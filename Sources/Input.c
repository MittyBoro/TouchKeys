#include "Input.h"
#include <ApplicationServices/ApplicationServices.h>
#include <dlfcn.h>
#include <pthread.h>
#include <math.h>
#include <string.h>
#include <time.h>

// Contact record layout of the arm64 MultitouchSupport driver.
typedef struct {
    int frame; double time;
    int path, state, finger, hand;
    float x, y, vx, vy;
    float tail[12];
} Contact;
_Static_assert(sizeof(Contact) == 96, "Unexpected contact layout");
typedef void (*Frame)(void *, Contact *, size_t, double, size_t);
static void *(*createDevice)(void);
static void (*releaseDevice)(void *);
static void (*subscribe)(void *, Frame), (*unsubscribe)(void *, Frame);
static int (*start)(void *, int), (*stop)(void *);
static void *device;
static GestureSink sendGesture;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static bool tapEnabled, swipeEnabled, musicEnabled, volumeEnabled, playbackEnabled;
typedef struct { int path; float x,y; } Origin;
typedef struct {
    int peak, seen, previous;
    bool cancelled, moved, fired;
    double start, releaseTime;
    bool awaitingRelease;
    Origin origins[4];
    float pairX, pairY;
    bool trackingVolume;
    float volumeAnchor;
    int volumeSteps;
    CGPoint cursor;
} Stroke;
static Stroke stroke;

// Scroll events can arrive after the final contact, followed by momentum.
typedef struct {
    bool blocking, released;
    uint64_t releaseTime;
} ScrollFilter;
static ScrollFilter scrollFilter;

static void updateScroll(ScrollFilter *filter, int n, uint64_t now) {
    if (n == 3) {
        *filter = (ScrollFilter){.blocking=true};
    } else if (n > 3 || (n && filter->released)) {
        *filter = (ScrollFilter){0};
    } else if (!n && filter->blocking && !filter->released) {
        filter->released = true;
        filter->releaseTime = now;
    }
}

static bool suppressScroll(ScrollFilter filter, bool momentum, uint64_t now) {
    if (!filter.blocking) return false;
    if (!filter.released) return true;
    return now - filter.releaseTime < (momentum ? 3000000000ULL : 80000000ULL);
}

bool inputSuppressScroll(bool momentum) {
    pthread_mutex_lock(&lock);
    ScrollFilter filter = scrollFilter;
    pthread_mutex_unlock(&lock);
    return suppressScroll(filter, momentum, clock_gettime_nsec_np(CLOCK_UPTIME_RAW));
}

static int volumeMovement(Stroke *s, float dy) {
    // One step per 7% of the pad after the initial 11% activation threshold.
    const float step = .07f;
    if (!s->trackingVolume) {
        s->trackingVolume = true;
        s->volumeAnchor = copysignf(.11f - step, dy);
    }
    float delta = dy - s->volumeAnchor;
    if (!isfinite(delta) || fabsf(delta) > 1.0f) return 0;
    // Keep exact step boundaries stable across small floating-point errors.
    int steps = (int)((delta + copysignf(.000001f, delta)) / step);
    if (!steps) return 0;
    s->volumeAnchor += steps * step;
    s->volumeSteps = steps > 0 ? steps : -steps;
    return steps > 0 ? TouchVolumeUp : TouchVolumeDown;
}

static inline bool movedBeyondTap(float dx, float dy) {
    return fabsf(dx) > .035f || fabsf(dy) > .045f;
}

static int recognize(Stroke *s, Contact *data, size_t length, double now, CGPoint *location) {
    // The first frame established the origin and release state. Until another
    // finger joins, only movement that rules out a tap can change the stroke.
    if (length == 1 && s->peak == 1 && s->seen == 1 &&
        (data->state == 3 || data->state == 4) && data->path == s->origins[0].path) {
        if (!s->moved)
            s->moved = movedBeyondTap(data->x - s->origins[0].x, data->y - s->origins[0].y);
        return 0;
    }
    Contact *active[4]; int n = 0;
    for (size_t i = 0; i < length; ++i) {
        if (data[i].state != 3 && data[i].state != 4) continue;
        if (n < 4) active[n] = &data[i];
        ++n;
    }
    if (s == &stroke && (musicEnabled || volumeEnabled)) {
        bool releasing = !n && scrollFilter.blocking && !scrollFilter.released;
        // A four-finger swipe may end with three fingers still touching.
        updateScroll(&scrollFilter, n == 3 && s->peak >= 4 ? 4 : n, releasing ? clock_gettime_nsec_np(CLOCK_UPTIME_RAW) : 0);
    }
    if (n != 3 || !volumeEnabled) s->trackingVolume = false;
    // A brief loss of all contacts can occur while fingers slide. Rearm only
    // after an uninterrupted release; the next frame is enough even after idle.
    if (s->fired && !s->trackingVolume) {
        const double releaseInterval = 0.08;
        if (!n) {
            if (!s->awaitingRelease) {
                s->awaitingRelease = true;
                s->releaseTime = now;
            }
            return 0;
        }
        if (!s->awaitingRelease || now - s->releaseTime < releaseInterval) {
            s->awaitingRelease = false;
            return 0;
        }
        memset(s, 0, sizeof(*s));
    }
    if (!n) {
        int action = 0;
        if (!s->moved && !s->cancelled && now - s->start <= 0.28) {
            if (s->peak == 3 && tapEnabled) action = TouchMiddleClick;
            if (s->peak == 4 && playbackEnabled) action = TouchPlayPause;
        }
        *location = s->cursor;
        memset(s, 0, sizeof(*s));
        return action;
    }
    if (!s->peak) s->start = now;
    if (n > s->peak) s->peak = n;
    if (n > 4 || (n == 4 && !playbackEnabled)) s->cancelled = true;
    if (s->cancelled) return 0;
    float dxSum = 0, dySum = 0;
    bool allLeft = true, allRight = true, allUp = true, allDown = true;
    for (int i = 0; i < n; ++i) {
        Contact *c = active[i];
        int j = 0;
        while (j < s->seen && s->origins[j].path != c->path) ++j;
        if (j == s->seen) {
            if (j == 4 || (j == 3 && s->peak < 4)) { s->cancelled = true; return 0; }
            s->origins[s->seen++] = (Origin){c->path, c->x, c->y};
        }
        float dx = c->x - s->origins[j].x, dy = c->y - s->origins[j].y;
        if (movedBeyondTap(dx,dy)) s->moved = true;
        if ((musicEnabled || volumeEnabled) && n == 3) {
            dxSum += dx;
            dySum += dy;
            allLeft &= dx < -.06f;
            allRight &= dx > .06f;
            allUp &= dy > .06f;
            allDown &= dy < -.06f;
        }
    }
    // Once four fingers have touched, only a stationary tap is eligible.
    if (s->peak == 4) return 0;
    if (s->previous < 2 && n >= 2) {
        CGEventRef event = CGEventCreate(NULL);
        if (event) { s->cursor = CGEventGetLocation(event); CFRelease(event); }
        else s->cancelled = true;
        s->pairX = (active[0]->x + active[1]->x) / 2;
        s->pairY = (active[0]->y + active[1]->y) / 2;
    }
    s->previous = n;
    if (!s->cancelled && (musicEnabled || volumeEnabled) && n == 3) {
        float dx = dxSum / 3, dy = dySum / 3;
        if (s->trackingVolume) {
            *location = s->cursor;
            return volumeMovement(s,dy);
        }
        int action = 0;
        if ((allUp || allDown) && fabsf(dy) > .11f && fabsf(dy) > 1.6f * fabsf(dx)) {
            if (!volumeEnabled) { s->cancelled = true; return 0; }
            action = volumeMovement(s,dy);
        } else if ((allLeft || allRight) && fabsf(dx) > .11f && fabsf(dx) > 1.6f * fabsf(dy)) {
            if (!musicEnabled) { s->cancelled = true; return 0; }
            action = allLeft ? TouchPreviousTrack : TouchNextTrack;
        }
        if (action) {
            s->fired = true;
            *location = s->cursor;
            return action;
        }
    }
    if (!s->cancelled && swipeEnabled && n == 2 && s->peak == 2 && s->seen == 2) {
        float dx = (active[0]->x + active[1]->x)/2 - s->pairX;
        float dy = (active[0]->y + active[1]->y)/2 - s->pairY;
        if (fabsf(dy) > .11f && fabsf(dy) > 1.6f * fabsf(dx)) {
            s->fired = true;
            *location = s->cursor;
            return dy < 0 ? TouchSwipeDown : TouchSwipeUp;
        }
        if (fabsf(dx) > .11f && fabsf(dx) > 1.6f * fabsf(dy)) {
            s->fired = true;
            *location = s->cursor;
            return dx < 0 ? TouchSwipeLeft : TouchSwipeRight;
        }
    }
    return 0;
}
static void frame(void *sender, Contact *data, size_t count, double time, size_t serial) {
    CGPoint point = CGPointZero;
    pthread_mutex_lock(&lock);
    int action = sender == device ? recognize(&stroke, data, count, time, &point) : 0;
    int repeats = (action == TouchVolumeUp || action == TouchVolumeDown) ? stroke.volumeSteps : 1;
    GestureSink sink = sendGesture;
    pthread_mutex_unlock(&lock);
    if (action && sink) for (int i=0; i<repeats; ++i) sink(action, point.x, point.y);
}
void inputEnable(bool tap, bool swipe, bool music, bool volume, bool playback) {
    pthread_mutex_lock(&lock);
    if (!music && !volume) scrollFilter = (ScrollFilter){0};
    if (!volume) stroke.trackingVolume = false;
    tapEnabled = tap; swipeEnabled = swipe; musicEnabled = music; volumeEnabled = volume;
    playbackEnabled = playback;
    pthread_mutex_unlock(&lock);
}
bool inputStart(GestureSink sink) {
    if (device) return true;
    static void *lib;
    if (!lib) lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LOCAL|RTLD_LAZY);
    if (!lib) return false;
#define LOAD(dst, name) if (!(dst = dlsym(lib, name))) return false
    LOAD(createDevice, "MTDeviceCreateDefault"); LOAD(releaseDevice, "MTDeviceRelease");
    LOAD(subscribe, "MTRegisterContactFrameCallback"); LOAD(unsubscribe, "MTUnregisterContactFrameCallback");
    LOAD(start, "MTDeviceStart"); LOAD(stop, "MTDeviceStop");
#undef LOAD
    void *d = createDevice();
    if (!d) return false;
    pthread_mutex_lock(&lock);
    device = d; sendGesture = sink;
    pthread_mutex_unlock(&lock);
    subscribe(d, frame);
    if (start(d, 0) != 0) { inputStop(); return false; }
    return true;
}
void inputStop(void) {
    pthread_mutex_lock(&lock);
    void *d = device;
    scrollFilter = (ScrollFilter){0};
    device = NULL; sendGesture = NULL; memset(&stroke, 0, sizeof(stroke));
    pthread_mutex_unlock(&lock);
    if (d) { unsubscribe(d, frame); stop(d); releaseDevice(d); }
}
bool inputTest(void) {
    Stroke s = {0}; CGPoint p;
    Contact c[5] = {{.path=1,.state=4},{.path=2,.state=4},{.path=3,.state=4},{.path=4,.state=4},{.path=5,.state=4}};
    inputEnable(true,true,true,false,false);
    // A finger that moves and returns before two others join must not click.
    recognize(&s,c,1,.1,&p);
    c[0].x = .05f;
    if (recognize(&s,c,1,.12,&p)) return false;
    c[0].x = 0;
    recognize(&s,c,1,.14,&p);
    recognize(&s,c,3,.16,&p);
    if (recognize(&s,c,0,.18,&p)) return false;
    // The very first two-finger movement must still trigger a swipe.
    recognize(&s,c,1,.3,&p);
    recognize(&s,c,1,.32,&p);
    recognize(&s,c,2,.34,&p);
    c[0].x = c[1].x = .12f;
    if (recognize(&s,c,2,.36,&p)!=TouchSwipeRight) return false;
    recognize(&s,c,0,.38,&p);
    c[0].x = c[1].x = 0;
    recognize(&s,c,1,1,&p); recognize(&s,c,3,1.04,&p); recognize(&s,c,2,1.08,&p);
    if (recognize(&s,c,0,1.12,&p)!=1) return false;
    recognize(&s,c,4,2,&p); recognize(&s,c,3,2.1,&p);
    if (recognize(&s,c,0,2.2,&p)) return false;
    inputEnable(true,true,true,true,true);
    if (recognize(&s,c,3,2.3,&p) || recognize(&s,c,4,2.32,&p) ||
        recognize(&s,c,3,2.35,&p) || recognize(&s,c,1,2.38,&p) ||
        recognize(&s,c,0,2.4,&p)!=TouchPlayPause || recognize(&s,c,0,2.41,&p)) return false;
    recognize(&s,c,4,2.5,&p);
    if (recognize(&s,c,0,2.8,&p)) return false;
    recognize(&s,c,5,2.81,&p);
    recognize(&s,c,4,2.82,&p);
    if (recognize(&s,c,0,2.85,&p)) return false;
    inputEnable(false,false,false,false,true);
    recognize(&s,c,4,2.86,&p);
    if (recognize(&s,c,0,2.95,&p)!=TouchPlayPause) return false;
    inputEnable(true,true,true,false,true);
    recognize(&s,c,2,3,&p); c[0].y=c[1].y=-.2f;
    if (recognize(&s,c,2,3.2,&p)!=2 || recognize(&s,c,2,3.3,&p)) return false;
    recognize(&s,c,0,3.4,&p); recognize(&s,c,2,4,&p); c[0].y=c[1].y=0;
    if (recognize(&s,c,2,4.2,&p)!=3) return false;

    // Replay a down swipe over stacked windows. Each returned action would hit
    // the next window once the first app has been hidden.
    memset(&s, 0, sizeof(s));
    recognize(&s,c,2,5,&p);
    c[0].y=c[1].y=-.2f;
    if (recognize(&s,c,2,5.1,&p)!=2) return false;
    recognize(&s,c,0,5.12,&p);
    recognize(&s,c,0,5.13,&p);
    c[0].path=5; c[1].path=6;
    if (recognize(&s,c,2,5.14,&p)) return false;
    c[0].y=c[1].y=-.4f;
    if (recognize(&s,c,2,5.3,&p)) return false;
    if (recognize(&s,c,1,6,&p) || recognize(&s,c,2,6.1,&p)) return false;
    recognize(&s,c,0,6.2,&p);
    recognize(&s,c,2,6.4,&p);
    c[0].y=c[1].y=-.6f;
    if (recognize(&s,c,2,6.5,&p)!=TouchSwipeDown) return false;
    for (int action=TouchSwipeLeft; action<=TouchSwipeRight; ++action) {
        memset(&s, 0, sizeof(s));
        recognize(&s,c,2,7,&p);
        float dx = action == TouchSwipeLeft ? -.2f : .2f;
        c[0].x += dx;
        c[1].x += dx;
        if (recognize(&s,c,2,7.1,&p)!=action ||
            recognize(&s,c,2,7.2,&p) || recognize(&s,c,0,7.3,&p)) return false;
    }
    recognize(&s,c,3,8,&p);
    for (int i=0; i<3; ++i) c[i].y += .2f;
    if (recognize(&s,c,3,8.1,&p) || recognize(&s,c,0,8.2,&p)) return false;
    inputEnable(false,false,true,true,true);
    for (int action=TouchPreviousTrack; action<=TouchNextTrack; ++action) {
        memset(&s, 0, sizeof(s));
        recognize(&s,c,2,9,&p);
        recognize(&s,c,3,9.01,&p);
        float dx = action == TouchPreviousTrack ? -.2f : .2f;
        c[0].x += dx;
        c[1].x += dx;
        if (recognize(&s,c,3,9.05,&p)) return false;
        c[2].x += dx;
        if (recognize(&s,c,3,9.1,&p)!=action || recognize(&s,c,0,9.12,&p) ||
            recognize(&s,c,3,9.14,&p) || recognize(&s,c,0,9.2,&p)) return false;
    }
    recognize(&s,c,4,10,&p);
    for (int i=0; i<3; ++i) c[i].x += .2f;
    if (recognize(&s,c,3,10.1,&p) || recognize(&s,c,0,10.2,&p)) return false;
    inputEnable(true,true,false,true,false);
    recognize(&s,c,3,11,&p);
    for (int i=0; i<3; ++i) c[i].x -= .2f;
    if (recognize(&s,c,3,11.1,&p) || recognize(&s,c,0,11.2,&p)) return false;

    for (int action=TouchVolumeUp; action<=TouchVolumeDown; ++action) {
        bool volumeOnly = action == TouchVolumeDown;
        inputEnable(!volumeOnly,!volumeOnly,!volumeOnly,true,false);
        memset(&s, 0, sizeof(s));
        recognize(&s,c,3,12,&p);
        float dy = action == TouchVolumeUp ? .13f : -.13f;
        c[0].y += dy;
        c[1].y += dy;
        if (recognize(&s,c,3,12.05,&p)) return false;
        c[2].y += dy;
        if (recognize(&s,c,3,12.1,&p)!=action || s.volumeSteps!=1) return false;
        if (recognize(&s,c,3,12.11,&p)) return false;
        for (int i=0; i<3; ++i) c[i].y += 2*dy;
        if (recognize(&s,c,3,12.15,&p)!=action || s.volumeSteps!=4) return false;
        for (int i=0; i<3; ++i) c[i].y -= dy;
        int reverse = action == TouchVolumeUp ? TouchVolumeDown : TouchVolumeUp;
        if (recognize(&s,c,3,12.17,&p)!=reverse || s.volumeSteps!=1) return false;
        if (recognize(&s,c,2,12.2,&p) || recognize(&s,c,0,12.25,&p)) return false;
    }
    // A single fast frame and many small frames must give the same total.
    for (int frames=1; frames<=40; frames+=39) {
        memset(&s, 0, sizeof(s));
        for (int i=0; i<3; ++i) c[i].y = .2f;
        recognize(&s,c,3,12.4,&p);
        int total = 0;
        for (int j=1; j<=frames; ++j) {
            for (int i=0; i<3; ++i) c[i].y = .2f + .39f*j/frames;
            int action = recognize(&s,c,3,12.4+.01*j,&p);
            if (action && action!=TouchVolumeUp) return false;
            if (action) total += s.volumeSteps;
        }
        if (total!=5 || recognize(&s,c,0,12.85,&p)) return false;
    }
    inputEnable(true,true,true,true,true);
    recognize(&s,c,3,13,&p);
    for (int i=0; i<3; ++i) { c[i].x += .2f; c[i].y += .2f; }
    if (recognize(&s,c,3,13.1,&p) || recognize(&s,c,0,13.2,&p)) return false;
    recognize(&s,c,4,14,&p);
    for (int i=0; i<3; ++i) c[i].y -= .2f;
    if (recognize(&s,c,3,14.1,&p) || recognize(&s,c,0,14.2,&p)) return false;

    recognize(&s,c,4,15,&p);
    c[3].x += .08f;
    if (recognize(&s,c,4,15.1,&p) || recognize(&s,c,0,15.2,&p)) return false;

    ScrollFilter filter = {0};
    updateScroll(&filter,2,0);
    if (suppressScroll(filter,false,0)) return false;
    updateScroll(&filter,3,1);
    if (!suppressScroll(filter,false,1)) return false;
    updateScroll(&filter,2,2);
    if (!suppressScroll(filter,false,2)) return false;
    updateScroll(&filter,0,3);
    if (!suppressScroll(filter,false,4) || !suppressScroll(filter,true,200000000) ||
        suppressScroll(filter,false,200000000)) return false;
    updateScroll(&filter,2,5);
    return !suppressScroll(filter,false,6) && !suppressScroll(filter,true,6);
}

#include "Input.h"
#include <ApplicationServices/ApplicationServices.h>
#include <dlfcn.h>
#include <pthread.h>
#include <math.h>
#include <string.h>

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
static bool tapEnabled, swipeEnabled;
typedef struct { int path; float x,y; } Origin;
typedef struct {
    int peak, seen, previous;
    bool cancelled, moved, fired;
    double start, releaseTime;
    bool awaitingRelease;
    Origin origins[3];
    float pairX, pairY;
    CGPoint cursor;
} Stroke;
static Stroke stroke;

static int recognize(Stroke *s, Contact *data, size_t length, double now, CGPoint *location) {
    Contact *active[3]; int n = 0;
    for (size_t i = 0; i < length; ++i) {
        if (data[i].state != 3 && data[i].state != 4) continue;
        if (n < 3) active[n] = &data[i];
        ++n;
    }
    // A brief loss of both contacts can occur while fingers slide. Rearm only
    // after an uninterrupted release; the next frame is enough even after idle.
    if (s->fired) {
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
        bool click = tapEnabled && s->peak == 3 && !s->moved && !s->cancelled &&
                     !s->fired && now - s->start <= 0.28;
        *location = s->cursor;
        memset(s, 0, sizeof(*s));
        return click ? 1 : 0;
    }
    if (!s->peak) s->start = now;
    if (n > s->peak) s->peak = n;
    if (n > 3) s->cancelled = true;
    if (s->cancelled || s->fired) return 0;
    for (int i = 0; i < n; ++i) {
        Contact *c = active[i];
        int j = 0;
        while (j < s->seen && s->origins[j].path != c->path) ++j;
        if (j == s->seen) {
            if (j == 3) { s->cancelled = true; return 0; }
            s->origins[s->seen++] = (Origin){c->path, c->x, c->y};
        }
        if (fabsf(c->x - s->origins[j].x) > .035f ||
            fabsf(c->y - s->origins[j].y) > .045f) s->moved = true;
    }
    if (s->previous < 2 && n >= 2) {
        CGEventRef event = CGEventCreate(NULL);
        if (event) { s->cursor = CGEventGetLocation(event); CFRelease(event); }
        else s->cancelled = true;
        s->pairX = (active[0]->x + active[1]->x) / 2;
        s->pairY = (active[0]->y + active[1]->y) / 2;
    }
    s->previous = n;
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
    GestureSink sink = sendGesture;
    pthread_mutex_unlock(&lock);
    if (action && sink) sink(action, point.x, point.y);
}
void inputEnable(bool tap, bool swipe) {
    pthread_mutex_lock(&lock);
    tapEnabled = tap; swipeEnabled = swipe;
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
    device = NULL; sendGesture = NULL; memset(&stroke, 0, sizeof(stroke));
    pthread_mutex_unlock(&lock);
    if (d) { unsubscribe(d, frame); stop(d); releaseDevice(d); }
}
bool inputTest(void) {
    Stroke s = {0}; CGPoint p;
    Contact c[4] = {{.path=1,.state=4},{.path=2,.state=4},{.path=3,.state=4},{.path=4,.state=4}};
    inputEnable(true,true);
    recognize(&s,c,1,1,&p); recognize(&s,c,3,1.04,&p); recognize(&s,c,2,1.08,&p);
    if (recognize(&s,c,0,1.12,&p)!=1) return false;
    recognize(&s,c,4,2,&p); recognize(&s,c,3,2.1,&p);
    if (recognize(&s,c,0,2.2,&p)) return false;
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
    return !recognize(&s,c,3,8.1,&p) && !recognize(&s,c,0,8.2,&p);
}

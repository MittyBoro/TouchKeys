#pragma once
#include <stdbool.h>
enum {
    TouchMiddleClick = 1, TouchSwipeDown, TouchSwipeUp, TouchSwipeLeft, TouchSwipeRight,
    TouchPreviousTrack, TouchNextTrack, TouchVolumeUp, TouchVolumeDown, TouchPlayPause
};
typedef void (*GestureSink)(int action, double x, double y);
bool inputStart(GestureSink sink);
void inputStop(void);
void inputEnable(bool tap, bool swipe, bool music, bool volume, bool playback);
bool inputSuppressScroll(bool momentum);
bool inputTest(void);

#pragma once
#include <stdbool.h>
enum {
    TouchMiddleClick = 1, TouchSwipeDown, TouchSwipeUp, TouchSwipeLeft, TouchSwipeRight
};
typedef void (*GestureSink)(int action, double x, double y);
bool inputStart(GestureSink sink);
void inputStop(void);
void inputEnable(bool tap, bool swipe);
bool inputTest(void);

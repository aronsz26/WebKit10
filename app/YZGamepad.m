#import "YZGamepad.h"
#import "YozoraGamepad.h"
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <pthread.h>

// the ios 5 sdk has no GameController headers
@protocol YZPadInput
- (float)value;
@end
@protocol YZPadDirection
- (id<YZPadInput>)xAxis;
- (id<YZPadInput>)yAxis;
- (id<YZPadInput>)up;
- (id<YZPadInput>)down;
- (id<YZPadInput>)left;
- (id<YZPadInput>)right;
@end
@protocol YZExtendedPad
- (id<YZPadDirection>)leftThumbstick;
- (id<YZPadDirection>)rightThumbstick;
- (id<YZPadDirection>)dpad;
- (id<YZPadInput>)buttonA;
- (id<YZPadInput>)buttonB;
- (id<YZPadInput>)buttonX;
- (id<YZPadInput>)buttonY;
- (id<YZPadInput>)leftShoulder;
- (id<YZPadInput>)rightShoulder;
- (id<YZPadInput>)leftTrigger;
- (id<YZPadInput>)rightTrigger;
- (id<YZPadInput>)buttonOptions;
- (id<YZPadInput>)buttonMenu;
- (id<YZPadInput>)leftThumbstickButton;
- (id<YZPadInput>)rightThumbstickButton;
- (id<YZPadInput>)buttonHome;
@end
@protocol YZController
+ (NSArray *)controllers;
- (id<YZExtendedPad, NSObject>)extendedGamepad;
@end

static Class<YZController> controllerClass;
static pthread_mutex_t padLock = PTHREAD_MUTEX_INITIALIZER;
static const yozora_core *requestedPage;
static const yozora_core *pollingPage;
static const yozora_core *samplePage;
static yozora_gamepad sample;

static int YZReadGamepad(const yozora_core *core, yozora_gamepad *out) {
    pthread_mutex_lock(&padLock);
    requestedPage = core;
    int connected = core && samplePage == core;
    if (connected)
        *out = sample;
    pthread_mutex_unlock(&padLock);
    return connected;
}

void YZGamepadStart(void) {
    if ([[[UIDevice currentDevice] systemVersion] integerValue] >= 8)
        yozora_set_gamepad_reader(YZReadGamepad);
}

static void YZLoadGameController(void) {
    // keep the framework loaded for the lifetime of its Objective-C classes
    if (!dlopen("/System/Library/Frameworks/GameController.framework/GameController", RTLD_LAZY | RTLD_LOCAL)) {
        NSLog(@"yozora: GameController unavailable: %s", dlerror());
        return;
    }
    Class cls = NSClassFromString(@"GCController");
    if ([cls respondsToSelector:@selector(controllers)] && [cls instancesRespondToSelector:@selector(extendedGamepad)])
        controllerClass = cls;
}

void YZGamepadReset(void) {
    pthread_mutex_lock(&padLock);
    requestedPage = NULL;
    pollingPage = NULL;
    samplePage = NULL;
    pthread_mutex_unlock(&padLock);
}

void YZGamepadFrame(const yozora_core *core) {
    if (!core)
        return;
    // WebCore never waits on UIKit, and pages that do not poll cost no controller reads
    pthread_mutex_lock(&padLock);
    BOOL wanted = requestedPage == core || pollingPage == core;
    pollingPage = requestedPage;
    requestedPage = NULL;
    if (!wanted || samplePage != core)
        samplePage = NULL;
    pthread_mutex_unlock(&padLock);
    if (!wanted)
        return;
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) {
        YZGamepadReset();
        return;
    }
    // keep GameController and its initializers out of the ios 9 launch path
    static dispatch_once_t once;
    dispatch_once(&once, ^{ YZLoadGameController(); });
    if (!controllerClass)
        return;
    for (id<YZController> controller in [controllerClass controllers]) {
        id<YZExtendedPad, NSObject> pad = [controller extendedGamepad];
        if (!pad)
            continue;
        id<YZPadDirection> left = [pad leftThumbstick], right = [pad rightThumbstick], cross = [pad dpad];
        yozora_gamepad state = {
            {[[left xAxis] value], -[[left yAxis] value], [[right xAxis] value], -[[right yAxis] value]},
            {[[pad buttonA] value], [[pad buttonB] value], [[pad buttonX] value], [[pad buttonY] value],
             [[pad leftShoulder] value], [[pad rightShoulder] value], [[pad leftTrigger] value], [[pad rightTrigger] value],
             0, 0, 0, 0, [[cross up] value], [[cross down] value], [[cross left] value], [[cross right] value], 0}
        };
        if ([pad respondsToSelector:@selector(buttonOptions)]) state.buttons[8] = [[pad buttonOptions] value];
        if ([pad respondsToSelector:@selector(buttonMenu)]) state.buttons[9] = [[pad buttonMenu] value];
        if ([pad respondsToSelector:@selector(leftThumbstickButton)]) state.buttons[10] = [[pad leftThumbstickButton] value];
        if ([pad respondsToSelector:@selector(rightThumbstickButton)]) state.buttons[11] = [[pad rightThumbstickButton] value];
        if ([pad respondsToSelector:@selector(buttonHome)]) state.buttons[16] = [[pad buttonHome] value];
        pthread_mutex_lock(&padLock);
        sample = state;
        samplePage = core;
        pthread_mutex_unlock(&padLock);
        return;
    }
    pthread_mutex_lock(&padLock);
    samplePage = NULL;
    pthread_mutex_unlock(&padLock);
}

#import <UIKit/UIKit.h>
#import <notify.h>
#import "PIIslandManager.h"

static int gPILockStateNotifyToken = -1;

static void PIRegisterLockStateObserver(void) {
    if (gPILockStateNotifyToken != -1) return;

    notify_register_dispatch("com.apple.springboard.lockstate",
                             &gPILockStateNotifyToken,
                             dispatch_get_main_queue(),
                             ^(int token) {
        uint64_t state = 0;
        notify_get_state(token, &state);
        [[PIIslandManager sharedManager] setLockScreenVisible:(state != 0)];
    });

    // 读取一次初始锁屏状态
    uint64_t initialState = 0;
    if (gPILockStateNotifyToken != -1) {
        notify_get_state(gPILockStateNotifyToken, &initialState);
        [[PIIslandManager sharedManager] setLockScreenVisible:(initialState != 0)];
    }
}

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PIRegisterLockStateObserver();
        [[PIIslandManager sharedManager] start];
    });
}

%end

%ctor {
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    if ([bundleID isEqualToString:@"com.apple.springboard"]) {
        %init;
    }
}

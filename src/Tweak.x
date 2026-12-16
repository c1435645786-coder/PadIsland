#import <UIKit/UIKit.h>
#import <notify.h>
#import "PIIslandManager.h"
#import "PIAppCleaner.h"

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

// 监听 iPadOS 15 多任务卡片网格激活/退出（SBAppSwitcherScrollView 经长期验证最稳健）
%hook SBAppSwitcherScrollView

- (void)setScrollEnabled:(BOOL)enabled {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[PIIslandManager sharedManager] setSwitcherVisibleHint:enabled];
    });
}

%end

// 辅助监听 Fluid Switcher 视图消失，彻底杜绝按钮残留
%hook SBFluidSwitcherViewController

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![[PIAppCleaner sharedCleaner] isMainSwitcherVisible]) {
            [[PIIslandManager sharedManager] setSwitcherVisibleHint:NO];
        }
    });
}

%end

%ctor {
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    if ([bundleID isEqualToString:@"com.apple.springboard"]) {
        %init;
    }
}

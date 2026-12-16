#import "PIAppCleaner.h"
#import <objc/message.h>

@protocol PIDisplayItemStub <NSObject>
@optional
- (NSString *)bundleIdentifier;
@end

@protocol PIAppLayoutStub <NSObject>
@optional
- (NSArray *)allItems;
- (NSDictionary *)rolesToLayoutItemsMap;
@end

@implementation PIAppCleaner

+ (instancetype)sharedCleaner {
    static PIAppCleaner *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (nullable id)activeSwitcherCoordinator {
    // iOS 15.2 / iPadOS 15.2 优先尝试 SBMainSwitcherControllerCoordinator，再回退 SBMainSwitcherViewController
    NSArray<NSString *> *classNames = @[
        @"SBMainSwitcherControllerCoordinator",
        @"SBMainSwitcherViewController"
    ];

    SEL sharedSel = @selector(sharedInstance);
    for (NSString *name in classNames) {
        Class cls = NSClassFromString(name);
        if (cls && [cls respondsToSelector:sharedSel]) {
            id instance = ((id (*)(id, SEL))objc_msgSend)(cls, sharedSel);
            if (instance) {
                return instance;
            }
        }
    }
    return nil;
}

- (nullable NSArray *)fetchRecentAppLayoutsFromSwitcher:(id)switcher {
    if (!switcher) return nil;
    SEL recentSel = @selector(recentAppLayouts);
    if ([switcher respondsToSelector:recentSel]) {
        id result = ((id (*)(id, SEL))objc_msgSend)(switcher, recentSel);
        if ([result isKindOfClass:[NSArray class]]) {
            return [(NSArray *)result copy];
        }
    }
    return nil;
}

- (BOOL)isMainSwitcherVisible {
    id switcher = [self activeSwitcherCoordinator];
    if (!switcher) return NO;

    SEL mainVisSel = @selector(isMainSwitcherVisible);
    if ([switcher respondsToSelector:mainVisSel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(switcher, mainVisSel);
    }

    SEL anyVisSel = @selector(isAnySwitcherVisible);
    if ([switcher respondsToSelector:anyVisSel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(switcher, anyVisSel);
    }

    return NO;
}

- (NSInteger)recentAppLayoutCount {
    id switcher = [self activeSwitcherCoordinator];
    NSArray *layouts = [self fetchRecentAppLayoutsFromSwitcher:switcher];
    return (NSInteger)layouts.count;
}

- (nullable NSString *)currentNowPlayingBundleID {
    Class sbMediaClass = NSClassFromString(@"SBMediaController");
    SEL sharedSel = @selector(sharedInstance);
    if (!sbMediaClass || ![sbMediaClass respondsToSelector:sharedSel]) {
        return nil;
    }

    id mediaCtrl = ((id (*)(id, SEL))objc_msgSend)(sbMediaClass, sharedSel);
    if (!mediaCtrl) return nil;

    // 仅在真正在播放时才保留
    SEL isPlayingSel = @selector(isPlaying);
    if ([mediaCtrl respondsToSelector:isPlayingSel]) {
        BOOL playing = ((BOOL (*)(id, SEL))objc_msgSend)(mediaCtrl, isPlayingSel);
        if (!playing) return nil;
    }

    SEL nowAppSel = @selector(nowPlayingApplication);
    if ([mediaCtrl respondsToSelector:nowAppSel]) {
        id app = ((id (*)(id, SEL))objc_msgSend)(mediaCtrl, nowAppSel);
        SEL bidSel = @selector(bundleIdentifier);
        if (app && [app respondsToSelector:bidSel]) {
            id bid = ((id (*)(id, SEL))objc_msgSend)(app, bidSel);
            if ([bid isKindOfClass:[NSString class]]) {
                return (NSString *)bid;
            }
        }
    }
    return nil;
}

- (NSArray<NSString *> *)bundleIdentifiersInLayout:(id)layout {
    NSMutableArray<NSString *> *bids = [NSMutableArray array];
    if (!layout) return bids;

    if ([layout respondsToSelector:@selector(allItems)]) {
        NSArray *items = [(id<PIAppLayoutStub>)layout allItems];
        if ([items isKindOfClass:[NSArray class]]) {
            for (id item in items) {
                if ([item respondsToSelector:@selector(bundleIdentifier)]) {
                    NSString *bid = [(id<PIDisplayItemStub>)item bundleIdentifier];
                    if ([bid isKindOfClass:[NSString class]] && bid.length > 0) {
                        [bids addObject:bid];
                    }
                }
            }
        }
    }

    if (bids.count == 0 && [layout respondsToSelector:@selector(rolesToLayoutItemsMap)]) {
        NSDictionary *map = [(id<PIAppLayoutStub>)layout rolesToLayoutItemsMap];
        if ([map isKindOfClass:[NSDictionary class]]) {
            for (id item in map.allValues) {
                if ([item respondsToSelector:@selector(bundleIdentifier)]) {
                    NSString *bid = [(id<PIDisplayItemStub>)item bundleIdentifier];
                    if ([bid isKindOfClass:[NSString class]] && bid.length > 0) {
                        [bids addObject:bid];
                    }
                }
            }
        }
    }

    return bids;
}

- (NSInteger)killAllBackgroundAppsPreservingNowPlaying:(BOOL)preserveNowPlaying {
    id switcher = [self activeSwitcherCoordinator];
    if (!switcher) return 0;

    NSArray *layouts = [self fetchRecentAppLayoutsFromSwitcher:switcher];
    if (layouts.count == 0) return 0;

    NSString *nowPlayingBID = preserveNowPlaying ? [self currentNowPlayingBundleID] : nil;

    SEL deleteLayoutSel = @selector(_deleteAppLayout:forReason:);
    SEL deleteByBIDSel = @selector(_deleteAppLayoutsMatchingBundleIdentifier:);
    BOOL canDeleteLayout = [switcher respondsToSelector:deleteLayoutSel];
    BOOL canDeleteByBID = [switcher respondsToSelector:deleteByBIDSel];

    if (!canDeleteLayout && !canDeleteByBID) {
        return 0;
    }

    NSInteger killedCount = 0;
    NSMutableSet<NSString *> *deletedBundleIDs = [NSMutableSet set];

    for (id layout in layouts) {
        NSArray<NSString *> *bids = [self bundleIdentifiersInLayout:layout];
        if (nowPlayingBID.length > 0 && [bids containsObject:nowPlayingBID]) {
            continue;
        }

        if (canDeleteLayout) {
            // reason = 1 对应用户上滑移除卡片的原生关闭流程（兼容 iPad 分屏卡片）
            ((void (*)(id, SEL, id, long long))objc_msgSend)(switcher, deleteLayoutSel, layout, 1);
            killedCount++;
        } else if (canDeleteByBID) {
            BOOL anyDeleted = NO;
            for (NSString *bid in bids) {
                if ([deletedBundleIDs containsObject:bid]) continue;
                [deletedBundleIDs addObject:bid];
                ((void (*)(id, SEL, id))objc_msgSend)(switcher, deleteByBIDSel, bid);
                anyDeleted = YES;
            }
            if (anyDeleted) {
                killedCount++;
            }
        }
    }

    return killedCount;
}

- (void)returnToHomeScreen {
    // 1. 优先调用 SBUIController 原生 Home 键单按退回主屏幕（iPad 6 最丝滑）
    Class uiCtrlCls = NSClassFromString(@"SBUIController");
    SEL sharedSel = @selector(sharedInstance);
    if (uiCtrlCls && [uiCtrlCls respondsToSelector:sharedSel]) {
        id uiCtrl = ((id (*)(id, SEL))objc_msgSend)(uiCtrlCls, sharedSel);
        if (uiCtrl) {
            SEL homeUpSel = @selector(handleHomeButtonSinglePressUp);
            if ([uiCtrl respondsToSelector:homeUpSel]) {
                ((void (*)(id, SEL))objc_msgSend)(uiCtrl, homeUpSel);
                return;
            }
            SEL menuSel = @selector(clickedMenuButton);
            if ([uiCtrl respondsToSelector:menuSel]) {
                ((BOOL (*)(id, SEL))objc_msgSend)(uiCtrl, menuSel);
                return;
            }
        }
    }

    // 2. 兜底调用 Switcher 自身的退回/切换方法
    id switcher = [self activeSwitcherCoordinator];
    if (switcher) {
        SEL dismissSel = @selector(dismissSwitcherAnimated:completion:);
        if ([switcher respondsToSelector:dismissSel]) {
            ((void (*)(id, SEL, BOOL, id))objc_msgSend)(switcher, dismissSel, YES, nil);
            return;
        }
        SEL toggleSel = @selector(toggleMainSwitcherWithSource:);
        if ([switcher respondsToSelector:toggleSel]) {
            ((BOOL (*)(id, SEL, long long))objc_msgSend)(switcher, toggleSel, 1);
            return;
        }
    }
}

@end

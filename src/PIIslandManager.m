#import "PIIslandManager.h"
#import "PIPreferences.h"
#import "PIMediaController.h"
#import "PIImageColorExtractor.h"
#import "PIAppCleaner.h"
#import "PISystemMonitor.h"
#import "PIIslandWindow.h"
#import "PIIslandView.h"
#import <CoreFoundation/CoreFoundation.h>

@interface PIIslandManager () <PIMediaControllerDelegate, PIIslandViewDelegate>

@property (nonatomic, strong, nullable) PIIslandWindow *overlayWindow;
@property (nonatomic, strong, nullable) PIIslandRootViewController *rootVC;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL isLockScreenVisible;
@property (nonatomic, assign) BOOL isSwitcherVisible;
@property (nonatomic, assign) BOOL isExpanded;
@property (nonatomic, assign) BOOL isScrubbing;
@property (nonatomic, assign) BOOL isShowingToast;
@property (nonatomic, assign) NSInteger sceneRetryCount;

@property (nonatomic, assign) NSUInteger lastExtractedArtworkHash;
@property (nonatomic, strong, nullable) UIColor *cachedArtworkColor;

@property (nonatomic, strong, nullable) NSTimer *progressTimer;
@property (nonatomic, strong, nullable) NSTimer *autoCollapseTimer;
@property (nonatomic, strong, nullable) NSTimer *idleClockTimer;
@property (nonatomic, strong, nullable) NSTimer *systemMonitorTimer;
@property (nonatomic, strong, nullable) NSTimer *toastDismissTimer;
@property (nonatomic, strong) NSDateFormatter *clockFormatter;

- (void)syncStateAnimated:(BOOL)animated;
- (void)syncCleanerButtonAnimated:(BOOL)animated;
- (void)performBackgroundCleanupFromSwitcher:(BOOL)fromSwitcher;
- (void)startSystemMonitorTimer;
- (void)stopSystemMonitorTimer;

@end

static void PIPreviewDarwinCallback(CFNotificationCenterRef center,
                                    void *observer,
                                    CFStringRef name,
                                    const void *object,
                                    CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        PIIslandManager *mgr = [PIIslandManager sharedManager];
        [[PIMediaController sharedController] toggleDemoMode];
        if ([PIMediaController sharedController].isDemoModeActive) {
            mgr.isExpanded = YES;
            [mgr syncStateAnimated:YES];
        } else {
            mgr.isExpanded = NO;
            [mgr syncStateAnimated:YES];
        }
    });
}

@implementation PIIslandManager

+ (instancetype)sharedManager {
    static PIIslandManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _clockFormatter = [[NSDateFormatter alloc] init];
        _clockFormatter.dateFormat = @"HH:mm";
    }
    return self;
}

- (void)start {
    if (self.started) return;
    self.started = YES;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handlePreferencesChanged)
                                                 name:kPIPrefsDidChangeLocalNotification
                                               object:nil];

    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self,
        PIPreviewDarwinCallback,
        (__bridge CFStringRef)kPIPrefsTogglePreviewNotification,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );

    [self attachOverlayWindowWithRetry];
}

- (nullable UIWindowScene *)findSpringBoardWindowScene {
    NSSet<UIScene *> *scenes = [UIApplication sharedApplication].connectedScenes;
    UIWindowScene *fallbackScene = nil;

    for (UIScene *scene in scenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            return ws;
        }
        if (!fallbackScene) {
            fallbackScene = ws;
        }
    }
    return fallbackScene;
}

- (void)attachOverlayWindowWithRetry {
    UIWindowScene *scene = [self findSpringBoardWindowScene];
    if (!scene) {
        if (self.sceneRetryCount < 20) {
            self.sceneRetryCount++;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self attachOverlayWindowWithRetry];
            });
        }
        return;
    }

    if (self.overlayWindow) return;

    PIIslandRootViewController *rootVC = [[PIIslandRootViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    rootVC.onBackdropTapped = ^{
        [weakSelf collapseIslandAnimated:YES];
    };
    rootVC.onCleanerButtonTapped = ^{
        [weakSelf performBackgroundCleanupFromSwitcher:YES];
    };
    [rootVC loadViewIfNeeded];

    PIIslandWindow *window = [[PIIslandWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelAlert + 200.0;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = YES;
    window.rootViewController = rootVC;
    window.islandView = rootVC.islandView;
    window.cleanerButton = rootVC.cleanerButton;
    rootVC.islandView.delegate = self;
    window.hidden = NO;

    self.rootVC = rootVC;
    self.overlayWindow = window;

    [self applyPreferencesToUI];
    [self startIdleClockTimer];

    PIMediaController *media = [PIMediaController sharedController];
    media.delegate = self;
    [media startMonitoring];
}

#pragma mark - Lock Screen, Switcher & Preferences

- (void)setLockScreenVisible:(BOOL)locked {
    if (self.isLockScreenVisible == locked) return;
    self.isLockScreenVisible = locked;
    if (locked) {
        self.isExpanded = NO;
        self.isSwitcherVisible = NO;
        [self syncCleanerButtonAnimated:YES];
    }
    [self syncStateAnimated:YES];
}

- (void)setSwitcherVisibleHint:(BOOL)visible {
    if (self.isLockScreenVisible && visible) {
        return;
    }

    self.isSwitcherVisible = visible;
    [self syncCleanerButtonAnimated:YES];

    if (visible) {
        // 延迟复核一次 SpringBoard 真实多任务状态，彻底杜绝按钮误残留在桌面或 App 上
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.isSwitcherVisible) return;
            if (![[PIAppCleaner sharedCleaner] isMainSwitcherVisible]) {
                strongSelf.isSwitcherVisible = NO;
                [strongSelf syncCleanerButtonAnimated:YES];
            } else {
                // 更新一下最新卡片数量
                [strongSelf syncCleanerButtonAnimated:NO];
            }
        });
    }
}

- (void)syncCleanerButtonAnimated:(BOOL)animated {
    if (!self.rootVC) return;
    PIPreferences *prefs = [PIPreferences sharedPreferences];
    BOOL shouldShow = prefs.enableSwitcherCleaner && self.isSwitcherVisible && !self.isLockScreenVisible;
    NSInteger count = shouldShow ? [[PIAppCleaner sharedCleaner] recentAppLayoutCount] : 0;
    [self.rootVC setCleanerButtonVisible:shouldShow appCount:count animated:animated];
}

- (void)performBackgroundCleanup {
    [self performBackgroundCleanupFromSwitcher:NO];
}

- (void)performBackgroundCleanupFromSwitcher:(BOOL)fromSwitcher {
    PIPreferences *prefs = [PIPreferences sharedPreferences];
    PIAppCleaner *cleaner = [PIAppCleaner sharedCleaner];

    NSInteger killedCount = [cleaner killAllBackgroundAppsPreservingNowPlaying:prefs.cleanerKeepNowPlaying];

    // 如果来自多任务界面，立即收起清理按钮并按设置返回桌面
    if (fromSwitcher) {
        self.isSwitcherVisible = NO;
        [self syncCleanerButtonAnimated:YES];

        if (prefs.cleanerReturnHome) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [cleaner returnToHomeScreen];
            });
        }
    }

    // 等待内核回收已终止进程页面后采样真实剩余内存，并刷新媒体状态
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        [[PIMediaController sharedController] refreshNowPlayingInfo];
        PISystemMetrics *fresh = [[PISystemMonitor sharedMonitor] sampleMetrics];
        [strongSelf.rootVC.islandView updateIdleSystemMetrics:fresh];

        NSString *memStr = [fresh formattedAvailableMemory];
        if (killedCount > 0) {
            NSString *msg = [NSString stringWithFormat:@"已清 %ld 个后台 · 余 %@", (long)killedCount, memStr];
            [strongSelf showToastMessage:msg
                              symbolName:@"checkmark.circle.fill"
                               tintColor:[UIColor colorWithRed:0.24 green:0.86 blue:0.56 alpha:1.0]
                                duration:2.3];
        } else {
            NSString *msg = [NSString stringWithFormat:@"后台已清空 · 余 %@", memStr];
            [strongSelf showToastMessage:msg
                              symbolName:@"sparkles"
                               tintColor:[UIColor colorWithRed:0.35 green:0.78 blue:1.00 alpha:1.0]
                                duration:1.9];
        }
    });
}

- (void)showToastMessage:(NSString *)text
              symbolName:(NSString *)symbolName
               tintColor:(UIColor *)tintColor
                duration:(NSTimeInterval)duration {
    if (!self.rootVC) return;
    [self.toastDismissTimer invalidate];
    self.toastDismissTimer = nil;

    self.isExpanded = NO;
    self.isShowingToast = YES;
    [self.rootVC.islandView updateToastWithText:text symbolName:symbolName tintColor:tintColor];
    [self syncStateAnimated:YES];

    __weak typeof(self) weakSelf = self;
    self.toastDismissTimer = [NSTimer scheduledTimerWithTimeInterval:duration repeats:NO block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isShowingToast = NO;
        strongSelf.toastDismissTimer = nil;
        [strongSelf syncStateAnimated:YES];
    }];
}

- (void)handlePreferencesChanged {
    [self applyPreferencesToUI];
    [self syncStateAnimated:YES];
    [self syncCleanerButtonAnimated:YES];
}

- (void)applyPreferencesToUI {
    PIPreferences *prefs = [PIPreferences sharedPreferences];
    if (!self.rootVC) return;

    self.rootVC.islandView.tapToExpand = prefs.tapToExpand;
    self.rootVC.islandView.idleDisplayMode = prefs.idleDisplayMode;
    [self updateAccentColorForCurrentInfo];
    [self.rootVC updateIslandLayoutAnimated:YES];
    [self.rootVC updateCleanerButtonLayoutAnimated:YES];
}

- (void)updateAccentColorForCurrentInfo {
    PIPreferences *prefs = [PIPreferences sharedPreferences];
    if (!self.rootVC) return;

    if (!prefs.dynamicArtworkColor) {
        self.rootVC.islandView.accentColor = [prefs fallbackAccentColor];
        return;
    }

    PINowPlayingInfo *info = [PIMediaController sharedController].currentInfo;
    if (!info.hasMedia || !info.artwork) {
        self.rootVC.islandView.accentColor = [prefs fallbackAccentColor];
        return;
    }

    if (info.artworkHash != 0 && info.artworkHash == self.lastExtractedArtworkHash && self.cachedArtworkColor) {
        self.rootVC.islandView.accentColor = self.cachedArtworkColor;
        return;
    }

    NSUInteger targetHash = info.artworkHash;
    __weak typeof(self) weakSelf = self;
    [PIImageColorExtractor extractVibrantColorFromImage:info.artwork
                                               fallback:[prefs fallbackAccentColor]
                                             completion:^(UIColor *color) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.lastExtractedArtworkHash = targetHash;
        strongSelf.cachedArtworkColor = color;
        if ([PIPreferences sharedPreferences].dynamicArtworkColor) {
            strongSelf.rootVC.islandView.accentColor = color;
        }
    }];
}

#pragma mark - State Machine

- (PIIslandState)resolvedTargetState {
    if (self.isShowingToast && !self.isLockScreenVisible) {
        return PIIslandStateToast;
    }

    PIPreferences *prefs = [PIPreferences sharedPreferences];
    if (!prefs.enabled) {
        return PIIslandStateHidden;
    }
    if (self.isLockScreenVisible && prefs.hideOnLockScreen) {
        return PIIslandStateHidden;
    }

    PINowPlayingInfo *info = [PIMediaController sharedController].currentInfo;
    if (info.hasMedia) {
        return self.isExpanded ? PIIslandStateExpanded : PIIslandStateCompact;
    }

    return prefs.hideWhenIdle ? PIIslandStateHidden : PIIslandStateIdle;
}

- (void)syncStateAnimated:(BOOL)animated {
    if (!self.rootVC || !self.overlayWindow) return;

    PIIslandState target = [self resolvedTargetState];
    if (target != PIIslandStateExpanded) {
        self.isExpanded = NO;
    }

    self.overlayWindow.captureOutsideTaps = (target == PIIslandStateExpanded);
    [self.rootVC transitionIslandToState:target animated:animated];

    if (target == PIIslandStateExpanded) {
        [self startProgressTimer];
        [self resetAutoCollapseTimer];
    } else {
        [self stopProgressTimer];
        [self stopAutoCollapseTimer];
    }

    // 仅在待机微胶囊可见且启用监控模式时运行 1s 采样定时器，其余状态彻底休眠省电
    BOOL needSystemMonitor = (target == PIIslandStateIdle) &&
                             !self.isLockScreenVisible &&
                             ([PIPreferences sharedPreferences].idleDisplayMode != 3);
    if (needSystemMonitor) {
        [self startSystemMonitorTimer];
    } else {
        [self stopSystemMonitorTimer];
    }
}

- (void)expandIslandAnimated:(BOOL)animated {
    if (![PIMediaController sharedController].currentInfo.hasMedia) return;
    self.isShowingToast = NO;
    [self.toastDismissTimer invalidate];
    self.toastDismissTimer = nil;
    self.isExpanded = YES;
    [self syncStateAnimated:animated];
}

- (void)collapseIslandAnimated:(BOOL)animated {
    if (!self.isExpanded) return;
    self.isExpanded = NO;
    [self syncStateAnimated:animated];
}

#pragma mark - Timers

- (void)startProgressTimer {
    if (self.progressTimer) return;
    __weak typeof(self) weakSelf = self;
    self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.isScrubbing) return;
        PINowPlayingInfo *info = [PIMediaController sharedController].currentInfo;
        [strongSelf.rootVC.islandView updateProgressWithElapsed:[info currentEstimatedElapsedTime] duration:info.duration];
    }];
}

- (void)stopProgressTimer {
    [self.progressTimer invalidate];
    self.progressTimer = nil;
}

- (void)resetAutoCollapseTimer {
    [self stopAutoCollapseTimer];
    if (self.isScrubbing) return;

    NSTimeInterval timeout = [PIPreferences sharedPreferences].autoCollapseSeconds;
    if (timeout < 1.0) return;

    __weak typeof(self) weakSelf = self;
    self.autoCollapseTimer = [NSTimer scheduledTimerWithTimeInterval:timeout repeats:NO block:^(NSTimer *timer) {
        [weakSelf collapseIslandAnimated:YES];
    }];
}

- (void)stopAutoCollapseTimer {
    [self.autoCollapseTimer invalidate];
    self.autoCollapseTimer = nil;
}

- (void)startIdleClockTimer {
    [self updateIdleClock];
    if (self.idleClockTimer) return;
    __weak typeof(self) weakSelf = self;
    self.idleClockTimer = [NSTimer scheduledTimerWithTimeInterval:15.0 repeats:YES block:^(NSTimer *timer) {
        [weakSelf updateIdleClock];
    }];
}

- (void)updateIdleClock {
    if (!self.rootVC) return;
    NSString *timeStr = [self.clockFormatter stringFromDate:[NSDate date]];
    [self.rootVC.islandView updateIdleClockText:timeStr];
}

- (void)startSystemMonitorTimer {
    if (self.systemMonitorTimer) return;
    [[PISystemMonitor sharedMonitor] resetSpeedBaseline];
    PISystemMetrics *initial = [[PISystemMonitor sharedMonitor] sampleMetrics];
    [self.rootVC.islandView updateIdleSystemMetrics:initial];

    __weak typeof(self) weakSelf = self;
    self.systemMonitorTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.rootVC) return;
        PISystemMetrics *metrics = [[PISystemMonitor sharedMonitor] sampleMetrics];
        [strongSelf.rootVC.islandView updateIdleSystemMetrics:metrics];
    }];
}

- (void)stopSystemMonitorTimer {
    if (!self.systemMonitorTimer) return;
    [self.systemMonitorTimer invalidate];
    self.systemMonitorTimer = nil;
    [[PISystemMonitor sharedMonitor] resetSpeedBaseline];
}

#pragma mark - PIMediaControllerDelegate

- (void)mediaController:(PIMediaController *)controller didUpdateNowPlayingInfo:(PINowPlayingInfo *)info {
    if (!self.rootVC) return;
    [self.rootVC.islandView updateWithMediaInfo:info];
    [self updateAccentColorForCurrentInfo];
    if (!info.hasMedia) {
        self.isExpanded = NO;
    }
    [self syncStateAnimated:YES];
}

#pragma mark - PIIslandViewDelegate

- (void)islandViewDidRequestExpand:(PIIslandView *)islandView {
    [self expandIslandAnimated:YES];
}

- (void)islandViewDidRequestCollapse:(PIIslandView *)islandView {
    [self collapseIslandAnimated:YES];
}

- (void)islandViewDidRequestOpenApp:(PIIslandView *)islandView {
    [self collapseIslandAnimated:YES];
    [[PIMediaController sharedController] openNowPlayingApplication];
}

- (void)islandViewDidTapPrevious:(PIIslandView *)islandView {
    [[PIMediaController sharedController] previousTrack];
}

- (void)islandViewDidTapPlayPause:(PIIslandView *)islandView {
    [[PIMediaController sharedController] togglePlayPause];
}

- (void)islandViewDidTapNext:(PIIslandView *)islandView {
    [[PIMediaController sharedController] nextTrack];
}

- (void)islandView:(PIIslandView *)islandView didBeginScrubbing:(BOOL)scrubbing {
    self.isScrubbing = scrubbing;
    if (scrubbing) {
        [self stopAutoCollapseTimer];
    } else {
        [self resetAutoCollapseTimer];
    }
}

- (void)islandView:(PIIslandView *)islandView didSeekToTime:(NSTimeInterval)seconds {
    [[PIMediaController sharedController] seekToTime:seconds];
}

- (void)islandViewDidInteract:(PIIslandView *)islandView {
    if (self.isExpanded) {
        [self resetAutoCollapseTimer];
    }
}

- (void)islandViewDidTapIdle:(PIIslandView *)islandView {
    if ([PIPreferences sharedPreferences].idleTapToClean) {
        [self performBackgroundCleanupFromSwitcher:NO];
    } else {
        [[PIMediaController sharedController] togglePlayPause];
    }
}

- (void)islandViewDidLongPressIdle:(PIIslandView *)islandView {
    if ([PIPreferences sharedPreferences].idleTapToClean) {
        [[PIMediaController sharedController] togglePlayPause];
    } else {
        [self performBackgroundCleanupFromSwitcher:NO];
    }
}

@end

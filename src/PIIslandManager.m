#import "PIIslandManager.h"
#import "PIPreferences.h"
#import "PIMediaController.h"
#import "PIImageColorExtractor.h"
#import "PIIslandWindow.h"
#import "PIIslandView.h"
#import <CoreFoundation/CoreFoundation.h>

@interface PIIslandManager () <PIMediaControllerDelegate, PIIslandViewDelegate>

@property (nonatomic, strong, nullable) PIIslandWindow *overlayWindow;
@property (nonatomic, strong, nullable) PIIslandRootViewController *rootVC;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL isLockScreenVisible;
@property (nonatomic, assign) BOOL isExpanded;
@property (nonatomic, assign) BOOL isScrubbing;
@property (nonatomic, assign) NSInteger sceneRetryCount;

@property (nonatomic, assign) NSUInteger lastExtractedArtworkHash;
@property (nonatomic, strong, nullable) UIColor *cachedArtworkColor;

@property (nonatomic, strong, nullable) NSTimer *progressTimer;
@property (nonatomic, strong, nullable) NSTimer *autoCollapseTimer;
@property (nonatomic, strong, nullable) NSTimer *idleClockTimer;
@property (nonatomic, strong) NSDateFormatter *clockFormatter;

- (void)syncStateAnimated:(BOOL)animated;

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
            // 预览时自动展开一下再展示，让效果一目了然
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
    [rootVC loadViewIfNeeded];

    PIIslandWindow *window = [[PIIslandWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelAlert + 200.0;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = YES;
    window.rootViewController = rootVC;
    window.islandView = rootVC.islandView;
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

#pragma mark - Lock Screen & Preferences

- (void)setLockScreenVisible:(BOOL)locked {
    if (self.isLockScreenVisible == locked) return;
    self.isLockScreenVisible = locked;
    if (locked && self.isExpanded) {
        self.isExpanded = NO;
    }
    [self syncStateAnimated:YES];
}

- (void)handlePreferencesChanged {
    [self applyPreferencesToUI];
    [self syncStateAnimated:YES];
}

- (void)applyPreferencesToUI {
    PIPreferences *prefs = [PIPreferences sharedPreferences];
    if (!self.rootVC) return;

    self.rootVC.islandView.tapToExpand = prefs.tapToExpand;
    [self updateAccentColorForCurrentInfo];
    [self.rootVC updateIslandLayoutAnimated:YES];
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
}

- (void)expandIslandAnimated:(BOOL)animated {
    if (![PIMediaController sharedController].currentInfo.hasMedia) return;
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

@end

#import "PIIslandWindow.h"
#import "PIPreferences.h"

@interface PIIslandRootViewController ()
@property (nonatomic, strong, readwrite) PIIslandView *islandView;
@property (nonatomic, strong, readwrite) UIControl *cleanerButton;
@property (nonatomic, assign, readwrite) BOOL cleanerButtonVisible;

@property (nonatomic, strong) UIVisualEffectView *cleanerBlurView;
@property (nonatomic, strong) UIImageView *cleanerIconView;
@property (nonatomic, strong) UILabel *cleanerTitleLabel;

@property (nonatomic, strong) UIControl *dismissBackdrop;
@property (nonatomic, strong, nullable) UIViewPropertyAnimator *activeAnimator;
@property (nonatomic, assign) CGSize lastKnownBoundsSize;
@end

@implementation PIIslandRootViewController

- (PIIslandView *)islandView {
    if (!_islandView) {
        _islandView = [[PIIslandView alloc] initWithFrame:CGRectMake(0, 0, 126, 28)];
        // 顶边中点钉死为锚点：展开时顶边纹丝不动，向下和向左右丝滑膨胀生长
        _islandView.layer.anchorPoint = CGPointMake(0.5, 0.0);
    }
    return _islandView;
}

- (UIControl *)cleanerButton {
    if (!_cleanerButton) {
        UIControl *btn = [[UIControl alloc] initWithFrame:CGRectMake(0, 0, 118, 36)];
        btn.backgroundColor = [UIColor clearColor];
        btn.alpha = 0.0;
        btn.hidden = YES;
        btn.layer.shadowColor = [UIColor blackColor].CGColor;
        btn.layer.shadowOpacity = 0.28f;
        btn.layer.shadowRadius = 12.0f;
        btn.layer.shadowOffset = CGSizeMake(0, 4);

        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark];
        UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
        blurView.frame = btn.bounds;
        blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        blurView.clipsToBounds = YES;
        blurView.userInteractionEnabled = NO;
        blurView.layer.cornerRadius = 18.0;
        blurView.layer.cornerCurve = kCACornerCurveContinuous;
        blurView.layer.borderWidth = 0.7;
        blurView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
        [btn addSubview:blurView];
        _cleanerBlurView = blurView;

        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"trash.fill" withConfiguration:symCfg]];
        icon.tintColor = [UIColor colorWithRed:1.0 green:0.43 blue:0.40 alpha:1.0];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.userInteractionEnabled = NO;
        [blurView.contentView addSubview:icon];
        _cleanerIconView = icon;

        UILabel *label = [[UILabel alloc] init];
        label.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        label.textColor = [UIColor whiteColor];
        label.text = @"一键清理";
        label.userInteractionEnabled = NO;
        [blurView.contentView addSubview:label];
        _cleanerTitleLabel = label;

        [btn addTarget:self action:@selector(handleCleanerTouchDown) forControlEvents:UIControlEventTouchDown];
        [btn addTarget:self action:@selector(handleCleanerTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [btn addTarget:self action:@selector(handleCleanerTap) forControlEvents:UIControlEventTouchUpInside];

        _cleanerButton = btn;
    }
    return _cleanerButton;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.userInteractionEnabled = YES;

    // 仅在展开态启用，用于点击外部空白处丝滑收起灵动岛
    _dismissBackdrop = [[UIControl alloc] initWithFrame:self.view.bounds];
    _dismissBackdrop.backgroundColor = [UIColor clearColor];
    _dismissBackdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dismissBackdrop.userInteractionEnabled = NO;
    [_dismissBackdrop addTarget:self action:@selector(handleBackdropTap) forControlEvents:UIControlEventTouchDown];
    [self.view addSubview:_dismissBackdrop];

    // 多任务毛玻璃清理按钮位于灵动岛下层，两者不重叠且互不干扰
    [self.view addSubview:self.cleanerButton];
    [self.view addSubview:self.islandView];
}

- (void)handleBackdropTap {
    if (self.onBackdropTapped) {
        self.onBackdropTapped();
    }
}

- (void)handleCleanerTouchDown {
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
        self.cleanerButton.transform = CGAffineTransformMakeScale(0.90, 0.90);
        self.cleanerButton.alpha = 0.80;
    } completion:nil];
}

- (void)handleCleanerTouchUp {
    if (!self.cleanerButtonVisible) return;
    [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.cleanerButton.transform = CGAffineTransformIdentity;
        self.cleanerButton.alpha = 1.0;
    } completion:nil];
}

- (void)handleCleanerTap {
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [gen impactOccurred];
    if (self.onCleanerButtonTapped) {
        self.onCleanerButtonTapped();
    }
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}

- (BOOL)prefersStatusBarHidden {
    return NO;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize currentSize = self.view.bounds.size;
    if (!CGSizeEqualToSize(currentSize, self.lastKnownBoundsSize)) {
        self.lastKnownBoundsSize = currentSize;
        [self updateIslandLayoutForBoundsSize:currentSize fromState:self.islandView.state animated:NO];
        [self updateCleanerButtonLayoutForBoundsSize:currentSize animated:NO];
    }
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    self.lastKnownBoundsSize = size;
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self updateIslandLayoutForBoundsSize:size fromState:self.islandView.state animated:NO];
        [self updateCleanerButtonLayoutForBoundsSize:size animated:NO];
    } completion:nil];
}

#pragma mark - Switcher Cleaner Button Layout & Transitions

- (void)setCleanerButtonVisible:(BOOL)visible appCount:(NSInteger)appCount animated:(BOOL)animated {
    self.cleanerButtonVisible = visible;

    if (visible) {
        NSString *title = (appCount > 0)
            ? [NSString stringWithFormat:@"一键清理 (%ld)", (long)appCount]
            : @"一键清理";
        self.cleanerTitleLabel.text = title;
        [self updateCleanerButtonLayoutForBoundsSize:self.view.bounds.size animated:NO];

        self.cleanerButton.hidden = NO;
        if (animated) {
            self.cleanerButton.alpha = 0.0;
            self.cleanerButton.transform = CGAffineTransformConcat(
                CGAffineTransformMakeScale(0.86, 0.86),
                CGAffineTransformMakeTranslation(0, -10.0)
            );
            [UIView animateWithDuration:0.36 delay:0.0 usingSpringWithDamping:0.78 initialSpringVelocity:0.45 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                self.cleanerButton.alpha = 1.0;
                self.cleanerButton.transform = CGAffineTransformIdentity;
            } completion:nil];
        } else {
            self.cleanerButton.alpha = 1.0;
            self.cleanerButton.transform = CGAffineTransformIdentity;
        }
    } else {
        if (animated && !self.cleanerButton.hidden) {
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionAllowUserInteraction animations:^{
                self.cleanerButton.alpha = 0.0;
                self.cleanerButton.transform = CGAffineTransformMakeScale(0.88, 0.88);
            } completion:^(BOOL finished) {
                if (!self.cleanerButtonVisible) {
                    self.cleanerButton.hidden = YES;
                    self.cleanerButton.transform = CGAffineTransformIdentity;
                }
            }];
        } else {
            self.cleanerButton.alpha = 0.0;
            self.cleanerButton.hidden = YES;
            self.cleanerButton.transform = CGAffineTransformIdentity;
        }
    }
}

- (void)updateCleanerButtonLayoutAnimated:(BOOL)animated {
    [self updateCleanerButtonLayoutForBoundsSize:self.view.bounds.size animated:animated];
}

- (void)updateCleanerButtonLayoutForBoundsSize:(CGSize)boundsSize animated:(BOOL)animated {
    if (boundsSize.width <= 0 || boundsSize.height <= 0) return;

    CGSize textSize = [self.cleanerTitleLabel sizeThatFits:CGSizeMake(180.0, 20.0)];
    CGFloat iconSize = 15.0;
    CGFloat gap = 6.0;
    CGFloat padX = 15.0;
    CGFloat btnW = MAX(108.0, padX * 2.0 + iconSize + gap + textSize.width);
    CGFloat btnH = 36.0;

    NSInteger pos = [PIPreferences sharedPreferences].cleanerButtonPosition;
    CGFloat centerX = boundsSize.width - btnW * 0.5 - 22.0;
    CGFloat centerY = 32.0 + btnH * 0.5;

    if (pos == 1) {
        // 左上角
        centerX = 22.0 + btnW * 0.5;
        centerY = 32.0 + btnH * 0.5;
    } else if (pos == 2) {
        // 底部居中
        centerX = boundsSize.width * 0.5;
        centerY = boundsSize.height - btnH * 0.5 - 28.0;
    }

    void (^applyFrame)(void) = ^{
        self.cleanerButton.bounds = CGRectMake(0, 0, btnW, btnH);
        self.cleanerButton.center = CGPointMake(centerX, centerY);
        self.cleanerBlurView.frame = self.cleanerButton.bounds;
        self.cleanerBlurView.layer.cornerRadius = btnH * 0.5;

        CGFloat contentW = iconSize + gap + textSize.width;
        CGFloat startX = (btnW - contentW) * 0.5;
        self.cleanerIconView.frame = CGRectMake(startX, (btnH - iconSize) * 0.5, iconSize, iconSize);
        self.cleanerTitleLabel.frame = CGRectMake(startX + iconSize + gap, (btnH - textSize.height) * 0.5, textSize.width, textSize.height);
    };

    if (animated) {
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.80 initialSpringVelocity:0.3 options:UIViewAnimationOptionAllowUserInteraction animations:applyFrame completion:nil];
    } else {
        applyFrame();
    }
}

#pragma mark - Island Layout & Liquid Spring Transitions

- (void)transitionIslandToState:(PIIslandState)state animated:(BOOL)animated {
    PIIslandState previous = self.islandView.state;
    CGFloat cw = CGRectGetWidth(self.view.bounds);
    BOOL shouldAnimate = animated && (previous != state);

    [self.islandView prepareTransitionFromState:previous
                                        toState:state
                                 containerWidth:cw
                                       animated:shouldAnimate];

    [self updateIslandLayoutForBoundsSize:self.view.bounds.size
                                fromState:previous
                                 animated:shouldAnimate];
}

- (void)updateIslandLayoutAnimated:(BOOL)animated {
    [self updateIslandLayoutForBoundsSize:self.view.bounds.size
                                fromState:self.islandView.state
                                 animated:animated];
}

- (void)updateIslandLayoutForBoundsSize:(CGSize)boundsSize
                              fromState:(PIIslandState)fromState
                               animated:(BOOL)animated {
    if (boundsSize.width <= 0 || boundsSize.height <= 0) return;

    PIPreferences *prefs = [PIPreferences sharedPreferences];
    PIIslandState state = self.islandView.state;
    BOOL isExpanded = (state == PIIslandStateExpanded);
    _dismissBackdrop.userInteractionEnabled = isExpanded;

    BOOL isLandscape = (boundsSize.width > boundsSize.height);
    CGFloat topOffset = isLandscape ? prefs.landscapeTopOffset : prefs.portraitTopOffset;
    CGFloat scale = prefs.islandScale;

    CGSize baseSize = [self.islandView preferredSizeForState:state containerWidth:boundsSize.width];
    CGFloat scaledW = baseSize.width * scale;

    CGFloat targetAnchorX = boundsSize.width * 0.5 + prefs.horizontalOffset;
    CGFloat minAnchorX = scaledW * 0.5 + 8.0;
    CGFloat maxAnchorX = boundsSize.width - scaledW * 0.5 - 8.0;
    if (minAnchorX <= maxAnchorX) {
        targetAnchorX = MIN(MAX(targetAnchorX, minAnchorX), maxAnchorX);
    } else {
        targetAnchorX = boundsSize.width * 0.5;
    }

    CGFloat targetAnchorY = topOffset;
    CGAffineTransform targetTransform = CGAffineTransformMakeScale(scale, scale);

    if (state == PIIslandStateHidden) {
        targetAnchorY = MAX(0.0, topOffset - 6.0);
        targetTransform = CGAffineTransformMakeScale(scale * 0.62, scale * 0.42);
    }

    void (^applyAll)(void) = ^{
        self.islandView.bounds = CGRectMake(0, 0, baseSize.width, baseSize.height);
        self.islandView.center = CGPointMake(targetAnchorX, targetAnchorY);
        self.islandView.transform = targetTransform;
        [self.islandView applyShellAppearanceForCurrentState];
    };

    if (self.activeAnimator && self.activeAnimator.state == UIViewAnimatingStateActive) {
        [self.activeAnimator stopAnimation:YES];
        self.activeAnimator = nil;
    }

    if (animated) {
        CGFloat dampingRatio = 0.78;
        NSTimeInterval duration = 0.48;
        if (state == PIIslandStateExpanded) {
            dampingRatio = 0.72;
            duration = 0.56;
        } else if (fromState == PIIslandStateExpanded) {
            dampingRatio = 0.82;
            duration = 0.44;
        } else if (state == PIIslandStateHidden) {
            dampingRatio = 0.92;
            duration = 0.30;
        } else if (state == PIIslandStateToast) {
            dampingRatio = 0.74;
            duration = 0.48;
        }

        UISpringTimingParameters *spring = [[UISpringTimingParameters alloc] initWithDampingRatio:dampingRatio
                                                                                  initialVelocity:CGVectorMake(0.0, 0.0)];
        UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:duration timingParameters:spring];
        [animator addAnimations:applyAll];
        self.activeAnimator = animator;
        [animator startAnimation];
    } else {
        applyAll();
    }
}

@end

@implementation PIIslandWindow

+ (BOOL)_isSecure {
    return YES;
}

- (BOOL)_canAffectStatusBarAppearance {
    return NO;
}

- (BOOL)_ignoresHitTest {
    return NO;
}

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (nullable PIIslandView *)resolvedIslandView {
    if (self.islandView) {
        return self.islandView;
    }
    if ([self.rootViewController isKindOfClass:[PIIslandRootViewController class]]) {
        PIIslandView *iv = ((PIIslandRootViewController *)self.rootViewController).islandView;
        self.islandView = iv;
        return iv;
    }
    return nil;
}

- (nullable UIControl *)resolvedCleanerButton {
    if (self.cleanerButton) {
        return self.cleanerButton;
    }
    if ([self.rootViewController isKindOfClass:[PIIslandRootViewController class]]) {
        UIControl *btn = ((PIIslandRootViewController *)self.rootViewController).cleanerButton;
        self.cleanerButton = btn;
        return btn;
    }
    return nil;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return NO;
    }

    UIControl *cleaner = [self resolvedCleanerButton];
    if (cleaner && !cleaner.hidden && cleaner.alpha > 0.05) {
        CGPoint ptInCleaner = [self convertPoint:point toView:cleaner];
        if (CGRectContainsPoint(CGRectInset(cleaner.bounds, -10.0, -10.0), ptInCleaner)) {
            return YES;
        }
    }

    PIIslandView *island = [self resolvedIslandView];
    if (!island || island.state == PIIslandStateHidden || island.alpha < 0.05) {
        return NO;
    }

    if (self.captureOutsideTaps && island.state == PIIslandStateExpanded) {
        return YES;
    }

    CGPoint ptInIsland = [self convertPoint:point toView:island];
    CGRect hitRect = CGRectInset(island.bounds, -10.0, -10.0);
    return CGRectContainsPoint(hitRect, ptInIsland);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return nil;
    }

    // 1. 优先响应灵动岛（含 10pt 容错）
    PIIslandView *island = [self resolvedIslandView];
    if (island && island.state != PIIslandStateHidden && island.alpha >= 0.05) {
        CGPoint ptInIsland = [self convertPoint:point toView:island];
        if (CGRectContainsPoint(island.bounds, ptInIsland)) {
            UIView *subHit = [island hitTest:ptInIsland withEvent:event];
            return subHit ?: island;
        }
        if (CGRectContainsPoint(CGRectInset(island.bounds, -10.0, -10.0), ptInIsland)) {
            return island;
        }
    }

    // 2. 响应多任务一键清理毛玻璃按钮（含 10pt 容错）
    UIControl *cleaner = [self resolvedCleanerButton];
    if (cleaner && !cleaner.hidden && cleaner.alpha > 0.05) {
        CGPoint ptInCleaner = [self convertPoint:point toView:cleaner];
        if (CGRectContainsPoint(CGRectInset(cleaner.bounds, -10.0, -10.0), ptInCleaner)) {
            return cleaner;
        }
    }

    // 3. 灵动岛展开态点击外部收起
    if (island && self.captureOutsideTaps && island.state == PIIslandStateExpanded) {
        return [super hitTest:point withEvent:event];
    }

    return nil;
}

@end

#import "PIIslandWindow.h"
#import "PIPreferences.h"

@interface PIIslandRootViewController ()
@property (nonatomic, strong, readwrite) PIIslandView *islandView;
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

    [self.view addSubview:self.islandView];
}

- (void)handleBackdropTap {
    if (self.onBackdropTapped) {
        self.onBackdropTapped();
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
    // 仅在根视图尺寸真正变化（如横竖屏旋转/初始化）时才无动画同步，避免打断正在进行的弹簧动画
    CGSize currentSize = self.view.bounds.size;
    if (!CGSizeEqualToSize(currentSize, self.lastKnownBoundsSize)) {
        self.lastKnownBoundsSize = currentSize;
        [self updateIslandLayoutForBoundsSize:currentSize fromState:self.islandView.state animated:NO];
    }
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    self.lastKnownBoundsSize = size;
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self updateIslandLayoutForBoundsSize:size fromState:self.islandView.state animated:NO];
    } completion:nil];
}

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

    // 计算顶部锚点 X，并确保灵动岛永不溢出左右屏幕边缘
    CGFloat targetAnchorX = boundsSize.width * 0.5 + prefs.horizontalOffset;
    CGFloat minAnchorX = scaledW * 0.5 + 8.0;
    CGFloat maxAnchorX = boundsSize.width - scaledW * 0.5 - 8.0;
    if (minAnchorX <= maxAnchorX) {
        targetAnchorX = MIN(MAX(targetAnchorX, minAnchorX), maxAnchorX);
    } else {
        targetAnchorX = boundsSize.width * 0.5;
    }

    // 锚点为 (0.5, 0.0)，center.y 即顶边坐标：展开/收起时顶边稳如泰山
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
        // 针对不同转换方向精调果冻物理弹簧参数：
        // - 展开：柔和有弹性（damping 0.72, 0.56s）
        // - 收起：利落贴合（damping 0.82, 0.44s）
        // - 出现/位置调节：柔和跟手（damping 0.78, 0.48s）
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

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return NO;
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

    PIIslandView *island = [self resolvedIslandView];
    if (!island || island.state == PIIslandStateHidden || island.alpha < 0.05) {
        return nil;
    }

    CGPoint ptInIsland = [self convertPoint:point toView:island];
    if (CGRectContainsPoint(island.bounds, ptInIsland)) {
        UIView *subHit = [island hitTest:ptInIsland withEvent:event];
        return subHit ?: island;
    }

    CGRect paddedRect = CGRectInset(island.bounds, -10.0, -10.0);
    if (CGRectContainsPoint(paddedRect, ptInIsland)) {
        return island;
    }

    if (self.captureOutsideTaps && island.state == PIIslandStateExpanded) {
        return [super hitTest:point withEvent:event];
    }

    return nil;
}

@end

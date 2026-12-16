#import "PIIslandWindow.h"
#import "PIPreferences.h"

@interface PIIslandRootViewController ()
@property (nonatomic, strong, readwrite) PIIslandView *islandView;
@property (nonatomic, strong) UIControl *dismissBackdrop;
@property (nonatomic, strong, nullable) UIViewPropertyAnimator *activeAnimator;
@end

@implementation PIIslandRootViewController

- (PIIslandView *)islandView {
    if (!_islandView) {
        _islandView = [[PIIslandView alloc] initWithFrame:CGRectMake(0, 0, 126, 28)];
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
    [self updateIslandLayoutAnimated:NO];
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [self updateIslandLayoutForBoundsSize:size animated:NO];
    } completion:nil];
}

- (void)transitionIslandToState:(PIIslandState)state animated:(BOOL)animated {
    PIIslandState previous = self.islandView.state;
    [self.islandView prepareForState:state];
    BOOL shouldAnimate = animated && (previous != state);
    [self updateIslandLayoutForBoundsSize:self.view.bounds.size animated:shouldAnimate];
}

- (void)updateIslandLayoutAnimated:(BOOL)animated {
    [self updateIslandLayoutForBoundsSize:self.view.bounds.size animated:animated];
}

- (void)updateIslandLayoutForBoundsSize:(CGSize)boundsSize animated:(BOOL)animated {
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
    CGFloat scaledH = baseSize.height * scale;

    // 计算中心点并保证永远不会超出屏幕边界
    CGFloat targetCenterX = boundsSize.width * 0.5 + prefs.horizontalOffset;
    CGFloat minCenterX = scaledW * 0.5 + 8.0;
    CGFloat maxCenterX = boundsSize.width - scaledW * 0.5 - 8.0;
    if (minCenterX <= maxCenterX) {
        targetCenterX = MIN(MAX(targetCenterX, minCenterX), maxCenterX);
    } else {
        targetCenterX = boundsSize.width * 0.5;
    }

    CGFloat targetCenterY = topOffset + scaledH * 0.5;
    // 隐藏态稍微上移并轻度缩小，呈现从顶部边缘自然滑出/收回的效果
    CGFloat effectiveScale = scale;
    if (state == PIIslandStateHidden) {
        targetCenterY = topOffset + scaledH * 0.20;
        effectiveScale = scale * 0.86;
    }

    void (^applyAll)(void) = ^{
        self.islandView.bounds = CGRectMake(0, 0, baseSize.width, baseSize.height);
        self.islandView.center = CGPointMake(targetCenterX, targetCenterY);
        self.islandView.transform = CGAffineTransformMakeScale(effectiveScale, effectiveScale);
        [self.islandView applyVisualAppearanceForCurrentState];
    };

    if (self.activeAnimator && self.activeAnimator.state == UIViewAnimatingStateActive) {
        [self.activeAnimator stopAnimation:YES];
        self.activeAnimator = nil;
    }

    if (animated) {
        UISpringTimingParameters *spring = [[UISpringTimingParameters alloc] initWithMass:1.0
                                                                                stiffness:320.0
                                                                                  damping:26.0
                                                                          initialVelocity:CGVectorMake(0, 0)];
        UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:0.48 timingParameters:spring];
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

    // 优先将胶囊本体及 10pt 容错边距内的点击直接分发给灵动岛及其内部控件
    CGPoint ptInIsland = [self convertPoint:point toView:island];
    if (CGRectContainsPoint(island.bounds, ptInIsland)) {
        UIView *subHit = [island hitTest:ptInIsland withEvent:event];
        return subHit ?: island;
    }

    CGRect paddedRect = CGRectInset(island.bounds, -10.0, -10.0);
    if (CGRectContainsPoint(paddedRect, ptInIsland)) {
        return island;
    }

    // 仅在展开态拦截外部点击以自动收起；收起/紧凑态全部透传到底层 App/桌面
    if (self.captureOutsideTaps && island.state == PIIslandStateExpanded) {
        return [super hitTest:point withEvent:event];
    }

    return nil;
}

@end

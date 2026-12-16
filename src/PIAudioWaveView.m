#import "PIAudioWaveView.h"
#import <QuartzCore/QuartzCore.h>

static const NSInteger kPIWaveBarCount = 5;

@interface PIAudioWaveView ()
@property (nonatomic, strong) NSMutableArray<CALayer *> *barLayers;
@end

@implementation PIAudioWaveView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        _waveColor = [UIColor colorWithWhite:0.95 alpha:1.0];
        _barLayers = [NSMutableArray arrayWithCapacity:kPIWaveBarCount];

        for (NSInteger i = 0; i < kPIWaveBarCount; i++) {
            CALayer *bar = [CALayer layer];
            bar.backgroundColor = _waveColor.CGColor;
            bar.anchorPoint = CGPointMake(0.5, 0.5);
            [self.layer addSublayer:bar];
            [_barLayers addObject:bar];
        }
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0 || h <= 0) return;

    CGFloat spacing = MAX(1.8, w * 0.10);
    CGFloat totalSpacing = spacing * (kPIWaveBarCount - 1);
    CGFloat barWidth = MAX(2.0, (w - totalSpacing) / kPIWaveBarCount);

    // 两侧稍短、中间稍高，形成自然声波包络
    static const CGFloat kMaxScale[kPIWaveBarCount] = {0.68, 0.92, 1.00, 0.88, 0.64};

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSInteger i = 0; i < kPIWaveBarCount; i++) {
        CALayer *bar = self.barLayers[i];
        CGFloat barHeight = h * kMaxScale[i];
        CGFloat x = i * (barWidth + spacing) + barWidth * 0.5;
        bar.bounds = CGRectMake(0, 0, barWidth, barHeight);
        bar.position = CGPointMake(x, h * 0.5);
        bar.cornerRadius = barWidth * 0.5;
    }
    [CATransaction commit];

    if (self.animating) {
        [self startBarAnimations];
    } else {
        [self applyRestingState];
    }
}

- (void)setWaveColor:(UIColor *)waveColor {
    if (!waveColor) return;
    _waveColor = waveColor;
    [self updateBarColors];
}

- (void)updateBarColors {
    UIColor *target = self.animating ? self.waveColor : [self.waveColor colorWithAlphaComponent:0.45];
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.25];
    for (CALayer *bar in self.barLayers) {
        bar.backgroundColor = target.CGColor;
    }
    [CATransaction commit];
}

- (void)setAnimating:(BOOL)animating {
    if (_animating == animating) return;
    _animating = animating;
    [self updateBarColors];
    if (animating) {
        [self startBarAnimations];
    } else {
        [self applyRestingState];
    }
}

- (void)startBarAnimations {
    static const CFTimeInterval kDurations[kPIWaveBarCount] = {0.62, 0.50, 0.56, 0.46, 0.66};
    static const CFTimeInterval kOffsets[kPIWaveBarCount]   = {0.00, 0.14, 0.28, 0.08, 0.22};
    NSArray<NSArray<NSNumber *> *> *sequences = @[
        @[@(0.32), @(0.88), @(0.42), @(0.96), @(0.32)],
        @[@(0.45), @(1.00), @(0.35), @(0.82), @(0.45)],
        @[@(0.30), @(0.95), @(0.52), @(1.00), @(0.30)],
        @[@(0.50), @(0.34), @(0.94), @(0.44), @(0.50)],
        @[@(0.35), @(0.84), @(0.38), @(0.90), @(0.35)]
    ];

    for (NSInteger i = 0; i < kPIWaveBarCount; i++) {
        CALayer *bar = self.barLayers[i];
        [bar removeAnimationForKey:@"piWaveScale"];
        bar.transform = CATransform3DIdentity;

        CAKeyframeAnimation *anim = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
        anim.values = sequences[i];
        anim.keyTimes = @[@(0.0), @(0.28), @(0.55), @(0.80), @(1.0)];
        anim.duration = kDurations[i];
        anim.timeOffset = kOffsets[i];
        anim.repeatCount = HUGE_VALF;
        anim.removedOnCompletion = NO;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [bar addAnimation:anim forKey:@"piWaveScale"];
    }
}

- (void)applyRestingState {
    for (CALayer *bar in self.barLayers) {
        [bar removeAnimationForKey:@"piWaveScale"];
        CABasicAnimation *settle = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
        settle.toValue = @(0.24);
        settle.duration = 0.22;
        settle.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        bar.transform = CATransform3DMakeScale(1.0, 0.24, 1.0);
        [bar addAnimation:settle forKey:@"piWaveSettle"];
    }
}

@end

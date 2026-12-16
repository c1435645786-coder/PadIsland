#import "PIIslandView.h"
#import "PIAudioWaveView.h"
#import <QuartzCore/QuartzCore.h>

@interface PIIslandView () <UIGestureRecognizerDelegate>

@property (nonatomic, assign, readwrite) PIIslandState state;
@property (nonatomic, assign) CGFloat lastContainerWidth;

// 双层壳体：shadowView 随外框逐帧同步平滑阴影；clipContainer 负责纯黑超椭圆裁切与微弱高光描边
@property (nonatomic, strong) UIView *shadowView;
@property (nonatomic, strong) UIView *clipContainer;

// Idle 待机监控微胶囊视图（支持网速+内存双列 / 上下行网速 / 仅内存 / 极简时钟）
@property (nonatomic, strong) UIView *idleContainer;
@property (nonatomic, strong) UIImageView *idleLeftIconView;
@property (nonatomic, strong) UILabel *idleLeftLabel;
@property (nonatomic, strong) UILabel *idleDotLabel;
@property (nonatomic, strong) UIImageView *idleRightIconView;
@property (nonatomic, strong) UILabel *idleRightLabel;
@property (nonatomic, copy) NSString *cachedClockText;
@property (nonatomic, strong, nullable) PISystemMetrics *cachedMetrics;

// Compact 紧凑播放视图
@property (nonatomic, strong) UIView *compactContainer;
@property (nonatomic, strong) UIImageView *compactArtworkView;
@property (nonatomic, strong) UILabel *compactTitleLabel;
@property (nonatomic, strong) PIAudioWaveView *compactWaveView;

// Toast 清理完成提示视图
@property (nonatomic, strong) UIView *toastContainer;
@property (nonatomic, strong) UIImageView *toastIconView;
@property (nonatomic, strong) UILabel *toastLabel;

// Expanded 展开控制视图（锁定最终目标尺寸排版，用 transform 丝滑缩放出现）
@property (nonatomic, strong) UIView *expandedContainer;
@property (nonatomic, strong) UIButton *expandedArtworkButton;
@property (nonatomic, strong) UILabel *expandedTitleLabel;
@property (nonatomic, strong) UILabel *expandedArtistLabel;
@property (nonatomic, strong) PIAudioWaveView *expandedWaveView;

// 进度条组件
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) UIView *progressTouchArea;
@property (nonatomic, strong) UIView *progressTrackView;
@property (nonatomic, strong) UIView *progressFillView;
@property (nonatomic, assign) BOOL isScrubbing;
@property (nonatomic, assign) NSTimeInterval currentDuration;
@property (nonatomic, assign) NSTimeInterval currentElapsed;
@property (nonatomic, assign) CGFloat scrubProgress;

// 底部播放控制按键
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *nextButton;

@property (nonatomic, strong) UIImage *placeholderArtwork;
@property (nonatomic, assign) NSUInteger lastArtworkHash;
@property (nonatomic, assign) BOOL isPlaying;

@end

@implementation PIIslandView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _state = PIIslandStateHidden;
        _lastContainerWidth = 768.0;
        _tapToExpand = YES;
        _idleDisplayMode = 0;
        _cachedClockText = @"00:00";
        _accentColor = [UIColor colorWithRed:0.93 green:0.95 blue:0.98 alpha:1.0];

        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES;

        [self buildPlaceholderArtwork];
        [self buildUI];
        [self setupGestures];
        [self applyImmediateContentState:PIIslandStateHidden];
    }
    return self;
}

- (void)buildPlaceholderArtwork {
    CGSize size = CGSizeMake(96, 96);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    _placeholderArtwork = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIColor *bg = [UIColor colorWithWhite:0.16 alpha:1.0];
        [bg setFill];
        UIRectFill(CGRectMake(0, 0, size.width, size.height));

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightMedium];
        UIImage *img = [[UIImage systemImageNamed:@"music.note" withConfiguration:cfg]
                        imageWithTintColor:[UIColor colorWithWhite:0.78 alpha:1.0]
                        renderingMode:UIImageRenderingModeAlwaysOriginal];
        if (img) {
            CGSize s = img.size;
            [img drawInRect:CGRectMake((size.width - s.width) * 0.5, (size.height - s.height) * 0.5, s.width, s.height)];
        }
    }];
}

- (void)buildUI {
    // 1. 逐帧同步阴影壳（不设固定 shadowPath，随 bounds 与 cornerRadius 原生连续插值，杜绝阴影跳变）
    _shadowView = [[UIView alloc] initWithFrame:self.bounds];
    _shadowView.backgroundColor = [UIColor blackColor];
    _shadowView.userInteractionEnabled = NO;
    _shadowView.layer.cornerCurve = kCACornerCurveContinuous;
    _shadowView.layer.shadowColor = [UIColor blackColor].CGColor;
    _shadowView.layer.shadowOpacity = 0.42f;
    _shadowView.layer.shadowRadius = 18.0f;
    _shadowView.layer.shadowOffset = CGSizeMake(0, 7);
    [self addSubview:_shadowView];

    // 2. 黑色灵动岛主体裁切容器
    _clipContainer = [[UIView alloc] initWithFrame:self.bounds];
    _clipContainer.backgroundColor = [UIColor blackColor];
    _clipContainer.clipsToBounds = YES;
    _clipContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _clipContainer.layer.borderWidth = 0.65;
    _clipContainer.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    [self addSubview:_clipContainer];

    // Idle 待机微胶囊（网速 + 剩余内存双列或单列监控）
    _idleContainer = [[UIView alloc] init];
    _idleContainer.userInteractionEnabled = NO;
    [_clipContainer addSubview:_idleContainer];

    UIImageSymbolConfiguration *idleSymCfg = [UIImageSymbolConfiguration configurationWithPointSize:11.5 weight:UIImageSymbolWeightSemibold];
    _idleLeftIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:idleSymCfg]];
    _idleLeftIconView.tintColor = [UIColor colorWithRed:0.32 green:0.74 blue:1.00 alpha:1.0];
    _idleLeftIconView.contentMode = UIViewContentModeScaleAspectFit;
    [_idleContainer addSubview:_idleLeftIconView];

    _idleLeftLabel = [[UILabel alloc] init];
    _idleLeftLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightSemibold];
    _idleLeftLabel.textColor = [UIColor colorWithWhite:0.94 alpha:1.0];
    _idleLeftLabel.text = @"0K/s";
    [_idleContainer addSubview:_idleLeftLabel];

    _idleDotLabel = [[UILabel alloc] init];
    _idleDotLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
    _idleDotLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.32];
    _idleDotLabel.textAlignment = NSTextAlignmentCenter;
    _idleDotLabel.text = @"·";
    [_idleContainer addSubview:_idleDotLabel];

    _idleRightIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"memorychip" withConfiguration:idleSymCfg]];
    _idleRightIconView.tintColor = [UIColor colorWithRed:0.26 green:0.88 blue:0.58 alpha:1.0];
    _idleRightIconView.contentMode = UIViewContentModeScaleAspectFit;
    [_idleContainer addSubview:_idleRightIconView];

    _idleRightLabel = [[UILabel alloc] init];
    _idleRightLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightSemibold];
    _idleRightLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    _idleRightLabel.text = @"--M";
    [_idleContainer addSubview:_idleRightLabel];

    // Compact 紧凑胶囊
    _compactContainer = [[UIView alloc] init];
    _compactContainer.userInteractionEnabled = NO;
    [_clipContainer addSubview:_compactContainer];

    _compactArtworkView = [[UIImageView alloc] init];
    _compactArtworkView.contentMode = UIViewContentModeScaleAspectFill;
    _compactArtworkView.clipsToBounds = YES;
    _compactArtworkView.layer.cornerRadius = 6.5;
    _compactArtworkView.layer.cornerCurve = kCACornerCurveContinuous;
    _compactArtworkView.image = _placeholderArtwork;
    [_compactContainer addSubview:_compactArtworkView];

    _compactTitleLabel = [[UILabel alloc] init];
    _compactTitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    _compactTitleLabel.textColor = [UIColor whiteColor];
    _compactTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _compactTitleLabel.textAlignment = NSTextAlignmentCenter;
    [_compactContainer addSubview:_compactTitleLabel];

    _compactWaveView = [[PIAudioWaveView alloc] init];
    _compactWaveView.waveColor = _accentColor;
    [_compactContainer addSubview:_compactWaveView];

    // Toast 提示胶囊内容
    _toastContainer = [[UIView alloc] init];
    _toastContainer.userInteractionEnabled = NO;
    [_clipContainer addSubview:_toastContainer];

    UIImageSymbolConfiguration *toastSymCfg = [UIImageSymbolConfiguration configurationWithPointSize:15.5 weight:UIImageSymbolWeightSemibold];
    _toastIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:toastSymCfg]];
    _toastIconView.tintColor = [UIColor colorWithRed:0.24 green:0.86 blue:0.56 alpha:1.0];
    _toastIconView.contentMode = UIViewContentModeScaleAspectFit;
    [_toastContainer addSubview:_toastIconView];

    _toastLabel = [[UILabel alloc] init];
    _toastLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    _toastLabel.textColor = [UIColor whiteColor];
    _toastLabel.text = @"已清理后台";
    [_toastContainer addSubview:_toastLabel];

    // Expanded 展开控制卡片
    _expandedContainer = [[UIView alloc] init];
    [_clipContainer addSubview:_expandedContainer];

    _expandedArtworkButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _expandedArtworkButton.imageView.contentMode = UIViewContentModeScaleAspectFill;
    _expandedArtworkButton.clipsToBounds = YES;
    _expandedArtworkButton.layer.cornerRadius = 14.0;
    _expandedArtworkButton.layer.cornerCurve = kCACornerCurveContinuous;
    _expandedArtworkButton.layer.borderWidth = 0.5;
    _expandedArtworkButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    [_expandedArtworkButton setImage:_placeholderArtwork forState:UIControlStateNormal];
    [_expandedArtworkButton addTarget:self action:@selector(handleArtworkTap) forControlEvents:UIControlEventTouchUpInside];
    [self attachPressAnimationToButton:_expandedArtworkButton];
    [_expandedContainer addSubview:_expandedArtworkButton];

    _expandedTitleLabel = [[UILabel alloc] init];
    _expandedTitleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightSemibold];
    _expandedTitleLabel.textColor = [UIColor whiteColor];
    _expandedTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_expandedContainer addSubview:_expandedTitleLabel];

    _expandedArtistLabel = [[UILabel alloc] init];
    _expandedArtistLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    _expandedArtistLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
    _expandedArtistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_expandedContainer addSubview:_expandedArtistLabel];

    _expandedWaveView = [[PIAudioWaveView alloc] init];
    _expandedWaveView.waveColor = _accentColor;
    [_expandedContainer addSubview:_expandedWaveView];

    // 进度条区域
    _elapsedLabel = [[UILabel alloc] init];
    _elapsedLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    _elapsedLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    _elapsedLabel.text = @"0:00";
    [_expandedContainer addSubview:_elapsedLabel];

    _remainingLabel = [[UILabel alloc] init];
    _remainingLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    _remainingLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    _remainingLabel.textAlignment = NSTextAlignmentRight;
    _remainingLabel.text = @"-0:00";
    [_expandedContainer addSubview:_remainingLabel];

    _progressTouchArea = [[UIView alloc] init];
    _progressTouchArea.backgroundColor = [UIColor clearColor];
    [_expandedContainer addSubview:_progressTouchArea];

    _progressTrackView = [[UIView alloc] init];
    _progressTrackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20];
    _progressTrackView.clipsToBounds = YES;
    _progressTrackView.userInteractionEnabled = NO;
    [_progressTouchArea addSubview:_progressTrackView];

    _progressFillView = [[UIView alloc] init];
    _progressFillView.backgroundColor = _accentColor;
    _progressFillView.userInteractionEnabled = NO;
    [_progressTrackView addSubview:_progressFillView];

    UIPanGestureRecognizer *scrubPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleProgressPan:)];
    scrubPan.delegate = self;
    [_progressTouchArea addGestureRecognizer:scrubPan];

    UITapGestureRecognizer *scrubTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleProgressTap:)];
    [_progressTouchArea addGestureRecognizer:scrubTap];

    // 底部媒体控制按钮
    _prevButton = [self createControlButtonWithSymbol:@"backward.fill" pointSize:22.0 action:@selector(handlePrevTap)];
    _playPauseButton = [self createControlButtonWithSymbol:@"play.fill" pointSize:29.0 action:@selector(handlePlayPauseTap)];
    _nextButton = [self createControlButtonWithSymbol:@"forward.fill" pointSize:22.0 action:@selector(handleNextTap)];

    [_expandedContainer addSubview:_prevButton];
    [_expandedContainer addSubview:_playPauseButton];
    [_expandedContainer addSubview:_nextButton];
}

- (UIButton *)createControlButtonWithSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightSemibold];
    UIImage *img = [[UIImage systemImageNamed:symbolName withConfiguration:cfg]
                    imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [btn setImage:img forState:UIControlStateNormal];
    btn.tintColor = [UIColor whiteColor];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self attachPressAnimationToButton:btn];
    return btn;
}

- (void)attachPressAnimationToButton:(UIButton *)btn {
    [btn addTarget:self action:@selector(handleButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [btn addTarget:self action:@selector(handleButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
}

- (void)handleButtonTouchDown:(UIButton *)btn {
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
        btn.transform = CGAffineTransformMakeScale(0.82, 0.82);
        btn.alpha = 0.72;
    } completion:nil];
}

- (void)handleButtonTouchUp:(UIButton *)btn {
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.58 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        btn.transform = CGAffineTransformIdentity;
        btn.alpha = 1.0;
    } completion:nil];
}

- (void)setupGestures {
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleIslandTap:)];
    tap.delegate = self;
    [self addGestureRecognizer:tap];

    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleIslandLongPress:)];
    longPress.minimumPressDuration = 0.36;
    longPress.delegate = self;
    [self addGestureRecognizer:longPress];

    UISwipeGestureRecognizer *swipeUp = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeUp:)];
    swipeUp.direction = UISwipeGestureRecognizerDirectionUp;
    swipeUp.delegate = self;
    [self addGestureRecognizer:swipeUp];

    UISwipeGestureRecognizer *swipeDown = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeDown:)];
    swipeDown.direction = UISwipeGestureRecognizerDirectionDown;
    swipeDown.delegate = self;
    [self addGestureRecognizer:swipeDown];
}

#pragma mark - Touch Jelly Feedback (Q 弹按压微交互)

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    if (self.state == PIIslandStateCompact || self.state == PIIslandStateIdle) {
        [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            self.clipContainer.transform = CGAffineTransformMakeScale(0.955, 0.94);
            self.shadowView.transform = CGAffineTransformMakeScale(0.955, 0.94);
        } completion:nil];
    }
}

- (void)restoreJellySqueeze {
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.58 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.clipContainer.transform = CGAffineTransformIdentity;
        self.shadowView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    [self restoreJellySqueeze];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
    [self restoreJellySqueeze];
}

#pragma mark - Sizing & Fixed-Geometry Subview Layout

- (CGSize)preferredSizeForState:(PIIslandState)state containerWidth:(CGFloat)containerWidth {
    CGFloat cw = (containerWidth > 100.0) ? containerWidth : _lastContainerWidth;
    switch (state) {
        case PIIslandStateHidden:
            return CGSizeMake(96.0, 22.0);
        case PIIslandStateIdle: {
            switch (self.idleDisplayMode) {
                case 0: // 实时网速 + 剩余内存
                    return CGSizeMake(196.0, 30.0);
                case 1: // 上下行实时网速
                    return CGSizeMake(190.0, 30.0);
                case 2: // 仅剩余内存
                    return CGSizeMake(126.0, 30.0);
                case 3: // 极简时钟
                default:
                    return CGSizeMake(108.0, 30.0);
            }
        }
        case PIIslandStateCompact: {
            CGFloat width = MIN(262.0, MAX(200.0, cw - 40.0));
            return CGSizeMake(width, 38.0);
        }
        case PIIslandStateExpanded: {
            CGFloat width = MIN(374.0, MAX(300.0, cw - 28.0));
            return CGSizeMake(width, 184.0);
        }
        case PIIslandStateToast: {
            CGFloat textW = [_toastLabel sizeThatFits:CGSizeMake(240.0, 22.0)].width;
            CGFloat width = MIN(276.0, MAX(172.0, textW + 62.0));
            return CGSizeMake(width, 38.0);
        }
    }
}

- (CGFloat)cornerRadiusForState:(PIIslandState)state {
    switch (state) {
        case PIIslandStateHidden:
            return 11.0;
        case PIIslandStateIdle:
            return 15.0;
        case PIIslandStateCompact:
            return 19.0;
        case PIIslandStateExpanded:
            return 36.0;
        case PIIslandStateToast:
            return 19.0;
    }
}

- (void)layoutFixedInternalSubtreesForContainerWidth:(CGFloat)containerWidth {
    if (containerWidth > 100.0) {
        _lastContainerWidth = containerWidth;
    }

    // 1. Idle 固定按当前待机模式目标尺寸排版（数值变化时外框纹丝不动，杜绝抖动）
    CGSize idleSz = [self preferredSizeForState:PIIslandStateIdle containerWidth:_lastContainerWidth];
    _idleContainer.bounds = CGRectMake(0, 0, idleSz.width, idleSz.height);
    BOOL dualColumn = (self.idleDisplayMode == 0 || self.idleDisplayMode == 1);
    _idleDotLabel.hidden = !dualColumn;
    _idleRightIconView.hidden = !dualColumn;
    _idleRightLabel.hidden = !dualColumn;

    CGFloat idleIconSz = 13.0;
    CGFloat idleGap = 4.5;
    if (dualColumn) {
        CGSize leftTxtSz = [_idleLeftLabel sizeThatFits:CGSizeMake(78.0, idleSz.height)];
        CGSize rightTxtSz = [_idleRightLabel sizeThatFits:CGSizeMake(78.0, idleSz.height)];
        CGFloat dotW = 12.0;
        CGFloat leftGroupW = idleIconSz + idleGap + leftTxtSz.width;
        CGFloat rightGroupW = idleIconSz + idleGap + rightTxtSz.width;
        CGFloat totalW = leftGroupW + dotW + rightGroupW;
        CGFloat startX = (idleSz.width - totalW) * 0.5;

        _idleLeftIconView.frame = CGRectMake(startX, (idleSz.height - idleIconSz) * 0.5, idleIconSz, idleIconSz);
        _idleLeftLabel.frame = CGRectMake(startX + idleIconSz + idleGap, (idleSz.height - leftTxtSz.height) * 0.5, leftTxtSz.width, leftTxtSz.height);
        _idleDotLabel.frame = CGRectMake(startX + leftGroupW, (idleSz.height - 16.0) * 0.5, dotW, 16.0);
        CGFloat rightStartX = startX + leftGroupW + dotW;
        _idleRightIconView.frame = CGRectMake(rightStartX, (idleSz.height - idleIconSz) * 0.5, idleIconSz, idleIconSz);
        _idleRightLabel.frame = CGRectMake(rightStartX + idleIconSz + idleGap, (idleSz.height - rightTxtSz.height) * 0.5, rightTxtSz.width, rightTxtSz.height);
    } else {
        CGSize leftTxtSz = [_idleLeftLabel sizeThatFits:CGSizeMake(idleSz.width - 30.0, idleSz.height)];
        CGFloat totalW = idleIconSz + idleGap + leftTxtSz.width;
        CGFloat startX = (idleSz.width - totalW) * 0.5;
        _idleLeftIconView.frame = CGRectMake(startX, (idleSz.height - idleIconSz) * 0.5, idleIconSz, idleIconSz);
        _idleLeftLabel.frame = CGRectMake(startX + idleIconSz + idleGap, (idleSz.height - leftTxtSz.height) * 0.5, leftTxtSz.width, leftTxtSz.height);
    }

    // 2. Compact 固定按紧凑胶囊目标尺寸排版（绝不在变形时被压扁或错位）
    CGSize compactSz = [self preferredSizeForState:PIIslandStateCompact containerWidth:_lastContainerWidth];
    _compactContainer.bounds = CGRectMake(0, 0, compactSz.width, compactSz.height);
    CGFloat compactArtSize = 24.0;
    CGFloat compactPadX = 8.0;
    CGFloat compactWaveW = 20.0;
    CGFloat compactWaveH = 14.0;
    _compactArtworkView.frame = CGRectMake(compactPadX, (compactSz.height - compactArtSize) * 0.5, compactArtSize, compactArtSize);
    _compactWaveView.frame = CGRectMake(compactSz.width - compactPadX - 4.0 - compactWaveW, (compactSz.height - compactWaveH) * 0.5, compactWaveW, compactWaveH);
    CGFloat titleX = CGRectGetMaxX(_compactArtworkView.frame) + 10.0;
    CGFloat titleMaxW = MAX(20.0, CGRectGetMinX(_compactWaveView.frame) - titleX - 10.0);
    _compactTitleLabel.frame = CGRectMake(titleX, (compactSz.height - 20.0) * 0.5, titleMaxW, 20.0);

    // 2.5 Toast 提示布局
    CGSize toastSz = [self preferredSizeForState:PIIslandStateToast containerWidth:_lastContainerWidth];
    _toastContainer.bounds = CGRectMake(0, 0, toastSz.width, toastSz.height);
    CGSize toastTextSz = [_toastLabel sizeThatFits:CGSizeMake(toastSz.width - 54.0, toastSz.height)];
    CGFloat tIcon = 18.0;
    CGFloat tGap = 8.0;
    CGFloat tTotalW = tIcon + tGap + toastTextSz.width;
    CGFloat tStartX = (toastSz.width - tTotalW) * 0.5;
    _toastIconView.frame = CGRectMake(tStartX, (toastSz.height - tIcon) * 0.5, tIcon, tIcon);
    _toastLabel.frame = CGRectMake(tStartX + tIcon + tGap, (toastSz.height - toastTextSz.height) * 0.5, toastTextSz.width, toastTextSz.height);

    // 3. Expanded 固定按展开大卡片目标尺寸排版（展开/收起全程零文字抖动、零控件挤压）
    CGSize expSz = [self preferredSizeForState:PIIslandStateExpanded containerWidth:_lastContainerWidth];
    _expandedContainer.bounds = CGRectMake(0, 0, expSz.width, expSz.height);
    CGFloat w = expSz.width;
    CGFloat h = expSz.height;
    CGFloat padX = 20.0;
    CGFloat topY = 18.0;
    CGFloat artSize = 56.0;
    _expandedArtworkButton.frame = CGRectMake(padX, topY, artSize, artSize);

    CGFloat expWaveW = 26.0;
    CGFloat expWaveH = 18.0;
    _expandedWaveView.frame = CGRectMake(w - padX - expWaveW, topY + (artSize - expWaveH) * 0.5, expWaveW, expWaveH);

    CGFloat textX = CGRectGetMaxX(_expandedArtworkButton.frame) + 14.0;
    CGFloat textW = MAX(40.0, CGRectGetMinX(_expandedWaveView.frame) - textX - 12.0);
    _expandedTitleLabel.frame = CGRectMake(textX, topY + 7.0, textW, 22.0);
    _expandedArtistLabel.frame = CGRectMake(textX, topY + 31.0, textW, 18.0);

    CGFloat progressRowY = topY + artSize + 18.0;
    CGFloat timeLabelW = 42.0;
    _elapsedLabel.frame = CGRectMake(padX, progressRowY, timeLabelW, 16.0);
    _remainingLabel.frame = CGRectMake(w - padX - timeLabelW, progressRowY, timeLabelW, 16.0);

    CGFloat trackAreaX = CGRectGetMaxX(_elapsedLabel.frame) + 8.0;
    CGFloat trackAreaW = MAX(40.0, CGRectGetMinX(_remainingLabel.frame) - trackAreaX - 8.0);
    _progressTouchArea.frame = CGRectMake(trackAreaX, progressRowY - 8.0, trackAreaW, 32.0);
    [self layoutProgressBarAnimated:NO];

    CGFloat controlsY = progressRowY + 26.0;
    CGFloat controlsH = MAX(44.0, h - controlsY - 12.0);
    CGFloat btnW = 56.0;
    CGFloat centerX = w * 0.5;
    CGFloat btnSpacing = MIN(88.0, w * 0.24);
    _playPauseButton.frame = CGRectMake(centerX - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
    _prevButton.frame = CGRectMake(centerX - btnSpacing - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
    _nextButton.frame = CGRectMake(centerX + btnSpacing - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0 || h <= 0) return;

    // 仅更新 bounds + center，保留按压果冻 transform 不被打断
    _shadowView.bounds = self.bounds;
    _shadowView.center = CGPointMake(w * 0.5, h * 0.5);
    _clipContainer.bounds = self.bounds;
    _clipContainer.center = CGPointMake(w * 0.5, h * 0.5);

    [self layoutFixedInternalSubtreesForContainerWidth:_lastContainerWidth];

    // 将四个内容层分别优雅锚定在顶部水平中轴（展开/收起时紧贴顶边自然生长与吸回）
    _idleContainer.center = CGPointMake(w * 0.5, _idleContainer.bounds.size.height * 0.5);
    _compactContainer.center = CGPointMake(w * 0.5, _compactContainer.bounds.size.height * 0.5);
    _toastContainer.center = CGPointMake(w * 0.5, _toastContainer.bounds.size.height * 0.5);
    _expandedContainer.center = CGPointMake(w * 0.5, _expandedContainer.bounds.size.height * 0.5);
}

- (void)layoutProgressBarAnimated:(BOOL)animated {
    CGFloat areaW = CGRectGetWidth(_progressTouchArea.bounds);
    CGFloat areaH = CGRectGetHeight(_progressTouchArea.bounds);
    if (areaW <= 0 || areaH <= 0) return;

    CGFloat trackH = self.isScrubbing ? 9.0 : 5.5;
    CGFloat progress = 0.0;
    if (self.isScrubbing) {
        progress = self.scrubProgress;
    } else if (self.currentDuration > 0.1) {
        progress = MIN(1.0, MAX(0.0, self.currentElapsed / self.currentDuration));
    }

    void (^applyFrames)(void) = ^{
        self.progressTrackView.frame = CGRectMake(0, (areaH - trackH) * 0.5, areaW, trackH);
        self.progressTrackView.layer.cornerRadius = trackH * 0.5;
        self.progressFillView.frame = CGRectMake(0, 0, areaW * progress, trackH);
        self.progressFillView.layer.cornerRadius = trackH * 0.5;
    };

    if (animated) {
        [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:applyFrames completion:nil];
    } else {
        applyFrames();
    }
}

#pragma mark - Liquid Staggered Transitions (液态错峰内容动画)

- (void)applyImmediateContentState:(PIIslandState)state {
    _idleContainer.alpha = (state == PIIslandStateIdle) ? 1.0 : 0.0;
    _idleContainer.transform = CGAffineTransformIdentity;

    _compactContainer.alpha = (state == PIIslandStateCompact) ? 1.0 : 0.0;
    _compactContainer.transform = CGAffineTransformIdentity;

    _toastContainer.alpha = (state == PIIslandStateToast) ? 1.0 : 0.0;
    _toastContainer.transform = CGAffineTransformIdentity;

    _expandedContainer.alpha = (state == PIIslandStateExpanded) ? 1.0 : 0.0;
    _expandedContainer.transform = CGAffineTransformIdentity;
    _expandedContainer.userInteractionEnabled = (state == PIIslandStateExpanded);
}

- (void)prepareTransitionFromState:(PIIslandState)fromState
                           toState:(PIIslandState)toState
                    containerWidth:(CGFloat)containerWidth
                          animated:(BOOL)animated {
    _state = toState;
    if (containerWidth > 100.0) {
        _lastContainerWidth = containerWidth;
    }
    [self layoutFixedInternalSubtreesForContainerWidth:_lastContainerWidth];

    _expandedContainer.userInteractionEnabled = (toState == PIIslandStateExpanded);

    if (!animated || fromState == toState) {
        [self applyImmediateContentState:toState];
        return;
    }

    // 取消可能尚未完成的旧内容动画
    [_idleContainer.layer removeAllAnimations];
    [_compactContainer.layer removeAllAnimations];
    [_toastContainer.layer removeAllAnimations];
    [_expandedContainer.layer removeAllAnimations];

    // 0. 切入 Toast 清理完成提示态
    if (toState == PIIslandStateToast) {
        _toastContainer.alpha = 0.0;
        _toastContainer.transform = CGAffineTransformMakeScale(0.84, 0.84);
        [UIView animateWithDuration:0.12 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.idleContainer.alpha = 0.0;
            self.compactContainer.alpha = 0.0;
            self.expandedContainer.alpha = 0.0;
        } completion:nil];
        [UIView animateWithDuration:0.38 delay:0.05 usingSpringWithDamping:0.76 initialSpringVelocity:0.45 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.toastContainer.alpha = 1.0;
            self.toastContainer.transform = CGAffineTransformIdentity;
        } completion:nil];
        return;
    }

    // 1. 紧凑态 -> 展开态：紧凑内容快速上浮淡出；展开卡片延迟 0.07s 弹性舒展显现
    if (toState == PIIslandStateExpanded) {
        _expandedContainer.alpha = 0.0;
        _expandedContainer.transform = CGAffineTransformConcat(
            CGAffineTransformMakeScale(0.84, 0.74),
            CGAffineTransformMakeTranslation(0, -16.0)
        );

        [UIView animateWithDuration:0.12 delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            self.compactContainer.alpha = 0.0;
            self.compactContainer.transform = CGAffineTransformMakeScale(1.08, 1.08);
            self.idleContainer.alpha = 0.0;
            self.toastContainer.alpha = 0.0;
        } completion:nil];

        [UIView animateWithDuration:0.46 delay:0.06 usingSpringWithDamping:0.80 initialSpringVelocity:0.35 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.expandedContainer.alpha = 1.0;
            self.expandedContainer.transform = CGAffineTransformIdentity;
        } completion:nil];
        return;
    }

    // 2. 展开态 -> 紧凑态 / 待机态 / 隐藏态：展开卡片立即快收淡出，避免被收缩边框裁剪露馅
    if (fromState == PIIslandStateExpanded) {
        [UIView animateWithDuration:0.13 delay:0.0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionAllowUserInteraction animations:^{
            self.expandedContainer.alpha = 0.0;
            self.expandedContainer.transform = CGAffineTransformConcat(
                CGAffineTransformMakeScale(0.84, 0.74),
                CGAffineTransformMakeTranslation(0, -14.0)
            );
        } completion:nil];

        if (toState == PIIslandStateCompact) {
            _compactContainer.alpha = 0.0;
            _compactContainer.transform = CGAffineTransformMakeScale(0.88, 0.88);
            [UIView animateWithDuration:0.32 delay:0.10 usingSpringWithDamping:0.84 initialSpringVelocity:0.3 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                self.compactContainer.alpha = 1.0;
                self.compactContainer.transform = CGAffineTransformIdentity;
            } completion:nil];
        } else if (toState == PIIslandStateIdle) {
            _idleContainer.alpha = 0.0;
            _idleContainer.transform = CGAffineTransformMakeScale(0.86, 0.86);
            [UIView animateWithDuration:0.30 delay:0.10 options:UIViewAnimationOptionCurveEaseOut animations:^{
                self.idleContainer.alpha = 1.0;
                self.idleContainer.transform = CGAffineTransformIdentity;
            } completion:nil];
        }
        return;
    }

    // 3. 隐藏 / Toast <-> 紧凑 / 待机：平滑果冻淡入淡出
    if (toState == PIIslandStateCompact) {
        _compactContainer.alpha = 0.0;
        _compactContainer.transform = CGAffineTransformMakeScale(0.82, 0.82);
        [UIView animateWithDuration:0.14 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.idleContainer.alpha = 0.0;
            self.toastContainer.alpha = 0.0;
            self.expandedContainer.alpha = 0.0;
        } completion:nil];
        [UIView animateWithDuration:0.38 delay:0.05 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.compactContainer.alpha = 1.0;
            self.compactContainer.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else if (toState == PIIslandStateIdle) {
        _idleContainer.alpha = 0.0;
        _idleContainer.transform = CGAffineTransformMakeScale(0.84, 0.84);
        [UIView animateWithDuration:0.14 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.compactContainer.alpha = 0.0;
            self.toastContainer.alpha = 0.0;
            self.expandedContainer.alpha = 0.0;
        } completion:nil];
        [UIView animateWithDuration:0.34 delay:0.06 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.idleContainer.alpha = 1.0;
            self.idleContainer.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.16 delay:0.0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self.idleContainer.alpha = 0.0;
            self.compactContainer.alpha = 0.0;
            self.toastContainer.alpha = 0.0;
            self.expandedContainer.alpha = 0.0;
        } completion:nil];
    }
}

- (void)applyShellAppearanceForCurrentState {
    CGFloat radius = [self cornerRadiusForState:self.state];
    BOOL isHidden = (self.state == PIIslandStateHidden);

    self.alpha = isHidden ? 0.0 : 1.0;
    _shadowView.layer.cornerRadius = radius;
    _clipContainer.layer.cornerRadius = radius;

    [self setNeedsLayout];
    [self layoutIfNeeded];
}

#pragma mark - Data Updates

- (void)setAccentColor:(UIColor *)accentColor {
    if (!accentColor) return;
    _accentColor = accentColor;
    _compactWaveView.waveColor = accentColor;
    _expandedWaveView.waveColor = accentColor;
    [UIView animateWithDuration:0.30 animations:^{
        self.progressFillView.backgroundColor = accentColor;
    }];
}

- (void)updateWithMediaInfo:(PINowPlayingInfo *)info {
    BOOL playStateChanged = (self.isPlaying != info.isPlaying);
    self.isPlaying = info.isPlaying;

    NSString *title = info.title.length > 0 ? info.title : @"正在播放";
    NSString *artist = info.artist.length > 0 ? info.artist : @"未知艺术家";

    _compactTitleLabel.text = title;
    _expandedTitleLabel.text = title;
    _expandedArtistLabel.text = artist;

    UIImage *art = info.artwork ?: _placeholderArtwork;
    if (info.artworkHash != self.lastArtworkHash || self.lastArtworkHash == 0) {
        self.lastArtworkHash = info.artworkHash;
        [UIView transitionWithView:_compactArtworkView duration:0.26 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
            self.compactArtworkView.image = art;
        } completion:nil];
        [UIView transitionWithView:_expandedArtworkButton duration:0.26 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
            [self.expandedArtworkButton setImage:art forState:UIControlStateNormal];
        } completion:nil];
    }

    _compactWaveView.animating = info.isPlaying;
    _expandedWaveView.animating = info.isPlaying;

    NSString *playSymbol = info.isPlaying ? @"pause.fill" : @"play.fill";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:29.0 weight:UIImageSymbolWeightSemibold];
    UIImage *btnImg = [[UIImage systemImageNamed:playSymbol withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (playStateChanged) {
        [UIView transitionWithView:_playPauseButton duration:0.20 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
            [self.playPauseButton setImage:btnImg forState:UIControlStateNormal];
        } completion:nil];
    } else {
        [_playPauseButton setImage:btnImg forState:UIControlStateNormal];
    }

    if (!self.isScrubbing) {
        [self updateProgressWithElapsed:[info currentEstimatedElapsedTime] duration:info.duration];
    }
}

- (void)updateProgressWithElapsed:(NSTimeInterval)elapsed duration:(NSTimeInterval)duration {
    if (self.isScrubbing) return;
    self.currentElapsed = MAX(0.0, elapsed);
    self.currentDuration = MAX(0.0, duration);

    if (duration > 0.5) {
        _elapsedLabel.text = [self formatTime:self.currentElapsed];
        NSTimeInterval remaining = MAX(0.0, duration - self.currentElapsed);
        _remainingLabel.text = [NSString stringWithFormat:@"-%@", [self formatTime:remaining]];
    } else {
        _elapsedLabel.text = [self formatTime:self.currentElapsed];
        _remainingLabel.text = @"LIVE";
    }
    [self layoutProgressBarAnimated:NO];
}

- (void)setIdleDisplayMode:(NSInteger)idleDisplayMode {
    if (_idleDisplayMode == idleDisplayMode) return;
    _idleDisplayMode = idleDisplayMode;
    [self refreshIdleDisplayContent];
}

- (void)refreshIdleDisplayContent {
    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:11.5 weight:UIImageSymbolWeightSemibold];
    PISystemMetrics *m = self.cachedMetrics;

    if (self.idleDisplayMode == 0) {
        // 模式 0：下行实时网速 + 剩余内存
        _idleLeftIconView.image = [UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:symCfg];
        _idleLeftIconView.tintColor = [UIColor colorWithRed:0.32 green:0.74 blue:1.00 alpha:1.0];
        _idleLeftLabel.text = m ? [m formattedDownloadSpeed] : @"0K/s";

        _idleRightIconView.image = [UIImage systemImageNamed:@"memorychip" withConfiguration:symCfg];
        _idleRightIconView.tintColor = m ? [m memoryStatusColor] : [UIColor colorWithRed:0.26 green:0.88 blue:0.58 alpha:1.0];
        _idleRightLabel.text = m ? [m formattedAvailableMemory] : @"--M";
    } else if (self.idleDisplayMode == 1) {
        // 模式 1：下行 + 上行网速
        _idleLeftIconView.image = [UIImage systemImageNamed:@"arrow.down" withConfiguration:symCfg];
        _idleLeftIconView.tintColor = [UIColor colorWithRed:0.32 green:0.74 blue:1.00 alpha:1.0];
        _idleLeftLabel.text = m ? [m formattedDownloadSpeed] : @"0K/s";

        _idleRightIconView.image = [UIImage systemImageNamed:@"arrow.up" withConfiguration:symCfg];
        _idleRightIconView.tintColor = [UIColor colorWithRed:0.26 green:0.88 blue:0.58 alpha:1.0];
        _idleRightLabel.text = m ? [m formattedUploadSpeed] : @"0K/s";
    } else if (self.idleDisplayMode == 2) {
        // 模式 2：仅剩余内存
        _idleLeftIconView.image = [UIImage systemImageNamed:@"memorychip" withConfiguration:symCfg];
        _idleLeftIconView.tintColor = m ? [m memoryStatusColor] : [UIColor colorWithRed:0.26 green:0.88 blue:0.58 alpha:1.0];
        _idleLeftLabel.text = m ? [NSString stringWithFormat:@"余 %@", [m formattedAvailableMemory]] : @"余 --M";
    } else {
        // 模式 3：极简时钟
        _idleLeftIconView.image = [UIImage systemImageNamed:@"clock.fill" withConfiguration:symCfg];
        _idleLeftIconView.tintColor = [UIColor colorWithWhite:0.65 alpha:1.0];
        _idleLeftLabel.text = self.cachedClockText.length > 0 ? self.cachedClockText : @"00:00";
    }

    [self layoutFixedInternalSubtreesForContainerWidth:_lastContainerWidth];
    [self setNeedsLayout];
}

- (void)updateIdleClockText:(NSString *)clockText {
    if (clockText.length > 0) {
        self.cachedClockText = clockText;
        if (self.idleDisplayMode == 3) {
            [self refreshIdleDisplayContent];
        }
    }
}

- (void)updateIdleSystemMetrics:(PISystemMetrics *)metrics {
    self.cachedMetrics = metrics;
    if (self.idleDisplayMode != 3) {
        [self refreshIdleDisplayContent];
    }
}

- (void)updateToastWithText:(NSString *)text symbolName:(NSString *)symbolName tintColor:(UIColor *)tintColor {
    _toastLabel.text = text.length > 0 ? text : @"已清理后台";
    if (symbolName.length > 0) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15.5 weight:UIImageSymbolWeightSemibold];
        _toastIconView.image = [UIImage systemImageNamed:symbolName withConfiguration:cfg];
    }
    if (tintColor) {
        _toastIconView.tintColor = tintColor;
    }
    [self layoutFixedInternalSubtreesForContainerWidth:_lastContainerWidth];
    [self setNeedsLayout];
}

- (NSString *)formatTime:(NSTimeInterval)seconds {
    NSInteger total = (NSInteger)llround(MAX(0.0, seconds));
    NSInteger hours = total / 3600;
    NSInteger mins = (total % 3600) / 60;
    NSInteger secs = total % 60;
    if (hours > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hours, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)mins, (long)secs];
}

#pragma mark - Gestures & Actions

- (void)triggerHapticLight {
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [gen impactOccurred];
}

- (void)pulseJellyBounce {
    [UIView animateWithDuration:0.11 animations:^{
        self.clipContainer.transform = CGAffineTransformMakeScale(0.95, 0.94);
        self.shadowView.transform = CGAffineTransformMakeScale(0.95, 0.94);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.clipContainer.transform = CGAffineTransformIdentity;
            self.shadowView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)handleIslandTap:(UITapGestureRecognizer *)gr {
    if (self.state == PIIslandStateCompact) {
        [self triggerHapticLight];
        if (self.tapToExpand) {
            [self.delegate islandViewDidRequestExpand:self];
        } else {
            [self pulseJellyBounce];
            [self.delegate islandViewDidRequestOpenApp:self];
        }
    } else if (self.state == PIIslandStateIdle) {
        [self triggerHapticLight];
        [self pulseJellyBounce];
        [self.delegate islandViewDidTapIdle:self];
    } else if (self.state == PIIslandStateExpanded) {
        [self.delegate islandViewDidInteract:self];
    }
}

- (void)handleIslandLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    if (self.state == PIIslandStateCompact) {
        [self triggerHapticLight];
        if (self.tapToExpand) {
            [self pulseJellyBounce];
            [self.delegate islandViewDidRequestOpenApp:self];
        } else {
            [self.delegate islandViewDidRequestExpand:self];
        }
    } else if (self.state == PIIslandStateIdle) {
        [self triggerHapticLight];
        [self pulseJellyBounce];
        [self.delegate islandViewDidLongPressIdle:self];
    }
}

- (void)handleSwipeUp:(UISwipeGestureRecognizer *)gr {
    if (self.state == PIIslandStateExpanded) {
        [self triggerHapticLight];
        [self.delegate islandViewDidRequestCollapse:self];
    }
}

- (void)handleSwipeDown:(UISwipeGestureRecognizer *)gr {
    if (self.state == PIIslandStateCompact) {
        [self triggerHapticLight];
        [self.delegate islandViewDidRequestExpand:self];
    }
}

- (void)handleArtworkTap {
    [self triggerHapticLight];
    [self.delegate islandViewDidRequestOpenApp:self];
}

- (void)handlePrevTap {
    [self triggerHapticLight];
    [self.delegate islandViewDidInteract:self];
    [self.delegate islandViewDidTapPrevious:self];
}

- (void)handlePlayPauseTap {
    [self triggerHapticLight];
    [self.delegate islandViewDidInteract:self];
    [self.delegate islandViewDidTapPlayPause:self];
}

- (void)handleNextTap {
    [self triggerHapticLight];
    [self.delegate islandViewDidInteract:self];
    [self.delegate islandViewDidTapNext:self];
}

- (void)handleProgressTap:(UITapGestureRecognizer *)gr {
    if (self.currentDuration <= 0.5) return;
    CGFloat w = CGRectGetWidth(_progressTouchArea.bounds);
    if (w <= 0) return;

    CGPoint pt = [gr locationInView:_progressTouchArea];
    CGFloat ratio = MIN(1.0, MAX(0.0, pt.x / w));
    NSTimeInterval target = ratio * self.currentDuration;

    [self triggerHapticLight];
    [self.delegate islandViewDidInteract:self];
    [self updateProgressWithElapsed:target duration:self.currentDuration];
    [self.delegate islandView:self didSeekToTime:target];
}

- (void)handleProgressPan:(UIPanGestureRecognizer *)gr {
    if (self.currentDuration <= 0.5) return;
    CGFloat w = CGRectGetWidth(_progressTouchArea.bounds);
    if (w <= 0) return;

    CGPoint pt = [gr locationInView:_progressTouchArea];
    CGFloat ratio = MIN(1.0, MAX(0.0, pt.x / w));

    if (gr.state == UIGestureRecognizerStateBegan) {
        self.isScrubbing = YES;
        self.scrubProgress = ratio;
        [self.delegate islandView:self didBeginScrubbing:YES];
        [self layoutProgressBarAnimated:YES];
        [self updateScrubbingTimeLabels:ratio];
    } else if (gr.state == UIGestureRecognizerStateChanged) {
        self.scrubProgress = ratio;
        [self layoutProgressBarAnimated:NO];
        [self updateScrubbingTimeLabels:ratio];
    } else if (gr.state == UIGestureRecognizerStateEnded || gr.state == UIGestureRecognizerStateCancelled) {
        NSTimeInterval target = ratio * self.currentDuration;
        self.isScrubbing = NO;
        self.currentElapsed = target;
        [self layoutProgressBarAnimated:YES];
        [self.delegate islandView:self didBeginScrubbing:NO];
        [self.delegate islandViewDidInteract:self];
        if (gr.state == UIGestureRecognizerStateEnded) {
            [self.delegate islandView:self didSeekToTime:target];
        }
    }
}

- (void)updateScrubbingTimeLabels:(CGFloat)ratio {
    NSTimeInterval previewElapsed = ratio * self.currentDuration;
    NSTimeInterval previewRem = MAX(0.0, self.currentDuration - previewElapsed);
    _elapsedLabel.text = [self formatTime:previewElapsed];
    _remainingLabel.text = [NSString stringWithFormat:@"-%@", [self formatTime:previewRem]];
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer.view == self) {
        if ([touch.view isKindOfClass:[UIControl class]] || touch.view == _progressTouchArea) {
            return NO;
        }
    }
    return YES;
}

@end

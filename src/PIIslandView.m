#import "PIIslandView.h"
#import "PIAudioWaveView.h"
#import <QuartzCore/QuartzCore.h>

@interface PIIslandView () <UIGestureRecognizerDelegate>

@property (nonatomic, assign, readwrite) PIIslandState state;
@property (nonatomic, strong) UIView *clipContainer;

// Idle 待机视图
@property (nonatomic, strong) UIView *idleContainer;
@property (nonatomic, strong) UIImageView *idleIconView;
@property (nonatomic, strong) UILabel *idleLabel;

// Compact 紧凑播放视图
@property (nonatomic, strong) UIView *compactContainer;
@property (nonatomic, strong) UIImageView *compactArtworkView;
@property (nonatomic, strong) UILabel *compactTitleLabel;
@property (nonatomic, strong) PIAudioWaveView *compactWaveView;

// Expanded 展开控制视图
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
@property (nonatomic, assign) BOOL isPlaying;

@end

@implementation PIIslandView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _state = PIIslandStateHidden;
        _tapToExpand = YES;
        _accentColor = [UIColor colorWithRed:0.93 green:0.95 blue:0.98 alpha:1.0];

        self.backgroundColor = [UIColor clearColor];
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.40f;
        self.layer.shadowRadius = 14.0f;
        self.layer.shadowOffset = CGSizeMake(0, 5);

        [self buildPlaceholderArtwork];
        [self buildUI];
        [self setupGestures];
        [self applyVisibilityForState:PIIslandStateHidden];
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
    // 黑色灵动岛主体容器（承载圆角裁切与极细玻璃高光边）
    _clipContainer = [[UIView alloc] initWithFrame:self.bounds];
    _clipContainer.backgroundColor = [UIColor blackColor];
    _clipContainer.clipsToBounds = YES;
    _clipContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _clipContainer.layer.borderWidth = 0.65;
    _clipContainer.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    [self addSubview:_clipContainer];

    // 1. Idle 待机微胶囊
    _idleContainer = [[UIView alloc] init];
    _idleContainer.userInteractionEnabled = NO;
    [_clipContainer addSubview:_idleContainer];

    UIImageSymbolConfiguration *idleSymCfg = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
    _idleIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note" withConfiguration:idleSymCfg]];
    _idleIconView.tintColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    _idleIconView.contentMode = UIViewContentModeScaleAspectFit;
    [_idleContainer addSubview:_idleIconView];

    _idleLabel = [[UILabel alloc] init];
    _idleLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    _idleLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    _idleLabel.text = @"PadIsland";
    [_idleContainer addSubview:_idleLabel];

    // 2. Compact 紧凑胶囊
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

    // 3. Expanded 展开控制卡片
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

    // 进度条拖拽与点按手势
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
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        btn.transform = CGAffineTransformMakeScale(0.84, 0.84);
        btn.alpha = 0.78;
    } completion:nil];
}

- (void)handleButtonTouchUp:(UIButton *)btn {
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.65 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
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

#pragma mark - Sizing & Layout

- (CGSize)preferredSizeForState:(PIIslandState)state containerWidth:(CGFloat)containerWidth {
    switch (state) {
        case PIIslandStateHidden:
            return CGSizeMake(110.0, 26.0);
        case PIIslandStateIdle:
            return CGSizeMake(126.0, 28.0);
        case PIIslandStateCompact: {
            CGFloat width = MIN(262.0, MAX(200.0, containerWidth - 40.0));
            return CGSizeMake(width, 38.0);
        }
        case PIIslandStateExpanded: {
            CGFloat width = MIN(374.0, MAX(300.0, containerWidth - 28.0));
            return CGSizeMake(width, 184.0);
        }
    }
}

- (CGFloat)cornerRadiusForState:(PIIslandState)state {
    switch (state) {
        case PIIslandStateHidden:
            return 13.0;
        case PIIslandStateIdle:
            return 14.0;
        case PIIslandStateCompact:
            return 19.0;
        case PIIslandStateExpanded:
            return 36.0;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0 || h <= 0) return;

    _clipContainer.frame = self.bounds;
    CGFloat radius = [self cornerRadiusForState:self.state];
    _clipContainer.layer.cornerRadius = radius;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:radius].CGPath;

    // 1. Idle 布局
    _idleContainer.frame = self.bounds;
    CGSize labelSize = [_idleLabel sizeThatFits:CGSizeMake(w - 36, h)];
    CGFloat iconW = 12.0;
    CGFloat gap = 5.0;
    CGFloat totalIdleW = iconW + gap + labelSize.width;
    CGFloat startX = (w - totalIdleW) * 0.5;
    _idleIconView.frame = CGRectMake(startX, (h - 12.0) * 0.5, iconW, 12.0);
    _idleLabel.frame = CGRectMake(startX + iconW + gap, (h - labelSize.height) * 0.5, labelSize.width, labelSize.height);

    // 2. Compact 布局
    _compactContainer.frame = self.bounds;
    CGFloat compactArtSize = 24.0;
    CGFloat compactPadX = 8.0;
    CGFloat compactWaveW = 20.0;
    CGFloat compactWaveH = 14.0;
    _compactArtworkView.frame = CGRectMake(compactPadX, (h - compactArtSize) * 0.5, compactArtSize, compactArtSize);
    _compactWaveView.frame = CGRectMake(w - compactPadX - 4.0 - compactWaveW, (h - compactWaveH) * 0.5, compactWaveW, compactWaveH);
    CGFloat titleX = CGRectGetMaxX(_compactArtworkView.frame) + 10.0;
    CGFloat titleMaxW = MAX(20.0, CGRectGetMinX(_compactWaveView.frame) - titleX - 10.0);
    _compactTitleLabel.frame = CGRectMake(titleX, (h - 20.0) * 0.5, titleMaxW, 20.0);

    // 3. Expanded 布局（固定按展开目标宽度做清晰排版，避免动画缩放时换行抖动）
    _expandedContainer.frame = self.bounds;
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

    // 进度条行
    CGFloat progressRowY = topY + artSize + 18.0;
    CGFloat timeLabelW = 42.0;
    _elapsedLabel.frame = CGRectMake(padX, progressRowY, timeLabelW, 16.0);
    _remainingLabel.frame = CGRectMake(w - padX - timeLabelW, progressRowY, timeLabelW, 16.0);

    CGFloat trackAreaX = CGRectGetMaxX(_elapsedLabel.frame) + 8.0;
    CGFloat trackAreaW = MAX(40.0, CGRectGetMinX(_remainingLabel.frame) - trackAreaX - 8.0);
    _progressTouchArea.frame = CGRectMake(trackAreaX, progressRowY - 8.0, trackAreaW, 32.0);
    [self layoutProgressBarAnimated:NO];

    // 底部控制按钮行
    CGFloat controlsY = progressRowY + 26.0;
    CGFloat controlsH = MAX(44.0, h - controlsY - 12.0);
    CGFloat btnW = 56.0;
    CGFloat centerX = w * 0.5;
    CGFloat btnSpacing = MIN(88.0, w * 0.24);
    _playPauseButton.frame = CGRectMake(centerX - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
    _prevButton.frame = CGRectMake(centerX - btnSpacing - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
    _nextButton.frame = CGRectMake(centerX + btnSpacing - btnW * 0.5, controlsY + (controlsH - 44.0) * 0.5, btnW, 44.0);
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
        [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:applyFrames completion:nil];
    } else {
        applyFrames();
    }
}

#pragma mark - State Transitions

- (void)applyVisibilityForState:(PIIslandState)state {
    _idleContainer.alpha = (state == PIIslandStateIdle) ? 1.0 : 0.0;
    _compactContainer.alpha = (state == PIIslandStateCompact) ? 1.0 : 0.0;
    _expandedContainer.alpha = (state == PIIslandStateExpanded) ? 1.0 : 0.0;
    _expandedContainer.userInteractionEnabled = (state == PIIslandStateExpanded);
}

- (void)prepareForState:(PIIslandState)state {
    _state = state;
}

- (void)applyVisualAppearanceForCurrentState {
    CGFloat targetRadius = [self cornerRadiusForState:self.state];
    self.alpha = (self.state == PIIslandStateHidden) ? 0.0 : 1.0;
    _clipContainer.layer.cornerRadius = targetRadius;
    [self applyVisibilityForState:self.state];
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

#pragma mark - Data Updates

- (void)setAccentColor:(UIColor *)accentColor {
    if (!accentColor) return;
    _accentColor = accentColor;
    _compactWaveView.waveColor = accentColor;
    _expandedWaveView.waveColor = accentColor;
    [UIView animateWithDuration:0.25 animations:^{
        self.progressFillView.backgroundColor = accentColor;
    }];
}

- (void)updateWithMediaInfo:(PINowPlayingInfo *)info {
    self.isPlaying = info.isPlaying;

    NSString *title = info.title.length > 0 ? info.title : @"正在播放";
    NSString *artist = info.artist.length > 0 ? info.artist : @"未知艺术家";

    _compactTitleLabel.text = title;
    _expandedTitleLabel.text = title;
    _expandedArtistLabel.text = artist;

    UIImage *art = info.artwork ?: _placeholderArtwork;
    _compactArtworkView.image = art;
    [_expandedArtworkButton setImage:art forState:UIControlStateNormal];

    _compactWaveView.animating = info.isPlaying;
    _expandedWaveView.animating = info.isPlaying;

    NSString *playSymbol = info.isPlaying ? @"pause.fill" : @"play.fill";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:29.0 weight:UIImageSymbolWeightSemibold];
    UIImage *btnImg = [[UIImage systemImageNamed:playSymbol withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [_playPauseButton setImage:btnImg forState:UIControlStateNormal];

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

- (void)updateIdleClockText:(NSString *)clockText {
    if (clockText.length > 0) {
        _idleLabel.text = clockText;
        [self setNeedsLayout];
    }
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
        self.clipContainer.transform = CGAffineTransformMakeScale(0.96, 0.96);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.60 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.clipContainer.transform = CGAffineTransformIdentity;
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
        [self.delegate islandViewDidTapPlayPause:self];
    } else if (self.state == PIIslandStateExpanded) {
        // 展开态下点非控件区域记一次交互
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
        // 避免展开状态下按钮或进度条拖拽被整卡手势干扰
        if ([touch.view isKindOfClass:[UIControl class]] || touch.view == _progressTouchArea) {
            return NO;
        }
    }
    return YES;
}

@end

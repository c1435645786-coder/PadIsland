#import <UIKit/UIKit.h>
#import "PIMediaController.h"
#import "PISystemMonitor.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PIIslandState) {
    PIIslandStateHidden = 0,
    PIIslandStateIdle,
    PIIslandStateCompact,
    PIIslandStateExpanded,
    PIIslandStateToast
};

@class PIIslandView;

@protocol PIIslandViewDelegate <NSObject>
- (void)islandViewDidRequestExpand:(PIIslandView *)islandView;
- (void)islandViewDidRequestCollapse:(PIIslandView *)islandView;
- (void)islandViewDidRequestOpenApp:(PIIslandView *)islandView;
- (void)islandViewDidTapPrevious:(PIIslandView *)islandView;
- (void)islandViewDidTapPlayPause:(PIIslandView *)islandView;
- (void)islandViewDidTapNext:(PIIslandView *)islandView;
- (void)islandView:(PIIslandView *)islandView didBeginScrubbing:(BOOL)scrubbing;
- (void)islandView:(PIIslandView *)islandView didSeekToTime:(NSTimeInterval)seconds;
- (void)islandViewDidInteract:(PIIslandView *)islandView;
- (void)islandViewDidTapIdle:(PIIslandView *)islandView;
- (void)islandViewDidLongPressIdle:(PIIslandView *)islandView;
@end

@interface PIIslandView : UIView

@property (nonatomic, weak, nullable) id<PIIslandViewDelegate> delegate;
@property (nonatomic, assign, readonly) PIIslandState state;
@property (nonatomic, assign) BOOL tapToExpand;
@property (nonatomic, assign) NSInteger idleDisplayMode;
@property (nonatomic, strong) UIColor *accentColor;

- (CGSize)preferredSizeForState:(PIIslandState)state containerWidth:(CGFloat)containerWidth;
- (CGFloat)cornerRadiusForState:(PIIslandState)state;

/// 准备状态并由控制器在统一弹簧动画中驱动尺寸/圆角，同时触发错峰内容过渡
- (void)prepareTransitionFromState:(PIIslandState)fromState
                           toState:(PIIslandState)toState
                    containerWidth:(CGFloat)containerWidth
                          animated:(BOOL)animated;

/// 放在主外框弹簧动画块中执行：同步同步外框圆角、阴影与透明度
- (void)applyShellAppearanceForCurrentState;

- (void)updateWithMediaInfo:(PINowPlayingInfo *)info;
- (void)updateProgressWithElapsed:(NSTimeInterval)elapsed duration:(NSTimeInterval)duration;
- (void)updateIdleClockText:(NSString *)clockText;
- (void)updateIdleSystemMetrics:(PISystemMetrics *)metrics;
- (void)updateToastWithText:(NSString *)text symbolName:(NSString *)symbolName tintColor:(UIColor *)tintColor;

@end

NS_ASSUME_NONNULL_END

#import <UIKit/UIKit.h>
#import "PIMediaController.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PIIslandState) {
    PIIslandStateHidden = 0,
    PIIslandStateIdle,
    PIIslandStateCompact,
    PIIslandStateExpanded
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
@end

@interface PIIslandView : UIView

@property (nonatomic, weak, nullable) id<PIIslandViewDelegate> delegate;
@property (nonatomic, assign, readonly) PIIslandState state;
@property (nonatomic, assign) BOOL tapToExpand;
@property (nonatomic, strong) UIColor *accentColor;

- (CGSize)preferredSizeForState:(PIIslandState)state containerWidth:(CGFloat)containerWidth;
- (CGFloat)cornerRadiusForState:(PIIslandState)state;

/// 将目标状态写入并准备动画过渡（需与 applyVisualAppearanceForCurrentState 在同一动画块中调用）
- (void)prepareForState:(PIIslandState)state;
- (void)applyVisualAppearanceForCurrentState;

- (void)updateWithMediaInfo:(PINowPlayingInfo *)info;
- (void)updateProgressWithElapsed:(NSTimeInterval)elapsed duration:(NSTimeInterval)duration;
- (void)updateIdleClockText:(NSString *)clockText;

@end

NS_ASSUME_NONNULL_END

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PIAudioWaveView : UIView

@property (nonatomic, strong) UIColor *waveColor;
@property (nonatomic, assign, getter=isAnimating) BOOL animating;

@end

NS_ASSUME_NONNULL_END

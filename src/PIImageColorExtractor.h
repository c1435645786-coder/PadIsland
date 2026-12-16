#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PIImageColorExtractor : NSObject

/// 在后台队列从专辑封面提取适合在纯黑胶囊上显示的高对比度亮色，并在主线程回调
+ (void)extractVibrantColorFromImage:(nullable UIImage *)image
                            fallback:(UIColor *)fallbackColor
                          completion:(void (^)(UIColor *color))completion;

@end

NS_ASSUME_NONNULL_END

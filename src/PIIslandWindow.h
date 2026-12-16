#import <UIKit/UIKit.h>
#import "PIIslandView.h"

NS_ASSUME_NONNULL_BEGIN

@interface PIIslandRootViewController : UIViewController

@property (nonatomic, strong, readonly) PIIslandView *islandView;
@property (nonatomic, copy, nullable) void (^onBackdropTapped)(void);

- (void)transitionIslandToState:(PIIslandState)state animated:(BOOL)animated;
- (void)updateIslandLayoutAnimated:(BOOL)animated;

@end

@interface PIIslandWindow : UIWindow

@property (nonatomic, weak, nullable) PIIslandView *islandView;
@property (nonatomic, assign) BOOL captureOutsideTaps;

@end

NS_ASSUME_NONNULL_END

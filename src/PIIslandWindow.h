#import <UIKit/UIKit.h>
#import "PIIslandView.h"

NS_ASSUME_NONNULL_BEGIN

@interface PIIslandRootViewController : UIViewController

@property (nonatomic, strong, readonly) PIIslandView *islandView;
@property (nonatomic, strong, readonly) UIControl *cleanerButton;
@property (nonatomic, assign, readonly) BOOL cleanerButtonVisible;

@property (nonatomic, copy, nullable) void (^onBackdropTapped)(void);
@property (nonatomic, copy, nullable) void (^onCleanerButtonTapped)(void);

- (void)transitionIslandToState:(PIIslandState)state animated:(BOOL)animated;
- (void)updateIslandLayoutAnimated:(BOOL)animated;

- (void)setCleanerButtonVisible:(BOOL)visible appCount:(NSInteger)appCount animated:(BOOL)animated;
- (void)updateCleanerButtonLayoutAnimated:(BOOL)animated;

@end

@interface PIIslandWindow : UIWindow

@property (nonatomic, weak, nullable) PIIslandView *islandView;
@property (nonatomic, weak, nullable) UIControl *cleanerButton;
@property (nonatomic, assign) BOOL captureOutsideTaps;

@end

NS_ASSUME_NONNULL_END

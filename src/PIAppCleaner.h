#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PIAppCleaner : NSObject

+ (instancetype)sharedCleaner;

/// 判断当前 SpringBoard 多任务界面是否可见
- (BOOL)isMainSwitcherVisible;

/// 当前后台应用卡片数量（用于按钮角标/状态展示）
- (NSInteger)recentAppLayoutCount;

/// 清理全部后台软件，返回已清理的卡片数量
- (NSInteger)killAllBackgroundAppsPreservingNowPlaying:(BOOL)preserveNowPlaying;

/// 清理完成后平滑返回主屏幕桌面
- (void)returnToHomeScreen;

@end

NS_ASSUME_NONNULL_END

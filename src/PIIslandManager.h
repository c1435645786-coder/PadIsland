#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PIIslandManager : NSObject

+ (instancetype)sharedManager;

/// 在 SpringBoard 启动完成后调用，安全挂载顶层灵动岛窗口并开始监听媒体
- (void)start;

/// 锁屏状态变化回调（供 Tweak Hook 或 Darwin 通知触发）
- (void)setLockScreenVisible:(BOOL)locked;

@end

NS_ASSUME_NONNULL_END

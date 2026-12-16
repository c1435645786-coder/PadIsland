#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PISystemMetrics : NSObject

@property (nonatomic, assign) double downloadBytesPerSec;
@property (nonatomic, assign) double uploadBytesPerSec;
@property (nonatomic, assign) double availableMemoryMB;
@property (nonatomic, assign) double totalMemoryMB;

- (NSString *)formattedDownloadSpeed;
- (NSString *)formattedUploadSpeed;
- (NSString *)formattedAvailableMemory;
- (UIColor *)memoryStatusColor;

@end

@interface PISystemMonitor : NSObject

+ (instancetype)sharedMonitor;

/// 采样一次最新实时网速与可用内存（供 1s 定时器调用）
- (PISystemMetrics *)sampleMetrics;

/// 单独快速查询当前可用内存（MB），用于清理后台后的实时对比反馈
- (double)currentAvailableMemoryMB;

/// 重置网速差分基准（避免长时间停采后首帧出现尖峰）
- (void)resetSpeedBaseline;

@end

NS_ASSUME_NONNULL_END

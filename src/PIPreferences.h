#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const kPIPrefsDomain;
extern NSString * const kPIPrefsReloadNotification;
extern NSString * const kPIPrefsTogglePreviewNotification;
extern NSString * const kPIPrefsDidChangeLocalNotification;

@interface PIPreferences : NSObject

@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) BOOL hideWhenIdle;
@property (nonatomic, assign, readonly) BOOL hideOnLockScreen;
@property (nonatomic, assign, readonly) BOOL tapToExpand;
@property (nonatomic, assign, readonly) BOOL dynamicArtworkColor;
@property (nonatomic, assign, readonly) NSInteger accentColorIndex;
@property (nonatomic, assign, readonly) NSTimeInterval autoCollapseSeconds;
@property (nonatomic, assign, readonly) CGFloat portraitTopOffset;
@property (nonatomic, assign, readonly) CGFloat landscapeTopOffset;
@property (nonatomic, assign, readonly) CGFloat horizontalOffset;
@property (nonatomic, assign, readonly) CGFloat islandScale;

// 后台一键清理相关设置
@property (nonatomic, assign, readonly) BOOL enableSwitcherCleaner;
@property (nonatomic, assign, readonly) BOOL cleanerKeepNowPlaying;
@property (nonatomic, assign, readonly) BOOL cleanerReturnHome;
@property (nonatomic, assign, readonly) NSInteger cleanerButtonPosition; // 0=右上角, 1=左上角, 2=底部居中

// 待机微胶囊监控与快捷清理设置
@property (nonatomic, assign, readonly) NSInteger idleDisplayMode; // 0=网速+内存, 1=上下行网速, 2=剩余内存, 3=极简时钟
@property (nonatomic, assign, readonly) BOOL idleTapToClean;       // YES=单击微胶囊释放后台，NO=单击恢复播放音乐

+ (instancetype)sharedPreferences;
- (void)reload;
- (UIColor *)fallbackAccentColor;

@end

NS_ASSUME_NONNULL_END

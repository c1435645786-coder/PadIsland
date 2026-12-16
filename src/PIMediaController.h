#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PINowPlayingInfo : NSObject

@property (nonatomic, assign) BOOL hasMedia;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) BOOL isDemoMode;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, strong, nullable) UIImage *artwork;
@property (nonatomic, assign) NSUInteger artworkHash;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) NSTimeInterval elapsedTime;
@property (nonatomic, strong, nullable) NSDate *timestamp;
@property (nonatomic, assign) double playbackRate;
@property (nonatomic, copy, nullable) NSString *bundleIdentifier;

- (NSTimeInterval)currentEstimatedElapsedTime;

@end

@class PIMediaController;

@protocol PIMediaControllerDelegate <NSObject>
- (void)mediaController:(PIMediaController *)controller didUpdateNowPlayingInfo:(PINowPlayingInfo *)info;
@end

@interface PIMediaController : NSObject

@property (nonatomic, weak, nullable) id<PIMediaControllerDelegate> delegate;
@property (nonatomic, strong, readonly) PINowPlayingInfo *currentInfo;
@property (nonatomic, assign, readonly, getter=isDemoModeActive) BOOL demoModeActive;

+ (instancetype)sharedController;

- (void)startMonitoring;
- (void)stopMonitoring;
- (void)refreshNowPlayingInfo;

- (void)togglePlayPause;
- (void)nextTrack;
- (void)previousTrack;
- (void)seekToTime:(NSTimeInterval)seconds;
- (void)openNowPlayingApplication;

/// 用于设置页中的「立即预览灵动岛」功能
- (void)toggleDemoMode;
- (void)stopDemoMode;

@end

NS_ASSUME_NONNULL_END

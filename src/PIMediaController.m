#import "PIMediaController.h"
#import <dlfcn.h>
#import <objc/message.h>

// MediaRemote 命令常量
typedef uint32_t PIMRCommand;
static const PIMRCommand kPIMRPlay = 0;
static const PIMRCommand kPIMRPause = 1;
static const PIMRCommand kPIMRTogglePlayPause = 2;
static const PIMRCommand kPIMRNextTrack = 4;
static const PIMRCommand kPIMRPreviousTrack = 5;

// MediaRemote 函数指针类型
typedef void (*MRRegisterNotificationsFn)(dispatch_queue_t queue);
typedef void (*MRGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(CFDictionaryRef information));
typedef void (*MRGetNowPlayingIsPlayingFn)(dispatch_queue_t queue, void (^completion)(Boolean isPlaying));
typedef void (*MRGetNowPlayingClientFn)(dispatch_queue_t queue, void (^completion)(id client));
typedef Boolean (*MRSendCommandFn)(PIMRCommand command, CFDictionaryRef options);
typedef void (*MRSetElapsedTimeFn)(double elapsedTime);

@interface UIApplication (PIPrivateLaunch)
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end

@protocol PIMRClientStub <NSObject>
@optional
- (NSString *)bundleIdentifier;
@end

@interface PISBMediaControllerStub : NSObject
+ (instancetype)sharedInstance;
- (id<PIMRClientStub>)nowPlayingApplication;
@end

@implementation PINowPlayingInfo

- (instancetype)init {
    self = [super init];
    if (self) {
        _title = @"";
        _artist = @"";
        _album = @"";
        _playbackRate = 0.0;
    }
    return self;
}

- (NSTimeInterval)currentEstimatedElapsedTime {
    NSTimeInterval base = self.elapsedTime;
    if (self.isPlaying && self.timestamp && self.playbackRate > 0.0) {
        NSTimeInterval delta = [[NSDate date] timeIntervalSinceDate:self.timestamp];
        if (delta > 0) {
            base += delta * self.playbackRate;
        }
    }
    if (base < 0) base = 0;
    if (self.duration > 0 && base > self.duration) {
        base = self.duration;
    }
    return base;
}

@end

@interface PIMediaController () {
    void *_mrHandle;
    MRRegisterNotificationsFn _fnRegister;
    MRGetNowPlayingInfoFn _fnGetInfo;
    MRGetNowPlayingIsPlayingFn _fnGetIsPlaying;
    MRGetNowPlayingClientFn _fnGetClient;
    MRSendCommandFn _fnSendCommand;
    MRSetElapsedTimeFn _fnSetElapsedTime;

    NSString *_notifInfoDidChange;
    NSString *_notifIsPlayingDidChange;
    NSString *_notifAppDidChange;

    NSString *_keyTitle;
    NSString *_keyArtist;
    NSString *_keyAlbum;
    NSString *_keyArtworkData;
    NSString *_keyDuration;
    NSString *_keyElapsedTime;
    NSString *_keyTimestamp;
    NSString *_keyPlaybackRate;

    BOOL _isMonitoring;
    NSUInteger _lastArtworkHash;
    UIImage *_cachedArtwork;
}

@property (nonatomic, strong, readwrite) PINowPlayingInfo *currentInfo;
@property (nonatomic, assign, readwrite, getter=isDemoModeActive) BOOL demoModeActive;
@property (nonatomic, assign) NSInteger demoTrackIndex;
@property (nonatomic, strong) NSArray<NSDictionary *> *demoTracks;

@end

@implementation PIMediaController

+ (instancetype)sharedController {
    static PIMediaController *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _currentInfo = [[PINowPlayingInfo alloc] init];
        _demoTracks = @[
            @{
                @"title": @"夜空中最亮的星",
                @"artist": @"PadIsland 演示模式",
                @"album": @"iPadOS 15.2 灵动岛",
                @"duration": @(252.0),
                @"c1": [UIColor colorWithRed:0.16 green:0.42 blue:0.96 alpha:1.0],
                @"c2": [UIColor colorWithRed:0.56 green:0.24 blue:0.92 alpha:1.0]
            },
            @{
                @"title": @"Midnight City Vibes",
                @"artist": @"Lo-Fi Studio",
                @"album": @"Late Night Sessions",
                @"duration": @(198.0),
                @"c1": [UIColor colorWithRed:0.98 green:0.42 blue:0.24 alpha:1.0],
                @"c2": [UIColor colorWithRed:0.86 green:0.18 blue:0.48 alpha:1.0]
            },
            @{
                @"title": @"Ocean Horizon",
                @"artist": @"Ambient Waves",
                @"album": @"Deep Focus",
                @"duration": @(226.0),
                @"c1": [UIColor colorWithRed:0.10 green:0.74 blue:0.62 alpha:1.0],
                @"c2": [UIColor colorWithRed:0.14 green:0.46 blue:0.86 alpha:1.0]
            }
        ];
        [self loadMediaRemoteSymbols];
    }
    return self;
}

- (void)dealloc {
    [self stopMonitoring];
}

- (NSString *)loadStringSymbol:(const char *)symbolName fallback:(NSString *)fallback {
    if (_mrHandle) {
        CFStringRef *sym = (CFStringRef *)dlsym(_mrHandle, symbolName);
        if (sym && *sym) {
            return (__bridge NSString *)(*sym);
        }
    }
    return fallback;
}

- (void)loadMediaRemoteSymbols {
    _mrHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (_mrHandle) {
        _fnRegister = (MRRegisterNotificationsFn)dlsym(_mrHandle, "MRMediaRemoteRegisterForNowPlayingNotifications");
        _fnGetInfo = (MRGetNowPlayingInfoFn)dlsym(_mrHandle, "MRMediaRemoteGetNowPlayingInfo");
        _fnGetIsPlaying = (MRGetNowPlayingIsPlayingFn)dlsym(_mrHandle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        _fnGetClient = (MRGetNowPlayingClientFn)dlsym(_mrHandle, "MRMediaRemoteGetNowPlayingClient");
        _fnSendCommand = (MRSendCommandFn)dlsym(_mrHandle, "MRMediaRemoteSendCommand");
        _fnSetElapsedTime = (MRSetElapsedTimeFn)dlsym(_mrHandle, "MRMediaRemoteSetElapsedTime");
    }

    _notifInfoDidChange = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoDidChangeNotification"
                                        fallback:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification"];
    _notifIsPlayingDidChange = [self loadStringSymbol:"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"
                                             fallback:@"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"];
    _notifAppDidChange = [self loadStringSymbol:"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"
                                       fallback:@"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"];

    _keyTitle = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoTitle"
                              fallback:@"kMRMediaRemoteNowPlayingInfoTitle"];
    _keyArtist = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoArtist"
                               fallback:@"kMRMediaRemoteNowPlayingInfoArtist"];
    _keyAlbum = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoAlbum"
                              fallback:@"kMRMediaRemoteNowPlayingInfoAlbum"];
    _keyArtworkData = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoArtworkData"
                                    fallback:@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    _keyDuration = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoDuration"
                                 fallback:@"kMRMediaRemoteNowPlayingInfoDuration"];
    _keyElapsedTime = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoElapsedTime"
                                    fallback:@"kMRMediaRemoteNowPlayingInfoElapsedTime"];
    _keyTimestamp = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoTimestamp"
                                  fallback:@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    _keyPlaybackRate = [self loadStringSymbol:"kMRMediaRemoteNowPlayingInfoPlaybackRate"
                                     fallback:@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
}

- (void)startMonitoring {
    if (_isMonitoring) return;
    _isMonitoring = YES;

    if (_fnRegister) {
        _fnRegister(dispatch_get_main_queue());
    }

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:_notifInfoDidChange object:nil];
    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:_notifIsPlayingDidChange object:nil];
    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:_notifAppDidChange object:nil];

    [self refreshNowPlayingInfo];
}

- (void)stopMonitoring {
    if (!_isMonitoring) return;
    _isMonitoring = NO;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)handleMediaRemoteNotification:(NSNotification *)note {
    if (self.demoModeActive) {
        // 真实媒体开始变化时自动退出演示模式，无缝切回真实媒体
        self.demoModeActive = NO;
    }
    [self refreshNowPlayingInfo];
}

- (void)refreshNowPlayingInfo {
    if (self.demoModeActive) {
        [self notifyDelegate];
        return;
    }
    if (!_fnGetInfo) return;

    __weak typeof(self) weakSelf = self;
    _fnGetInfo(dispatch_get_main_queue(), ^(CFDictionaryRef information) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.demoModeActive) return;

        NSDictionary *dict = (__bridge NSDictionary *)information;
        PINowPlayingInfo *info = [[PINowPlayingInfo alloc] init];

        if (dict && dict.count > 0) {
            NSString *title = [dict[_keyTitle] isKindOfClass:[NSString class]] ? dict[_keyTitle] : @"";
            NSString *artist = [dict[_keyArtist] isKindOfClass:[NSString class]] ? dict[_keyArtist] : @"";
            NSString *album = [dict[_keyAlbum] isKindOfClass:[NSString class]] ? dict[_keyAlbum] : @"";

            info.title = title;
            info.artist = artist.length > 0 ? artist : album;
            info.album = album;
            info.hasMedia = (title.length > 0 || artist.length > 0 || album.length > 0);

            if ([dict[_keyDuration] respondsToSelector:@selector(doubleValue)]) {
                info.duration = [dict[_keyDuration] doubleValue];
            }
            if ([dict[_keyElapsedTime] respondsToSelector:@selector(doubleValue)]) {
                info.elapsedTime = [dict[_keyElapsedTime] doubleValue];
            }
            if ([dict[_keyTimestamp] isKindOfClass:[NSDate class]]) {
                info.timestamp = dict[_keyTimestamp];
            } else {
                info.timestamp = [NSDate date];
            }
            if ([dict[_keyPlaybackRate] respondsToSelector:@selector(doubleValue)]) {
                info.playbackRate = [dict[_keyPlaybackRate] doubleValue];
            }

            NSData *artworkData = [dict[_keyArtworkData] isKindOfClass:[NSData class]] ? dict[_keyArtworkData] : nil;
            if (artworkData.length > 0) {
                NSUInteger hash = artworkData.length ^ artworkData.hash;
                if (hash == strongSelf->_lastArtworkHash && strongSelf->_cachedArtwork) {
                    info.artwork = strongSelf->_cachedArtwork;
                    info.artworkHash = hash;
                } else {
                    UIImage *decoded = [UIImage imageWithData:artworkData];
                    strongSelf->_lastArtworkHash = hash;
                    strongSelf->_cachedArtwork = decoded;
                    info.artwork = decoded;
                    info.artworkHash = hash;
                }
            } else {
                // 某些媒体刷新包不携带封面字段，若标题一致则沿用缓存避免闪烁
                if (strongSelf.currentInfo.hasMedia &&
                    [strongSelf.currentInfo.title isEqualToString:info.title] &&
                    strongSelf->_cachedArtwork) {
                    info.artwork = strongSelf->_cachedArtwork;
                    info.artworkHash = strongSelf->_lastArtworkHash;
                } else {
                    strongSelf->_lastArtworkHash = 0;
                    strongSelf->_cachedArtwork = nil;
                }
            }
        } else {
            strongSelf->_lastArtworkHash = 0;
            strongSelf->_cachedArtwork = nil;
        }

        // 查询实时播放状态与客户端 Bundle ID
        void (^finalizeUpdate)(BOOL isPlaying, NSString *bundleID) = ^(BOOL isPlaying, NSString *bundleID) {
            if (strongSelf.demoModeActive) return;
            info.isPlaying = info.hasMedia ? isPlaying : NO;
            if (info.isPlaying && info.playbackRate <= 0.0) {
                info.playbackRate = 1.0;
            }
            info.bundleIdentifier = bundleID ?: [strongSelf fallbackNowPlayingBundleID];
            strongSelf.currentInfo = info;
            [strongSelf notifyDelegate];
        };

        if (strongSelf->_fnGetIsPlaying) {
            strongSelf->_fnGetIsPlaying(dispatch_get_main_queue(), ^(Boolean isPlaying) {
                BOOL playingFlag = isPlaying ? YES : (info.playbackRate > 0.05);
                if (strongSelf->_fnGetClient) {
                    strongSelf->_fnGetClient(dispatch_get_main_queue(), ^(id client) {
                        NSString *bid = nil;
                        if (client && [client respondsToSelector:@selector(bundleIdentifier)]) {
                            bid = [(id<PIMRClientStub>)client bundleIdentifier];
                        }
                        finalizeUpdate(playingFlag, bid);
                    });
                } else {
                    finalizeUpdate(playingFlag, nil);
                }
            });
        } else {
            finalizeUpdate(info.playbackRate > 0.05, nil);
        }
    });
}

- (nullable NSString *)fallbackNowPlayingBundleID {
    Class sbMediaClass = NSClassFromString(@"SBMediaController");
    SEL sharedSel = @selector(sharedInstance);
    if (sbMediaClass && [sbMediaClass respondsToSelector:sharedSel]) {
        id mediaCtrl = ((id (*)(id, SEL))objc_msgSend)(sbMediaClass, sharedSel);
        SEL appSel = @selector(nowPlayingApplication);
        if (mediaCtrl && [mediaCtrl respondsToSelector:appSel]) {
            id<PIMRClientStub> app = ((id (*)(id, SEL))objc_msgSend)(mediaCtrl, appSel);
            if (app && [app respondsToSelector:@selector(bundleIdentifier)]) {
                return [app bundleIdentifier];
            }
        }
    }
    return nil;
}

- (void)notifyDelegate {
    if ([self.delegate respondsToSelector:@selector(mediaController:didUpdateNowPlayingInfo:)]) {
        [self.delegate mediaController:self didUpdateNowPlayingInfo:self.currentInfo];
    }
}

#pragma mark - Playback Commands

- (void)togglePlayPause {
    if (self.demoModeActive) {
        NSTimeInterval current = [self.currentInfo currentEstimatedElapsedTime];
        self.currentInfo.elapsedTime = current;
        self.currentInfo.timestamp = [NSDate date];
        self.currentInfo.isPlaying = !self.currentInfo.isPlaying;
        self.currentInfo.playbackRate = self.currentInfo.isPlaying ? 1.0 : 0.0;
        [self notifyDelegate];
        return;
    }

    if (_fnSendCommand) {
        Boolean sent = _fnSendCommand(self.currentInfo.isPlaying ? kPIMRPause : kPIMRPlay, NULL);
        if (!sent) {
            _fnSendCommand(kPIMRTogglePlayPause, NULL);
        }
        // 部分播放器状态更新稍慢，做轻量延迟同步状态
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self refreshNowPlayingInfo];
        });
    }
}

- (void)nextTrack {
    if (self.demoModeActive) {
        self.demoTrackIndex = (self.demoTrackIndex + 1) % (NSInteger)self.demoTracks.count;
        [self applyDemoTrackAtIndex:self.demoTrackIndex];
        return;
    }

    if (_fnSendCommand) {
        _fnSendCommand(kPIMRNextTrack, NULL);
    }
}

- (void)previousTrack {
    if (self.demoModeActive) {
        self.demoTrackIndex = (self.demoTrackIndex - 1 + (NSInteger)self.demoTracks.count) % (NSInteger)self.demoTracks.count;
        [self applyDemoTrackAtIndex:self.demoTrackIndex];
        return;
    }

    if (_fnSendCommand) {
        _fnSendCommand(kPIMRPreviousTrack, NULL);
    }
}

- (void)seekToTime:(NSTimeInterval)seconds {
    NSTimeInterval clamped = MAX(0.0, seconds);
    if (self.currentInfo.duration > 0) {
        clamped = MIN(clamped, self.currentInfo.duration);
    }

    self.currentInfo.elapsedTime = clamped;
    self.currentInfo.timestamp = [NSDate date];

    if (self.demoModeActive) {
        [self notifyDelegate];
        return;
    }

    if (_fnSetElapsedTime) {
        _fnSetElapsedTime(clamped);
    }
    [self notifyDelegate];
}

- (void)openNowPlayingApplication {
    if (self.demoModeActive) return;
    NSString *bundleID = self.currentInfo.bundleIdentifier ?: [self fallbackNowPlayingBundleID];
    if (bundleID.length == 0) return;

    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
        [app launchApplicationWithIdentifier:bundleID suspended:NO];
    }
}

#pragma mark - Demo Mode (For Settings Preview)

- (UIImage *)generateDemoArtworkWithColor1:(UIColor *)c1 color2:(UIColor *)c2 {
    CGSize size = CGSizeMake(120, 120);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef cg = context.CGContext;
        NSArray *colors = @[(__bridge id)c1.CGColor, (__bridge id)c2.CGColor];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
        CGColorSpaceRelease(cs);
        CGContextDrawLinearGradient(cg, gradient, CGPointZero, CGPointMake(size.width, size.height), 0);
        CGGradientRelease(gradient);

        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightSemibold];
        UIImage *note = [UIImage systemImageNamed:@"music.note" withConfiguration:symCfg];
        if (note) {
            UIImage *whiteNote = [note imageWithTintColor:[UIColor colorWithWhite:1.0 alpha:0.92] renderingMode:UIImageRenderingModeAlwaysOriginal];
            CGSize nSize = whiteNote.size;
            [whiteNote drawInRect:CGRectMake((size.width - nSize.width) / 2.0, (size.height - nSize.height) / 2.0, nSize.width, nSize.height)];
        }
    }];
}

- (void)applyDemoTrackAtIndex:(NSInteger)index {
    NSDictionary *item = self.demoTracks[index % self.demoTracks.count];
    PINowPlayingInfo *info = [[PINowPlayingInfo alloc] init];
    info.hasMedia = YES;
    info.isPlaying = YES;
    info.isDemoMode = YES;
    info.title = item[@"title"];
    info.artist = item[@"artist"];
    info.album = item[@"album"];
    info.duration = [item[@"duration"] doubleValue];
    info.elapsedTime = 42.0;
    info.timestamp = [NSDate date];
    info.playbackRate = 1.0;
    info.artwork = [self generateDemoArtworkWithColor1:item[@"c1"] color2:item[@"c2"]];
    info.artworkHash = (NSUInteger)(0xDE000 + index);
    self.currentInfo = info;
    [self notifyDelegate];
}

- (void)toggleDemoMode {
    if (self.demoModeActive) {
        [self stopDemoMode];
    } else {
        self.demoModeActive = YES;
        [self applyDemoTrackAtIndex:self.demoTrackIndex];
    }
}

- (void)stopDemoMode {
    if (!self.demoModeActive) return;
    self.demoModeActive = NO;
    [self refreshNowPlayingInfo];
}

@end

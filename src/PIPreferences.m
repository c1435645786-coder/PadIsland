#import "PIPreferences.h"
#import <CoreFoundation/CoreFoundation.h>

NSString * const kPIPrefsDomain = @"com.padisland.prefs";
NSString * const kPIPrefsReloadNotification = @"com.padisland.prefs/ReloadPrefs";
NSString * const kPIPrefsTogglePreviewNotification = @"com.padisland.prefs/TogglePreview";
NSString * const kPIPrefsDidChangeLocalNotification = @"PIPreferencesDidChangeLocalNotification";

@interface PIPreferences ()
@property (nonatomic, assign, readwrite) BOOL enabled;
@property (nonatomic, assign, readwrite) BOOL hideWhenIdle;
@property (nonatomic, assign, readwrite) BOOL hideOnLockScreen;
@property (nonatomic, assign, readwrite) BOOL tapToExpand;
@property (nonatomic, assign, readwrite) BOOL dynamicArtworkColor;
@property (nonatomic, assign, readwrite) NSInteger accentColorIndex;
@property (nonatomic, assign, readwrite) NSTimeInterval autoCollapseSeconds;
@property (nonatomic, assign, readwrite) CGFloat portraitTopOffset;
@property (nonatomic, assign, readwrite) CGFloat landscapeTopOffset;
@property (nonatomic, assign, readwrite) CGFloat horizontalOffset;
@property (nonatomic, assign, readwrite) CGFloat islandScale;
@property (nonatomic, assign, readwrite) BOOL enableSwitcherCleaner;
@property (nonatomic, assign, readwrite) BOOL cleanerKeepNowPlaying;
@property (nonatomic, assign, readwrite) BOOL cleanerReturnHome;
@property (nonatomic, assign, readwrite) NSInteger cleanerButtonPosition;
@property (nonatomic, assign, readwrite) NSInteger idleDisplayMode;
@property (nonatomic, assign, readwrite) BOOL idleTapToClean;
@end

static void PIPrefsDarwinReloadCallback(CFNotificationCenterRef center,
                                        void *observer,
                                        CFStringRef name,
                                        const void *object,
                                        CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[PIPreferences sharedPreferences] reload];
        [[NSNotificationCenter defaultCenter] postNotificationName:kPIPrefsDidChangeLocalNotification object:nil];
    });
}

@implementation PIPreferences

+ (instancetype)sharedPreferences {
    static PIPreferences *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self reload];
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self,
            PIPrefsDarwinReloadCallback,
            (__bridge CFStringRef)kPIPrefsReloadNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
    }
    return self;
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self,
        (__bridge CFStringRef)kPIPrefsReloadNotification,
        NULL
    );
}

- (id)prefValueForKey:(NSString *)key {
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kPIPrefsDomain);
    if (!value) {
        return nil;
    }
    return CFBridgingRelease(value);
}

- (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue {
    id val = [self prefValueForKey:key];
    if ([val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    return defaultValue;
}

- (CGFloat)floatForKey:(NSString *)key defaultValue:(CGFloat)defaultValue min:(CGFloat)minVal max:(CGFloat)maxVal {
    id val = [self prefValueForKey:key];
    CGFloat result = defaultValue;
    if ([val respondsToSelector:@selector(doubleValue)]) {
        result = (CGFloat)[val doubleValue];
    }
    if (result < minVal) result = minVal;
    if (result > maxVal) result = maxVal;
    return result;
}

- (NSInteger)integerForKey:(NSString *)key defaultValue:(NSInteger)defaultValue {
    id val = [self prefValueForKey:key];
    if ([val respondsToSelector:@selector(integerValue)]) {
        return [val integerValue];
    }
    return defaultValue;
}

- (void)reload {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kPIPrefsDomain);

    self.enabled = [self boolForKey:@"enabled" defaultValue:YES];
    self.hideWhenIdle = [self boolForKey:@"hideWhenIdle" defaultValue:NO];
    self.hideOnLockScreen = [self boolForKey:@"hideOnLockScreen" defaultValue:NO];
    self.tapToExpand = [self boolForKey:@"tapToExpand" defaultValue:YES];
    self.dynamicArtworkColor = [self boolForKey:@"dynamicArtworkColor" defaultValue:YES];
    self.accentColorIndex = [self integerForKey:@"accentColorIndex" defaultValue:0];
    self.autoCollapseSeconds = [self floatForKey:@"autoCollapseSeconds" defaultValue:8.0 min:0.0 max:60.0];
    self.portraitTopOffset = [self floatForKey:@"portraitTopOffset" defaultValue:6.0 min:0.0 max:120.0];
    self.landscapeTopOffset = [self floatForKey:@"landscapeTopOffset" defaultValue:6.0 min:0.0 max:120.0];
    self.horizontalOffset = [self floatForKey:@"horizontalOffset" defaultValue:0.0 min:-240.0 max:240.0];
    self.islandScale = [self floatForKey:@"islandScale" defaultValue:1.0 min:0.75 max:1.40];

    self.enableSwitcherCleaner = [self boolForKey:@"enableSwitcherCleaner" defaultValue:YES];
    self.cleanerKeepNowPlaying = [self boolForKey:@"cleanerKeepNowPlaying" defaultValue:NO];
    self.cleanerReturnHome = [self boolForKey:@"cleanerReturnHome" defaultValue:YES];
    self.cleanerButtonPosition = [self integerForKey:@"cleanerButtonPosition" defaultValue:0];
    self.idleDisplayMode = [self integerForKey:@"idleDisplayMode" defaultValue:0];
    self.idleTapToClean = [self boolForKey:@"idleTapToClean" defaultValue:YES];
}

- (UIColor *)fallbackAccentColor {
    switch (self.accentColorIndex) {
        case 1: // 活力橙
            return [UIColor colorWithRed:1.00 green:0.58 blue:0.22 alpha:1.0];
        case 2: // 冰川蓝
            return [UIColor colorWithRed:0.30 green:0.72 blue:1.00 alpha:1.0];
        case 3: // 翡翠绿
            return [UIColor colorWithRed:0.24 green:0.86 blue:0.56 alpha:1.0];
        case 4: // 霓虹粉
            return [UIColor colorWithRed:1.00 green:0.36 blue:0.62 alpha:1.0];
        case 0: // 星光白
        default:
            return [UIColor colorWithRed:0.93 green:0.95 blue:0.98 alpha:1.0];
    }
}

@end

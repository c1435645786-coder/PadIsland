#import "PIRootListController.h"
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>

extern char **environ;

static NSString * const kPIPrefsDomain = @"com.padisland.prefs";
static NSString * const kPIPrefsReloadNotification = @"com.padisland.prefs/ReloadPrefs";
static NSString * const kPIPrefsTogglePreviewNotification = @"com.padisland.prefs/TogglePreview";

@implementation PIRootListController

- (NSMutableArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.title = @"PadIsland 灵动岛";
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return [specifier propertyForKey:@"default"];

    CFPreferencesAppSynchronize((__bridge CFStringRef)kPIPrefsDomain);
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kPIPrefsDomain);
    if (value) {
        return CFBridgingRelease(value);
    }
    return [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return;

    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)kPIPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kPIPrefsDomain);

    NSString *notif = [specifier propertyForKey:@"PostNotification"] ?: kPIPrefsReloadNotification;
    if (notif.length > 0) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)notif,
            NULL,
            NULL,
            YES
        );
    }
}

- (void)togglePreviewIsland {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kPIPrefsTogglePreviewNotification,
        NULL,
        NULL,
        YES
    );
}

- (void)resetDefaultPreferences {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"恢复默认设置"
                                                                   message:@"确定要将所有 PadIsland 参数重置为默认值吗？"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"重置" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSArray<NSString *> *keys = @[
            @"enabled", @"hideWhenIdle", @"hideOnLockScreen", @"tapToExpand",
            @"dynamicArtworkColor", @"accentColorIndex", @"autoCollapseSeconds",
            @"portraitTopOffset", @"landscapeTopOffset", @"horizontalOffset", @"islandScale",
            @"enableSwitcherCleaner", @"cleanerKeepNowPlaying", @"cleanerReturnHome", @"cleanerButtonPosition",
            @"idleDisplayMode", @"idleTapToClean"
        ];
        for (NSString *key in keys) {
            CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, (__bridge CFStringRef)kPIPrefsDomain);
        }
        CFPreferencesAppSynchronize((__bridge CFStringRef)kPIPrefsDomain);
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)kPIPrefsReloadNotification,
            NULL,
            NULL,
            YES
        );
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)respringDevice {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"注销桌面（Respring）"
                                                                   message:@"大部分设置无需注销即可实时生效。确定要重新加载 SpringBoard 吗？"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"注销" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        pid_t pid = 0;
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray<NSString *> *sbreloadCandidates = @[@"/var/jb/usr/bin/sbreload", @"/usr/bin/sbreload"];
        for (NSString *path in sbreloadCandidates) {
            if ([fm isExecutableFileAtPath:path]) {
                const char *args[] = {"sbreload", NULL};
                posix_spawn(&pid, path.UTF8String, NULL, NULL, (char *const *)args, environ);
                return;
            }
        }

        NSString *killallPath = [fm isExecutableFileAtPath:@"/var/jb/usr/bin/killall"]
            ? @"/var/jb/usr/bin/killall"
            : @"/usr/bin/killall";
        const char *args[] = {"killall", "-9", "SpringBoard", NULL};
        posix_spawn(&pid, killallPath.UTF8String, NULL, NULL, (char *const *)args, environ);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

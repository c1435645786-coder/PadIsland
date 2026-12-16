#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

@interface PIRootListController : PSListController

- (void)togglePreviewIsland;
- (void)resetDefaultPreferences;
- (void)respringDevice;

@end

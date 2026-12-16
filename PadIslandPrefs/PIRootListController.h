#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

@interface PSListController (PICompat)
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
@end

@interface PIRootListController : PSListController

- (void)togglePreviewIsland;
- (void)resetDefaultPreferences;
- (void)respringDevice;

@end

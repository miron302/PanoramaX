// Temporary "Panorama" tab in Settings: pick panoramas + switch between drawing/trigger methods.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import "PXSettings.h"

// Minimal declarations of Apple's private Settings classes (resolved at runtime).
@interface PSListController : UIViewController {
    NSArray *_specifiers;
}
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
@end

@interface PXRootListController : PSListController
@end

static NSString *const kDomain = @"com.miron302.panoramax";
static void PXPost(const char *name) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)@(name), NULL, NULL, YES);
}

@implementation PXRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (void)alert:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

// PXGridController / PXStore live in the tweak (it is injected into Settings too).
- (void)chooseTapped {
    Class grid = NSClassFromString(@"PXGridController");
    if (!grid) { [self alert:@"PanoramaX isn't loaded in Settings" message:@"Respring, then open this page again."]; return; }
    [(UINavigationController *)self.navigationController pushViewController:[grid new] animated:YES];
}

- (void)clearTarget:(NSInteger)target {
    Class store = NSClassFromString(@"PXStore");
    if (!store) return;
    ((void (*)(id, SEL, id, NSInteger))objc_msgSend)(store, NSSelectorFromString(@"setSelectedID:forTarget:"), nil, target);
}
- (void)clearLock { [self clearTarget:0]; [self alert:@"Lock Screen" message:@"Panorama cleared."]; }
- (void)clearHome { [self clearTarget:1]; [self alert:@"Home Screen" message:@"Panorama cleared."]; }

- (void)respring { PXPost("com.miron302.panoramax/respring"); }
- (void)dumpTree { PXPost("com.miron302.panoramax/dump"); [self alert:@"Done" message:@"Wrote a view-tree dump (only needed if I ask for it)."]; }

- (void)resetOptions {
    for (NSString *k in [PXSettings optionKeys])
        CFPreferencesSetValue((__bridge CFStringRef)k, NULL, (__bridge CFStringRef)kDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)kDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    PXPost("com.miron302.panoramax/prefs");
    [self reloadSpecifiers];
}
@end

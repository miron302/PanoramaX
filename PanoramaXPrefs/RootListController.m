// Temporary "Panorama" tab in Settings: pick panoramas + switch between drawing/trigger methods.
#import <UIKit/UIKit.h>
#import <objc/message.h>

// Minimal declarations of Apple's private Settings classes (resolved at runtime).
@interface PSListController : UIViewController
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
@end

@interface PXRootListController : PSListController
@end

static void PXPost(const char *name) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)@(name), NULL, NULL, YES);
}

@implementation PXRootListController

- (NSArray *)specifiers {
    NSArray *s = [self valueForKey:@"_specifiers"];   // KVC: no link-time dependency on the ivar
    if (!s) {
        s = [self loadSpecifiersFromPlistName:@"Root" target:self];
        [self setValue:s forKey:@"_specifiers"];
    }
    return s;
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
@end

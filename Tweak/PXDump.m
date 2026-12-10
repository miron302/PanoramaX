#import "PXDump.h"
#import "PXStore.h"
#import <UIKit/UIKit.h>

@interface UIWindow (PXPrivate)
+ (NSArray *)allWindowsIncludingInternalWindows:(BOOL)internal onlyVisibleWindows:(BOOL)visible;
@end

static const int kMaxLines = 2500;

static void PXDumpView(UIView *v, int depth, NSMutableString *out, int *count) {
    if (*count >= kMaxLines || depth > 30) return;
    (*count)++;
    NSString *cls = NSStringFromClass(v.class);
    [out appendFormat:@"%@%@ f=%@ a=%.2f hid=%d z=%.0f", [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0],
        cls, NSStringFromCGRect(v.frame), v.alpha, v.hidden, v.layer.zPosition];
    if ([v isKindOfClass:UILabel.class]) [out appendFormat:@" text=\"%@\"", ((UILabel *)v).text ?: @""];
    if ([v isKindOfClass:UIScrollView.class]) {
        UIScrollView *s = (UIScrollView *)v;
        [out appendFormat:@" content=%@ inset=%@ offset=%@", NSStringFromCGSize(s.contentSize), NSStringFromUIEdgeInsets(s.contentInset), NSStringFromCGPoint(s.contentOffset)];
    }
    if ([v respondsToSelector:NSSelectorFromString(@"variant")]) {
        @try { [out appendFormat:@" variant=%@", [v valueForKey:@"variant"]]; } @catch (__unused id e) {}
    }
    UIResponder *r = v.nextResponder;
    if ([r isKindOfClass:UIViewController.class]) [out appendFormat:@" vc=%@", NSStringFromClass(r.class)];
    BOOL prune = [cls containsString:@"Icon"] || [cls containsString:@"Dock"];
    if (prune && v.subviews.count) [out appendFormat:@" (%lu children pruned)", (unsigned long)v.subviews.count];
    [out appendString:@"\n"];
    if (prune) return;
    for (UIView *s in v.subviews) PXDumpView(s, depth + 1, out, count);
}

static NSString *PXDumpAllWindows(void) {
    NSMutableOrderedSet *wins = [NSMutableOrderedSet orderedSet];
    if ([UIWindow respondsToSelector:@selector(allWindowsIncludingInternalWindows:onlyVisibleWindows:)])
        [wins addObjectsFromArray:[UIWindow allWindowsIncludingInternalWindows:YES onlyVisibleWindows:NO] ?: @[]];
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) [wins addObjectsFromArray:((UIWindowScene *)sc).windows];
    [wins addObjectsFromArray:UIApplication.sharedApplication.windows ?: @[]];
    NSArray *sorted = [wins.array sortedArrayUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
        return a.windowLevel < b.windowLevel ? NSOrderedAscending : (a.windowLevel > b.windowLevel ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableString *out = [NSMutableString string];
    int count = 0;
    for (UIWindow *w in sorted) {
        [out appendFormat:@"=== WINDOW %@ level=%.1f hidden=%d key=%d root=%@\n", NSStringFromClass(w.class), w.windowLevel, w.hidden, w.isKeyWindow,
            w.rootViewController ? NSStringFromClass(w.rootViewController.class) : @"-"];
        PXDumpView(w, 0, out, &count);
    }
    return out;
}

void PXDumpNow(NSString *reason) {
    static int n = 0;
    n = n % 6 + 1;
    NSString *proc = NSProcessInfo.processInfo.processName;
    NSString *text = [NSString stringWithFormat:@"%@\nreason: %@\nprocess: %@ (%@) iOS %@\n\n%@", [NSDate date], reason, proc,
                      NSBundle.mainBundle.bundleIdentifier, UIDevice.currentDevice.systemVersion, PXDumpAllWindows()];
    NSString *path = PXWriteSupportFile([NSString stringWithFormat:@"hierarchy-%@-%d.txt", proc, n], text);
    PXLog(@"hierarchy dump (%@) -> %@", reason, path ?: @"FAILED to write anywhere");
}

static void PXDumpCallback(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) {
    dispatch_async(dispatch_get_main_queue(), ^{ PXDumpNow(@"manual (notifyutil)"); });
}

void PXDumpInstallObserver(void) {
    static int token;
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), &token, PXDumpCallback,
                                    CFSTR("com.miron302.panoramax/dump"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}

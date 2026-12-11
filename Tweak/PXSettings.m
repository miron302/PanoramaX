#import "PXSettings.h"

static NSDictionary *PXDefaults(void) {
    static NSDictionary *d; static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            // how the panorama is drawn: 0 off, 1 wallpaper views (by variant), 2 wallpaper views (any variant), 3 smart scan, 4 own window
            @"lockMethod": @4, @"homeMethod": @3,
            // when PanoramaX re-checks the overlay
            @"trigLayout": @YES, @"trigMoveToWindow": @YES, @"trigAddSubview": @YES,
            @"trigLockState": @YES, @"trigDisplay": @YES, @"trigFrontApp": @YES,
            @"trigCoverSheet": @NO, @"trigBurst": @NO, @"trigHeartbeat": @NO,
            // overlay behaviour
            @"hideOriginal": @NO, @"overlayAtBottom": @NO, @"windowPlacement": @0, @"debugBadge": @NO,
            // motion
            @"motionOff": @NO, @"ignoreVisibility": @NO,
            // gallery
            @"galleryButton": @YES,
            // user-facing options
            @"customSensitivity": @NO, @"sensitivity": @1.0, @"lastLookCompat": @YES
        };
    });
    return d;
}

static NSDictionary *cache;

// Any process: drop the cached values when the Settings tab says something changed.
static void PXSettingsChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) { cache = nil; }

// Everything except these is fixed to the defaults above (stale values left over from testing are ignored).
static NSSet *PXUserKeys(void) { return [NSSet setWithObjects:@"windowPlacement", @"customSensitivity", @"sensitivity", @"lastLookCompat", nil]; }

@implementation PXSettings

+ (void)reload {
    NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:@"com.miron302.panoramax"];
    [ud synchronize];
    NSDictionary *cur = [ud dictionaryRepresentation];
    NSMutableDictionary *m = [PXDefaults() mutableCopy];
    for (NSString *k in PXDefaults()) if (cur[k]) m[k] = cur[k];
    cache = m;
}

+ (id)valueFor:(NSString *)key {
    if (![PXUserKeys() containsObject:key]) return PXDefaults()[key];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (const void *)&cache, PXSettingsChanged,
                                        CFSTR("com.miron302.panoramax/prefs"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    });
    if (!cache) [self reload];
    return cache[key] ?: PXDefaults()[key];
}

+ (BOOL)boolFor:(NSString *)key { return [[self valueFor:key] boolValue]; }
+ (NSInteger)intFor:(NSString *)key { return [[self valueFor:key] integerValue]; }
+ (double)doubleFor:(NSString *)key { return [[self valueFor:key] doubleValue]; }
+ (NSArray<NSString *> *)optionKeys { return PXUserKeys().allObjects; }
@end

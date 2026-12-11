// PanoramaX by miron302
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach-o/dyld.h>
#import <strings.h>
#import "PXStore.h"
#import "PXPanoramaView.h"
#import "PXMotion.h"
#import "PXVisibility.h"
#import "PXDump.h"
#import "PXSettings.h"

extern void PXPickerInit(void);

@interface SpringBoard : UIApplication
- (void)_relaunchSpringBoardNow;
@end
@interface SBFWallpaperView : UIView @end
@interface PBUIWallpaperView : UIView @end
@interface CSCoverSheetViewController : UIViewController @end
@interface SBHomeScreenViewController : UIViewController @end
@interface UIWindow (PXPrivateSB)
+ (NSArray *)allWindowsIncludingInternalWindows:(BOOL)internal onlyVisibleWindows:(BOOL)visible;
@end

typedef NS_ENUM(NSInteger, PXMethod) {
    PXMethodOff = 0,
    PXMethodWallpaperViews = 1,       // overlay inside Apple's wallpaper views, matched by variant
    PXMethodWallpaperViewsAny = 2,    // overlay inside every wallpaper view
    PXMethodSmartScan = 3,            // find big "Wallpaper"/"Poster" views in the windows and cover them
    PXMethodOwnWindow = 4             // our own window at a level next to Apple's lock / home window
};

static const void *kOverlayKey = &kOverlayKey;
static const void *kSeenKey = &kSeenKey;
static const void *kAlphaKey = &kAlphaKey;

@interface PXOverlayWindow : UIWindow @end
@implementation PXOverlayWindow
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e { return NO; } // never steal touches
@end

// ---------------------------------------------------------------- window helpers
static NSArray<UIWindow *> *PXAllWindows(void) {
    NSMutableOrderedSet *s = [NSMutableOrderedSet orderedSet];
    if ([UIWindow respondsToSelector:@selector(allWindowsIncludingInternalWindows:onlyVisibleWindows:)])
        [s addObjectsFromArray:[UIWindow allWindowsIncludingInternalWindows:YES onlyVisibleWindows:NO] ?: @[]];
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) [s addObjectsFromArray:((UIWindowScene *)sc).windows];
    return s.array;
}

static BOOL PXLooksLock(UIWindow *w) {
    NSString *c = NSStringFromClass(w.class);
    NSString *r = w.rootViewController ? NSStringFromClass(w.rootViewController.class) : @"";
    for (NSString *k in @[@"CoverSheet", @"CSCover", @"DashBoard", @"SBLockScreen", @"LockScreen"])
        if ([c containsString:k] || [r containsString:k]) return YES;
    return NO;
}

static BOOL PXContainsClass(UIView *v, NSArray<NSString *> *names, int depth) {
    if (depth > 7) return NO;
    NSString *c = NSStringFromClass(v.class);
    for (NSString *n in names) if ([c containsString:n]) return YES;
    for (UIView *s in v.subviews) if (PXContainsClass(s, names, depth + 1)) return YES;
    return NO;
}

static void PXScan(UIView *v, int depth, CGSize screen, NSMutableArray *out) {
    if (depth > 10 || [v isKindOfClass:PXPanoramaView.class]) return;
    NSString *c = NSStringFromClass(v.class);
    if ([c containsString:@"Icon"] || [c containsString:@"Dock"]) return;
    BOOL named = [c localizedCaseInsensitiveContainsString:@"wallpaper"] || [c localizedCaseInsensitiveContainsString:@"poster"];
    if (named && !v.hidden && v.bounds.size.width >= screen.width * 0.8 && v.bounds.size.height >= screen.height * 0.8) {
        [out addObject:v];
        return; // outermost match only
    }
    for (UIView *s in v.subviews) PXScan(s, depth + 1, screen, out);
}

// ---------------------------------------------------------------- LastLook helpers
// LastLook (by AnthoPak) fades the wallpaper to a true-black background when you lock, then shows its own content.
static BOOL PXLastLookInstalled(void) {
    static BOOL found; static CFAbsoluteTime lastCheck;
    if (found) return YES;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastCheck < 5) return NO;
    lastCheck = now;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strcasestr(name, "lastlook")) { found = YES; PXLog(@"LastLook detected in SpringBoard"); break; }
    }
    return found;
}

static BOOL PXIsLastLookName(NSString *n) {
    if ([n localizedCaseInsensitiveContainsString:@"lastlook"]) return YES;
    return n.length > 2 && [n hasPrefix:@"LL"] && [[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:[n characterAtIndex:2]];
}

static BOOL PXViewHasLastLook(UIView *v, int depth) {
    if (depth > 6 || v.hidden || v.alpha < 0.01) return NO;
    NSString *c = NSStringFromClass(v.class);
    if ([c containsString:@"Icon"] || [c containsString:@"Dock"]) return NO;
    if (PXIsLastLookName(c)) return YES;
    for (UIView *s in v.subviews) if (PXViewHasLastLook(s, depth + 1)) return YES;
    return NO;
}

static CGFloat PXEffectiveAlpha(UIView *v) {
    CGFloat a = 1;
    for (UIView *x = v; x; x = x.superview) { if (x.hidden) return 0; a *= x.alpha; }
    return a;
}

// ---------------------------------------------------------------- controller
@interface PXController : NSObject
+ (instancetype)shared;
- (void)start;
- (void)scheduleReload;
- (void)settingsChanged;
- (void)event:(NSString *)reason;
- (void)wallpaperView:(UIView *)wv trigger:(NSString *)trigger;
- (void)wallpaperView:(UIView *)wv addedSubview:(UIView *)sub;
@end

static void PXChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[PXController shared] scheduleReload]; });
}
static void PXPrefsChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[PXController shared] settingsChanged]; });
}
static void PXRespring(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) {
    dispatch_async(dispatch_get_main_queue(), ^{
        SpringBoard *sb = (SpringBoard *)UIApplication.sharedApplication;
        if ([sb respondsToSelector:@selector(_relaunchSpringBoardNow)]) [sb _relaunchSpringBoardNow];
    });
}

@implementation PXController {
    NSHashTable<PXPanoramaView *> *_overlays;
    NSHashTable<UIView *> *_wallpaperViews;
    NSMutableDictionary<NSNumber *, PXOverlayWindow *> *_ownWindows;
    NSMutableDictionary<NSNumber *, PXPanoramaView *> *_ownOverlays;
    NSDictionary<NSNumber *, NSString *> *_selected;
    NSDictionary<NSString *, UIImage *> *_images;
    dispatch_queue_t _decodeQueue;
    BOOL _visible;
    NSTimer *_heartbeat;
    NSTimer *_llTimer;
    NSInteger _burstGen;
    BOOL _llFaded;
}

+ (instancetype)shared {
    static PXController *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [PXController new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _overlays = [NSHashTable weakObjectsHashTable];
        _wallpaperViews = [NSHashTable weakObjectsHashTable];
        _ownWindows = [NSMutableDictionary dictionary];
        _ownOverlays = [NSMutableDictionary dictionary];
        _selected = @{};
        _images = @{};
        _decodeQueue = dispatch_queue_create("com.miron302.panoramax.decode",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    }
    return self;
}

- (void)start {
    [PXStore prepareDirectories];
    [PXSettings reload];
    PXLog(@"SpringBoard started (iOS %@)", UIDevice.currentDevice.systemVersion);
    __weak typeof(self) weak = self;
    PXVisibility.shared.onChange = ^(BOOL v) { [weak visibilityChanged:v]; };
    PXVisibility.shared.onEvent = ^(NSString *r) { [weak event:r]; };
    PXMotion.shared.onUpdate = ^(CGFloat p) { [weak applyProgress:p]; };
    [PXVisibility.shared start];
    _visible = PXVisibility.shared.visible;
    CFNotificationCenterRef c = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(c, (__bridge const void *)self, PXChanged, CFSTR(PX_NOTIFY), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(c, (__bridge const void *)self, PXPrefsChanged, CFSTR("com.miron302.panoramax/prefs"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(c, (__bridge const void *)self, PXRespring, CFSTR("com.miron302.panoramax/respring"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    [self reload];
}

// ---------------------------------------------------------------- selection + decoding
- (void)scheduleReload {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reload) object:nil];
    [self performSelector:@selector(reload) withObject:nil afterDelay:0.1];
    [self performSelector:@selector(reload) withObject:nil afterDelay:0.7];
}

- (void)reload {
    NSMutableDictionary *sel = [NSMutableDictionary dictionary];
    NSString *l = [PXStore selectedIDForTarget:PXTargetLock], *h = [PXStore selectedIDForTarget:PXTargetHome];
    if (l) sel[@(PXTargetLock)] = l;
    if (h) sel[@(PXTargetHome)] = h;
    NSSet *need = [NSSet setWithArray:sel.allValues];
    NSDictionary *existing = _images;
    CGFloat px = UIScreen.mainScreen.nativeBounds.size.height;
    dispatch_async(_decodeQueue, ^{
        NSMutableDictionary *fresh = [NSMutableDictionary dictionary];
        for (NSString *ident in need) {
            UIImage *img = existing[ident] ?: [PXStore decodedImageForID:ident maxHeightPixels:px];
            if (img) fresh[ident] = img;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL changed = ![self->_selected isEqualToDictionary:sel];
            self->_selected = sel;
            self->_images = fresh;
            if (changed) PXLog(@"reload: lock=%@ home=%@ decoded=%lu", l ?: @"-", h ?: @"-", (unsigned long)fresh.count);
            [self syncAll];
        });
    });
}

// ---------------------------------------------------------------- settings / triggers
- (PXMethod)methodFor:(PXTarget)t { return (PXMethod)[PXSettings intFor:(t == PXTargetLock ? @"lockMethod" : @"homeMethod")]; }

- (void)settingsChanged {
    [PXSettings reload];
    [PXMotion.shared reloadSettings];
    PXLog(@"settings changed: lockMethod=%ld homeMethod=%ld", (long)[self methodFor:PXTargetLock], (long)[self methodFor:PXTargetHome]);
    [self syncAll];
}

- (void)event:(NSString *)reason {
    NSString *key = @{@"display": @"trigDisplay", @"lock": @"trigLockState", @"front": @"trigFrontApp", @"coversheet": @"trigCoverSheet"}[reason];
    if (key && ![PXSettings boolFor:key]) return;
    [self syncAll];
    if ([PXSettings boolFor:@"trigBurst"] || [self lastLookCompatOn]) {
        NSInteger gen = ++_burstGen;
        for (NSNumber *d in @[@0.1, @0.4, @1.0, @2.5]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (gen == self->_burstGen) [self syncAll];
            });
        }
    }
}

- (void)updateHeartbeat {
    [self updateLastLookTimer];
    BOOL want = [PXSettings boolFor:@"trigHeartbeat"] && _visible;
    if (want && !_heartbeat) {
        __weak typeof(self) weak = self;
        _heartbeat = [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *t) { [weak syncAll]; }];
        _heartbeat.tolerance = 0.5;
    } else if (!want && _heartbeat) {
        [_heartbeat invalidate]; _heartbeat = nil;
    }
}

// ---------------------------------------------------------------- overlay plumbing
- (void)restoreOriginalsIn:(UIView *)host {
    for (UIView *s in host.subviews) {
        NSNumber *a = objc_getAssociatedObject(s, kAlphaKey);
        if (a) { s.alpha = a.doubleValue; objc_setAssociatedObject(s, kAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
}

- (void)applyHideOriginalIn:(UIView *)host overlay:(PXPanoramaView *)ov {
    if (![PXSettings boolFor:@"hideOriginal"]) { [self restoreOriginalsIn:host]; return; }
    for (UIView *s in host.subviews) {
        if (s == ov) continue;
        if (!objc_getAssociatedObject(s, kAlphaKey)) objc_setAssociatedObject(s, kAlphaKey, @(s.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (s.alpha != 0) s.alpha = 0;
    }
}

- (void)removeOverlayFrom:(UIView *)host {
    PXPanoramaView *ov = objc_getAssociatedObject(host, kOverlayKey);
    if (!ov) return;
    [ov removeFromSuperview];
    objc_setAssociatedObject(host, kOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self restoreOriginalsIn:host];
    PXLog(@"overlay removed from %@", NSStringFromClass(host.class));
}

- (void)attachOverlayTo:(UIView *)host target:(PXTarget)t method:(PXMethod)m tag:(NSString *)tag {
    NSString *ident = _selected[@(t)];
    if (!ident) { [self removeOverlayFrom:host]; return; }
    UIImage *img = _images[ident];
    if (!img) return; // still decoding: leave things as they are

    BOOL bottom = [PXSettings boolFor:@"overlayAtBottom"];
    PXPanoramaView *ov = objc_getAssociatedObject(host, kOverlayKey);
    if (!ov) {
        ov = [PXPanoramaView new];
        [_overlays addObject:ov];
        objc_setAssociatedObject(host, kOverlayKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        PXLog(@"overlay attached to %@ (%@, method %ld, %@)", NSStringFromClass(host.class), t == PXTargetLock ? @"lock" : @"home", (long)m, tag);
    }
    ov.target = t;
    ov.method = m;
    if (ov.image != img) ov.image = img;
    if (ov.superview != host) { if (bottom) [host insertSubview:ov atIndex:0]; else [host addSubview:ov]; }
    ov.layer.zPosition = bottom ? -1 : 100000;
    if (!CGRectEqualToRect(ov.frame, host.bounds)) ov.frame = host.bounds;
    if (bottom) { if (host.subviews.firstObject != ov) [host sendSubviewToBack:ov]; }
    else if (host.subviews.lastObject != ov) [host bringSubviewToFront:ov];
    [self applyHideOriginalIn:host overlay:ov];
    [self badge:ov text:[NSString stringWithFormat:@"%@ | %@ | m%ld %@", t == PXTargetLock ? @"LOCK" : @"HOME", NSStringFromClass(host.class), (long)m, tag]];
}

- (void)badge:(PXPanoramaView *)ov text:(NSString *)text {
    if ([PXSettings boolFor:@"debugBadge"]) [ov setBadge:text color:(ov.target == PXTargetLock ? UIColor.redColor : UIColor.blueColor)];
    else [ov setBadge:nil color:nil];
}

// ---------------------------------------------------------------- method 1 + 2: wallpaper views
- (NSInteger)variantOf:(UIView *)wv {
    @try { return [[wv valueForKey:@"variant"] integerValue]; } @catch (__unused id e) { return -1; }
}

- (void)evaluateWallpaperView:(UIView *)wv {
    NSInteger variant = [self variantOf:wv];
    if (!objc_getAssociatedObject(wv, kSeenKey)) {
        objc_setAssociatedObject(wv, kSeenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        PXLog(@"wallpaper view %@ variant=%ld", NSStringFromClass(wv.class), (long)variant);
    }
    PXMethod ml = [self methodFor:PXTargetLock], mh = [self methodFor:PXTargetHome];
    BOOL lockOK = ml == PXMethodWallpaperViewsAny || (ml == PXMethodWallpaperViews && (variant == 0 || variant < 0));
    BOOL homeOK = mh == PXMethodWallpaperViewsAny || (mh == PXMethodWallpaperViews && (variant == 1 || variant < 0));
    PXTarget t; PXMethod m;
    if (lockOK && homeOK) { t = (variant == 0) ? PXTargetLock : PXTargetHome; }
    else if (lockOK) t = PXTargetLock;
    else if (homeOK) t = PXTargetHome;
    else { [self removeOverlayFrom:wv]; return; }
    m = [self methodFor:t];
    [self attachOverlayTo:wv target:t method:m tag:@"wallpaperView"];
}

- (void)wallpaperView:(UIView *)wv trigger:(NSString *)trigger {
    [_wallpaperViews addObject:wv];
    NSString *key = [trigger isEqualToString:@"layout"] ? @"trigLayout" : @"trigMoveToWindow";
    if (![PXSettings boolFor:key]) return;
    [self evaluateWallpaperView:wv];
}

- (void)wallpaperView:(UIView *)wv addedSubview:(UIView *)sub {
    PXPanoramaView *ov = objc_getAssociatedObject(wv, kOverlayKey);
    if (!ov || sub == ov || ov.superview != wv) return;
    if (![PXSettings boolFor:@"trigAddSubview"]) return;
    if ([PXSettings boolFor:@"hideOriginal"]) { [self evaluateWallpaperView:wv]; return; }
    if (![PXSettings boolFor:@"overlayAtBottom"] && wv.subviews.lastObject != ov) [wv bringSubviewToFront:ov];
}

// ---------------------------------------------------------------- method 3: smart scan
- (void)runSmartScan {
    PXMethod ml = [self methodFor:PXTargetLock], mh = [self methodFor:PXTargetHome];
    if (ml != PXMethodSmartScan && mh != PXMethodSmartScan) return;
    CGSize screen = UIScreen.mainScreen.bounds.size;
    for (UIWindow *w in PXAllWindows()) {
        if ([w isKindOfClass:PXOverlayWindow.class]) continue;
        PXTarget t = PXLooksLock(w) ? PXTargetLock : PXTargetHome;
        if ([self methodFor:t] != PXMethodSmartScan) continue;
        NSMutableArray *hits = [NSMutableArray array];
        PXScan(w, 0, screen, hits);
        for (UIView *h in hits) [self attachOverlayTo:h target:t method:PXMethodSmartScan tag:NSStringFromClass(w.class)];
    }
}

// ---------------------------------------------------------------- LastLook compatibility
- (BOOL)lastLookCompatOn { return [PXSettings boolFor:@"lastLookCompat"] && PXLastLookInstalled(); }

// Apple's own lock wallpaper faded out / hidden (that is what LastLook does when it takes over the screen).
- (BOOL)lockWallpaperFaded {
    BOOL any = NO;
    for (UIView *wv in _wallpaperViews.allObjects) {
        if (!wv.window || [self variantOf:wv] != 0) continue;
        any = YES;
        if (PXEffectiveAlpha(wv) > 0.05) return NO;
    }
    return any;
}

- (BOOL)lastLookShowing {
    if (![self lastLookCompatOn]) return NO;
    PXVisibility *v = PXVisibility.shared;
    if (!v.screenOn || !v.locked) return NO;
    for (UIWindow *w in PXAllWindows()) {
        if ([w isKindOfClass:PXOverlayWindow.class] || w.hidden || w.alpha < 0.01) continue;
        NSString *rc = w.rootViewController ? NSStringFromClass(w.rootViewController.class) : @"";
        if (PXIsLastLookName(NSStringFromClass(w.class)) || PXIsLastLookName(rc) || PXViewHasLastLook(w, 0)) return YES;
    }
    return [self lockWallpaperFaded];
}

// While locked with the screen on, check once a second whether LastLook came or went. Off the rest of the time.
- (void)updateLastLookTimer {
    PXVisibility *v = PXVisibility.shared;
    BOOL want = [self lastLookCompatOn] && v.locked && v.screenOn && [self methodFor:PXTargetLock] == PXMethodOwnWindow;
    if (want && !_llTimer) {
        __weak typeof(self) weak = self;
        _llTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) { [weak syncOwnWindowFor:PXTargetLock]; }];
        _llTimer.tolerance = 0.5;
    } else if (!want && _llTimer) {
        [_llTimer invalidate]; _llTimer = nil;
    }
}

// ---------------------------------------------------------------- method 4: own window
- (UIWindow *)referenceWindowFor:(PXTarget)t {
    UIWindow *best = nil;
    for (UIWindow *w in PXAllWindows()) {
        if ([w isKindOfClass:PXOverlayWindow.class]) continue;
        BOOL match = (t == PXTargetLock) ? PXLooksLock(w)
                                         : (!PXLooksLock(w) && PXContainsClass(w, @[@"IconListView", @"RootFolderView", @"HomeScreenView"], 0));
        if (match && (!best || w.windowLevel > best.windowLevel)) best = w;
    }
    return best;
}

- (BOOL)ownWindowShouldShowFor:(PXTarget)t {
    PXVisibility *v = PXVisibility.shared;
    if (!v.screenOn) return NO;
    return t == PXTargetLock ? v.locked : (!v.locked && !v.appInFront);
}

- (void)syncOwnWindowFor:(PXTarget)t {
    NSNumber *key = @(t);
    PXOverlayWindow *w = _ownWindows[key];
    NSString *ident = _selected[key];
    UIImage *img = ident ? _images[ident] : nil;
    if ([self methodFor:t] != PXMethodOwnWindow || !ident) {
        if (w) { w.hidden = YES; [_ownWindows removeObjectForKey:key]; [_ownOverlays removeObjectForKey:key]; if (t == PXTargetLock) _llFaded = NO; }
        return;
    }
    if (!img) return;
    UIWindow *ref = [self referenceWindowFor:t];
    if (!ref && !w) { PXLog(@"own window: no reference window for %@", t == PXTargetLock ? @"lock" : @"home"); return; }

    if (!w) {
        w = ref.windowScene ? [[PXOverlayWindow alloc] initWithWindowScene:ref.windowScene] : [[PXOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        w.backgroundColor = UIColor.clearColor;
        w.userInteractionEnabled = NO;
        UIViewController *vc = [UIViewController new];
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.userInteractionEnabled = NO;
        w.rootViewController = vc;
        PXPanoramaView *ov = [PXPanoramaView new];
        ov.target = t;
        ov.method = PXMethodOwnWindow;
        ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [vc.view addSubview:ov];
        [_overlays addObject:ov];
        _ownWindows[key] = w;
        _ownOverlays[key] = ov;
        PXLog(@"own window created for %@ next to %@ (level %.1f)", t == PXTargetLock ? @"lock" : @"home", ref ? NSStringFromClass(ref.class) : @"-", ref.windowLevel);
    }
    PXPanoramaView *ov = _ownOverlays[key];
    if (ref) {
        CGFloat base = ref.windowLevel;
        switch ([PXSettings intFor:@"windowPlacement"]) {
            case 0: w.windowLevel = base - 0.5; break;                      // just below Apple's window
            case 1: w.windowLevel = base + 0.5; break;                      // just above it
            case 2: w.windowLevel = -1000; break;                           // behind everything
            default: w.windowLevel = UIWindowLevelAlert + 1000; break;      // above everything
        }
    }
    w.frame = UIScreen.mainScreen.bounds;
    ov.frame = w.bounds;
    if (ov.image != img) ov.image = img;
    [self badge:ov text:[NSString stringWithFormat:@"%@ | own window | level %.1f", t == PXTargetLock ? @"LOCK" : @"HOME", w.windowLevel]];
    BOOL show = [self ownWindowShouldShowFor:t];
    if (t == PXTargetLock) {
        // LastLook compatibility: fade the panorama to black together with Apple's wallpaper, so LastLook's
        // content sits on a normal black background instead of a black box over a bright panorama.
        if (show && [self lastLookShowing]) {
            if (!_llFaded) {
                _llFaded = YES;
                [UIView animateWithDuration:0.5 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ w.alpha = 0; }
                                 completion:^(BOOL finished) { if (self->_llFaded) w.hidden = YES; }]; // hidden = no motion, no drawing
            }
            return;
        }
        if (_llFaded) {
            _llFaded = NO;
            if (show) {
                w.hidden = NO; w.alpha = 0;
                [UIView animateWithDuration:0.4 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ w.alpha = 1; } completion:nil];
                return;
            }
            w.alpha = 1;
        }
    }
    if (w.hidden == show) w.hidden = !show;
}

// ---------------------------------------------------------------- sync everything
- (void)syncAll {
    // drop overlays whose method was switched off / changed
    for (PXPanoramaView *ov in _overlays.allObjects) {
        if (ov.method == PXMethodOwnWindow) continue;
        UIView *host = ov.superview;
        if (host && [self methodFor:ov.target] != ov.method) [self removeOverlayFrom:host];
    }
    for (UIView *wv in _wallpaperViews.allObjects) if (wv.window) [self evaluateWallpaperView:wv];
    [self runSmartScan];
    [self syncOwnWindowFor:PXTargetLock];
    [self syncOwnWindowFor:PXTargetHome];
    [self updateHeartbeat];
    [self updateMotion];
}

// ---------------------------------------------------------------- motion
- (void)visibilityChanged:(BOOL)v { _visible = v; [self updateHeartbeat]; [self updateMotion]; }

- (void)updateMotion {
    BOOL live = NO;
    for (PXPanoramaView *ov in _overlays.allObjects) if (ov.window && !ov.window.hidden) { live = YES; break; }
    BOOL allowed = ([PXSettings boolFor:@"ignoreVisibility"] || _visible) && ![PXSettings boolFor:@"motionOff"];
    if (allowed && live) [PXMotion.shared start];
    else {
        [PXMotion.shared stop];
        if ([PXSettings boolFor:@"motionOff"]) [self applyProgress:0];
    }
}

- (void)applyProgress:(CGFloat)p {
    for (PXPanoramaView *ov in _overlays.allObjects) [ov setProgress:p];
}
@end

// ---------------------------------------------------------------- hooks
%group SpringBoardHooks

%hook SBFWallpaperView
- (void)layoutSubviews { %orig; [[PXController shared] wallpaperView:self trigger:@"layout"]; }
- (void)didMoveToWindow { %orig; if (self.window) [[PXController shared] wallpaperView:self trigger:@"window"]; }
- (void)didAddSubview:(UIView *)sub { %orig; [[PXController shared] wallpaperView:self addedSubview:sub]; }
%end

%hook PBUIWallpaperView
- (void)layoutSubviews { %orig; [[PXController shared] wallpaperView:self trigger:@"layout"]; }
- (void)didMoveToWindow { %orig; if (self.window) [[PXController shared] wallpaperView:self trigger:@"window"]; }
- (void)didAddSubview:(UIView *)sub { %orig; [[PXController shared] wallpaperView:self addedSubview:sub]; }
%end

%hook CSCoverSheetViewController
- (void)viewWillAppear:(BOOL)a { %orig; [[PXController shared] event:@"coversheet"]; }
- (void)viewDidAppear:(BOOL)a { %orig; [[PXController shared] event:@"coversheet"]; }
%end

%hook SBHomeScreenViewController
- (void)viewDidAppear:(BOOL)a { %orig; [[PXController shared] event:@"coversheet"]; }
%end

// Fires whenever an app comes to the front or the user goes back home.
%hook SpringBoard
- (void)frontDisplayDidChange:(id)display { %orig; [[PXVisibility shared] reevaluate]; }
%end

%end

%ctor {
    @autoreleasepool {
        NSString *bid = NSBundle.mainBundle.bundleIdentifier;
        if ([bid isEqualToString:@"com.apple.springboard"]) {
            %init(SpringBoardHooks);
            PXPickerInit();            // in case the wallpaper gallery is hosted inside SpringBoard
            PXDumpInstallObserver();
            dispatch_async(dispatch_get_main_queue(), ^{ [[PXController shared] start]; });
        } else if ([bid hasPrefix:@"com.apple."]) {
            PXPickerInit();
            PXDumpInstallObserver();
        }
    }
}

// Adds a "Panorama" button to the top row of Apple's "Add New Wallpaper" gallery
// (the round buttons: Photos, People, Photo Shuffle, Emoji, ...).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "PXStore.h"
#import "PXPickerUI.h"
#import "PXDump.h"
#import "PXSettings.h"

#define PX_SETTINGS_SECTION 1 // 1 = also add the old "Panorama" section to Settings > Wallpaper (on in this debug build so you can still set a panorama)

static const void *kRowKey = &kRowKey;
#if PX_SETTINGS_SECTION
static const void *kSectionKey = &kSectionKey;
#endif

// ---------------------------------------------------------------- helpers
static NSSet<NSString *> *PXRowTexts(void) {
    static NSSet *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NSSet setWithObjects:@"Photos", @"People", @"Photo Shuffle", @"Emoji", nil]; });
    return s;
}

static void PXCollectRowLabels(UIView *v, NSMutableArray *out) {
    if ([v isKindOfClass:PXRowItem.class]) return; // never look at ourselves
    if ([v isKindOfClass:UILabel.class]) {
        NSString *t = ((UILabel *)v).text;
        if (t && [PXRowTexts() containsObject:t] && v.window) [out addObject:v];
    }
    for (UIView *s in v.subviews) PXCollectRowLabels(s, out);
}

// The round icon that belongs to one of Apple's buttons (used to copy its exact size and position).
static UIView *PXFindCircle(UILabel *label) {
    UIView *host = label.superview;
    for (int up = 0; up < 2 && host; up++, host = host.superview) {
        for (UIView *s in host.subviews) {
            if (s == label || s.hidden) continue;
            CGRect b = s.bounds;
            if (b.size.width > 40 && fabs(b.size.width - b.size.height) < 2 && s.layer.cornerRadius >= b.size.width / 2 - 1.5) return s;
        }
    }
    return nil;
}

static UIViewController *PXViewControllerFor(UIView *v) {
    UIResponder *r = v;
    while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
    return (UIViewController *)r;
}

static UIViewController *PXTop(UIViewController *vc) {
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static void PXOpenGrid(UIView *from) {
    UIViewController *host = PXViewControllerFor(from) ?: from.window.rootViewController;
    if (!host) { PXLog(@"open grid: no view controller to present from"); return; }

    PXGridController *grid = [PXGridController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:grid];
    grid.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:grid action:@selector(dismissSelf)];

    __weak UIViewController *weakHost = host;
    __weak UINavigationController *weakNav = nav;
    grid.onFinish = ^{ // after "Set": close our screens and the gallery too, like Apple's own flow
        UINavigationController *n = weakNav;
        [n dismissViewControllerAnimated:YES completion:^{
            UIViewController *p = weakHost.presentingViewController;
            if (p) [p dismissViewControllerAnimated:YES completion:nil];
        }];
    };
    [PXTop(host) presentViewController:nav animated:YES completion:nil];
}

// ---------------------------------------------------------------- injection
static void PXFail(NSString *why) { // log + one view-tree dump per process, so we can see what Apple's screen is made of
    static BOOL dumped;
    PXLog(@"row: %@", why);
    if (!dumped) { dumped = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ PXDumpNow(@"row injection failed"); }); }
}

static void PXTryInjectRow(UILabel *seed, int attempt) {
    UIScrollView *sv = nil;
    for (UIView *v = seed.superview; v; v = v.superview) {
        if ([v isKindOfClass:UIScrollView.class]) { sv = (UIScrollView *)v; break; }
    }
    if (objc_getAssociatedObject(sv, kRowKey)) return;
    if (!sv) { PXFail([NSString stringWithFormat:@"label \"%@\" has no scroll view ancestor", seed.text]); return; }

    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    PXCollectRowLabels(sv, labels);
    BOOL horizontal = sv.contentSize.width > sv.bounds.size.width + 1;
    if (labels.count < 2 || !horizontal) {
        if (attempt < 6) {
            __weak UILabel *weak = seed;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.25 + attempt * 0.4) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (weak) PXTryInjectRow(weak, attempt + 1);
            });
        } else {
            PXFail([NSString stringWithFormat:@"gave up (labels=%lu horizontal=%d scroll=%@ content=%@)", (unsigned long)labels.count, horizontal, NSStringFromClass(sv.class), NSStringFromCGSize(sv.contentSize)]);
        }
        return;
    }

    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGFloat xa = CGRectGetMidX([a convertRect:a.bounds toView:sv]), xb = CGRectGetMidX([b convertRect:b.bounds toView:sv]);
        return xa < xb ? NSOrderedAscending : NSOrderedDescending;
    }];
    UILabel *l0 = labels[0], *l1 = labels[1];
    CGRect r0 = [l0 convertRect:l0.bounds toView:sv], r1 = [l1 convertRect:l1.bounds toView:sv];
    CGFloat pitch = CGRectGetMidX(r1) - CGRectGetMidX(r0);
    if (pitch < 40 || pitch > 220) { PXFail([NSString stringWithFormat:@"odd pitch %.1f", pitch]); return; }

    UIView *circ = PXFindCircle(l0);
    CGRect cr;
    if (circ) {
        cr = [circ.superview convertRect:circ.frame toView:sv];
    } else {
        CGFloat d = pitch * 0.8; // fallback: same proportions as Apple's buttons
        cr = CGRectMake(CGRectGetMidX(r0) - d / 2, CGRectGetMinY(r0) - 8 - d, d, d);
    }

    // Our button goes first in the row: same size and spacing as its neighbours, one slot to the left.
    __weak UIScrollView *weakSV = sv;
    PXRowItem *item = [[PXRowItem alloc] initWithCircleRect:CGRectOffset(cr, -pitch, 0)
                                                  labelRect:CGRectOffset(r0, -pitch, 0)
                                                   refLabel:l0
                                                      onTap:^{ if (weakSV) PXOpenGrid(weakSV); }];
    item.baseLeftInset = sv.contentInset.left;
    item.extraInset = pitch;
    objc_setAssociatedObject(sv, kRowKey, item, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UIEdgeInsets ins = sv.contentInset;
    BOOL atStart = sv.contentOffset.x <= -ins.left + 1;
    ins.left += pitch;
    sv.contentInset = ins;
    if (atStart) sv.contentOffset = CGPointMake(-ins.left, sv.contentOffset.y);
    [sv addSubview:item];
    PXLog(@"row: injected into %@ (pitch %.1f, circle %@, first=%@ second=%@)", NSStringFromClass(sv.class), pitch,
          circ ? @"copied" : @"estimated", l0.text, l1.text);
}

#if PX_SETTINGS_SECTION
static UIScrollView *PXFindScrollView(UIView *v) {
    UIScrollView *best = nil;
    NSMutableArray *queue = [NSMutableArray arrayWithObject:v];
    while (queue.count) {
        UIView *c = queue.firstObject; [queue removeObjectAtIndex:0];
        if ([c isKindOfClass:UIScrollView.class] && !objc_getAssociatedObject(c, kSectionKey)) {
            CGFloat a = c.bounds.size.width * c.bounds.size.height;
            CGFloat b = best ? best.bounds.size.width * best.bounds.size.height : 0;
            if (a > b) best = (UIScrollView *)c;
        }
        [queue addObjectsFromArray:c.subviews];
    }
    return best;
}
static void PXTryInjectSection(UIViewController *vc, int attempt) {
    if (!vc.viewIfLoaded.window) return;
    UIScrollView *sv = PXFindScrollView(vc.view);
    if (!sv || objc_getAssociatedObject(sv, kSectionKey)) return;
    if (sv.contentSize.height < 50) {
        if (attempt < 6) {
            __weak UIViewController *weak = vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.3 + attempt * 0.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (weak) PXTryInjectSection(weak, attempt + 1); });
        }
        return;
    }
    __weak UIScrollView *weakSV = sv;
    PXSectionView *section = [[PXSectionView alloc] initWithReference:nil leading:20 onTap:^{ if (weakSV) PXOpenGrid(weakSV); }];
    objc_setAssociatedObject(sv, kSectionKey, section, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIEdgeInsets i = sv.contentInset;
    sv.contentInset = UIEdgeInsetsMake(i.top, i.left, i.bottom + [PXSectionView height], i.right);
    [sv addSubview:section];
    [section repositionInScrollView:sv];
}
#endif

// ---------------------------------------------------------------- hooks
%group PickerHooks

// Fires when Apple's round buttons appear on screen, whichever view controller shows them.
%hook UILabel
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    if (![PXSettings boolFor:@"galleryButton"]) return;
    NSString *t = self.text;
    if (t.length && ![PXRowTexts() containsObject:t]) return; // cheap early-out for every other label
    __weak UILabel *weak = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        UILabel *l = weak;
        if (!(l && l.window && [PXRowTexts() containsObject:l.text ?: @""])) return;
        static BOOL seen;
        if (!seen) { seen = YES; PXLog(@"saw gallery label \"%@\" in %@ (%@)", l.text, NSProcessInfo.processInfo.processName, NSBundle.mainBundle.bundleIdentifier); }
        PXTryInjectRow(l, 0);
    });
}
%end

%hook UIScrollView
- (void)layoutSubviews {
    %orig;
    PXRowItem *row = objc_getAssociatedObject(self, kRowKey);
    if (row) [row maintainInScrollView:self];
#if PX_SETTINGS_SECTION
    PXSectionView *s = objc_getAssociatedObject(self, kSectionKey);
    if (s) [s repositionInScrollView:self];
#endif
}
%end

#if PX_SETTINGS_SECTION
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NSString *n = NSStringFromClass(self.class);
    if ([n hasPrefix:@"PX"] || [n hasPrefix:@"UI"] || [n hasPrefix:@"_UI"]) return;
    if ([n containsString:@"Wallpaper"] || [n containsString:@"Gallery"]) PXTryInjectSection(self, 0);
}
%end
#endif

%end

void PXPickerInit(void) {
    %init(PickerHooks);
}

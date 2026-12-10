#import "PXVisibility.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <notify.h>

@interface SBBacklightController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)screenIsOn;
@end
@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isUILocked;
@end

@implementation PXVisibility {
    int _dispToken, _lockToken;
    BOOL _started;
    NSTimer *_poll;
    NSString *_lastReason;
}

+ (instancetype)shared {
    static PXVisibility *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [PXVisibility new]; });
    return s;
}

- (void)start {
    if (_started) return;
    _started = YES;
    __weak typeof(self) weak = self;
    notify_register_dispatch("com.apple.iokit.hid.displayStatus", &_dispToken, dispatch_get_main_queue(), ^(int t) { [weak reevaluateWithReason:@"display"]; });
    notify_register_dispatch("com.apple.springboard.lockstate", &_lockToken, dispatch_get_main_queue(), ^(int t) { [weak reevaluateWithReason:@"lock"]; });
    if (![objc_getClass("SpringBoard") instancesRespondToSelector:NSSelectorFromString(@"frontDisplayDidChange:")]) {
        _poll = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) { [weak evaluate]; }];
        _poll.tolerance = 0.5;
    }
    [self evaluate];
}

- (BOOL)readScreenOn {
    id bl = [objc_getClass("SBBacklightController") sharedInstance];
    if ([bl respondsToSelector:@selector(screenIsOn)]) return [bl screenIsOn];
    uint64_t state = 1; notify_get_state(_dispToken, &state);
    return state != 0;
}

- (BOOL)readLocked {
    id mgr = [objc_getClass("SBLockScreenManager") sharedInstance];
    return [mgr respondsToSelector:@selector(isUILocked)] ? [mgr isUILocked] : NO;
}

- (BOOL)readAppInFront {
    UIApplication *app = UIApplication.sharedApplication;
    SEL sel = NSSelectorFromString(@"_accessibilityFrontMostApplication");
    if (![app respondsToSelector:sel]) return NO;
    return ((id (*)(id, SEL))objc_msgSend)(app, sel) != nil;
}

- (void)evaluate {
    _screenOn = [self readScreenOn];
    _locked = [self readLocked];
    _appInFront = [self readAppInFront];
    BOOL v = _screenOn && (_locked || !_appInFront);
    if (v == _visible) return;
    _visible = v;
    if (self.onChange) self.onChange(v);
}

- (void)reevaluate { [self reevaluateWithReason:@"front"]; }

- (void)reevaluateWithReason:(NSString *)reason {
    [self evaluate];
    if (self.onEvent) self.onEvent(reason);
    _lastReason = reason;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(settled) object:nil];
    [self performSelector:@selector(settled) withObject:nil afterDelay:0.7]; // once the transition animation has finished
}

- (void)settled {
    [self evaluate];
    if (self.onEvent) self.onEvent(_lastReason ?: @"front");
}
@end

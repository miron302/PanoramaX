#import "PXMotion.h"
#import <CoreMotion/CoreMotion.h>
#import "PXSettings.h"

static const double kBaseRange  = 0.40;   // gravity.x span (~23 degrees) that maps to the full pan at sensitivity 1.0
static const double kSmoothing  = 0.18;   // low-pass factor per sample (kills jitter)
static const double kRecenter   = 0.0015; // slow auto-recentering (fixes the "stuck at one end" problem)

@implementation PXMotion {
    CMMotionManager *_mm;
    NSOperationQueue *_queue;
    BOOL _running;
    BOOL _primed;
    double _smooth, _base, _lastSent;
    double _range;
}

+ (instancetype)shared {
    static PXMotion *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [PXMotion new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _range = kBaseRange;
        _mm = [CMMotionManager new];
        _mm.deviceMotionUpdateInterval = 1.0 / 30.0; // 30 Hz is plenty and cheap
        _queue = [NSOperationQueue new];
        _queue.maxConcurrentOperationCount = 1;
        _queue.qualityOfService = NSQualityOfServiceUtility;
    }
    return self;
}

- (void)reloadSettings {
    double s = [PXSettings boolFor:@"customSensitivity"] ? [PXSettings doubleFor:@"sensitivity"] : 1.0;
    s = MAX(0.3, MIN(3.0, s));
    _range = kBaseRange / s; // higher sensitivity = less tilt needed for the full pan
}

- (void)start {
    [self reloadSettings];
    if (_running || !_mm.deviceMotionAvailable) return;
    _running = YES;
    _primed = NO;
    __weak typeof(self) weak = self;
    [_mm startDeviceMotionUpdatesToQueue:_queue withHandler:^(CMDeviceMotion *m, NSError *e) {
        if (m) [weak process:m.gravity.x];
    }];
}

- (void)stop {
    if (!_running) return;
    _running = NO;
    [_mm stopDeviceMotionUpdates];
}

- (void)process:(double)g {
    if (!_primed) { _smooth = _base = g; _lastSent = 2; _primed = YES; }
    _smooth += (g - _smooth) * kSmoothing;
    _base   += (_smooth - _base) * kRecenter;
    double x = MAX(-1.0, MIN(1.0, (_smooth - _base) / _range));
    double n = tanh(1.5 * x) / tanh(1.5);              // soft ends instead of a hard wall
    if (fabs(n - _lastSent) < 0.0005) return;          // nothing changed, don't wake the main thread
    _lastSent = n;
    void (^cb)(CGFloat) = self.onUpdate;
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb((CGFloat)n); });
}

@end

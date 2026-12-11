#import <UIKit/UIKit.h>

// Emits a smoothed tilt value in [-1, 1] (left/right tilt of the phone).
@interface PXMotion : NSObject
+ (instancetype)shared;
@property (nonatomic, copy) void (^onUpdate)(CGFloat progress);
- (void)reloadSettings; // re-reads the sensitivity setting
- (void)start;
- (void)stop;
@end

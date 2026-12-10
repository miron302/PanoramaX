#import <Foundation/Foundation.h>

// visible = screen on AND (Lock Screen showing OR no app in front)
@interface PXVisibility : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL visible, screenOn, locked, appInFront;
@property (nonatomic, copy) void (^onChange)(BOOL visible);
@property (nonatomic, copy) void (^onEvent)(NSString *reason); // "display", "lock", "front"
- (void)start;
- (void)reevaluate;                                // = reason "front"
- (void)reevaluateWithReason:(NSString *)reason;
@end

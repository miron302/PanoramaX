#import <UIKit/UIKit.h>
#import "PXStore.h"

@interface PXPanoramaView : UIView
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) PXTarget target;
@property (nonatomic) NSInteger method;
- (void)setProgress:(CGFloat)progress; // -1 (far left) ... 1 (far right)
- (void)setBadge:(NSString *)text color:(UIColor *)color; // nil text = off
@end

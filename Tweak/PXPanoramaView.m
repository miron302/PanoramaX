#import "PXPanoramaView.h"
#import <QuartzCore/QuartzCore.h>

@implementation PXPanoramaView {
    CALayer *_content;
    CGFloat _travel;
    CGFloat _progress;
    UILabel *_badge;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.blackColor;
        _content = [CALayer layer];
        _content.contentsGravity = kCAGravityResize;
        _content.magnificationFilter = kCAFilterLinear;
        _content.minificationFilter = kCAFilterTrilinear;
        [self.layer addSublayer:_content];
    }
    return self;
}

- (void)setImage:(UIImage *)image {
    _image = image;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _content.contents = (__bridge id)image.CGImage;
    [CATransaction commit];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    if (_badge && !_badge.hidden) {
        CGSize b = [_badge sizeThatFits:CGSizeMake(s.width - 16, 400)];
        _badge.frame = CGRectMake(8, 60, MIN(b.width, s.width - 16), b.height);
        [self bringSubviewToFront:_badge];
    }
    if (!_image || s.height <= 0 || _image.size.height <= 0) return;
    CGFloat aspect = _image.size.width / _image.size.height;
    CGFloat h = s.height, w = h * aspect;
    if (w < s.width * 1.2) { // non-panoramic image: still give it a little room to move
        w = s.width * 1.2; h = MAX(s.height, w / aspect); w = h * aspect;
    }
    _travel = (w - s.width) / 2.0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _content.bounds = CGRectMake(0, 0, w, h);
    _content.position = CGPointMake(s.width / 2.0, s.height / 2.0);
    _content.transform = CATransform3DMakeTranslation(-_progress * _travel, 0, 0);
    [CATransaction commit];
}

- (void)setBadge:(NSString *)text color:(UIColor *)color {
    if (!text) { _badge.hidden = YES; self.layer.borderWidth = 0; return; }
    if (!_badge) {
        _badge = [UILabel new];
        _badge.numberOfLines = 0;
        _badge.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
        _badge.textColor = UIColor.whiteColor;
        _badge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
        [self addSubview:_badge];
    }
    _badge.hidden = NO;
    _badge.text = text;
    self.layer.borderColor = color.CGColor;
    self.layer.borderWidth = 5;
    [self setNeedsLayout];
}

- (void)setProgress:(CGFloat)p {
    p = MAX(-1, MIN(1, p));
    CGFloat delta = fabs(p - _progress);
    _progress = p;
    // Small steps glide over one frame, big jumps (e.g. after waking) ease in gently.
    [CATransaction begin];
    [CATransaction setAnimationDuration:MAX(1.0 / 30.0, MIN(0.45, delta * 1.2))];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear]];
    _content.transform = CATransform3DMakeTranslation(-p * _travel, 0, 0);
    [CATransaction commit];
}

@end

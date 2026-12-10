#import <UIKit/UIKit.h>

// Round "Panorama" button that sits in the top row of the Add New Wallpaper gallery
// (next to Photos, People, Photo Shuffle, Emoji...).
@interface PXRowItem : UIView
// Rects are in the row scroll view's content coordinates, already placed where this item should sit.
- (instancetype)initWithCircleRect:(CGRect)circle labelRect:(CGRect)label refLabel:(UILabel *)ref onTap:(void (^)(void))tap;
@property (nonatomic) CGFloat extraInset;     // room we added on the left of the row
@property (nonatomic) CGFloat baseLeftInset;  // the row's original left inset
@property (nonatomic) NSInteger repairs;
- (void)maintainInScrollView:(UIScrollView *)sv;
@end

// Legacy: a "Panorama" section row for the Settings wallpaper page (off by default).
@interface PXSectionView : UIView
+ (CGFloat)height;
- (instancetype)initWithReference:(UILabel *)reference leading:(CGFloat)leading onTap:(void (^)(void))tap;
- (void)repositionInScrollView:(UIScrollView *)sv;
@end

// Grid of panoramas, styled like the Collections view.
@interface PXGridController : UICollectionViewController
@property (nonatomic, copy) void (^onFinish)(void); // set when opened from the gallery; closes everything after Set
@end

// Full-screen live preview with the Set Lock Screen / Home Screen / Both sheet.
@interface PXPreviewController : UIViewController
@property (nonatomic, copy) NSString *ident;
@end

#import "PXPickerUI.h"
#import "PXStore.h"
#import "PXPanoramaView.h"
#import "PXMotion.h"
#import <PhotosUI/PhotosUI.h>

static UIFont *PXCaptionFont(void) { return [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]; }

static void PXRound(UIView *v, CGFloat r) {
    v.layer.cornerRadius = r;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.clipsToBounds = YES;
}

// ---------------------------------------------------------------- section row
@implementation PXSectionView {
    UILabel *_header;
    UIImageView *_tile;
    UILabel *_caption;
    CGFloat _leading;
    void (^_tap)(void);
}

+ (CGFloat)height { return 250; }

- (instancetype)initWithReference:(UILabel *)ref leading:(CGFloat)leading onTap:(void (^)(void))tap {
    if ((self = [super initWithFrame:CGRectZero])) {
        _leading = leading;
        _tap = [tap copy];
        _header = [UILabel new];
        _header.text = @"Panorama";
        _header.font = ref.font ?: [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
        _header.textColor = ref.textColor ?: UIColor.labelColor;
        [self addSubview:_header];

        _tile = [UIImageView new];
        _tile.contentMode = UIViewContentModeScaleAspectFill;
        _tile.backgroundColor = UIColor.secondarySystemFillColor;
        PXRound(_tile, 14);
        [self addSubview:_tile];

        _caption = [UILabel new];
        _caption.text = @"Panorama";
        _caption.font = PXCaptionFont();
        _caption.textColor = UIColor.secondaryLabelColor;
        [self addSubview:_caption];

        NSString *first = [PXStore availableIDs].firstObject;
        if (first) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                UIImage *t = [PXStore thumbnailForID:first];
                dispatch_async(dispatch_get_main_queue(), ^{ self->_tile.image = t; });
            });
        }
        UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:g];
    }
    return self;
}

- (void)tapped { if (_tap) _tap(); }

- (void)layoutSubviews {
    [super layoutSubviews];
    _header.frame = CGRectMake(_leading, 8, self.bounds.size.width - _leading * 2, 26);
    _tile.frame = CGRectMake(_leading, CGRectGetMaxY(_header.frame) + 10, 108, 160);
    _caption.frame = CGRectMake(_leading, CGRectGetMaxY(_tile.frame) + 6, 140, 18);
}

- (void)repositionInScrollView:(UIScrollView *)sv {
    CGRect f = CGRectMake(0, sv.contentSize.height, sv.bounds.size.width, [PXSectionView height]);
    if (!CGRectEqualToRect(f, self.frame)) self.frame = f;
}
@end

// ---------------------------------------------------------------- grid
@interface PXCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, copy) NSString *ident;
@end

@implementation PXCell
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _image = [UIImageView new];
        _image.contentMode = UIViewContentModeScaleAspectFill;
        _image.backgroundColor = UIColor.secondarySystemFillColor;
        PXRound(_image, 14);
        [self.contentView addSubview:_image];
        _title = [UILabel new];
        _title.font = PXCaptionFont();
        _title.textColor = UIColor.secondaryLabelColor;
        [self.contentView addSubview:_title];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _image.frame = CGRectMake(0, 0, w, h - 26);
    _title.frame = CGRectMake(2, h - 20, w - 4, 18);
}
@end

@interface PXGridController () <PHPickerViewControllerDelegate>
@end

@implementation PXGridController {
    NSArray<NSString *> *_ids;
    UIBarButtonItem *_addItem;
    UILabel *_empty;
}

- (instancetype)init {
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.minimumInteritemSpacing = 14;
    l.minimumLineSpacing = 22;
    l.sectionInset = UIEdgeInsetsMake(16, 20, 24, 20);
    return [super initWithCollectionViewLayout:l];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Panorama";
    self.collectionView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    [self.collectionView registerClass:PXCell.class forCellWithReuseIdentifier:@"c"];
    _addItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain target:self action:@selector(addTapped)];
    self.navigationItem.rightBarButtonItem = _addItem;
    _empty = [UILabel new];
    _empty.text = @"No panoramas yet.\nTap + to add your own photos.";
    _empty.numberOfLines = 0; _empty.textAlignment = NSTextAlignmentCenter;
    _empty.textColor = UIColor.secondaryLabelColor;
    [self reloadIDs];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadIDs];
}

- (void)reloadIDs {
    _ids = [PXStore availableIDs];
    self.collectionView.backgroundView = _ids.count ? nil : _empty;
    [self.collectionView reloadData];
}

- (void)dismissSelf { [self dismissViewControllerAnimated:YES completion:nil]; }

// ---- import
- (void)addTapped {
    PHPickerConfiguration *cfg = [PHPickerConfiguration new];
    cfg.filter = [PHPickerFilter imagesFilter];   // the system picker has a Panoramas album
    cfg.selectionLimit = 0;                       // pick as many as you like
    cfg.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCurrent;
    PHPickerViewController *p = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)setBusy:(BOOL)busy {
    if (busy) {
        UIActivityIndicatorView *s = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [s startAnimating];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:s];
    } else {
        self.navigationItem.rightBarButtonItem = _addItem;
    }
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!results.count) return;
    [self setBusy:YES];

    dispatch_group_t group = dispatch_group_create();
    NSObject *lock = [NSObject new];
    __block NSInteger failed = 0;
    __block NSString *lastError = nil;
    for (PHPickerResult *r in results) {
        NSItemProvider *p = r.itemProvider;
        NSString *name = p.suggestedName;
        dispatch_group_enter(group);
        [p loadFileRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSURL *url, NSError *err) {
            // The temp file only exists inside this handler, so import right here.
            NSError *e = err;
            NSString *newID = url ? [PXStore importImageAtURL:url suggestedName:name error:&e] : nil;
            if (!newID) @synchronized (lock) { failed++; lastError = e.localizedDescription ?: @"Unknown error"; }
            dispatch_group_leave(group);
        }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [self setBusy:NO];
        [self reloadIDs];
        if (failed) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Couldn't import everything"
                message:[NSString stringWithFormat:@"%ld photo%@ failed. %@", (long)failed, failed == 1 ? @"" : @"s", lastError ?: @""]
                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
        }
    });
}

// ---- collection
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return _ids.count; }

- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat cols = cv.bounds.size.width > 700 ? 3 : 2;
    CGFloat w = floor((cv.bounds.size.width - 40 - 14 * (cols - 1)) / cols);
    return CGSizeMake(w, w * 1.5 + 26);
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    PXCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    NSString *ident = _ids[ip.item];
    c.ident = ident;
    c.title.text = [PXStore titleForID:ident];
    c.image.image = nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *t = [PXStore thumbnailForID:ident];
        dispatch_async(dispatch_get_main_queue(), ^{ if ([c.ident isEqualToString:ident]) c.image.image = t; });
    });
    return c;
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    PXPreviewController *p = [PXPreviewController new];
    p.ident = _ids[ip.item];
    [self.navigationController pushViewController:p animated:YES];
}

// Touch and hold one of your own panoramas to delete it (the bundled presets can't be deleted).
- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)cv contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)ip point:(CGPoint)pt {
    NSString *ident = _ids[ip.item];
    if (![PXStore isImportedID:ident]) return nil;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *del = [UIAction actionWithTitle:@"Delete" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *a) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                [PXStore deleteImportedID:ident];
                dispatch_async(dispatch_get_main_queue(), ^{ [self reloadIDs]; });
            });
        }];
        del.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:@"" children:@[del]];
    }];
}
@end

// ---------------------------------------------------------------- preview
@implementation PXPreviewController {
    PXPanoramaView *_pano;
}

- (BOOL)prefersStatusBarHidden { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _pano = [[PXPanoramaView alloc] initWithFrame:self.view.bounds];
    _pano.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_pano];

    NSString *ident = self.ident;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *img = [PXStore previewImageForID:ident];
        dispatch_async(dispatch_get_main_queue(), ^{ self->_pano.image = img; });
    });

    UIButton *cancel = [self pill:@"Cancel" action:@selector(cancel)];
    UIButton *set = [self pill:@"Set" action:@selector(chooseTarget)];
    cancel.frame = CGRectMake(20, 56, 96, 40);
    cancel.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
    set.frame = CGRectMake(0, self.view.bounds.size.height - 110, 120, 46);
    set.center = CGPointMake(self.view.bounds.size.width / 2, set.center.y);
    set.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    [self.view addSubview:cancel];
    [self.view addSubview:set];
}

- (UIButton *)pill:(NSString *)title action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    PXRound(b, 22);
    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    bg.userInteractionEnabled = NO;
    bg.frame = CGRectMake(0, 0, 200, 60);
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b insertSubview:bg atIndex:0];
    [b bringSubviewToFront:b.titleLabel];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    [self.navigationController setNavigationBarHidden:YES animated:a];
}

- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    __weak typeof(self) weak = self;
    PXMotion.shared.onUpdate = ^(CGFloat p) { PXPreviewController *strong = weak; [strong->_pano setProgress:p]; };
    [PXMotion.shared start];
}

- (void)viewWillDisappear:(BOOL)a {
    [super viewWillDisappear:a];
    [PXMotion.shared stop];
    PXMotion.shared.onUpdate = nil;
    [self.navigationController setNavigationBarHidden:NO animated:a];
}

- (void)cancel { [self.navigationController popViewControllerAnimated:YES]; }

- (void)chooseTarget {
    UIAlertController *s = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [s addAction:[UIAlertAction actionWithTitle:@"Set Lock Screen" style:UIAlertActionStyleDefault handler:^(id a) { [self applyLock:YES home:NO]; }]];
    [s addAction:[UIAlertAction actionWithTitle:@"Set Home Screen" style:UIAlertActionStyleDefault handler:^(id a) { [self applyLock:NO home:YES]; }]];
    [s addAction:[UIAlertAction actionWithTitle:@"Set Both" style:UIAlertActionStyleDefault handler:^(id a) { [self applyLock:YES home:YES]; }]];
    [s addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    s.popoverPresentationController.sourceView = self.view;
    s.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height - 90, 1, 1);
    [self presentViewController:s animated:YES completion:nil];
}

- (void)applyLock:(BOOL)lock home:(BOOL)home {
    // Write both choices first and notify once, so SpringBoard never sees a half-applied state.
    if (lock) [PXStore setSelectedID:self.ident forTarget:PXTargetLock];
    if (home) [PXStore setSelectedID:self.ident forTarget:PXTargetHome];
    UINavigationController *nav = self.navigationController;
    NSUInteger i = [nav.viewControllers indexOfObject:self];
    PXGridController *grid = (i >= 1 && [nav.viewControllers[i - 1] isKindOfClass:PXGridController.class]) ? (PXGridController *)nav.viewControllers[i - 1] : nil;
    if (grid.onFinish) grid.onFinish();                                      // opened from the Add New Wallpaper gallery
    else if (i >= 2) [nav popToViewController:nav.viewControllers[i - 2] animated:YES];
    else [nav dismissViewControllerAnimated:YES completion:nil];
}
@end

// ---------------------------------------------------------------- gallery row button
@implementation PXRowItem {
    void (^_tap)(void);
}

- (instancetype)initWithCircleRect:(CGRect)cr labelRect:(CGRect)lr refLabel:(UILabel *)ref onTap:(void (^)(void))tap {
    CGFloat lw = MAX(lr.size.width, cr.size.width + 16);
    CGRect labelRect = CGRectMake(CGRectGetMidX(lr) - lw / 2, lr.origin.y, lw, lr.size.height);
    CGRect frame = CGRectUnion(cr, labelRect);
    if ((self = [super initWithFrame:frame])) {
        _tap = [tap copy];

        UIView *circle = [[UIView alloc] initWithFrame:CGRectOffset(cr, -frame.origin.x, -frame.origin.y)];
        circle.backgroundColor = [UIColor colorWithRed:0.96 green:0.70 blue:0.60 alpha:1];
        PXRound(circle, cr.size.width / 2);
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:cr.size.width * 0.42 weight:UIImageSymbolWeightRegular];
        UIImage *glyph = [UIImage systemImageNamed:@"pano" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"photo.on.rectangle" withConfiguration:cfg];
        UIImageView *icon = [[UIImageView alloc] initWithImage:glyph];
        icon.tintColor = [UIColor colorWithRed:0.72 green:0.27 blue:0.16 alpha:1];
        icon.contentMode = UIViewContentModeCenter;
        icon.frame = circle.bounds;
        [circle addSubview:icon];
        [self addSubview:circle];

        UILabel *l = [UILabel new];
        l.text = @"Panorama";
        l.font = ref.font;
        l.textColor = ref.textColor;
        l.textAlignment = NSTextAlignmentCenter;
        l.frame = CGRectOffset(labelRect, -frame.origin.x, -frame.origin.y);
        [self addSubview:l];

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
        self.accessibilityLabel = @"Panorama";
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)tapped { if (_tap) _tap(); }

// The gallery's layout can recycle views or reset insets. Put things back, but never fight it forever.
- (void)maintainInScrollView:(UIScrollView *)sv {
    if (self.superview != sv) [sv addSubview:self];
    CGFloat want = self.baseLeftInset + self.extraInset;
    if (sv.contentInset.left < want - 0.5 && self.repairs < 4) {
        self.repairs++;
        UIEdgeInsets i = sv.contentInset; i.left = want;
        sv.contentInset = i;
        PXLog(@"row inset repaired (%ld)", (long)self.repairs);
    }
}
@end

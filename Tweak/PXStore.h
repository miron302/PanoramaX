#import <UIKit/UIKit.h>

#define PX_DOMAIN @"com.miron302.panoramax"
#define PX_NOTIFY "com.miron302.panoramax/changed"
#define PX_DEBUG_LOG 1 // writes /var/mobile/Library/PanoramaX/panoramax.log (state changes only, capped at 100 KB)

typedef NS_ENUM(NSInteger, PXTarget) { PXTargetLock = 0, PXTargetHome = 1 };

#ifdef __cplusplus
extern "C" {
#endif
void PXLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *PXWriteSupportFile(NSString *name, NSString *text); // returns the path it managed to write, or nil
#ifdef __cplusplus
}
#endif

@interface PXStore : NSObject
+ (void)prepareDirectories;
+ (NSArray<NSString *> *)availableIDs;                       // imported (newest first), then bundled presets
+ (BOOL)isImportedID:(NSString *)ident;
+ (NSString *)titleForID:(NSString *)ident;
+ (NSString *)selectedIDForTarget:(PXTarget)target;          // nil = no panorama set
+ (void)setSelectedID:(NSString *)ident forTarget:(PXTarget)target; // nil clears
+ (UIImage *)decodedImageForID:(NSString *)ident maxHeightPixels:(CGFloat)height; // blocking, call off-main
+ (UIImage *)previewImageForID:(NSString *)ident;            // cached full-height decode, call off-main
+ (UIImage *)thumbnailForID:(NSString *)ident;               // cached small thumbnail, call off-main

// Import / delete the user's own panoramas. Call off-main.
+ (NSString *)importImageAtURL:(NSURL *)url suggestedName:(NSString *)name error:(NSError **)error;
+ (BOOL)deleteImportedID:(NSString *)ident;
@end

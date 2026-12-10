#import "PXStore.h"
#import <ImageIO/ImageIO.h>
#import <notify.h>

static NSString *const kLockKey = @"lockID";
static NSString *const kHomeKey = @"homeID";
static NSString *const kImportedPrefix = @"imported/";
static NSString *const kSupportDir = @"/var/mobile/Library/PanoramaX";

// Some processes (PosterBoard, ...) are sandboxed, so try several folders and use the first one that works.
static NSString *PXLogDir(void) {
    static NSString *dir; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *candidates = @[kSupportDir, @"/var/tmp/PanoramaX", @"/var/mobile/Library/Caches/PanoramaX",
                                [NSTemporaryDirectory() stringByAppendingPathComponent:@"PanoramaX"]];
        for (NSString *c in candidates) {
            [fm createDirectoryAtPath:c withIntermediateDirectories:YES attributes:nil error:nil];
            if ([@"x" writeToFile:[c stringByAppendingPathComponent:@".probe"] atomically:NO encoding:NSUTF8StringEncoding error:nil]) { dir = c; break; }
        }
    });
    return dir;
}

NSString *PXWriteSupportFile(NSString *name, NSString *text) {
    NSString *dir = PXLogDir();
    if (!dir) return nil;
    NSString *path = [dir stringByAppendingPathComponent:name];
    return [text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil] ? path : nil;
}

void PXLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[PanoramaX] %@", msg);
#if PX_DEBUG_LOG
    static dispatch_queue_t q; static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.miron302.panoramax.log", DISPATCH_QUEUE_SERIAL); });
    NSString *proc = NSProcessInfo.processInfo.processName;
    dispatch_async(q, ^{
        NSString *dir = PXLogDir();
        if (!dir) return;
        NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"panoramax-%@.log", proc]];
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([[fm attributesOfItemAtPath:path error:nil] fileSize] > 100 * 1024) [fm removeItemAtPath:path error:nil];
        static BOOL first = YES;
        NSString *line = [NSString stringWithFormat:@"%@%@ %@\n", first ? [NSString stringWithFormat:@"--- log dir: %@\n", dir] : @"", [NSDate date], msg];
        first = NO;
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
        if (h) { [h seekToEndOfFile]; [h writeData:d]; [h closeFile]; } else { [d writeToFile:path atomically:NO]; }
    });
#endif
}

@implementation PXStore

+ (NSUserDefaults *)defaults {
    static NSUserDefaults *d; static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [[NSUserDefaults alloc] initWithSuiteName:PX_DOMAIN]; });
    return d;
}

// ---------------------------------------------------------------- folders
// Bundled presets (read-only, rootless + rootful).
+ (NSString *)presetDirectory {
    static NSString *dir; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *rootless = @"/var/jb/Library/PanoramaX/Panoramas";
        dir = [[NSFileManager defaultManager] fileExistsAtPath:rootless] ? rootless : @"/Library/PanoramaX/Panoramas";
    });
    return dir;
}

// The user's own panoramas (writable by mobile, so Settings can save into it).
+ (NSString *)importedDirectory { return [kSupportDir stringByAppendingPathComponent:@"Imported"]; }

+ (void)prepareDirectories {
    [[NSFileManager defaultManager] createDirectoryAtPath:[self importedDirectory]
                              withIntermediateDirectories:YES
                                               attributes:@{NSFilePosixPermissions: @0755}
                                                    error:nil];
}

+ (BOOL)isImportedID:(NSString *)ident { return [ident hasPrefix:kImportedPrefix]; }

+ (NSString *)pathForID:(NSString *)ident {
    if (!ident.length) return nil;
    BOOL imported = [self isImportedID:ident];
    NSString *name = imported ? [ident substringFromIndex:kImportedPrefix.length] : ident;
    if (!name.length || [name containsString:@"/"] || [name hasPrefix:@"."]) return nil;
    NSString *dir = imported ? [self importedDirectory] : [self presetDirectory];
    NSString *p = [dir stringByAppendingPathComponent:name];
    return [[NSFileManager defaultManager] fileExistsAtPath:p] ? p : nil;
}

+ (NSArray<NSString *> *)imageFilesIn:(NSString *)dir newestFirst:(BOOL)newest {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSSet *ok = [NSSet setWithObjects:@"jpg", @"jpeg", @"png", @"heic", nil];
    NSMutableArray *files = [NSMutableArray array];
    for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[]) {
        if ([ok containsObject:f.pathExtension.lowercaseString]) [files addObject:f];
    }
    if (newest) {
        NSMutableDictionary *dates = [NSMutableDictionary dictionary];
        for (NSString *f in files) {
            dates[f] = [[fm attributesOfItemAtPath:[dir stringByAppendingPathComponent:f] error:nil] fileModificationDate] ?: [NSDate distantPast];
        }
        return [files sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [dates[b] compare:dates[a]]; }];
    }
    return [files sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

+ (NSArray<NSString *> *)availableIDs {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *f in [self imageFilesIn:[self importedDirectory] newestFirst:YES]) [out addObject:[kImportedPrefix stringByAppendingString:f]];
    [out addObjectsFromArray:[self imageFilesIn:[self presetDirectory] newestFirst:NO]];
    return out;
}

+ (NSString *)titleForID:(NSString *)ident { return ident.lastPathComponent.stringByDeletingPathExtension; }

// ---------------------------------------------------------------- selection
+ (NSString *)selectedIDForTarget:(PXTarget)target {
    NSUserDefaults *d = [self defaults];
    [d synchronize];
    NSString *ident = [d stringForKey:(target == PXTargetLock ? kLockKey : kHomeKey)];
    return [self pathForID:ident] ? ident : nil;
}

+ (void)setSelectedID:(NSString *)ident forTarget:(PXTarget)target {
    NSUserDefaults *d = [self defaults];
    NSString *key = (target == PXTargetLock ? kLockKey : kHomeKey);
    if (ident) [d setObject:ident forKey:key]; else [d removeObjectForKey:key];
    [d synchronize];
    PXLog(@"selection %@ = %@", target == PXTargetLock ? @"lock" : @"home", ident ?: @"(none)");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(PX_NOTIFY), NULL, NULL, YES);
}

// ---------------------------------------------------------------- decoding
+ (UIImage *)thumbnailFromSource:(CGImageSourceRef)src maxPixelSize:(CGFloat)maxPx {
    NSDictionary *opts = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceShouldCacheImmediately: @YES,   // decode now, not on first draw
        (id)kCGImageSourceThumbnailMaxPixelSize: @(maxPx)
    };
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
    if (!cg) return nil;
    UIImage *img = [UIImage imageWithCGImage:cg scale:1 orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    return img;
}

// Longest side so that the image ends up `height` px tall, never above 8192 px wide.
+ (CGFloat)maxPixelSizeForSource:(CGImageSourceRef)src targetHeight:(CGFloat)height {
    NSDictionary *props = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
    CGFloat w = [props[(id)kCGImagePropertyPixelWidth] doubleValue];
    CGFloat h = [props[(id)kCGImagePropertyPixelHeight] doubleValue];
    if ([props[(id)kCGImagePropertyOrientation] integerValue] >= 5) { CGFloat t = w; w = h; h = t; }
    if (w <= 0 || h <= 0) return 0;
    return MIN(MAX(w, h) * MIN(1.0, height / h), 8192);
}

+ (UIImage *)decodedImageForID:(NSString *)ident maxHeightPixels:(CGFloat)height {
    NSString *path = [self pathForID:ident];
    if (!path) return nil;
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!src) return nil;
    CGFloat maxPx = [self maxPixelSizeForSource:src targetHeight:height];
    UIImage *img = maxPx > 0 ? [self thumbnailFromSource:src maxPixelSize:maxPx] : nil;
    CFRelease(src);
    return img;
}

+ (NSCache *)cacheNamed:(NSString *)n limit:(NSUInteger)limit {
    static NSMutableDictionary *caches; static dispatch_once_t once;
    dispatch_once(&once, ^{ caches = [NSMutableDictionary dictionary]; });
    @synchronized (caches) {
        NSCache *c = caches[n];
        if (!c) { c = [NSCache new]; c.countLimit = limit; caches[n] = c; }
        return c;
    }
}

+ (UIImage *)previewImageForID:(NSString *)ident {
    NSCache *c = [self cacheNamed:@"preview" limit:2];
    UIImage *img = [c objectForKey:ident];
    if (!img) {
        img = [self decodedImageForID:ident maxHeightPixels:UIScreen.mainScreen.nativeBounds.size.height];
        if (img) [c setObject:img forKey:ident];
    }
    return img;
}

+ (UIImage *)thumbnailForID:(NSString *)ident {
    NSCache *c = [self cacheNamed:@"thumb" limit:24];
    UIImage *img = [c objectForKey:ident];
    if (!img) {
        NSString *path = [self pathForID:ident];
        CGImageSourceRef src = path ? CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL) : NULL;
        if (src) { img = [self thumbnailFromSource:src maxPixelSize:700]; CFRelease(src); }
        if (img) [c setObject:img forKey:ident];
    }
    return img;
}

// ---------------------------------------------------------------- import / delete
+ (NSError *)errorWithText:(NSString *)t { return [NSError errorWithDomain:@"PanoramaX" code:1 userInfo:@{NSLocalizedDescriptionKey: t}]; }

// Re-encodes the photo as a screen-height JPEG (orientation baked in, max 8192 px wide) so it loads fast
// and takes little space, whatever the original was (HEIC, 40 MP panorama, ...).
+ (NSString *)importImageAtURL:(NSURL *)url suggestedName:(NSString *)name error:(NSError **)error {
    @synchronized (self) {
        [self prepareDirectories];
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (!src) { if (error) *error = [self errorWithText:@"That file isn't a readable image."]; return nil; }
        CGFloat maxPx = [self maxPixelSizeForSource:src targetHeight:UIScreen.mainScreen.nativeBounds.size.height];
        UIImage *img = maxPx > 0 ? [self thumbnailFromSource:src maxPixelSize:maxPx] : nil;
        CFRelease(src);
        if (!img) { if (error) *error = [self errorWithText:@"Couldn't decode the image."]; return nil; }

        NSMutableString *base = [(name.length ? name.stringByDeletingPathExtension : @"Panorama") mutableCopy];
        for (NSString *bad in @[@"/", @":", @"\\", @"."]) [base replaceOccurrencesOfString:bad withString:@"" options:0 range:NSMakeRange(0, base.length)];
        NSString *clean = [base stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!clean.length) clean = @"Panorama";
        if (clean.length > 40) clean = [clean substringToIndex:40];

        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [self importedDirectory], *file = [clean stringByAppendingString:@".jpg"];
        for (int i = 2; [fm fileExistsAtPath:[dir stringByAppendingPathComponent:file]]; i++) {
            file = [NSString stringWithFormat:@"%@ %d.jpg", clean, i];
        }
        NSString *dest = [dir stringByAppendingPathComponent:file];
        CGImageDestinationRef dst = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:dest], CFSTR("public.jpeg"), 1, NULL);
        if (!dst) { if (error) *error = [self errorWithText:@"Couldn't write to the PanoramaX folder."]; PXLog(@"import: cannot create %@", dest); return nil; }
        CGImageDestinationAddImage(dst, img.CGImage, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality: @0.9});
        BOOL ok = CGImageDestinationFinalize(dst);
        CFRelease(dst);
        if (!ok) { if (error) *error = [self errorWithText:@"Couldn't save the image."]; PXLog(@"import: finalize failed for %@", dest); return nil; }
        PXLog(@"imported %@ (%dx%d)", file, (int)img.size.width, (int)img.size.height);
        return [kImportedPrefix stringByAppendingString:file];
    }
}

+ (BOOL)deleteImportedID:(NSString *)ident {
    if (![self isImportedID:ident]) return NO;
    NSString *path = [self pathForID:ident];
    if (!path) return NO;
    // If it's currently a wallpaper, clear that first so SpringBoard lets go of it.
    for (NSNumber *t in @[@(PXTargetLock), @(PXTargetHome)]) {
        NSString *key = t.integerValue == PXTargetLock ? kLockKey : kHomeKey;
        if ([[[self defaults] stringForKey:key] isEqualToString:ident]) [self setSelectedID:nil forTarget:(PXTarget)t.integerValue];
    }
    BOOL ok = [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    [[self cacheNamed:@"thumb" limit:24] removeObjectForKey:ident];
    [[self cacheNamed:@"preview" limit:2] removeObjectForKey:ident];
    PXLog(@"deleted %@ ok=%d", ident, ok);
    return ok;
}

@end

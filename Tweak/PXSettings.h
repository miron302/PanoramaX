#import <Foundation/Foundation.h>

// Experiment switches shared by the tweak and the Settings tab.
@interface PXSettings : NSObject
+ (void)reload;                       // re-read from disk (call after the Settings tab changes something)
+ (BOOL)boolFor:(NSString *)key;
+ (NSInteger)intFor:(NSString *)key;
+ (double)doubleFor:(NSString *)key;
+ (NSArray<NSString *> *)optionKeys;
@end

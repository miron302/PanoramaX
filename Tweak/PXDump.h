#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
// Writes this process's whole view hierarchy to hierarchy-<process>-<n>.txt (next to the log).
void PXDumpNow(NSString *reason);
// Also dumps on: notifyutil -p com.miron302.panoramax/dump
void PXDumpInstallObserver(void);
#ifdef __cplusplus
}
#endif

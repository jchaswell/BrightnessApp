#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import "CPrivateDisplay.h"

// macOS has no public way to read Night Shift. This is the layout that
// -[CBBlueLightClient getBlueLightStatus:] fills in, as used by the `nightlight` tool.
typedef struct {
    BOOL active;
    BOOL enabled;
    BOOL sunSchedulePermitted;
    int mode;  // 0 off, 1 sunset to sunrise, 2 custom times
    int schedule[4];
    unsigned long long disableFlags;
    BOOL available;
} BlueLightStatus;

@protocol BlueLightClient
- (BOOL)getBlueLightStatus:(void *)status;
- (void)setStatusNotificationBlock:(void (^)(void *status))block;
@end

static id Client(void) {
    static id client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW);
        client = [[NSClassFromString(@"CBBlueLightClient") alloc] init];
    });
    return client;
}

NightShiftState NightShiftRead(void) {
    id client = Client();
    // Extra room, in case a newer macOS writes a longer status.
    union { BlueLightStatus status; char bytes[256]; } result = {0};
    if (![client respondsToSelector:@selector(getBlueLightStatus:)] ||
        ![(id<BlueLightClient>)client getBlueLightStatus:&result]) {
        return (NightShiftState){false, false, false};
    }
    return (NightShiftState){true, result.status.enabled, result.status.mode != 0};
}

void NightShiftObserve(void (^handler)(void)) {
    id client = Client();
    if ([client respondsToSelector:@selector(setStatusNotificationBlock:)]) {
        [(id<BlueLightClient>)client setStatusNotificationBlock:^(void *status) { handler(); }];
    }
}

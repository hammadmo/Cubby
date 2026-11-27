#import "MenuBarShim.h"
#import <dlfcn.h>
#import <objc/message.h>

static NSString *const CBFrameworkPath = @"/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore";
static NSString *const CBConfigurationClass = @"MBAssessmentModeConfiguration";
static NSString *const CBAssertionClass = @"MBAssessmentModeAssertion";

static NSError *CBError(NSString *reason) {
    return [NSError errorWithDomain:@"CubbyVisibility" code:1 userInfo:@{NSLocalizedDescriptionKey: reason}];
}

BOOL CBVisibilityIsAvailable(void) {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!dlopen(CBFrameworkPath.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL)) return;
        Class configuration = NSClassFromString(CBConfigurationClass);
        Class assertion = NSClassFromString(CBAssertionClass);
        available = configuration && assertion
            && [configuration instancesRespondToSelector:@selector(initWithAllowedSystemItems:allowedBundleIdentifiers:)]
            && [assertion instancesRespondToSelector:@selector(activateWithConfiguration:completionHandler:)]
            && [assertion instancesRespondToSelector:@selector(invalidate)];
    });
    return available;
}

void CBVisibilityActivate(NSArray<NSString *> *allowedBundleIdentifiers,
                          void (^completion)(id _Nullable, NSError * _Nullable)) {
    void (^finish)(id, NSError *) = ^(id assertion, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(assertion, error); });
    };
    if (!CBVisibilityIsAvailable()) {
        finish(nil, CBError(@"MenuBarClientCore is unavailable on this version of macOS."));
        return;
    }
    // System item ids to keep. Unknown ids are ignored (Hidden Bar checked 0-63 on 27.0).
    NSMutableArray<NSNumber *> *systemItems = [NSMutableArray arrayWithCapacity:64];
    for (int i = 0; i < 64; i++) [systemItems addObject:@(i)];
    @try {
        // Both lists must be NSArrays: the framework indexes into them.
        id configuration = ((id (*)(id, SEL, NSArray *, NSArray *))objc_msgSend)(
            [NSClassFromString(CBConfigurationClass) alloc],
            @selector(initWithAllowedSystemItems:allowedBundleIdentifiers:),
            [systemItems copy], [allowedBundleIdentifiers copy]);
        id assertion = [[NSClassFromString(CBAssertionClass) alloc] init];
        if (!configuration || !assertion) {
            finish(nil, CBError(@"Unable to create the visibility configuration."));
            return;
        }
        ((void (*)(id, SEL, id, void (^)(NSError *)))objc_msgSend)(
            assertion, @selector(activateWithConfiguration:completionHandler:), configuration, ^(NSError *error) {
                finish(error ? nil : assertion, error);
            });
    } @catch (NSException *exception) {
        finish(nil, CBError([NSString stringWithFormat:@"%@: %@", exception.name, exception.reason]));
    }
}

void CBVisibilityInvalidate(id assertion) {
    @try {
        if ([assertion respondsToSelector:@selector(invalidate)]) {
            ((void (*)(id, SEL))objc_msgSend)(assertion, @selector(invalidate));
        }
    } @catch (NSException *exception) {
        NSLog(@"Cubby: invalidate raised %@: %@", exception.name, exception.reason);
    }
}

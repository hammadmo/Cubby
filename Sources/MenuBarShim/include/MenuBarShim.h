// The only boundary to macOS 27's private MenuBarClientCore framework.
// Objective-C so that an exception from a changed private API is caught
// instead of crashing Cubby. See docs/research/menu-bar-hiding.md.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Whether the framework, both classes, and every selector used below resolve.
BOOL CBVisibilityIsAvailable(void);

/// Keeps only the given apps (plus macOS's own items) visible; macOS hides
/// every other app's icons. The completion runs on the main queue with the
/// assertion to hold, or an error. Hiding lasts until the assertion is
/// invalidated or this process exits.
void CBVisibilityActivate(NSArray<NSString *> *allowedBundleIdentifiers,
                          void (^completion)(id _Nullable assertion, NSError * _Nullable error));

void CBVisibilityInvalidate(id assertion);

NS_ASSUME_NONNULL_END

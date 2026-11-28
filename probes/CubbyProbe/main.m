// CubbyProbe: throwaway checks for docs/research/menu-bar-hiding.md.
// Usage: open -W ~/Applications/CubbyProbe.app --args <mode> <logPath> [arg]
//   info            availability, AX trust, own status item width, AX extras list
//   hide <secs>     allow only CubbyProbe for <secs>, list extras while hidden
//   lift <bundle>   hide all, then allow <bundle> temporarily and AXPress its item
//   watch <secs>    hide all, poll AX attributes of hidden items for changes
// Any hiding ends when this process exits.

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <Intents/Intents.h>

static NSString *gLogPath;
static CFAbsoluteTime gStart;

static void L(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *line = [NSString stringWithFormat:@"[%6.3f] %@\n", CFAbsoluteTimeGetCurrent() - gStart, s];
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
    if (!h) { [@"" writeToFile:gLogPath atomically:NO encoding:NSUTF8StringEncoding error:nil]; h = [NSFileHandle fileHandleForWritingAtPath:gLogPath]; }
    [h seekToEndOfFile]; [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [h closeFile];
}

// MARK: MenuBarClientCore

static BOOL MBAvailable(void) {
    if (!dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW | RTLD_LOCAL)) {
        L(@"dlopen failed: %s", dlerror()); return NO;
    }
    Class c = NSClassFromString(@"MBAssessmentModeConfiguration");
    Class a = NSClassFromString(@"MBAssessmentModeAssertion");
    BOOL ok = c && a
        && [c instancesRespondToSelector:@selector(initWithAllowedSystemItems:allowedBundleIdentifiers:)]
        && [a instancesRespondToSelector:@selector(activateWithConfiguration:completionHandler:)]
        && [a instancesRespondToSelector:@selector(invalidate)];
    L(@"MenuBarClientCore classes: config=%@ assertion=%@ selectors ok=%d", c, a, ok);
    return ok;
}

static void MBActivate(NSArray<NSString *> *bundles, void (^done)(id assertion, NSError *error)) {
    NSMutableArray *sys = [NSMutableArray array];
    for (int i = 0; i < 64; i++) [sys addObject:@(i)];
    @try {
        id cfg = ((id (*)(id, SEL, NSArray *, NSArray *))objc_msgSend)(
            [NSClassFromString(@"MBAssessmentModeConfiguration") alloc],
            @selector(initWithAllowedSystemItems:allowedBundleIdentifiers:), sys, bundles);
        id asrt = [[NSClassFromString(@"MBAssessmentModeAssertion") alloc] init];
        CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
        ((void (*)(id, SEL, id, void (^)(NSError *)))objc_msgSend)(asrt, @selector(activateWithConfiguration:completionHandler:), cfg, ^(NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{
                L(@"activate(%@) -> %@ in %.0f ms", bundles, e ?: @"ok", (CFAbsoluteTimeGetCurrent() - t0) * 1000);
                done(e ? nil : asrt, e);
            });
        });
    } @catch (NSException *x) {
        L(@"activate raised %@: %@", x.name, x.reason); done(nil, nil);
    }
}

static void MBInvalidate(id asrt) {
    if (asrt) { ((void (*)(id, SEL))objc_msgSend)(asrt, @selector(invalidate)); L(@"invalidated"); }
}

// MARK: Accessibility

static id AXAttr(AXUIElementRef el, CFStringRef name) {
    CFTypeRef v = NULL;
    if (AXUIElementCopyAttributeValue(el, name, &v) != kAXErrorSuccess || !v) return nil;
    return CFBridgingRelease(v);
}

static NSRect AXFrame(AXUIElementRef el) {
    NSRect r = NSZeroRect;
    id pos = AXAttr(el, kAXPositionAttribute), size = AXAttr(el, kAXSizeAttribute);
    if (pos) AXValueGetValue((__bridge AXValueRef)pos, kAXValueTypeCGPoint, &r.origin);
    if (size) AXValueGetValue((__bridge AXValueRef)size, kAXValueTypeCGSize, &r.size);
    return r;
}

typedef struct { NSString *bundle; NSString *label; NSRect frame; } Extra;

// Every menu bar extra of every running app, via AXExtrasMenuBar.
static NSArray<NSDictionary *> *ListExtras(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        AXUIElementRef ax = AXUIElementCreateApplication(app.processIdentifier);
        AXUIElementSetMessagingTimeout(ax, 0.25);
        id bar = AXAttr(ax, (CFStringRef)@"AXExtrasMenuBar");
        if (bar) {
            NSArray *kids = AXAttr((__bridge AXUIElementRef)bar, kAXChildrenAttribute);
            for (id kid in kids) {
                AXUIElementRef k = (__bridge AXUIElementRef)kid;
                NSString *label = AXAttr(k, kAXTitleAttribute);
                if (!label.length) label = AXAttr(k, kAXDescriptionAttribute);
                if (!label.length) label = AXAttr(k, (CFStringRef)@"AXIdentifier");
                [out addObject:@{@"bundle": app.bundleIdentifier ?: @"?", @"label": label ?: @"",
                                 @"frame": [NSValue valueWithRect:AXFrame(k)], @"el": kid}];
            }
        }
        CFRelease(ax);
    }
    return out;
}

static void LogExtras(NSString *when) {
    NSArray *xs = ListExtras();
    L(@"--- extras %@: %lu items", when, (unsigned long)xs.count);
    for (NSDictionary *x in xs) L(@"  %@ | %@ | %@", x[@"bundle"], x[@"label"], NSStringFromRect([x[@"frame"] rectValue]));
}

static NSDictionary *Snapshot(AXUIElementRef el) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *n in @[@"AXTitle", @"AXDescription", @"AXValue", @"AXHelp", @"AXEnabled", @"AXSelected"]) {
        id v = AXAttr(el, (__bridge CFStringRef)n);
        if (v) d[n] = [v description];
    }
    return d;
}

// MARK: App

@interface Probe : NSObject <NSApplicationDelegate>
@property NSStatusItem *item;
@property id assertion;
@end

@implementation Probe
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSArray *args = NSProcessInfo.processInfo.arguments;
    NSString *mode = args.count > 1 ? args[1] : @"info";
    gLogPath = args.count > 2 ? args[2] : [NSHomeDirectory() stringByAppendingPathComponent:@"CubbyProbe.log"];
    NSString *arg = args.count > 3 ? args[3] : nil;
    L(@"==== mode=%@ arg=%@ bundle=%@ path=%@ macOS=%@", mode, arg, NSBundle.mainBundle.bundleIdentifier,
      NSBundle.mainBundle.bundlePath, NSProcessInfo.processInfo.operatingSystemVersionString);

    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.title = @"Cb";
    BOOL trusted = AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge id)kAXTrustedCheckOptionPrompt: @YES});
    L(@"AX trusted=%d", trusted);
    L(@"NSStatusItemSpacing=%@ SelectionPadding=%@",
      [NSUserDefaults.standardUserDefaults objectForKey:@"NSStatusItemSpacing"],
      [NSUserDefaults.standardUserDefaults objectForKey:@"NSStatusItemSelectionPadding"]);
    BOOL avail = MBAvailable();

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        L(@"own status item window frame=%@", NSStringFromRect(self.item.button.window.frame));
        if ([mode isEqual:@"info"]) { LogExtras(@"now"); [self quitAfter:0.2]; }
        else if (!avail) { L(@"framework unavailable; stopping"); [self quitAfter:0.2]; }
        else if ([mode isEqual:@"hide"]) [self hide:arg ? arg.doubleValue : 6];
        else if ([mode isEqual:@"lift"]) [self lift:arg];
        else if ([mode isEqual:@"watch"]) [self watch:arg ? arg.doubleValue : 60];
        else if ([mode isEqual:@"except"]) [self except:arg];
        else if ([mode isEqual:@"attrs"]) [self attrs:arg];
        else if ([mode isEqual:@"focus"]) [self focus:arg ? arg.doubleValue : 40];
        else if ([mode isEqual:@"ownid"]) [self ownID];
        else if ([mode isEqual:@"highlight"]) [self highlight:arg];
    });
}

- (NSString *)me { return NSBundle.mainBundle.bundleIdentifier; }

- (void)quitAfter:(double)s {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MBInvalidate(self.assertion); self.assertion = nil;
        L(@"==== done"); [NSApp terminate:nil];
    });
}

- (void)hide:(double)secs {
    LogExtras(@"before hide");
    MBActivate(@[self.me], ^(id a, NSError *e) {
        self.assertion = a;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            LogExtras(@"while hidden");
            L(@"own status item window frame while hidden=%@ visible=%d", NSStringFromRect(self.item.button.window.frame), self.item.button.window.isVisible);
        });
        [self quitAfter:secs];
    });
}

- (void)lift:(NSString *)bundle {
    MBActivate(@[self.me], ^(id a, NSError *e) {
        self.assertion = a;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            NSDictionary *target = nil;
            for (NSDictionary *x in ListExtras()) if ([x[@"bundle"] isEqual:bundle]) { target = x; break; }
            L(@"hidden frame of %@: %@", bundle, target ? NSStringFromRect([target[@"frame"] rectValue]) : @"no AX extra");
            id old = self.assertion;
            MBActivate(@[self.me, bundle], ^(id a2, NSError *e2) {
                self.assertion = a2; MBInvalidate(old);
                CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
                NSRect before = target ? [target[@"frame"] rectValue] : NSZeroRect;
                __block int polls = 0;
                __block void (^poll)(void);
                __block void (^pollRef)(void);
                poll = ^{
                    NSDictionary *now = nil;
                    for (NSDictionary *x in ListExtras()) if ([x[@"bundle"] isEqual:bundle]) { now = x; break; }
                    NSRect f = now ? [now[@"frame"] rectValue] : NSZeroRect;
                    BOOL moved = !NSEqualRects(f, before);
                    if ((moved || ++polls > 40) && now) {
                        L(@"after lift: frame=%@ changed=%d after %.0f ms (%d polls)", NSStringFromRect(f), moved, (CFAbsoluteTimeGetCurrent() - t0) * 1000, polls);
                        AXError err = AXUIElementPerformAction((__bridge AXUIElementRef)now[@"el"], kAXPressAction);
                        L(@"AXPress -> %d (0 = success)", err);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                            AXUIElementPerformAction((__bridge AXUIElementRef)now[@"el"], kAXCancelAction);
                            [self quitAfter:0.5];
                        });
                        pollRef = nil;
                    } else if (!now && polls > 40) {
                        L(@"no AX extra for %@", bundle); [self quitAfter:0.2]; pollRef = nil;
                    } else {
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_MSEC), dispatch_get_main_queue(), pollRef);
                    }
                };
                pollRef = poll;
                poll();
            });
        });
    });
}

// S-036: what INFocusStatusCenter tells a third-party app about Focus.
- (void)focus:(double)secs {
    INFocusStatusCenter *center = INFocusStatusCenter.defaultCenter;
    L(@"authorization before: %ld", (long)center.authorizationStatus);
    [center requestAuthorizationWithCompletionHandler:^(INFocusStatusAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            L(@"authorization after request: %ld (3 = authorized)", (long)status);
            __block NSNumber *last = nil;
            [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
                NSNumber *now = center.focusStatus.isFocused;
                if (![now isEqual:last]) L(@"isFocused = %@", now ?: @"nil");
                last = now;
            }];
            [self quitAfter:secs];
        });
    }];
}

// Probe 7: every AX attribute of an app's first menu bar icon.
- (void)attrs:(NSString *)bundle {
    for (NSDictionary *x in ListExtras()) {
        if (![x[@"bundle"] isEqual:bundle]) continue;
        AXUIElementRef el = (__bridge AXUIElementRef)x[@"el"];
        CFArrayRef names = NULL;
        AXUIElementCopyAttributeNames(el, &names);
        for (NSString *n in (__bridge NSArray *)names) {
            id v = AXAttr(el, (__bridge CFStringRef)n);
            NSString *d = [[v description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            L(@"  %@ = %@", n, d.length > 160 ? [d substringToIndex:160] : d);
        }
        if (names) CFRelease(names);
        CFArrayRef actions = NULL;
        AXUIElementCopyActionNames(el, &actions);
        L(@"  actions = %@", actions ? [(__bridge NSArray *)actions componentsJoinedByString:@","] : @"-");
        if (actions) CFRelease(actions);
        break;
    }
    [self quitAfter:0.2];
}

// Probe 7: the ivars of our own NSStatusItem, to learn how items are identified.
- (void)ownID {
    for (Class c = [self.item class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivars = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            NSString *value = @"";
            if (type && type[0] == '@') {
                id v = object_getIvar(self.item, ivars[i]);
                value = [[[v description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "] copy];
                if (value.length > 140) value = [value substringToIndex:140];
            }
            L(@"  %@.%s (%s) = %@", NSStringFromClass(c), ivar_getName(ivars[i]), type ?: "?", value);
        }
        free(ivars);
    }
    [self quitAfter:0.2];
}

// Probe 7: ask MBMenuBarItemManager to highlight an item by ID (harmless if it works).
- (void)highlight:(NSString *)itemID {
    if ([itemID isEqual:@"own"]) {
        Ivar ivar = class_getInstanceVariable(NSClassFromString(@"NSSceneStatusItem"), "_sceneIdentifier");
        itemID = ivar ? object_getIvar(self.item, ivar) : @"?";
        L(@"own scene id = %@", itemID);
    }
    Class cls = NSClassFromString(@"MBMenuBarItemManager");
    id manager = [[cls alloc] init];
    L(@"manager=%@", manager);
    @try {
        ((void (*)(id, SEL, id, BOOL, void (^)(NSError *)))objc_msgSend)(manager, @selector(setItemWithID:isHighlighted:completionHandler:), itemID, YES, ^(NSError *e) {
            L(@"highlight(%@, YES) -> %@", itemID, e ?: @"ok");
        });
    } @catch (NSException *x) { L(@"raised %@: %@", x.name, x.reason); }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        @try {
            ((void (*)(id, SEL, id, BOOL, void (^)(NSError *)))objc_msgSend)(manager, @selector(setItemWithID:isHighlighted:completionHandler:), itemID, NO, ^(NSError *e) {
                L(@"highlight(%@, NO) -> %@", itemID, e ?: @"ok");
            });
        } @catch (NSException *x) { L(@"raised %@: %@", x.name, x.reason); }
        [self quitAfter:1.5];
    });
}

// Allow every running app except a comma-separated list, for 6 seconds.
- (void)except:(NSString *)list {
    NSSet *blocked = [NSSet setWithArray:[list componentsSeparatedByString:@","]];
    NSMutableOrderedSet *allowed = [NSMutableOrderedSet orderedSetWithObject:self.me];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.bundleIdentifier && ![blocked containsObject:app.bundleIdentifier]) [allowed addObject:app.bundleIdentifier];
    }
    L(@"allowing %lu bundles, blocking %@", (unsigned long)allowed.count, blocked);
    MBActivate(allowed.array, ^(id a, NSError *e) {
        self.assertion = a;
        [self quitAfter:6];
    });
}

- (void)watch:(double)secs {
    MBActivate(@[self.me], ^(id a, NSError *e) {
        self.assertion = a;
        NSMutableDictionary *last = [NSMutableDictionary dictionary];
        __block int ticks = 0;
        NSTimer *t = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *tm) {
            NSMutableDictionary *seen = [NSMutableDictionary dictionary];
            for (NSDictionary *x in ListExtras()) {
                // Key by bundle and position within the bundle: labels change.
                int idx = [seen[x[@"bundle"]] intValue]; seen[x[@"bundle"]] = @(idx + 1);
                NSString *key = [NSString stringWithFormat:@"%@#%d", x[@"bundle"], idx];
                NSDictionary *s = Snapshot((__bridge AXUIElementRef)x[@"el"]);
                if (last[key] && ![last[key] isEqual:s]) L(@"CHANGED %@: %@ -> %@", key, last[key], s);
                last[key] = s;
            }
            if (++ticks == 1) L(@"watching %lu hidden/visible items", (unsigned long)last.count);
        }];
        (void)t;
        [self quitAfter:secs];
    });
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        gStart = CFAbsoluteTimeGetCurrent();
        NSApplication *app = NSApplication.sharedApplication;
        Probe *p = [Probe new];
        app.delegate = p;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}

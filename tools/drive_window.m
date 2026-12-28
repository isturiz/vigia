// Drives the real window from inside, to check what no headless test sees: the menu bar,
// the right button, the titlebar, how the system looks and where the window was.
// `drive-window.sh` loads it in the app; the app knows nothing about it.
//
// A plan is steps separated by `;`, one every half second:
//   menus               print the menu bar
//   menu:Run Now        choose an item, by its title
//   cmd:5:23            ⌘ and a key, with its key code
//   key:j:38            a key
//   click:X:Y  right:X:Y  move:X:Y  down:X:Y  drag:X:Y  up:X:Y
//   look:light          what the system looks like, light or dark
//   frame:W:H           resize the window
//   shot:NAME           save what is drawn as NAME.png
//   wait  quit
#import <AppKit/AppKit.h>
#include <dlfcn.h>

@interface NSView (Drive)
- (uint64_t)shellHandle;
@end

static NSString *folder;

static NSWindow *app_window(void) {
    for (NSWindow *w in NSApp.windows)
        if (w.styleMask & NSWindowStyleMaskTitled) return w;
    return nil;
}

static void shot(NSString *name) {
    uint64_t (*save)(uint64_t, const uint8_t *, uint64_t) = dlsym(RTLD_DEFAULT, "blood_ui_screenshot");
    uint64_t host = 0;
    for (NSView *v in app_window().contentView.subviews)
        if ([v respondsToSelector:@selector(shellHandle)]) host = v.shellHandle;
    const char *path = [folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]].fileSystemRepresentation;
    BOOL saved = save && host && save(host, (const uint8_t *)path, strlen(path)) == 1;
    fprintf(stderr, "%s %s, “%s” at %s\n", saved ? "saved" : "could not save", path, app_window().title.UTF8String, NSStringFromRect(app_window().frame).UTF8String);
}

static void menus(void) {
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        NSMutableArray *titles = [NSMutableArray array];
        for (NSMenuItem *item in top.submenu.itemArray)
            if (!item.separatorItem) [titles addObject:item.title];
        fprintf(stderr, "%s: %s\n", top.submenu.title.UTF8String, [titles componentsJoinedByString:@", "].UTF8String);
    }
}

static void choose(NSString *title) {
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        NSInteger at = [top.submenu indexOfItemWithTitle:title];
        if (at >= 0) return [top.submenu performActionForItemAtIndex:at];
    }
    fprintf(stderr, "no menu has “%s”\n", title.UTF8String);
}

static void mouse(NSEventType type, NSArray<NSString *> *step) {
    NSWindow *w = app_window();
    NSPoint at = NSMakePoint(step[1].doubleValue, w.contentView.frame.size.height - step[2].doubleValue);
    [NSApp postEvent:[NSEvent mouseEventWithType:type location:at modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime
                                    windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1] atStart:NO];
}

static void key(NSArray<NSString *> *step, NSEventModifierFlags held) {
    for (int up = 0; up < 2; up++)
        [NSApp postEvent:[NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:held
                                         timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:app_window().windowNumber context:nil
                                        characters:step[1] charactersIgnoringModifiers:step[1] isARepeat:NO
                                           keyCode:(unsigned short)step[2].intValue] atStart:NO];
}

static void take(NSArray<NSString *> *step) {
    NSString *what = step[0];
    NSDictionary *buttons = @{ @"right": @(NSEventTypeRightMouseDown), @"move": @(NSEventTypeMouseMoved), @"down": @(NSEventTypeLeftMouseDown),
                               @"drag": @(NSEventTypeLeftMouseDragged), @"up": @(NSEventTypeLeftMouseUp) };
    if (buttons[what]) mouse([buttons[what] unsignedIntegerValue], step);
    else if ([what isEqual:@"click"]) { mouse(NSEventTypeLeftMouseDown, step); mouse(NSEventTypeLeftMouseUp, step); }
    else if ([what isEqual:@"key"]) key(step, 0);
    else if ([what isEqual:@"cmd"]) key(step, NSEventModifierFlagCommand);
    else if ([what isEqual:@"menus"]) menus();
    else if ([what isEqual:@"menu"]) choose(step[1]);
    else if ([what isEqual:@"shot"]) shot(step[1]);
    else if ([what isEqual:@"look"]) NSApp.appearance = [NSAppearance appearanceNamed:[step[1] isEqual:@"light"] ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
    else if ([what isEqual:@"frame"]) [app_window() setFrame:NSMakeRect(120, 120, step[1].doubleValue, step[2].doubleValue) display:YES];
    else if ([what isEqual:@"quit"]) [NSApp terminate:nil];
}

__attribute__((constructor)) static void start(void) {
    NSDictionary *env = NSProcessInfo.processInfo.environment;
    folder = env[@"DRIVE_OUT"];
    if (!env[@"DRIVE_PLAN"]) return;
    unsetenv("DYLD_INSERT_LIBRARIES");
    double at = 1.5;
    for (NSString *step in [env[@"DRIVE_PLAN"] componentsSeparatedByString:@";"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(at * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ take([step componentsSeparatedByString:@":"]); });
        at += 0.5;
    }
}

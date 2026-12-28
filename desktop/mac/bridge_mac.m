#import <AppKit/AppKit.h>
#include <fcntl.h>
#include <objc/runtime.h>
#include <stdatomic.h>
#include <unistd.h>

#include "bridge_mac.h"

static _Atomic int g_wake = -1;
static int g_read = -1;
static NSMutableArray<NSNumber *> *g_commands;
static NSMutableArray<NSMenuItem *> *g_added;
static NSEvent *g_pressed;

static NSString *text(const uint8_t *bytes, uint64_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] ?: @"";
}

void vigia_mac_wake(void) {
    int fd = atomic_load(&g_wake);
    uint8_t one = 1;
    // A full pipe is readable already.
    if (fd >= 0) (void)write(fd, &one, 1);
}

void vigia_mac_drain(void) {
    uint8_t rest[64];
    while (g_read >= 0 && read(g_read, rest, sizeof rest) > 0) {}
}

@interface VigiaListener : NSObject
- (void)choose:(NSMenuItem *)item;
@end

@implementation VigiaListener
- (void)choose:(NSMenuItem *)item {
    [g_commands addObject:@(item.tag)];
    vigia_mac_wake();
}
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    vigia_mac_wake();
}
@end

static VigiaListener *g_listener;

// `ui` hears the left button only. The right one arrives as what it means on a Mac: a click
// with the control key.
static NSEvent *as_control_click(NSEvent *e) {
    NSView *view = [e.window.contentView hitTest:[e.window.contentView.superview convertPoint:e.locationInWindow fromView:nil]];
    if (!view) return e;
    NSEventModifierFlags flags = e.modifierFlags | NSEventModifierFlagControl;
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:e.locationInWindow modifierFlags:flags
                                      timestamp:e.timestamp windowNumber:e.windowNumber context:nil
                                    eventNumber:e.eventNumber clickCount:1 pressure:1];
    NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:e.locationInWindow modifierFlags:flags
                                    timestamp:e.timestamp windowNumber:e.windowNumber context:nil
                                  eventNumber:e.eventNumber clickCount:1 pressure:0];
    if (!down || !up) return e;
    [view mouseDown:down];
    [NSApp postEvent:up atStart:NO];
    return nil;
}

// AppKit keeps the presses on the titlebar to move the window, even over what `ui` draws
// there. Its view takes them all, and what is empty asks for the drag.
static BOOL never_moves(id self, SEL _cmd) { return NO; }

// `ui` also passes every press on to what contains its view, and from there it would reach
// the titlebar, which moves the window whatever was pressed. It ends here.
@interface VigiaPaper : NSView
@end
@implementation VigiaPaper
- (void)mouseDown:(NSEvent *)e {}
@end

int32_t vigia_mac_start(void) {
    if (g_read >= 0) return g_read;
    int fds[2];
    if (pipe(fds) != 0) return -1;
    for (int i = 0; i < 2; i++) {
        (void)fcntl(fds[i], F_SETFL, O_NONBLOCK);
        (void)fcntl(fds[i], F_SETFD, FD_CLOEXEC);
    }
    g_read = fds[0];
    atomic_store(&g_wake, fds[1]);
    g_commands = [NSMutableArray array];
    g_added = [NSMutableArray array];
    g_listener = [VigiaListener new];
    [NSApplication sharedApplication];
    [NSApp addObserver:g_listener forKeyPath:@"effectiveAppearance" options:0 context:NULL];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown handler:^NSEvent *(NSEvent *e) {
        return as_control_click(e);
    }];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *e) {
        g_pressed = e;
        return e;
    }];
    Class view = NSClassFromString(@"UiMetalView");
    if (view) class_replaceMethod(view, @selector(mouseDownCanMoveWindow), (IMP)never_moves, "c@:");
    return g_read;
}

// Asked by itself, a menu of AppKit answers ⌘C with an item of ⇧⌘C, and `ui` asks one by
// one. These answer the keys they show. Shift is let go on signs, which some keyboards
// write with it.
@interface VigiaMenu : NSMenu
@end
@implementation VigiaMenu
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    const NSEventModifierFlags all = NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl;
    NSString *typed = e.charactersIgnoringModifiers.lowercaseString;
    if (typed.length == 0) return NO;
    BOOL letter = [NSCharacterSet.letterCharacterSet characterIsMember:[typed characterAtIndex:0]];
    NSEventModifierFlags held = e.modifierFlags & all;
    if (!letter) held &= ~NSEventModifierFlagShift;
    [self update];
    for (NSInteger i = 0; i < self.numberOfItems; i++) {
        NSMenuItem *item = [self itemAtIndex:i];
        if (item.submenu || !item.enabled || ![item.keyEquivalent.lowercaseString isEqualToString:typed]) continue;
        NSEventModifierFlags wanted = item.keyEquivalentModifierMask & all;
        if (letter && ![item.keyEquivalent isEqualToString:typed]) wanted |= NSEventModifierFlagShift;
        if (wanted != held) continue;
        [self performActionForItemAtIndex:i];
        return YES;
    }
    return NO;
}
@end

// A menu by the title it had in English, whatever it says now.
static NSMenuItem *menu_named(NSString *title) {
    for (NSMenuItem *item in NSApp.mainMenu.itemArray) {
        NSString *name = [item.representedObject isKindOfClass:NSString.class] ? item.representedObject : item.submenu.title;
        if ([name isEqualToString:title]) return item;
    }
    return nil;
}

static NSMenuItem *menu_for(NSString *title) {
    NSMenu *bar = NSApp.mainMenu;
    if (title.length == 0) return bar.itemArray.firstObject;
    NSMenuItem *found = menu_named(title);
    if (found) return found;
    NSMenuItem *item = [NSMenuItem new];
    item.representedObject = title;
    item.submenu = [[VigiaMenu alloc] initWithTitle:title];
    NSMenuItem *window = menu_named(@"Window");
    // Help goes last, after Window.
    NSInteger at = window && ![title isEqualToString:@"Help"] ? [bar indexOfItem:window] : bar.numberOfItems;
    [bar insertItem:item atIndex:at];
    [g_added addObject:item];
    if ([title isEqualToString:@"Help"]) NSApp.helpMenu = item.submenu;
    return item;
}

void vigia_mac_menu_add(const uint8_t *menu, uint64_t menu_len, const uint8_t *title, uint64_t title_len,
                        uint32_t key, uint32_t mods, int32_t command) {
    if (!NSApp.mainMenu || !g_listener) return;
    NSString *name = text(menu, menu_len);
    NSMenu *sub = menu_for(name).submenu;
    if (object_getClass(sub) == NSMenu.class) object_setClass(sub, VigiaMenu.class);
    unichar c = (unichar)key;
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:text(title, title_len) action:@selector(choose:)
                                           keyEquivalent:key ? [NSString stringWithCharacters:&c length:1] : @""];
    item.keyEquivalentModifierMask = ((mods & 1) ? NSEventModifierFlagCommand : 0) | ((mods & 2) ? NSEventModifierFlagShift : 0) |
                                     ((mods & 4) ? NSEventModifierFlagOption : 0);
    item.target = g_listener;
    item.tag = command;
    // The app's own menu ends with hiding and quitting: settings go before them.
    if (name.length == 0) {
        [sub insertItem:item atIndex:0];
        NSMenuItem *line = [NSMenuItem separatorItem];
        [sub insertItem:line atIndex:1];
        [g_added addObject:line];
    } else {
        [sub addItem:item];
    }
    [g_added addObject:item];
}

void vigia_mac_menu_clear(void) {
    for (NSMenuItem *item in g_added) [item.menu removeItem:item];
    [g_added removeAllObjects];
}

static void name_in(NSMenu *menu, NSString *from, NSString *to) {
    for (NSMenuItem *item in menu.itemArray) {
        if ([g_added containsObject:item] && !item.submenu) continue;
        // The first name stays, to find it by whatever it is called later.
        if (!item.representedObject) item.representedObject = item.submenu ? item.submenu.title : item.title;
        if ([item.representedObject isEqual:from]) {
            item.title = to;
            item.submenu.title = to;
        }
        if (item.submenu) name_in(item.submenu, from, to);
    }
}

void vigia_mac_menu_name(const uint8_t *from, uint64_t from_len, const uint8_t *to, uint64_t to_len) {
    if (NSApp.mainMenu) name_in(NSApp.mainMenu, text(from, from_len), text(to, to_len));
}

int32_t vigia_mac_take_command(void) {
    if (g_commands.count == 0) return -1;
    int32_t command = g_commands.firstObject.intValue;
    [g_commands removeObjectAtIndex:0];
    return command;
}

int32_t vigia_mac_dark(void) {
    NSAppearanceName name = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
    return [name isEqualToString:NSAppearanceNameDarkAqua];
}

uint64_t vigia_mac_languages(uint8_t *out, uint64_t cap) {
    NSData *all = [[NSLocale.preferredLanguages componentsJoinedByString:@","] dataUsingEncoding:NSUTF8StringEncoding];
    if (out && cap) memcpy(out, all.bytes, MIN(all.length, cap));
    return all.length;
}

uint64_t vigia_mac_saved_size(const uint8_t *name, uint64_t name_len) {
    NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:[@"NSWindow Frame " stringByAppendingString:text(name, name_len)]];
    NSArray<NSString *> *parts = [saved componentsSeparatedByString:@" "];
    if (parts.count < 4) return 0;
    double w = parts[2].doubleValue, h = parts[3].doubleValue;
    return w >= 100 && w < 20000 && h >= 100 && h < 20000 ? ((uint64_t)w << 32 | (uint64_t)h) : 0;
}

static NSWindow *main_window(void) {
    for (NSWindow *window in NSApp.windows)
        if (window.styleMask & NSWindowStyleMaskTitled) return window;
    return nil;
}

int32_t vigia_mac_remember_frame(const uint8_t *name, uint64_t name_len) {
    NSWindow *window = main_window();
    if (!window) return 0;
    if (object_getClass(window.contentView) == NSView.class) object_setClass(window.contentView, VigiaPaper.class);
    [window setFrameUsingName:text(name, name_len)];
    (void)[window setFrameAutosaveName:text(name, name_len)];
    return 1;
}

void vigia_mac_titlebar(uint32_t clicks) {
    NSWindow *window = main_window();
    if (!window || !g_pressed) return;
    if (clicks == 2) {
        NSString *action = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleActionOnDoubleClick"];
        if ([action isEqualToString:@"Minimize"]) [window performMiniaturize:nil];
        else if (![action isEqualToString:@"None"]) [window performZoom:nil];
    } else if (NSEvent.pressedMouseButtons & 1) {
        [window performWindowDragWithEvent:g_pressed];
        // The drag keeps the release, which `ui` waits for.
        NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:g_pressed.locationInWindow modifierFlags:0
                                        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber context:nil
                                      eventNumber:g_pressed.eventNumber clickCount:1 pressure:0];
        if (up) [NSApp postEvent:up atStart:NO];
    }
}

void vigia_mac_front(void) {
    [NSApp activateIgnoringOtherApps:YES];
    [main_window() makeKeyAndOrderFront:nil];
}

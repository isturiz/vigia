// What the window needs of macOS that Blood's `ui` does not have: commands in the menu bar,
// the system's appearance and languages, the right button, and the frame between launches.
// Everything but `vigia_mac_wake` belongs to the main thread.
#ifndef VIGIA_BRIDGE_MAC_H
#define VIGIA_BRIDGE_MAC_H

#include <stdint.h>

// Starts listening to the system. Returns the descriptor that becomes readable when there is
// something to look at (a command, a change of appearance, a wake), or -1.
int32_t vigia_mac_start(void);
// Makes the descriptor readable. Any thread may call it.
void vigia_mac_wake(void);
// Empties the descriptor, before looking at what there is.
void vigia_mac_drain(void);

// The menu bar. `menu` is the English title of the one to add to ("" is the app's), which
// is created before Window when there is none. `mods`: 1 command, 2 shift, 4 option.
void vigia_mac_menu_add(const uint8_t *menu, uint64_t menu_len, const uint8_t *title, uint64_t title_len,
                        uint32_t key, uint32_t mods, int32_t command);
// Takes the added commands out again.
void vigia_mac_menu_clear(void);
// Calls whatever AppKit or `ui` named `from` something else.
void vigia_mac_menu_name(const uint8_t *from, uint64_t from_len, const uint8_t *to, uint64_t to_len);
// The oldest command chosen and not taken yet, or -1.
int32_t vigia_mac_take_command(void);

int32_t vigia_mac_dark(void);
// The preferred languages, best first, separated by commas. Returns their length, which may
// be more than what fit.
uint64_t vigia_mac_languages(uint8_t *out, uint64_t cap);

// The size of the frame saved under `name`, in points: width << 32 | height, or 0.
uint64_t vigia_mac_saved_size(const uint8_t *name, uint64_t name_len);
// Takes charge of the window: puts it where it was, remembers its frame from now on and
// keeps for `ui` the presses on its titlebar. False while there is no window.
int32_t vigia_mac_remember_frame(const uint8_t *name, uint64_t name_len);
void vigia_mac_front(void);
// The left button went down on an empty part of the titlebar: once drags the window, twice
// does what the user set up for it.
void vigia_mac_titlebar(uint32_t clicks);

#endif

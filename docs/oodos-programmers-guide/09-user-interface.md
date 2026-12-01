# 9 User interface (OOUI)

OOUI is the OO-1's toolkit for programs with windows: menus, dialogs, buttons, lists, scroll bars, sliders, text
fields and a file picker, the same in every program that uses it. A program describes its screen as a table of
widget records in its own memory. OOUI draws them on the video card's text layers, reads the keyboard and the mouse
from the program's OOLIB event area, and hands the program back one event a call. The program never draws a widget
itself.

This chapter is the reference: the calls, the records, the events, the errors, the themes and the `OOUI.BNK` file.
The design record, with the reasons and the options turned down, is [hw/ooui.md](../../hw/ooui.md).
[`oodos/include/ooui.inc`](../../oodos/include/ooui.inc) is the include a program assembles against, after
`oodos.inc` and `oolib.inc`.

**The current `UI_IFACE` is 3**: the version of OOUI's interface that `ooui.inc` describes and a program is built
for. `UI_IFACE` is an equate in `ooui.inc`; the same number is the interface version in `OOUI.BNK`'s header, and
after `ui_load` the program finds the loaded bank's in `UI_BANKIF` (below). Version 1 was OOUI as a banked library
(phase U3a); 2 split the picker's old flag in two, `UP_ADD` and `UP_STAY`; 3 is OODOS 1.0's interface audit: a
two-byte `UV_Y`, a 16-byte `UI_EV`, a `UISTATE` of 2,048 bytes, format 2 of `OOUI.BNK` with 1 to 4 blocks,
`UI_BANKIF`, and later banks and event areas taken
([hw/ooui.md, "The 1.0 interface audit"](../../hw/ooui.md#the-10-interface-audit-ui_iface-3)). A program may report
the version it got; it never refuses to run on a later one.

## What OOUI is

- **A text backend.** The screen is a grid of 80 columns and 30 rows of cells, as `ui_info` reports it, on the
  video card's two text layers: the widgets on one layer, menus, dialogs and overlay windows on the other, or all
  of them on one. Positions and sizes are in cells, never pixels; colours are entries of a theme's palette group.
  A bitmap backend (`UB_BITMAP` in `ui_info`'s Y) is part of the interface's shape but isn't built: `ui_info`
  always says `UB_TEXT`.
- **A banked library.** OOUI's code is the file `OOUI.BNK`, on A: in user 0. A program calls `ui_load` once, which
  loads the file into blocks the program allocates (1 to 4; the bank built today has 3), and reaches its calls
  through small stubs linked into the program, each a far call ([chapter 5, "Far calls:
  FARCALL"](05-memory-and-banking.md#far-calls-farcall)). The program links only OOUI's program part: the stubs,
  `ui_load`, `UISTATE`, OOUI's zero page, and the two themes if it names them.
- **Built on OOLIB.** OOUI takes its card memory, its layers, its palette entries and its sprites through OOLIB's
  graphics library ([chapter 8, "Graphics"](08-game-services.md#graphics)), and its input from the program's event
  area ([chapter 8, "The event area"](08-game-services.md#the-event-area)). It has no interrupt, DMA channel or
  timer of its own.
- **One session at a time.** `ui_open` starts a session with a table, `ui_close` ends it. While it is open OOUI is
  the only reader of the event area's queue: what it doesn't use reaches the program as an event of its own
  (`UE_RAW`).

Status: **built**. OOUI's core and text backend came in phase U1, the rest of the widgets, the message box and the
file picker in U2; U3a made it the banked library, and U3b added what OO-Amp's port needed and made the repaint
cheaper ([hw/ooui.md, "The plan"](../../hw/ooui.md#the-plan)).

## What a program does

In order, each step's refusal checked:

1. **Opens an event area** of layout 2, with [function 80's](07-function-reference.md#bdos-80) `FT_OPEN`: 256
   bytes is advised, room for 15 events.
2. **Starts OOLIB's graphics** with the same area: `GX_INIT`, then `GX_PALINIT` and `GX_SPRINIT`. The palette's
   shadow and the sprite table are OOLIB's, shared with the program, and OOUI can't tell whether they were made
   (a program's BSS isn't cleared), so it never makes them itself.
3. **Loads OOUI:** [`ui_load`](#ui-load), with A/X 0 for `A:OOUI.BNK`.
4. **Opens a session:** [`ui_open`](#ui-open), with a block that names the event area, the table, the theme, the layers and
   the sprites.
5. **Polls:** [`ui_poll`](#ui-poll) until it returns `UE_NONE`, acting on each event; then the program's own work for the
   frame; then polls again. Nothing OOUI draws shows until the first poll.
6. **Closes the session:** [`ui_close`](#ui-close), which frees OOUI's card memory and gives the screen back to the console;
   then the program ends by the warm boot. The warm boot frees `OOUI.BNK`'s blocks, and the card memory of a
   program that ends without `ui_close`, and brings the console's screen back
   ([chapter 8, "When the program ends"](08-game-services.md#when-the-program-ends)). The event area stays the
   program's to close.

[UIDEMO](#a-program-to-read-uidemo), at the end of this chapter, does each of these.

## Linking

A program that uses OOUI is a `.COM` or a `.PRL` linked with `build/ooui.lib`, then `build/oolib.lib`, in that
order (OOUI's program part calls OOLIB's). Both come from OODOS's build (`make -C oodos ooui` makes `ooui.lib` and
`OOUI.BNK`). The program's link config has a memory area of its own for the `UISTATE` segment: 2,048 bytes
(`UI_STATE_LEN`), on a page (its address's low byte 0), outside `$4000-$7FFF`. The area is BSS: it isn't in the
file, and `ui_load` zeroes it. A program that puts `UISTATE` at an address that isn't on a page fails to link (an
`.assert` in OOUI's `uistate.s`), and one that gets round that is refused by `ui_load` (`UX_STATE`).

UIDEMO's config, [`oodos/demo/uidemo.cfg`](../../oodos/demo/uidemo.cfg), is OODOS's `.COM` config with that area
added at `$8000`:

<!-- listing: ../../oodos/demo/uidemo.cfg -->
```
# UIDEMO's link (demo/uidemo.s, on the demo card): an ordinary .COM, as
# cfg/com.cfg links one, with OOUI's UISTATE in a memory area of its own at
# $8000, on a page and outside $4000-$7FFF (the W1 contract), as
# test/ui/uiprog.cfg links OOUI's test programs. The area is BSS only: not
# in the file, and ui_load zeroes it.
SYMBOLS {
    __OODOS_FLAGS__: type = export, value = $00;
}
MEMORY {
    HDR:  start = $0000, size = $0010, file = %O, fill = yes;
    ZP:   start = $0000, size = $00F0, type = rw, define = yes;
    TPA:  start = $0300, size = $7D00, type = rw, file = %O, define = yes; # to $7FFF (the UI state's after)
    UIS:  start = $8000, size = $0800, type = rw, define = yes;
}
SEGMENTS {
    HEADER:   load = HDR, type = ro;
    ZEROPAGE: load = ZP,  type = zp, define = yes;
    CODE:     load = TPA, type = ro;
    RODATA:   load = TPA, type = ro;
    DATA:     load = TPA, type = rw;
    BSS:      load = TPA, type = bss, define = yes;
    UISTATE:  load = UIS, type = bss, define = yes, optional = yes;
}
```

OODOS's Makefile builds such a program through the 65C816 rules gate and the W1 check (`tools/w1.py`), as it
builds OOUI's own test programs: `make -C oodos SRC=demo OOUI_USERS=uidemo OOUI_CFG=demo/uidemo.cfg
build/uidemo.com`.

What the program part puts in the program:

| Part | Bytes | Segment |
|---|---|---|
| `ui_load` | about 1,310: its code, its tables, and 5 bytes of data | `CODE`, `RODATA`, `DATA` |
| The stubs, then `UI_NOIMP` and `UI_BANKIF` | 161: 22 stubs of `UI_STUB_LEN` (7) bytes, then `UI_NOIMP_LEN` (6), then 1 | `DATA` |
| OOUI's zero page: `UIP`, `UIQ`, `UIR` and `UIT`, two bytes each | 8 | `ZEROPAGE` |
| `UISTATE` | 2,048 (`UI_STATE_LEN`) | `UISTATE` |
| `UI_HOUSE`, `UI_TURBO` | 96 each (the theme and its 16 colours), only if the program names it | `RODATA` |

OOUI's zero page holds nothing between calls: the program may use those 8 bytes between OOUI's calls, but not in a
routine OOUI calls back (a list's rows, a canvas's cells, the picker's column). Nothing of OOUI's is in `$F0-$FF`.

**In an overlay.** `ui_load` runs once, so a program short of room may put it in an overlay
([chapter 6, "Overlays"](06-program-formats.md#overlays-function-59)). The stubs, `UI_NOIMP`, `UI_BANKIF` and
`UISTATE` stay in the root, so what `ui_load` gave them outlives the overlay. An overlay that calls OOUI uses the
root's stubs and the root's OOLIB at the root's addresses, as it uses the root's zero page
([chapter 8, "Linking the library into an overlay"](08-game-services.md#linking-the-library-into-an-overlay)), and
never links stubs or an OOLIB of its own: `ui_load` wouldn't fill the one, and the other would keep a second record
of the card memory and W1 that OOUI's calls don't see.

## Loading: ui_load and OOUI.BNK

[`ui_load`](#ui-load) opens the file (an FCB the program gives, or `A:OOUI.BNK` in user 0), checks its header, allocates a
block of 16 KB for each of the file's blocks (function 55), loads each block's image by DMA
([function 83's](07-function-reference.md#bdos-83) `DM_LOAD`) to the block's `$0800` on, applies its fixups (the
addresses of `UISTATE`, OOUI's zero page, the other blocks and the program's OOLIB routines), zeroes `UISTATE` and
fills the stubs. [Its entry](#ui-load) says what it refuses; the file's format is [OOUI.BNK](#oouibnk), at the
chapter's end.

**The stubs.** Each of the 22 calls the bank serves has a 7-byte stub in the program (`UI_STUB_LEN`), in the order
of `ooui.inc`'s `.global` lines. Before `ui_load` a stub refuses: carry set and A `UX_VERSION`, so a call made too
early goes nowhere. `ui_load` makes each one a `JSR FARCALL`, the block's number, the call's address in it, and an
`RTS`: a call costs a far call, about 320 cycles more than a `JSR` would (measured at U3a by `test_oodos_ui`'s
`what_a_call_and_a_crossing_cost`). `ui_load` itself is the program's own code, not a stub.

**`UI_NOIMP`** is the 6 bytes (`UI_NOIMP_LEN`) after the stubs, at their start plus `UI_STUB_LEN` × 22: `CLD`,
then carry set and A = X = `$FF`, and `RTS`. A later bank may call an OOLIB routine that a program built earlier
doesn't link; `ui_load` points each such call at `UI_NOIMP`, and the bank, which reads the program's count of
imports at `UISTATE` + `UI_IMPSAT`, turns off what needs one it wasn't given ([the imports](#imports)).

**`UI_BANKIF`** is the byte after `UI_NOIMP`: the loaded bank's interface version (its header's +4), which
`ui_load` sets. A program may report it (SYSINFO does: `OOUI.BNK   A:, format 2, interface N, 3 blocks`); it never
refuses on it. Before `ui_load` it is 0.

**Later banks.** `ui_load` is never refused for being newer: a bank of a later header format, or with more calls or
more imports than the program knows, loads, and the program uses the calls it has. It refuses what it can't serve: a
bank that needs more `UISTATE` than the program has, more than 4 blocks, or that lacks a call the program has.

## The program's memory

### UISTATE

`UISTATE` is OOUI's state in the program's memory: 2,048 bytes (`UI_STATE_LEN`), where the program's link put it,
zeroed by `ui_load`. The program reads its first 32 bytes, at fixed places; the rest is OOUI's, which the program
neither reads nor writes.

| Offset | Name | Bytes | What |
|---|---|---|---|
| +0 | `UI_EV` | 16 | the event `ui_poll` returned last: 13 bytes used (`UV_LEN`), +13-15 reserved, 0 |
| +16 | `UI_RECT` | 4 | `ui_rect`'s answer: a widget's column, row, width and height on the screen, in cells. Good only until the next OOUI call, which may place other widgets there: a program copies it first |
| +20 | `UI_RAW` | 8 | a `UE_RAW` event's queue entry, as the event area holds it (`EQ_LEN` bytes) |
| +28 | `UI_IMPSAT` | 1 | the program's count of OOLIB imports, which `ui_load` writes for the bank |
| +29-31 | | 3 | reserved, 0 |
| +32 on | | | OOUI's own |

`UISTATE`, `UI_EV`, `UI_RECT` and `UI_RAW` are labels the program part exports (`.global` in `ooui.inc`);
`UI_IMPSAT` is an offset from `UISTATE`. The bank built today uses about 1,500 of the 2,048 bytes: the rest is
room for later banks.

### The W1 contract

OOUI draws through OOLIB, which maps the card memory it draws in into W1 under the W1 contract
([chapter 5, "The W1 contract"](05-memory-and-banking.md#the-w1-contract)). While OOUI runs, the program's own
`$4000-$7FFF` is out of reach, so **everything OOUI reads is in `$0300-$3FFF` or `$8000-$BFFC`**: the widget
table, its texts, the theme, the accelerator table, the event area, the message box's and the picker's blocks and
buffers, what a routine OOUI calls back returns, and `UISTATE`. OODOS's build checks the programs it links with
OOUI for this (`tools/w1.py`). `OOUI.BNK`'s blocks run in W3, at `$C800-$F7FF`; `$F800-$FFFF` is common memory,
the same whichever block is in W3.

### Blocks, card memory and sprites

- **Blocks.** `OOUI.BNK` takes 1 to 4 of the 20 blocks programs allocate (3 for the bank built today), by function
  55, from `ui_load` to the warm boot. No call gives them back.
- **Card memory.** `ui_open` allocates one card bank, 64 card pages (16 KB) aligned to 64, with `GX_VALLOC`, and
  `ui_close` frees it. In it, from its first page:

  | Offset | Size | What |
  |---|---|---|
  | `$0000` | 4,800 bytes | the base layer's map, 80 × 30 cells |
  | `$1400` | 4,800 bytes | the overlay layer's map (unused when the session has one layer) |
  | `$2800` | 2 KB | sprite images, a card page each: the pointer's, then OOUI's own thumbs' |
  | `$3000` | 4 KB | OOUI's font: the console's, copied, with OOUI's glyphs written over it |

  The console's card memory is OODOS's; OOUI copies its font and never writes it.
- **Sprites.** OOUI uses the sprites `ui_open`'s block gives it, from `UO_SPRITE` on: the first for the pointer,
  the rest for the thumbs the program asks for. It writes only those sprites and only its palette groups' entries,
  so the program's own sprites and colours stay its own.

## Calling OOUI

- **A call is a `JSR`** to a name in `ooui.inc` (`ui_open`), whose stub crosses into the bank. The constants are
  equates, upper case (`UT_BUTTON`, `UE_CLICK`).
- **Registers, as the BDOS's:** a byte in A, a word in A (low) and X (high), written A/X. A call that takes a
  handle and a word takes the handle in Y. A result comes back in A, or A/X.
- **Carry is the answer:** clear for done, set for refused with A an error (`UX_*`). Unlike the BDOS, OOUI doesn't
  put the flags back.
- **Every call changes A, X and Y**, unless its entry says otherwise, **and W1 and aperture slot 1**: OOUI draws
  through OOLIB's `GX_VMAP`, which puts the program's card bank in slot 1 and slot 1's window in W1. It leaves the
  interrupt flag as it was.
- **The decimal flag:** a program calls OOUI with it clear, as it calls the BDOS, and it comes back clear. The calls
  that do OOUI's work clear it on entry whatever it was; a few pass the caller's through: `ui_info`, `ui_getfocus`,
  `ui_redraw`, `ui_theme` without a session or while suspended, and every stub before `ui_load`. Called with D set,
  those return it set, and `ui_getfocus` and `ui_redraw` count under it.
- **Only in the program's own time:** never from a hook (function 80's frame and tick hooks, function 82's), and
  never from a routine OOUI calls back.
- **Only while OOUI is open,** but for `ui_load`, `ui_open`, `ui_close`, `ui_poll`, `ui_info`, `ui_theme`,
  `ui_suspend` and `ui_resume`, whose entries say what each does without a session (`ui_poll` returns `UE_NONE`
  and touches nothing, `ui_resume` only clears the suspended mark). The others work on the session's state,
  which isn't there before `ui_open` or after `ui_close`.
- **No call blocks.** The message box and the picker are put up by one call and answered by an event from
  `ui_poll`, so a program that plays a stream or runs a game keeps its frame.
- **BDOS calls inside OOUI:** `ui_load`'s (functions 15, 16, 32, 55, 57, 72, 73, and 83's `DM_LOAD`); `ui_open`'s
  (80's `FT_INFO`); `ui_open`'s and `ui_resume`'s for the pointer (81's `IN_MOUSE`, 83's `DM_POINTER`); `ui_close`'s and
  `ui_suspend`'s (83's `DM_POINTER`, the pointer off); `ui_pick`'s (25 and 32, the current drive and user); and inside `ui_poll` the picker's directory
  reads (17, 18, 26, 32, 45, 49, 51 and 52) and the pointer set up when a mouse is plugged in (81, 83). OOLIB's
  graphics calls that OOUI makes use function 83 too.

## Handles

A widget is named by its handle, a byte:

| Handle | Name | What |
|---|---|---|
| 0-239 | | a record of the program's table: record *h* is at the table + *h* × 16. `UI_MAXREC` (240) is the most a table holds |
| `$F0` | `UI_MSG` | the message box's window (`ui_msgbox`) |
| `$F1` | `UI_PICKER` | the file picker's window (`ui_pick`) |
| `$F2-$F4` | | the message box's text, its first button and its second |
| `$F5-$FD` | | the picker's drive choice, user choice, list, name field, OK (or Add), Cancel (or Close), extra button, status line and Add all |
| `$FE` | | reserved |
| `$FF` | `UI_NONE` | no widget: a top-level record's parent, an event with no widget, no focus |

The dialogs' widgets are OOUI's records, made at the first `ui_msgbox` or `ui_pick` of a session; events and
`ui_getfocus` name them by these handles, and a call that takes a handle takes them once they are made. A program
uses them to recognise them, and to hide a dialog (`ui_hide` on `UI_MSG` or `UI_PICKER`); it writes none of their
fields.

## The widget table

The table is an array of 16-byte records (`UW_LEN`) in the program's memory, `UO_COUNT` of them, which the program
makes, usually with the layout macros below, and gives to `ui_open`. OOUI reads it while it draws and writes some
of its fields: `UW_FLAGS`'s `UF_DIRTY`, `UW_STATE`, and the values the user changes. A parent comes before its
children, so a pass from record 0 up draws back to front, and one from the last down finds the front-most widget
under the pointer.

### A record

| Offset | Name | What |
|---|---|---|
| +0 | `UW_TYPE` | the type, `UT_*` (below) |
| +1 | `UW_PARENT` | the parent's handle; `UI_NONE` for a record at the top, placed on the whole screen |
| +2 | `UW_X` | the column, signed, from the left of the parent's client area (inside its frame); negative counts from its right, -1 the last column |
| +3 | `UW_Y` | the row, the same from the top and the bottom |
| +4 | `UW_W` | the width in cells (a window's includes its frame); 0 to the client area's edge, negative that many short of it; held to the room the client area leaves |
| +5 | `UW_H` | the height, the same |
| +6 | `UW_FLAGS` | `UF_*` (below): bits 0-3 every type's, bits 4-7 the type's own |
| +7 | `UW_STATE` | OOUI's (`US_*`, below); the program leaves it 0 |
| +8-9 | `UW_TEXT` | a 0-terminated string (0 none), or what the type keeps there |
| +10-11 | `UW_VALUE` | the value, by type |
| +12-13 | `UW_A` | by type |
| +14-15 | `UW_B` | by type |

Positions and sizes are cells of the grid `ui_info` reports, never pixels. A size that would reach past the client
area's edge is held to it, and one that comes to less than nothing is 0. A window's, a framed panel's and a framed
group's client area is inside its frame, a cell in on each side; a menu bar takes the top row of its parent's
client area whatever its own position and size.

**Strings** are code page 437, 0-terminated. A `&` before a character makes it the widget's key letter, drawn in
the theme's `TC_ACCEL` colour: Alt and the letter for a menu's title, the letter alone for a button, a check box, a
radio button or a menu's item. `&&` is a `&`. A label's text, and the message box's, is split into lines at CR
(`$0D`), a line a row. In a list's row, a TAB (`$09`) puts what follows it at the row's right.

### The types

`UT_COUNT` (23) is one more than the last type; `ui_open` refuses a record of `UT_COUNT` or more. A new type would
be added after `UT_CHOICE`, and the numbers never change. "Focus" says whether the type can take the focus.

| # | Type | `UW_TEXT` | `UW_VALUE` | `UW_A` | `UW_B` | Focus |
|---|---|---|---|---|---|---|
| 0 | `UT_NONE` | an unused record: skipped, so a table can keep a handle free; a zeroed record is one | | | | |
| 1 | `UT_DESKTOP` | | | | | no |
| 2 | `UT_WINDOW` | the title | | | | no |
| 3 | `UT_PANEL` | the title, 0 none | | | | no |
| 4 | `UT_LABEL` | the text | the low byte: the label's own attribute, 0 the theme's `TC_LABEL` | | | no |
| 5 | `UT_BUTTON` | the text | a toggle's state, 0 or 1 | | | yes |
| 6 | `UT_CHECK` | the text | 0 or 1 | | | yes |
| 7 | `UT_GROUP` | the title, 0 none | the radio button chosen, 0 its first | | | no |
| 8 | `UT_RADIO` | the text; a group's child | | | | yes |
| 9 | `UT_MENUBAR` | | | | | no |
| 10 | `UT_MENU` | the title; a menu bar's child | | | | no |
| 11 | `UT_ITEM` | the text; a menu's child | a check mark, 0 or 1 | +12 the HID usage of the key it shows, +13 that key's modifiers (`UK_*`); 0 none | | no |
| 12 | `UT_SEP` | a line across a menu; a menu's child | | | | no |
| 13 | `UT_VSCROLL` | with `UF_SPRITE`: +8 the size byte of a `UF_OWNTHUMB` thumb, +9 the thumb's sprite | the position, 0 to `UW_A` | the last position | the page (the thumb's share of the track); with `UF_MARGIN`, +14 the page (0-255) and +15 the margin byte | no |
| 14 | `UT_HSCROLL` | as `UT_VSCROLL` | | | | no |
| 15 | `UT_LIST` | the rows: an array of `UW_A` string pointers, or with `UF_ROUTINE` the row routine | the selection, `$FFFF` none | the rows | the first row shown | yes |
| 16 | `UT_FIELD` | the buffer, 0-terminated | the cursor | +12 the buffer's size with its 0, +13 the first character shown | | yes |
| 17 | `UT_VBAR` | | the level, 0 to `UW_A` | the top | | no |
| 18 | `UT_HBAR` | as `UT_VBAR` | | | | no |
| 19 | `UT_VSLIDER` | +8 a `UF_OWNTHUMB` thumb's size byte; +9 with `UF_MARGIN` the margin byte | the value, 0 to `UW_A` | the top | +14 a key's step (0 is 1), +15 with `UF_SPRITE` the thumb's sprite | yes |
| 20 | `UT_HSLIDER` | as `UT_VSLIDER` | | | | yes |
| 21 | `UT_CANVAS` | with `UF_ROUTINE`, the routine of its cells | | | | no |
| 22 | `UT_CHOICE` | an array of `UW_A` string pointers | the one shown, below `UW_A`; `$FFFF` none | the texts, 1-255 (the low byte read) | | yes |

What each does:

- **`UT_DESKTOP`** fills its place (the whole screen at the top) with the theme's `TH_DESKCHAR` in `TC_DESKTOP`.
- **`UT_WINDOW`**: a frame (the theme's window style, its dialog style with `UF_MODAL`) with the title centred on its
  top line, its inside in `TC_CLIENT`. With `UF_CLOSE` a close box, `[x]` on its top line from its third column: a click
  there, or Escape in it with no cancel button, gives `UE_CLOSE`, and the program hides the window or keeps it.
  `UF_MODAL`: while it shows, the input is its own: the focus stays inside it, and a press, a key letter or an
  accelerator for a widget outside it does nothing. `UF_OVERLAY`: on the overlay layer. `UF_NOFRAME`: no frame, no title.
- **`UT_PANEL`**: its inside in `TC_CLIENT`; with `UF_FRAME` a frame (the panel style) and its title.
- **`UT_LABEL`**: its text, a line a row, left-aligned, `UF_CENTRE` centred or `UF_RIGHT` right-aligned; in
  `TC_DISABLED` when disabled. It takes no input: a click on it does nothing.
- **`UT_BUTTON`**: a click (pressed and released over it), Space or Enter with the focus, its key letter, Enter for
  `UF_DEFAULT`, Escape for `UF_CANCEL`, or the accelerator table's `UA_PRESS` gives `UE_CLICK`. With `UF_TOGGLE`
  each press flips `UW_VALUE` first.
- **`UT_CHECK`**: `UG_BOX` or `UG_BOXON` and its text; pressed as a button is, it flips `UW_VALUE` and gives
  `UE_CHANGE` with the new value.
- **`UT_GROUP`** draws as a panel (`UF_FRAME`) and holds radio buttons, its children; the *n*th radio child is
  value *n*, 0 the first. **`UT_RADIO`**: `UG_RADIO` or `UG_RADIOON` and its text. Space, Enter, its key letter or a click
  chooses it; Up and Left choose the one before, Down and Right the next, the focus with them. Each gives
  `UE_CHANGE` with X the group and `UV_VALUE` the radio button's place among them.
- **`UT_MENUBAR`** holds menus, whose titles run along it a column in, each followed by the theme's `TM_MENUGAP`.
  A click on a title, Alt and its key letter, or F10 (the first) puts a **`UT_MENU`** down: a frame (the menu
  style) under its title, on the overlay layer (the base with one layer), with its **`UT_ITEM`**s one a row and **`UT_SEP`** lines. While a menu
  is down the keys are its: Up and Down move along its items, Left and Right go to the next menu along the bar,
  Enter or Space chooses, an item's key letter chooses it, Escape puts it up. An item chosen, by the keys or a
  click, gives `UE_MENU` with X the item, Y its menu, and `UV_VALUE` its value; an item hidden or disabled, or in
  a menu hidden or disabled, can't be chosen. An item shows a check mark for a value of 1, and the name of the key
  in `UW_A` at its right; showing the key doesn't bind it, which the accelerator table does.
- **`UT_VSCROLL`, `UT_HSCROLL`**: an arrow at each end, the track in `TC_SCROLL` and the thumb in `TC_THUMB`. A click
  on an arrow moves the position one, on the track either side of the thumb a page; the thumb is dragged
  (`UE_CHANGE` with `UV_LIVE` while it moves, then one without at the release); the wheel over it moves it, a step
  up taking the position down; the accelerator table's `UA_UP` and `UA_DOWN` move it one. With `UF_SPRITE` the
  thumb is a sprite, placed to the pointer unit after each paint, as long as the sprite (OOUI's 8 × 8, or the
  program's with `UF_OWNTHUMB`); with `UF_NOARROWS` the bar has no arrows, its track is the whole bar, and a press
  anywhere on it pages or takes the thumb. With `UF_MARGIN`, `UF_OWNTHUMB` and `UF_NOARROWS` together, the margin
  byte's bits 4-7, not 0, are the thumb's length in 4-pixel steps (4 to 60 pixels), in place of the sprite's.
- **`UT_LIST`**: a row a line from `UW_B` on; the selection in `TC_LISTSEL` (`TC_LISTCUR` without the focus). Up,
  Down, PgUp, PgDn, Home and End move the selection and keep it in view (`UE_CHANGE`, `UV_VALUE` the row); Enter
  chooses it (`UE_SELECT`). A click selects a row (`UE_CHANGE`), a double-click chooses it (`UE_SELECT`); the wheel
  scrolls. With `UF_SCROLL` its last column is its own scroll bar, which pages it. With `UF_MULTI`, Space or a
  click marks a row: `UE_MARK` with the row, and the program changes its own record of the mark and calls
  `ui_dirty`; OOUI shows the marks only as the row routine's `UL_MARKED` says.
- **`UT_FIELD`**: the buffer's text in `TC_FIELD` (`TC_FIELDFOCUS` with the focus, the cursor's cell its colours
  swapped), scrolled to keep the cursor in view. With the focus it takes the printable keys, at the cursor, while
  the buffer has room (in capitals with `UF_UPPER`); Left, Right, Home and End move the cursor; Backspace and
  Delete take a character out. Each change gives `UE_CHANGE` with `UV_LIVE`; Enter gives a last `UE_CHANGE`
  without it, and so does the focus leaving it after a change (at the next `ui_poll`). `UV_VALUE` is the cursor. A
  click puts the cursor there.
- **`UT_VBAR`, `UT_HBAR`**: a level from 0 to `UW_A`, filled cells in `TC_BAR`, the rest in `TC_BAREMPTY`, with
  OOUI's glyphs between: a vertical bar *n* cells long shows 16*n* levels from the bottom, a horizontal one 8*n*
  from the left. A bar takes no input.
- **`UT_VSLIDER`, `UT_HSLIDER`**: the track in `TC_SCROLL`, the thumb a cell in `TC_THUMB` or, with `UF_SPRITE`, a
  sprite centred on the value, OOUI's 8 × 8 image or, with `UF_OWNTHUMB`, the program's own, which OOUI never
  writes. Up and Right step the value up by `UW_B`'s low byte, Down and Left down; PgUp and PgDn an eighth of the
  range; Home the top, End 0; the wheel steps it, unless `UF_NOWHEEL`, when the wheel over it is the program's
  `UE_WHEEL`. A click or a drag puts it where the pointer is, finer than a cell (`UE_CHANGE` with `UV_LIVE` as it
  moves, one without at the release). A vertical slider's top is at its top end, a horizontal one's at its right.
- **`UT_CANVAS`**: transparent cells, so the layer under OOUI's shows through (a visualizer on the program's own
  layer), or with `UF_ROUTINE` the cells its routine gives. The pointer on it is `UE_CANVAS`.
- **`UT_CHOICE`**: `◄ text ►` (code page 437's `$11` and `$10`), the text centred, in `TC_FIELD`
  (`TC_FIELDFOCUS` with the focus). Right, Up and Space show the next text, Left and Down the one before (Space goes
  round the list, the arrows stop at its ends); a click on its left half shows the one before, on its right half
  the next. Each gives `UE_CHANGE` with `UV_VALUE` the one now shown.

### The flags

`UW_FLAGS`: bits 0-3 mean the same for every type; bits 4-7 are the type's own, so one name's bit is another's.

| Bit | Every type | Window | Panel, group | Label | Button | List | Field | Slider | Scroll bar | Canvas |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 `$01` | `UF_HIDDEN`: not drawn, with its children (set by `ui_hide`) | | | | | | | | | |
| 1 `$02` | `UF_DISABLED`: drawn dim, takes no input or focus | | | | | | | | | |
| 2 `$04` | `UF_DIRTY`: to be drawn at the next paint. OOUI's alone | | | | | | | | | |
| 3 `$08` | `UF_NOFOCUS`: never takes the focus (not by Tab, a click, `ui_focus`, or at `ui_open`); the pointer, its key letter or an accelerator still presses it | | | | | | | | | |
| 4 `$10` | | `UF_CLOSE`: a close box | `UF_FRAME`: framed | `UF_CENTRE` | `UF_DEFAULT`: Enter | `UF_MULTI`: rows marked | `UF_UPPER`: capitals | `UF_SPRITE`: a sprite thumb | `UF_SPRITE` | |
| 5 `$20` | | `UF_MODAL` | | `UF_RIGHT` | `UF_CANCEL`: Escape | `UF_SCROLL`: its own scroll bar | | `UF_OWNTHUMB`: the program's thumb image | `UF_OWNTHUMB` | |
| 6 `$40` | | `UF_OVERLAY` | | | `UF_TOGGLE` | `UF_ROUTINE`: rows from a routine | | `UF_MARGIN`: a margin that takes presses | `UF_MARGIN` | `UF_ROUTINE`: cells from a routine |
| 7 `$80` | | `UF_NOFRAME` | | | | | | `UF_NOWHEEL`: the wheel the program's | `UF_NOARROWS`: no arrows | |

- **`UF_DIRTY` is OOUI's alone.** Its calls set it, and a program asks for a widget to be drawn with `ui_dirty`; a
  bit the program set by writing `UW_FLAGS` would name a record OOUI's list of dirty records doesn't hold, which
  might not be drawn. `ui_flags` neither sets nor clears it.
- **A sprite thumb** (`UF_SPRITE`, a slider or a scroll bar) is one of OOUI's sprites after the pointer's
  (`UO_SPRITE` + 1 on), named in `UW_B`'s high byte (a slider) or `UW_TEXT`'s high byte (a scroll bar). OOUI draws
  its image unless `UF_OWNTHUMB`, when the program has set the sprite's image with `GX_SPRIMG` and gives its size
  byte in `UW_TEXT`'s low byte: `GX_SPRATTR`'s Y (the height << 6, the width << 4, the palette group), never 0.
  The sprite is centred on the value by its size, shows only where its first and last cells along the track both
  show, and goes out of sight while the widget is hidden or covered.
- **A margin** (`UF_MARGIN`, a slider or a scroll bar) makes the cells round the widget its own for a press: the
  margin byte's bits 0-3 are the cells across the track on each side; bits 4-7, a slider's only, the cells beyond
  each end along it. A press there is a press on the widget where the pointer is (an end's value beyond an end), and
  a drag follows; the wheel and `US_HOT` use the widget's own cells. A margin takes a press only where the widget
  under the pointer is one of its own parents, or none: never from another widget, in front or behind. Where two
  margins meet, the later record's has the cell.

### The state

`UW_STATE` is OOUI's. The program leaves it 0 in its table (`ui_open` clears it anyway) and may read it:

| Bit | Name | Set while |
|---|---|---|
| `$01` | `US_PRESSED` | a button or a check box is held down by the pointer |
| `$02` | `US_HOT` | the pointer is over the widget |
| `$04` | `US_OPEN` | a menu is down |
| `$08` | `US_FOCUS` | it has the focus |
| `$10` | `US_DRAG` | a slider's or a scroll bar's thumb is dragged |
| `$20` | `US_EDIT` | a field has been edited since it took the focus |
| `$80` | | OOUI's own |

### The table's rules

`ui_open` refuses a table (`UX_TABLE`) that breaks one:

- `UO_COUNT` is 1-240.
- Every type is below `UT_COUNT`.
- A record's parent comes before it, and isn't an unused record (`UT_NONE`). An unused record is skipped whatever
  its parent says, so a zeroed record is good.
- A menu's parent is a menu bar; an item's or a line's is a menu; a radio button's is a group. A menu, an item, a
  line or a radio button can't be at the top, and no other type can have a menu bar, a menu, an item or a line as
  its parent.
- No record is more than 16 deep (its parents and itself).

And it refuses a slider or a scroll bar whose sprite thumb isn't one of OOUI's after the pointer's, or whose own
thumb's size byte is 0 (`UX_SPRITE`). It holds each value to its range.

### The layout macros

`ooui.inc`'s macros write a table as data, one record a macro. Each defines its `id` as the record's handle and
checks (with an `.assert`) that the parent came first and that the table has no more than 240 records. A text is a
string literal, which the macro puts in `RODATA` with its 0, or an address (0 none). Arguments in brackets may be
left out.

| Macro | Arguments | The record |
|---|---|---|
| `UI_BEGIN` | `name` | starts the table at `name`, in `DATA` (OOUI writes its records); handles from 0 |
| `UI_END` | `name` | ends it, defining `name_COUNT` as its records and `name_WIDGETS` as 0 (for `UO_WIDGETS`) |
| `UI_DESKTOP` | `id` | a desktop at the top |
| `UI_WINDOW` | `id, parent, x, y, w, h, text, flags` | a window, its title |
| `UI_PANEL` | `id, parent, x, y, w, h, text, flags` | a panel, its title |
| `UI_LABEL` | `id, parent, x, y, w, text, flags [, attr]` | a label one row high; `attr` its own attribute |
| `UI_BUTTON` | `id, parent, x, y, w, text, flags` | a button one row high |
| `UI_CHECK` | `id, parent, x, y, w, text, value, flags` | a check box one row high |
| `UI_MENUBAR` | `id, parent` | a menu bar |
| `UI_MENU` | `id, menubar, text` | a menu, its title |
| `UI_ITEM` | `id, menu, text, usage, mods, flags` | an item, the key it shows (`usage` and `mods` in `UW_A`) |
| `UI_SEP` | `id, menu` | a menu's line |
| `UI_GROUP` | `id, parent, x, y, w, h, text, value, flags` | a group, its title and its radio button chosen |
| `UI_RADIO` | `id, group, x, y, w, text, flags` | a radio button one row high |
| `UI_VSCROLL`, `UI_HSCROLL` | `id, parent, x, y, len, last, page, flags [, sprite, thumb, margin]` | a scroll bar one cell across and `len` along; `sprite` and `thumb` into `UW_TEXT`, `margin` into `UW_B`'s high byte (an `.assert` wants `UF_MARGIN` in `flags` and a page below 256 with it) |
| `UI_LIST` | `id, parent, x, y, w, h, rows, count, flags` | a list, no row selected |
| `UI_FIELD` | `id, parent, x, y, w, buffer, size, flags` | a field one row high, the cursor 0 |
| `UI_VBAR`, `UI_HBAR` | `id, parent, x, y, len, top, flags` | a bar one cell across, at level 0 |
| `UI_VSLIDER`, `UI_HSLIDER` | `id, parent, x, y, len, top, value, step, sprite, flags [, thumb, margin]` | a slider one cell across; `step` and `sprite` into `UW_B`, `thumb` and `margin` into `UW_TEXT` |
| `UI_CANVAS` | `id, parent, x, y, w, h, flags [, routine]` | a canvas; `routine` its cells' with `UF_ROUTINE` |
| `UI_CHOICE` | `id, parent, x, y, w, texts, count, value, flags` | a choice one row high |

`UT_NONE` has no macro: a program that keeps a handle free writes 16 zero bytes between the macros.

### Changing a record

The program may write any field of its own records, then tell OOUI:

- after a text, a value or a range written by hand, `ui_dirty` on the record (or `ui_settext`, `ui_setvalue` and
  `ui_setrange`, which do both);
- after a window's `UF_MODAL`, `UF_OVERLAY` or `UF_HIDDEN` written by hand, `ui_dirty` on that window (or
  `ui_flags`, `ui_show` and `ui_hide` instead);
- after a record moved or resized by its fields (`UW_X`, `UW_Y`, `UW_W`, `UW_H`), its type or its parent
  changed, or those flags written on a record that isn't a window, `ui_redraw`: what covers what may have changed,
  and only `ui_redraw` says so. Until then the pointer still finds the record where it was.

It never writes `UF_DIRTY` or `UW_STATE`.

### A list's rows and a canvas's cells

With `UF_ROUTINE`, a list's `UW_TEXT` is a routine OOUI calls (`JSR`, with the bank in W3) for each row it draws:

- **In:** A/X the row, Y the list's handle.
- **Out:** A/X the row's text, 0-terminated, in the program's memory below `$4000` or in `$8000-$BFFF`; Y its
  style: `UL_NORMAL` (0) in `TC_LIST`, `UL_CURRENT` (1) in `TC_LISTCUR`, `UL_DIM` (2) in `TC_LISTDIM`, with
  `UL_MARKED` (`$80`) added for a marked row, in `TC_LISTMARK`. The selection is in its own colour whatever the
  style.
- It may map W1 itself (OOUI maps its own again after), call the BDOS and FARCALL, and use the program's zero page
  but not OOUI's 8 bytes; it may not call OOUI. OOUI clears the decimal flag after it. A routine of 0 calls
  nothing: every row is empty, in `TC_LIST`, the selection still shown.

With `UF_ROUTINE`, a canvas's `UW_TEXT` is a routine OOUI calls the same way for each row of the canvas a paint
draws, top first:

- **In:** A/X the row, 0 the canvas's first; Y the canvas's handle.
- **Out:** A/X the row's cells, as many as the canvas is wide (`ui_rect`'s width), each 2 bytes, a character (code
  page 437) and an attribute as the card's cells have them, in the layer's palette group; in the program's memory
  below `$4000` or in `$8000-$BFFF`. 0 leaves the row transparent.
- It may map W1 and use the program's zero page, as a list's may; it may call neither OOUI, nor the BDOS, nor
  FARCALL, since it runs inside the paint. It is called only for the rows a paint draws, maybe more than once for a
  row in one paint, so its answer mustn't depend on how often or for which rows it is called. A routine of 0 calls
  nothing, every row transparent. The program calls `ui_dirty` on the canvas when its cells change.

## Keys and the mouse

**A key** pressed goes to the first of these that takes it:

1. the menu that is down;
2. the widget with the focus: a list, a field, a slider, a radio button or a choice takes its own keys (above);
3. Space or Enter: the button or check box with the focus is pressed;
4. Enter: the first `UF_DEFAULT` button in the scope that shows and is enabled is pressed. The scope is the modal
   window that shows, or else the window that holds the focus;
5. Tab and Shift+Tab: the focus moves to the next or the one before that can take it, round the table
   (`UE_FOCUS`);
6. F10 puts the first menu down; Alt and a letter the menu with that key letter;
7. Escape: the scope's `UF_CANCEL` button is pressed; or, if it has none, the scope's window with `UF_CLOSE` gives
   `UE_CLOSE`;
8. a letter alone (no Ctrl, no Alt): the button, check box or radio button in the scope whose key letter it is
   gets the focus, if it takes it, and is pressed;
9. the accelerator table, `UO_KEYS`;
10. else the program: `UE_KEY`, X the focus, Y the key's HID usage.

A modifier key alone, and a key's release, give nothing. OOUI turns a usage into a character with a table of its own
for a US keyboard (Ctrl and a letter its control character), which `UV_CHAR` gives. It repeats the keys a list, a
field, a slider or a choice takes while they are held, after the theme's delay (`TH_TIMES` +26) and at its rate
(+27), since the queue's events don't repeat; the repeat stops when the focus moves or a modal window comes or goes.

**The accelerator table** (`UO_KEYS`) is entries of `UK_LEN` (4) bytes, ended by an entry whose usage is 0:

| Offset | Name | What |
|---|---|---|
| +0 | `UK_USAGE` | the key's HID usage |
| +1 | `UK_MODS` | the modifiers held: `UK_CTRL` (`$11`), `UK_SHIFT` (`$22`), `UK_ALT` (`$44`), each either side's bits of `EV_MODS`, added together; 0 none. The modifiers held must be exactly these, the GUI keys aside |
| +2 | `UK_HANDLE` | the widget |
| +3 | `UK_ACTION` | `UA_PRESS` (0): as if clicked: a button's `UE_CLICK`, a check box's `UE_CHANGE`, an item's `UE_MENU` (its menu down or not); `UA_UP` (1) and `UA_DOWN` (2): as the Up and Down keys to the widget (a slider, a scroll bar or a list moved by one); `UA_FOCUS` (3): the focus there (`UE_FOCUS`) |

An entry whose widget is hidden, disabled or outside the modal window takes the key and does nothing.

**The mouse.** The pointer is a sprite on the sprites' 320 × 240 grid, so a cell is 4 × 8 pointer units: the cell
under it is column `EV_MX` ÷ 4, row `EV_MY` ÷ 8. OOUI reads the left button's presses and releases and the wheel
from the queue, the position from `EV_MX` and `EV_MY`. The other buttons' presses are taken from the queue and give
nothing; the program reads their state in `EV_MBUTTONS`, and the wheel's sum in `EV_MWHEEL`, in its area.
A press goes to the front-most widget under the pointer that shows, inside its parents' client areas and the modal
window (a press outside the modal window does nothing), or a slider's or a scroll bar's margin:

- on a menu bar's title, its menu goes down; with a menu down, a press on an item chooses it, on another title
  puts that menu down, anywhere else puts the menu up;
- on a button or a check box, it is held (`US_PRESSED`) and gets the focus (`UE_FOCUS` if it moved); released over
  it, it is pressed;
- on a window's close box, `UE_CLOSE`;
- on a list, a field, a slider, a scroll bar, a radio button, a choice or a canvas, the widget is held until the
  release and takes the press, the drag and the release itself; the focus moves to it if it takes it, with
  `UE_FOCUS` when the press gives no event of its own. A second press on the same widget within the theme's
  double-click time (`TH_TIMES` +28, in frames) is a double-click (`UV_DOUBLE`);
- on the desktop, a window's inside, a panel or a label, nothing.

The wheel goes to the list, scroll bar, slider (but for `UF_NOWHEEL`) or canvas under the pointer; anywhere else
it is `UE_WHEEL`.

## Events

[`ui_poll`](#ui-poll) returns one event a call: its code in A and `UI_EV`'s `UV_CODE`, its widget in X and `UV_HANDLE`.

| # | Event | X | Y | `UV_VALUE`, and when |
|---|---|---|---|---|
| 0 | `UE_NONE` | `UI_NONE` | 0 | nothing waits, and what changed has been drawn |
| 1 | `UE_CLICK` | the button | 0 | a button pressed; its value after (a toggle's new state) |
| 2 | `UE_CHANGE` | the widget | 0 | a check box's new value; a group's radio button chosen (X the group); a slider's or a scroll bar's value; a list's selection; a choice's text shown; a field's cursor. `UV_LIVE` while a drag or an edit goes on |
| 3 | `UE_SELECT` | the list | 0 | a row chosen, by Enter or a double-click: the row |
| 4 | `UE_MARK` | the list | 0 | a `UF_MULTI` list's row to mark or unmark, by Space or a click: the row |
| 5 | `UE_MENU` | the item | its menu | an item chosen: its value |
| 6 | `UE_CLOSE` | the window | 0 | its close box, or Escape: the program hides it or keeps it. For `UI_MSG`, the box's answer: 0 OK or Yes, 1 Cancel or No |
| 7 | `UE_FOCUS` | the widget | 0 | the user moved the focus there |
| 8 | `UE_KEY` | the focus | the HID usage | a key that nothing took; `UV_MODS`, `UV_CHAR` |
| 9 | `UE_WHEEL` | the widget under the pointer | 0 | wheel steps nothing took, signed |
| 10 | `UE_CANVAS` | the canvas | 0 | the pointer on a canvas: `UV_KIND`, `UV_X`, `UV_Y`; the wheel's steps for `UC_WHEEL` |
| 11 | `UE_PICK` | `UI_PICKER` | 0 | the picker's answer: 0 chosen, 1 cancelled, 2 its extra button, 3 Add all |
| 12 | `UE_RAW` | `UI_NONE` | the kind (`EK_*`) | a queue entry OOUI doesn't use, its 8 bytes in `UI_RAW` |
| 13 | `UE_MODAL` | the window | 0 | 1: the first modal window shown; 0: the last one hidden (X the last shown). The program may dim its own layer |

**`UI_EV`** (`UISTATE` + 0, 16 bytes):

| Offset | Name | What |
|---|---|---|
| +0 | `UV_CODE` | the event, `UE_*` |
| +1 | `UV_HANDLE` | its widget |
| +2-3 | `UV_VALUE` | its value |
| +4-5 | `UV_X` | a canvas's event: the pointer's column from the canvas's left, in pointer units (4 a cell) |
| +6-7 | `UV_Y` | a canvas's event: its row from the canvas's top, in pointer units (8 a cell) |
| +8 | `UV_KIND` | a canvas's event: `UC_PRESS` (1), `UC_RELEASE` (2), `UC_MOVE` (3, while the button is held), `UC_WHEEL` (4); else 0 |
| +9 | `UV_MODS` | the modifiers of the last queue entry OOUI took (`EV_MODS`'s then) |
| +10 | `UV_USAGE` | the code of the last queue entry OOUI took: a key's HID usage |
| +11 | `UV_CHAR` | a key's character, ASCII, 0 none; 0 in an event no key made |
| +12 | `UV_FLAGS` | `UV_LIVE` (`$01`): a drag or an edit going on, more to come; `UV_DOUBLE` (`$02`): a double-click; `UV_KEYED` (`$04`): made by a key |
| +13-15 | | reserved, 0 |

`UV_LEN` (13) is the bytes used. `UV_X` and `UV_Y` are written only by a canvas's event, so after another event
they hold what the last canvas event put there. `UV_MODS` and `UV_USAGE` hold the last queue entry OOUI read, so in
an event no key made in this call (a field's last change as the focus leaves, a click) they may still hold an
earlier key's: a program acting on a key tests `UV_KEYED`. In `UE_NONE` they are 0.

**`UI_RECT`** (`UISTATE` + 16, 4 bytes): [`ui_rect`](#ui-rect)'s answer, good until the next OOUI call, +0 the column, +1 the row, +2 the width, +3 the
height, in cells on the screen.

**`UI_RAW`** (`UISTATE` + 20, 8 bytes): a `UE_RAW` event's queue entry, as the event area holds it
([chapter 8, "The queue"](08-game-services.md#the-queue)): `EQ_KIND`, `EQ_CODE`, `EQ_VALUE`, `EQ_MODS` and the
millisecond counter. While OOUI is open the queue is its, so a program reads its controllers, its devices and its
sound card's events here, and, while OOUI is suspended, every key and button.

## Errors

A refusal comes back with carry set and the error in A:

| # | Name | From | Why |
|---|---|---|---|
| 1 | `UX_VERSION` | every call before `ui_load`; `ui_open`; `ui_load` | no `ui_load` yet; OODOS without input or DMA (function 80's `OA_INPUT`, `OA_DMA`); a bank this program can't take (0 or more than 4 blocks, more `UISTATE` than the program has, a call it lacks) |
| 2 | `UX_AREA` | `ui_open` | no event area, or one below layout 2 (2 and later are taken; layout 2 is final) |
| 3 | `UX_MEMORY` | `ui_open`, `ui_load` | no card bank free, or the font's copy or the maps' clearing refused; no block free |
| 4 | `UX_TABLE` | `ui_open` | the table breaks one of its rules |
| 5 | `UX_HANDLE` | the calls that take a handle; `ui_focus` | a handle that names no record; a widget that can't take the focus |
| 6 | `UX_BUSY` | `ui_open`, `ui_load`, `ui_msgbox`, `ui_pick` | a session open already; OOUI loaded already; no session, or the box or the picker up already |
| 7 | `UX_LAYER` | `ui_open` | `UO_BASE` past 1, or `UO_OVER` neither `$FF` nor above the base |
| 8 | `UX_PICK` | `ui_pick` | no work buffer to speak of (under 16 bytes), or no room for a result |
| 9 | `UX_SPRITE` | `ui_open`, `ui_flags`, `ui_settext` | a thumb's sprite not one of OOUI's after the pointer's, or an own thumb's size byte 0; an own thumb changed while its sprite shows |
| 10 | `UX_LOAD` | `ui_load` | no file, a short read, not an `OOUI.BNK`, or a bank that breaks its format |
| 11 | `UX_GX` | `ui_load` | OOLIB refused a block in W1 (`GX_INIT` not called first, or it refused) |
| 12 | `UX_STATE` | `ui_load` | `UISTATE` not on a page |

`UI_NOIMP`, the answer a later bank gets from an OOLIB routine the program doesn't link, is carry set with A = X =
`$FF`, not a `UX_*` error.

## The calls

One entry for each call, in the order of `ooui.inc`'s `.global` lines. Every call but `ui_load` is a stub that
refuses with carry set and A `UX_VERSION` until `ui_load` has filled it; the entries don't repeat that. Every call
changes A, X and Y, unless its Exit says one is kept, and W1 and aperture slot 1; called with the decimal flag clear,
it returns with it clear ([Calling OOUI](#calling-ooui)). A handle is a record's index in the table, 0-239, or one of OOUI's dialogs' (`$F0-$FD`); a handle past the
table, or a dialog's while no dialog has been made, is refused with `UX_HANDLE` by every call that takes one.

<a id="ui-open"></a>
### ui_open: start a session with a table

#### Entry

- A/X = a block of `UO_LEN` (16) bytes, in the program's memory outside `$4000-$7FFF`, which OOUI copies:

  | Offset | Name | What |
  |---|---|---|
  | +0-1 | `UO_AREA` | the event area the program opened with function 80's `FT_OPEN`, layout 2 or later; 256 bytes advised. The same area `GX_INIT` was given |
  | +2-3 | `UO_TABLE` | the widget table: `UO_COUNT` records of `UW_LEN` (16) bytes |
  | +4 | `UO_COUNT` | the table's records, 1-240 (`UI_MAXREC`) |
  | +5-6 | `UO_THEME` | a theme of `TH_LEN` (64) bytes; 0 the default, `UI_HOUSE` |
  | +7-8 | `UO_KEYS` | the accelerator table; 0 none |
  | +9 | `UO_BASE` | the layer the widgets go on, 0 or 1 |
  | +10 | `UO_OVER` | the layer for menus, dialogs and `UF_OVERLAY` windows: the layer above the base (1, with `UO_BASE` 0), or `$FF` for none: they go on the base layer, and what they covered is drawn again when they go |
  | +11 | `UO_SPRITE` | the first sprite OOUI may use: the pointer's |
  | +12 | `UO_SPRITES` | how many, 0-16, from `UO_SPRITE` on; 0 is no pointer and no sprite thumb |
  | +13 | `UO_FLAGS` | `UO_OWNMOUSE` (`$01`): the program sets the mouse's mode and the pointer itself, and OOUI sets neither; the other bits 0 |
  | +14-15 | `UO_WIDGETS` | ignored: every widget type is in `OOUI.BNK`. `UI_END` defines `name_WIDGETS` as 0 for it |

- Before it: the area opened, `GX_INIT` given the same area, `GX_PALINIT` and `GX_SPRINIT` called, `ui_load` done.

#### Exit

- Carry clear: the session is open.
- Carry set: refused, A the error, and no card memory taken.

#### Refusals

Checked in this order:

- `UX_BUSY`: a session is open already. Nothing is changed.
- `UX_VERSION`: OODOS's function 80 doesn't report both `OA_INPUT` and `OA_DMA` (`FT_INFO`).
- `UX_AREA`: `UO_AREA` is 0, or its area's layout (`EV_LAYOUT`) is below 2.
- `UX_LAYER`: `UO_BASE` is past 1, or `UO_OVER` is neither `$FF` nor 1 with `UO_BASE` 0.
- `UX_TABLE`: `UO_COUNT` is 0 or past 240.
- Then the records, one by one from 0, each first for `UX_TABLE` and then for `UX_SPRITE`, so the first bad record
  decides:
  - `UX_TABLE`: it breaks a rule of the widget table's (a type of `UT_COUNT` or more, a parent at or after it, an
    unused record as its parent, a menu not on a menu bar, an item or a line not in a menu, a radio button not in a
    group, a menu, item, line or radio button at the top, a parent that is a menu bar, a menu, an item or a line
    but for a menu on a menu bar and an item or a line in a menu, more than 16 deep);
  - `UX_SPRITE`: a slider's or a scroll bar's `UF_SPRITE` thumb names a sprite that isn't one of OOUI's after the
    pointer's (`UO_SPRITE` + 1 to `UO_SPRITE` + `UO_SPRITES` - 1), or its `UF_OWNTHUMB` size byte is 0.
- `UX_MEMORY`: `GX_VALLOC` found no card bank free, or the copy of the console's font or the clearing of the maps
  was refused (the card memory is freed again).

#### Side effects

- The block, the theme's address and the table's address are kept; OOUI reads the table, its texts, the theme
  and the accelerator table where they are, from now until `ui_close`.
- Each record's `UW_STATE` is set to 0 and its `UF_DIRTY` set as the table is checked, and each widget's value is
  held to its range, as `ui_setvalue` holds it. A refusal by `UX_TABLE` or `UX_SPRITE` may leave some records so
  changed.
- OOUI's card memory is taken, its font made (the console's, with OOUI's glyphs) and both maps cleared to
  transparent cells.
- Unless `UO_OWNMOUSE`, `UO_SPRITES` is 0, or no mouse is plugged in (`EV_DEVICES`): the pointer's image is
  written, the mouse set to absolute mode with limits 319 and 239 (function 81's `IN_MOUSE`), and OODOS told to
  move sprite `UO_SPRITE` with it (function 83's `DM_POINTER`). A mouse plugged in later gets the pointer at a
  later `ui_poll`.
- The focus goes to the first widget, from handle 0, that can take it, or nowhere.
- **Nothing is drawn, and the layers aren't touched.** The layers' registers, the palette's entries and the
  video card's CTRL stay as the program left them until the end of the first `ui_poll`'s paint, which sets them
  and shows OOUI's layers with their picture finished. A console on layer 0 shows until then.

#### Since

`UI_IFACE` 3: an event area of layout 2 or later taken. (`ui_open` itself is U1's.)

#### Status

**built**

<a id="ui-close"></a>
### ui_close: end the session

#### Entry

None.

#### Exit

- Carry clear, whether a session was open or not.

#### Refusals

None.

#### Side effects

While a session is open:

- A press held is let go (a widget's last `UE_CHANGE` isn't given), and a key's repeat and a first click
  forgotten.
- The pointer goes out of sight and OODOS stops moving it, if OOUI set it; the pointer's sprite's image is put on
  card page 0, off the memory OOUI frees, unless `UO_OWNMOUSE` or `UO_SPRITES` 0.
- OOUI's sprite thumbs go out of sight, and those whose image is OOUI's are put on card page 0; a `UF_OWNTHUMB`
  image stays as the program set it.
- OOUI's card memory is freed (`GX_VFREE`) and the console's screen shown again (`GX_CONSOLE`).

The table, the event area and the blocks stay: the program may call `ui_open` again, with the same table or
another, without `ui_load`. A session that isn't open is left as it is.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-poll"></a>
### ui_poll: take one event, or draw

#### Entry

None.

#### Exit

- Without a session: A = `UE_NONE`, X = `UI_NONE`, Y = 0, carry clear; nothing else is read or written (`UI_EV`
  is left as it was, and no event area is read).
- A = the event (`UE_*`), X = its widget's handle (`UI_NONE` for none; a dialog's widget by its public handle,
  `$F0-$FD`), Y = what the event says it is (the key's HID usage for `UE_KEY`, the menu for `UE_MENU`, the queue
  entry's kind for `UE_RAW`; else 0).
- `UI_EV` holds the event: its code, its handle, `UV_VALUE`, `UV_KIND`, `UV_MODS`, `UV_USAGE`, `UV_CHAR` and
  `UV_FLAGS` set for this event; `UV_X` and `UV_Y` written only by a canvas's event.
- Carry clear.

#### Refusals

None.

#### Side effects

One call, one event. In this order, the first that gives an event ends the call:

1. An event left waiting by an earlier call (a field's last `UE_CHANGE` when the focus left it; a slider's or a
   scroll bar's last when `ui_hide` let it go).
2. The pointer, if it has moved: a drag goes on (`UE_CHANGE` with `UV_LIVE`, a canvas's `UC_MOVE`), and the widget
   under it is found again (`US_HOT`).
3. The event area's queue: one entry taken, `EV_QTAIL` moved on. A key goes where [keys go](#keys-and-the-mouse), the left
   button presses and releases, the wheel goes to what is under the pointer. A key's release, a modifier key
   alone, and the other mouse buttons are taken and give nothing; an entry OOUI doesn't use (a controller, a
   device plugged in or out, the sound card's) is `UE_RAW`, its 8 bytes in `UI_RAW`. A mouse plugged in gets the
   pointer, as `ui_open` sets it. While OOUI is suspended, every entry is `UE_RAW`.
4. With the queue empty: the picker's listing goes on (a few files a poll); a key held repeats, after the theme's
   delay and at its rate, while the focus and the modal window stay; the first modal window shown, or the last
   hidden, gives `UE_MODAL`.
5. With nothing else: **the paint**. Every record marked is drawn, and whatever lies under a place that changed; the sprite thumbs are placed; on the first paint after `ui_open`, `ui_resume` or a
   `ui_theme` before it, the layers' registers, the palette and CTRL are set at its end, so the picture shows
   finished. Then `UE_NONE`, with X `UI_NONE` and Y 0. A poll with nothing changed draws nothing. While OOUI is
   suspended nothing is drawn.

Each event passes the message box's and the picker's filters first, which keep their own widgets' events and turn
a finished dialog into its answer. Keys and the mouse are routed as [Keys and the mouse](#keys-and-the-mouse) says.

The program calls `ui_poll` until it returns `UE_NONE`, then does its frame's work. It polls once before it
expects OOUI's screen to be seen.

#### Since

`UI_IFACE` 3: the 16-byte `UI_EV`, `UV_X` and `UV_Y` only from a canvas.

#### Status

**built**

<a id="ui-show"></a>
### ui_show: show a widget

#### Entry

- A = a handle.

#### Exit

- Carry clear.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

- `UF_HIDDEN` is cleared; the widget and its children are drawn at the next paint.
- The focus stays where it is if it still can; else it moves to the next widget that can take it. A
  `UF_MODAL` window shown takes the input: the focus goes into it, and a menu down outside it goes up. The
  first modal window shown gives `UE_MODAL` at a later `ui_poll`.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-hide"></a>
### ui_hide: hide a widget

#### Entry

- A = a handle.

#### Exit

- Carry clear.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

- A press held on the widget or inside it is let go: a slider's or a scroll bar's last `UE_CHANGE` comes at the
  next `ui_poll`; a button comes up with no click.
- `UF_HIDDEN` is set; what the widget covered, its shadow too, is drawn again at the next paint.
- A menu down inside it goes up. The focus moves on if it was inside it. The last modal window hidden gives
  `UE_MODAL` 0 at a later `ui_poll`.
- `UI_MSG` takes the message box away, and `UI_PICKER` the picker, with no answer; the picker's listing stops.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-flags"></a>
### ui_flags: set and clear a widget's flags

#### Entry

- Y = a handle.
- A = the flags to set, X = the flags to clear (`UF_*`). `UF_DIRTY` and `UF_HIDDEN` are taken out of both:
  `ui_show` and `ui_hide` change `UF_HIDDEN`, and only OOUI sets `UF_DIRTY`. A bit in both is cleared.

#### Exit

- Carry clear, A = the widget's flags now.
- Carry set, A = the error, the flags as they were.

#### Refusals

- `UX_HANDLE`: a handle that names no record.
- `UX_SPRITE`, a slider or a scroll bar, the record left as it was and nothing marked to draw: the new flags would
  give a `UF_SPRITE` thumb a sprite that isn't one of OOUI's after the pointer's, or a `UF_OWNTHUMB` thumb a size
  byte of 0, as `ui_open` checks them; or they change `UF_OWNTHUMB` while `UF_SPRITE` is set both before and after
  (the sprite's image would change hands while it shows). Turning `UF_SPRITE` on or off in the same call as
  `UF_OWNTHUMB` is taken.

#### Side effects

- Where the widget was, and the widget, are drawn again at the next paint; the focus, the modal window and the
  overlay are found again (a widget disabled loses the focus; a menu down that is disabled goes up).
- A sprite thumb whose `UF_SPRITE` is cleared goes out of sight.
- On a scroll bar, `UF_MARGIN` changes what `UW_B` means (with it, the page is its low byte and the margin its
  high byte; without it, the page is the whole word), so the program writes `UW_B` for the new meaning first.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-settext"></a>
### ui_settext: give a widget its text

#### Entry

- Y = a handle.
- A/X = the word for `UW_TEXT`: a 0-terminated string, 0 for none, or what the type keeps there (a list's or a
  canvas's routine with `UF_ROUTINE`, a list's or a choice's array, a field's buffer, a slider's or a scroll bar's
  thumb bytes).

#### Exit

- Carry clear.
- Carry set, A = the error.

#### Refusals

- `UX_HANDLE`: a handle that names no record.
- `UX_SPRITE`, a slider or a scroll bar with `UF_SPRITE`: the word would give the thumb a sprite that isn't one of
  OOUI's after the pointer's (a scroll bar's, the high byte), or a `UF_OWNTHUMB` size byte of 0 (the low byte). The
  word is put back as it was.

#### Side effects

- The widget is drawn again at the next paint, when the word is taken. A refusal (`UX_SPRITE`) leaves the record
  exactly as it was, `UF_DIRTY` included, as `ui_flags`'s refusal does.
- A button's, a check box's or a radio button's new key letter (its `&`) takes effect.
- A scroll bar's thumb that takes a new sprite: the old sprite goes out of sight, and the new one is placed at the
  next paint.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-setvalue"></a>
### ui_setvalue: set a widget's value

#### Entry

- Y = a handle.
- A/X = the value for `UW_VALUE`.

#### Exit

- Carry clear.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

- A button's (a toggle's state), a check box's and a menu item's (its check mark) value is 1 for any value but 0.
- The value is held to the type's range: a bar's, a slider's and a scroll bar's to 0-`UW_A`; a list's and a
  choice's below `UW_A`, their `$FFFF` (none) kept, and one with no rows or texts given `$FFFF`. Another type's is
  written as it is (a group's radio button, a field's cursor).
- The widget is drawn at the next paint; for a slider or a scroll bar with a sprite thumb, only the thumb is
  placed again.
- No event: `UE_CHANGE` is for what the user changes.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-getvalue"></a>
### ui_getvalue: read a widget's value

#### Entry

- Y = a handle.

#### Exit

- Carry clear, A/X = its `UW_VALUE`.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

None. The program may read `UW_VALUE` in its table as well; `ui_getvalue` also reads a dialog's widget's.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-dirty"></a>
### ui_dirty: draw a widget again

#### Entry

- A = a handle.

#### Exit

- Carry clear.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

- The widget is marked to be drawn, with its children, at the next paint; an item's menu and a menu's menu bar
  with it.
- A button's, a check box's or a radio button's key letter is read again from its text.
- On a window: the modal window and the overlay are found again, since the program may have written the window's
  `UF_MODAL` or `UF_OVERLAY` itself.

The call after the program writes a record's text, value or other fields itself. After it moves or resizes a
record by its fields (`UW_X`, `UW_Y`, `UW_W`, `UW_H`, a window's frame), or changes a record's type or parent, or
writes `UF_MODAL`, `UF_OVERLAY` or `UF_HIDDEN` on a record that isn't a window, it calls `ui_redraw` instead:
`ui_dirty` draws the record where it now is, but doesn't say that what covers what has changed.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-redraw"></a>
### ui_redraw: draw everything again

#### Entry

None.

#### Exit

- Carry clear.

#### Refusals

None.

#### Side effects

- The whole screen, both layers, is drawn again at the next paint.
- Every record's key letter is read again, and the modal window, the overlay and every record's place are found
  again.

After the program has had the screen (outside `ui_suspend`), or changed records by their fields in a way
`ui_dirty` doesn't cover.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-focus"></a>
### ui_focus: move the focus

#### Entry

- A = a handle.

#### Exit

- Carry clear: the focus is there.
- Carry set, A = `UX_HANDLE`: it isn't, and the focus stays.

#### Refusals

- `UX_HANDLE`: a handle that names no record, or a widget that can't take the focus: a type that takes none, hidden
  (or a parent hidden), `UF_DISABLED`, `UF_NOFOCUS`, or outside the modal window that shows.

#### Side effects

- The old and the new focus are drawn again, and their windows if the focus changes window (the title's colour).
- A field that had the focus and was edited gives its last `UE_CHANGE` at the next `ui_poll`.
- No `UE_FOCUS`: that event is for what the user moves.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-getfocus"></a>
### ui_getfocus: which widget has the focus

#### Entry

None.

#### Exit

- Carry clear, A = the focus's handle (a dialog's widget's public one), or `UI_NONE` for none.

#### Refusals

None.

#### Side effects

None.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-rect"></a>
### ui_rect: where a widget is on the screen

#### Entry

- A = a handle.

#### Exit

- `UI_RECT` = the widget's place on the screen, in cells: +0 its column, +1 its row, +2 its width, +3 its height,
  the width and height held to the room its parent's client area leaves.
- Carry clear: it shows.
- Carry set, A = 0: it doesn't show (it, or a parent, is hidden; an item of a menu that isn't down; a record more
  than 16 deep). `UI_RECT` then holds where it would be, but for a record more than 16 deep or an item with no place
  on its menu bar, where it holds no place to use.
- `UI_RECT` is good until the next OOUI call, which may overwrite it: a program copies what it needs first.

#### Refusals

- `UX_HANDLE`: a handle that names no record (carry set, A `UX_HANDLE` (5), `UI_RECT` unchanged). A widget that
  doesn't show isn't refused: carry set and A = 0 tell the two apart.

#### Side effects

None.

#### Since

`UI_IFACE` 3: `UI_RECT` at `UISTATE` + 16.

#### Status

**built**

<a id="ui-info"></a>
### ui_info: the grid and the backend

#### Entry

None.

#### Exit

- Carry clear, A = the grid's columns (80), X = its rows (30), Y = the backend: `UB_TEXT` (0). `UB_BITMAP` (1)
  is a bitmap backend's, which isn't built.

#### Refusals

None.

#### Side effects

None. It needs no session.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-theme"></a>
### ui_theme: change the theme

#### Entry

- A/X = a theme of `TH_LEN` (64) bytes, in the program's memory outside `$4000-$7FFF`; 0 for the default,
  `UI_HOUSE` (the bank's own copy).

#### Exit

- Carry clear.

#### Refusals

None.

#### Side effects

- The theme is kept, and read where it is from now on.
- While a session is open and not suspended: the layers' palette groups, the theme's colours and the pointer's are
  set now (or, before the first paint after `ui_open` or `ui_resume`, at that paint's end), and everything is drawn
  again at the next paint.
- While OOUI is suspended, the theme is only kept: nothing on the card changes, and `ui_resume` sets it. While no
  session is open it has no effect: `ui_open` takes its block's `UO_THEME`.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-suspend"></a>
### ui_suspend: give the program the screen

#### Entry

None.

#### Exit

- Carry clear.

#### Refusals

None.

#### Side effects

- A key's repeat, a first click and a press held are dropped (a held widget's last `UE_CHANGE` waits for the next
  `ui_poll`).
- The pointer goes out of sight, if OOUI set it, and OOUI's sprite thumbs go out of sight.
- OOUI draws nothing until `ui_resume`: the layers, the palette and CTRL are the program's. `ui_poll` gives every
  queue entry as `UE_RAW` (keys pressed and released, every button, the wheel), runs no picker listing and gives
  no `UE_MODAL`.
- A second `ui_suspend` does nothing more. Without a session it only marks OOUI suspended, which `ui_open` clears.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-resume"></a>
### ui_resume: take the screen back

#### Entry

None. Without a session it only clears the suspended mark (which `ui_suspend` sets without a session, and
`ui_open` clears anyway), carry clear: no pointer is set, no card memory is touched, and the video card's registers
stay as they were, so it is safe after `ui_close` and before `ui_open`.

#### Exit

- Carry clear.

#### Refusals

None.

#### Side effects

- OOUI is no longer suspended. The pointer is set again, as `ui_open` sets it (functions 81 and 83).
- Everything is drawn again at the next paint, at whose end the layers' registers, the palette (in the theme chosen
  meanwhile) and CTRL are set again.
- A key letter the program wrote into a record's text meanwhile takes effect at the next `ui_redraw` or `ui_dirty`
  on that record.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-setrange"></a>
### ui_setrange: set a widget's range

#### Entry

- Y = a handle.
- A/X = the word for `UW_A`: a list's rows, a choice's texts, a bar's, a slider's or a scroll bar's top (its
  value's highest).

#### Exit

- Carry clear.

#### Refusals

- `UX_HANDLE`: a handle that names no record.

#### Side effects

- `UW_A` is written, and the value held to the new range as `ui_setvalue` holds it: a list's selection past its
  last row moves to the last (none, `$FFFF`, with no rows).
- The widget is drawn again at the next paint. No event.
- On another type the word is written into `UW_A` as it is: a field's `UW_A` is its buffer's size and first
  character shown, an item's the key it shows.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-msgbox"></a>
### ui_msgbox: put up a message box

#### Entry

- A/X = a block of `UM_LEN` (6) bytes:

  | Offset | Name | What |
  |---|---|---|
  | +0-1 | `UM_TEXT` | the text, 0-terminated, its lines split at CR (`$0D`), 4 lines at most; 0 none |
  | +2-3 | `UM_TITLE` | the title, 0-terminated |
  | +4 | `UM_BUTTONS` | `UM_OK` (0): OK; `UM_OKCANCEL` (1): OK and Cancel; `UM_YESNO` (2): Yes and No |
  | +5 | `UM_DEFAULT` | the button the focus starts on, 0 the first or 1 the second (with two) |

  OOUI copies the block; the text and the title are read where they are while the box is up.

#### Exit

- Carry clear: the box is up.
- Carry set, A = the error.

#### Refusals

- `UX_BUSY`: no session is open, or a message box is up already (the live one is left as it is).

#### Side effects

- A modal window of OOUI's (`UI_MSG`), on the overlay, centred. Its width is the largest of its longest line, its
  title plus 2, and 22, plus 4, at most 78; its height is its lines plus 4. Its buttons are 10 cells wide on
  its last row. The focus goes to the default button; `UE_MODAL` follows as for any modal window.
- Enter presses the button with the focus, Escape the last button (OK alone is both); a click on a button, or Y
  and N in a Yes/No box, press it. The answer is `UE_CLOSE` with X `UI_MSG` and `UV_VALUE` 0 (OK or Yes) or 1
  (Cancel or No), and the box goes. Its other widgets' events are kept from the program, but for `UE_MODAL`.
- `ui_hide` on `UI_MSG` takes the box away with no answer.
- A message box is drawn over the picker if both are up.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-pick"></a>
### ui_pick: put up the file picker

#### Entry

- A/X = a block of `UP_LEN` (20) bytes, which OOUI copies, but for `UP_CHOSEN`, which it writes in the program's
  block:

  | Offset | Name | What |
  |---|---|---|
  | +0-1 | `UP_TITLE` | the window's title |
  | +2-3 | `UP_TYPES` | the types listed: three-letter types one after another, ended by 0 (`"MP3SIDWAV", 0`); 0 every file |
  | +4 | `UP_FLAGS` | `UP_MULTI`, `UP_NEW`, `UP_DRIVES`, `UP_USERS`, `UP_ADD`, `UP_ALL`, `UP_STAY` ([The file picker](#the-file-picker)) |
  | +5 | `UP_DRIVE` | the drive to start on: 1 A: … 7 G:, 13 M:; 0 the current drive. Another drive starts on A: |
  | +6 | `UP_USER` | the user to start on, 0-15; `$FF` the current user |
  | +7-8 | `UP_RESULT` | the result buffer: `UP_ELEN` (16) bytes an entry |
  | +9 | `UP_ROOM` | its room, in entries, 1-255 |
  | +10 | `UP_CHOSEN` | the entries given (OOUI writes it, at an answer of 0, 1 or 3) |
  | +11-12 | `UP_COLUMN` | a column routine, 0 none ([The file picker](#the-file-picker)) |
  | +13-14 | `UP_EXTRA` | an extra button's text, 0 none |
  | +15-16 | `UP_WORK` | a work buffer for the listing |
  | +17-18 | `UP_WORKLEN` | its length in bytes: `UP_ELEN` a file listed, so the length ÷ 16 files |
  | +19 | | reserved, 0 |

  The title, the types, the result and work buffers, the column routine and the extra text are read where they
  are while the picker is up.

#### Exit

- Carry clear: the picker is up.
- Carry set, A = the error.

#### Refusals

- `UX_BUSY`: no session is open, or the picker is up already (the live one is left as it is).
- `UX_PICK`: a work buffer of fewer than 16 bytes, or `UP_ROOM` 0.

#### Side effects

- A modal window of OOUI's (`UI_PICKER`), on the overlay: the drive and user choices (each shown only with its
  flag), a list of 16 rows, a status line, the name field, and its buttons. The focus goes to the list.
- The drive and user to start on are read (functions 25 and 32) when the block doesn't give them.
- The listing starts: the directory is read a few files at each idle `ui_poll`, with the status line saying
  "Reading..." until it is done.
- The answer is `UE_PICK` ([The file picker](#the-file-picker)).

#### Since

`UI_IFACE` 2: `UP_ADD` and `UP_STAY`; Add all closes the picker without `UP_STAY`.

#### Status

**built**

<a id="ui-relist"></a>
### ui_relist: read the picker's directory again

#### Entry

None.

#### Exit

- Carry clear.

#### Refusals

None.

#### Side effects

- The picker's listing starts again: nothing listed, no selection, the list's top at its first row, "Reading..."
  in its status line, and the directory read again a few files at each idle `ui_poll`. For a program that
  changed a drive under the picker (mounted a disk image, say).
- With the picker not up, nothing shows; its listing doesn't run.

#### Since

`UI_IFACE` 1

#### Status

**built**

<a id="ui-load"></a>
### ui_load: load OOUI.BNK

#### Entry

- A/X = an FCB with its drive and name set, in the program's memory outside `$4000-$7FFF`, opened in the program's
  current user; or 0 for `A:OOUI.BNK`, opened in user 0.
- After `GX_INIT`, before `ui_open`.

#### Exit

- Carry clear: loaded. The stubs are filled, `UISTATE` is zeroed, `UISTATE` + `UI_IMPSAT` holds the program's
  import count, `UI_BANKIF` the bank's interface version.
- Carry set, A = the error.

#### Refusals

Checked in this order:

- `UX_STATE`: `UISTATE` doesn't start on a page. Nothing is opened.
- `UX_BUSY`: OOUI is loaded already. A program loads it once.
- `UX_LOAD`: the file can't be opened; its header can't be read; it isn't an `OOUI.BNK` (its first bytes aren't
  `OUB`, or its format is below 2).
- `UX_VERSION`: the bank has 0 or more than 4 blocks, needs more `UISTATE` than `UI_STATE_LEN`, or serves fewer
  calls than the program's 22. Checked before a block is taken.
- `UX_LOAD`: a block's image is 0 bytes or past `$3000`, or a call's block or address is out of range (the
  address outside `$C800-$F7FF`).
- `UX_MEMORY`: function 55 has no block free.
- Then block by block: `UX_LOAD`, the block's image short; `UX_GX`, OOLIB refused to put the block in W1
  (`GX_INIT` not called first, or it refused); `UX_LOAD`, its fixups short, or a fixup outside its image, of a kind
  `ui_load` doesn't know, naming a block the bank hasn't, an import past the header's count or past the 48 slots,
  or a variable's import the program hasn't.

After a refusal the file is closed, the program's user put back, every block taken freed again (function 57),
OOLIB's W1 map read again and block 1 put back in W1; the stubs still refuse.

#### Side effects

- The program's user is read and put back (function 32), whatever happens; the default name is opened in user 0.
- The DMA address and segment are never changed: the header and the fixups are read by `DM_LOAD` into `UISTATE`
  (function 73 gives its physical address), the images straight into the blocks.
- A block of 16 KB for each of the bank's (function 55), held until the warm boot; each image loaded at the
  block's `$0800` and its fixups applied through W1. Each fixup of a call to an OOLIB routine the program doesn't
  link is pointed at `UI_NOIMP`.
- `UISTATE` zeroed; `UI_BANKIF` set; the stubs filled from the header's entry table.

A record, not a promise: from M:, `ui_load` took 2,067,222 cycles when U3a measured it (`test_oodos_ui`).

#### Since

`UI_IFACE` 3: format 2, 1 to 4 blocks, `UI_BANKIF`, later banks taken.

#### Status

**built**

## The file picker

[`ui_pick`](#ui-pick) puts up the picker, a modal window of OOUI's on the overlay: the drive and the user, each a choice, a
list of the files of the types asked for, a status line, a name field, and its buttons. `UP_FLAGS` shapes it:

| Bit | Name | What |
|---|---|---|
| `$01` | `UP_MULTI` | several files: Space or a click marks a row (the picker keeps its own marks), and OK gives the marked files, or the selected one when none is marked |
| `$02` | `UP_NEW` | a name typed for a file that needn't exist (saving): the name field takes keys, and Enter in it gives that name. Without it the field is disabled and shows the selected file's name |
| `$04` | `UP_DRIVES` | the drive choice: A: to G: and M: |
| `$08` | `UP_USERS` | the user choice: 0 to 15 |
| `$10` | `UP_ADD` | OK reads "Add"; nothing else changes (since `UI_IFACE` 2) |
| `$20` | `UP_ALL` | an "Add all" button: every file listed is given |
| `$40` | `UP_STAY` | the picker stays up after answers 0 and 3, its marks kept, and Cancel reads "Close" (since `UI_IFACE` 2) |

**The listing.** The picker reads the directory with functions 17 and 18 in idle `ui_poll`s, a few files a poll (4
plus half the files it has listed, at most 64), so a large directory never takes a frame. OODOS keeps one
search, which the program may use between polls, so each poll's part walks the directory from its start with the
picker's own FCB, passes the files listed already and lists the next few: a search of the program's between polls
neither ends the picker's nor is taken over by it, but it must end before the program polls again. A directory that
changed between polls is read as it now is: a file gone leaves the list, the selection moving with it (or going, if
its own file went). The picker lists each file once, however many extents it has, and only those whose type is one
of `UP_TYPES`. It names the drive in its FCB, so the current drive never changes, and for each part it sets the user
(function 32), the DMA address and segment (26, 51) and the error mode (45), having read the program's (32, 52, and
the SCB by 49), and puts the program's back after. The status line reads "Reading..." while it lists, then the files
it found ("12 files"), "No files", "Drive error" for a drive it can't read, or "40 of 52 files" when the work buffer
held only some. Choosing another drive or user in the picker, or `ui_relist`, starts the listing again.

**An entry** of the result buffer, or of the work buffer, is `UP_ELEN` (16) bytes:

| Offset | Name | What |
|---|---|---|
| +0 | `UP_EDRIVE` | the drive, 1 A: |
| +1 | `UP_EUSER` | the user |
| +2-12 | `UP_ENAME` | the name and type, 8 + 3, as an FCB holds them: capitals, padded with spaces, the attribute bits clear |
| +13-15 | | 0 in the result; the picker's own in the work buffer |

A program makes an FCB of an entry by putting +0 at the FCB's +0 and +2-12 at its +1, and sets the user (function
32) before it opens the file.

**The answer** is `UE_PICK`, X `UI_PICKER`, `UV_VALUE`:

| Value | Made by | The result | The picker |
|---|---|---|---|
| 0 | OK (or Add), Enter or a double-click in the list, Enter in the name field (`UP_NEW`) | the marked files, else the selected one; or with `UP_NEW` the name in the name field, `d:` before it naming the drive. `UP_CHOSEN` their count, as many as `UP_ROOM` holds | closes; stays with `UP_STAY` |
| 1 | Cancel (or Close), Escape | none; `UP_CHOSEN` 0 | closes |
| 2 | the extra button (`UP_EXTRA`) | `UP_CHOSEN` not written | stays up |
| 3 | Add all (`UP_ALL`) | every file listed so far, as many as `UP_ROOM` holds; while the status still reads "Reading...", only those listed | closes; stays with `UP_STAY` |

OK with nothing marked or selected does nothing. A name typed that isn't one file's (a wildcard, a delimiter, a name
of more than 8 or a type of more than 3, or none) gives no answer: the status line says "Not a file name". With
`UP_NEW`, only Enter in the name field (its change with `UV_KEYED` set and `UV_LIVE` clear) chooses the typed name.
The focus leaving the field (Tab, or a click on Cancel, the extra button or the list) chooses nothing: Cancel then
answers `UE_PICK` 1, and Enter back in the field still chooses the name.

While the picker is up its own widgets' events are its own, but for `UE_KEY` (a key nothing took is the program's,
X the picker's widget with the focus) and `UE_MODAL`. A message box put up meanwhile is drawn over it. "Add all"
is drawn leftmost of the buttons and comes last in the Tab order.

**The column routine** (`UP_COLUMN`) gives each row a short text at its right, after a TAB, such as a song's title
read from the file. OOUI calls it (`JSR`, the bank in W3) as it fills a row: A/X the entry (in the work buffer), Y
the row. It returns A/X a 0-terminated string, in the program's memory outside `$4000-$7FFF`; or 0 for "not yet",
and OOUI asks again at a later poll, so a slow look inside each file can be spread over frames. A row's text is 39
characters at most. As a list's row routine, it may map W1 itself, call the BDOS and FARCALL, and use the program's
zero page but not OOUI's; it may not call OOUI. OOUI clears the decimal flag after it.

## Themes

A theme is `TH_LEN` (64) bytes: the colours, the frames' styles and the times that make OOUI's look, in the
program's memory outside `$4000-$7FFF` (or OOUI's own). `ui_open`'s `UO_THEME` and [`ui_theme`](#ui-theme) name it; 0 is the
default. Colours are entries 0-15 of a palette group of 16, the layer's PALOFS, so a theme stays out of the
program's own entries; 0 is transparent, as the card makes it.

| Offset | Name | What |
|---|---|---|
| +0 | `TH_VERSION` | 1, which a program writes. OOUI reads nothing of it today; a later OOUI may read a longer theme by it |
| +1 | `TH_FLAGS` | `TF_SHADOW` (`$01`): framed windows and menus cast a shadow, `TM_SHADOWX` columns to the right and `TM_SHADOWY` rows below, the characters under it in `TC_SHADOW`. `TF_DIM` (`$02`): while a modal window on the overlay shows, the base layer is put on `TH_DIMGROUP`. `TF_HOT` (`$04`): a button under the pointer (`US_HOT`) is drawn in `TC_BUTTONFOCUS`'s colours |
| +2-3 | `TH_PALETTE` | 16 colours for the base layer's group, 2 bytes each as `GX_PALSET` takes them; 0 the BIOS's CGA colours |
| +4-5 | `TH_OVERPAL` | 16 colours for the overlay layer's group; 0 `TH_PALETTE`'s |
| +6 | `TH_GROUP` | the base layer's group (PALOFS, 0-15) |
| +7 | `TH_OVERGROUP` | the overlay layer's group, and the pointer's |
| +8 | `TH_DIMGROUP` | with `TF_DIM`, a group of the base's colours, each halved, for the base under a modal window on the overlay. Not written when it is `TH_GROUP`, or when the session has one layer, where nothing dims |
| +9 | `TH_DESKCHAR` | the desktop's character (`$B1`, a medium shade, in both of OOUI's themes) |
| +10-17 | `TH_METRICS` | in cells: +10 `TM_FRAME` a frame's width, +11 `TM_TITLE` a title's rows, +12 `TM_PAD` a button's padding, +13 `TM_SCROLL` a scroll bar's width, +14 `TM_SHADOWX` a shadow's columns, +15 `TM_SHADOWY` its rows, +16 `TM_MENUGAP` the space after each menu title, +17 reserved. The text backend reads `TM_SHADOWX`, `TM_SHADOWY` and `TM_MENUGAP`; it draws a frame a cell wide with the title on its top line, a scroll bar a cell wide, whatever the others say |
| +18-25 | `TH_PIXELS` | a bitmap backend's sizes in pixels (a cell's width and height, a line's, a bevel's, reserved); the text backend ignores them |
| +26-29 | `TH_TIMES` | in frames: +26 a key's delay before it repeats, +27 the frames between repeats, +28 a double-click's longest gap, +29 a cursor's blink (not used: the text backend's cursor doesn't blink) |
| +30-33 | `TH_FRAMES` | a frame's style for +30 a window, +31 a modal window, +32 a panel or a group, +33 a menu: `TS_NONE` (0, a frame of spaces, still a cell wide), `TS_SINGLE` (1), `TS_DOUBLE` (2), `TS_HEAVY` (3, in block characters) |
| +34-62 | `TH_COLOURS` | an attribute, the background in bits 7-4 and the foreground in 3-0, for each of the 29 roles (`TC_COUNT`) below |
| +63 | `TH_POINTER` | the pointer's colours: its outline in bits 7-4, its fill in 3-0 |

The roles, each `TC_*` an offset in the theme (`TH_COLOURS` + *n*):

| *n* | Role | Colours |
|---|---|---|
| 0 | `TC_DESKTOP` | the desktop |
| 1 | `TC_FRAME` | the frames of windows, panels and groups |
| 2 | `TC_TITLE` | the title of the window that holds the focus |
| 3 | `TC_TITLEOFF` | the other windows' titles |
| 4 | `TC_CLIENT` | a window's, a panel's and a group's inside |
| 5 | `TC_LABEL` | a label, and a panel's and a group's title |
| 6 | `TC_BUTTON` | a button |
| 7 | `TC_BUTTONFOCUS` | the button with the focus; with `TF_HOT`, the one under the pointer |
| 8 | `TC_BUTTONDOWN` | a button held down |
| 9 | `TC_DISABLED` | a disabled widget |
| 10 | `TC_ACCEL` | a key letter: its foreground only, on the widget's background |
| 11 | `TC_CHECK` | a check box and a radio button |
| 12 | `TC_MENUBAR` | the menu bar |
| 13 | `TC_MENU` | a menu's items |
| 14 | `TC_MENUSEL` | the item selected, and the title of the menu down |
| 15 | `TC_LIST` | a list's rows |
| 16 | `TC_LISTSEL` | the selection, with the focus |
| 17 | `TC_LISTCUR` | the selection without the focus, and a `UL_CURRENT` row |
| 18 | `TC_LISTDIM` | a `UL_DIM` row |
| 19 | `TC_LISTMARK` | a marked row |
| 20 | `TC_FIELD` | a field, and a choice |
| 21 | `TC_FIELDFOCUS` | the field or choice with the focus |
| 22 | `TC_SCROLL` | a scroll bar's and a slider's track |
| 23 | `TC_THUMB` | a thumb drawn as a cell |
| 24 | `TC_BAR` | a bar's filled cells |
| 25 | `TC_BAREMPTY` | the rest of a bar |
| 26 | `TC_SHADOW` | a shadow |
| 27 | `TC_DIALOG` | kept for a dialog's inside; the text backend draws the dialogs with `TC_CLIENT` |
| 28 | `TC_DIALOGFRAME` | kept for a dialog's frame; the text backend draws it with `TC_FRAME` |

**OOUI's two themes.** `UI_HOUSE`, the default, is the OO-1's own look: OO-Amp's 16 colours in their order, single
frames with a double one for modal windows, shadows. `UI_TURBO` is Turbo Vision's blue, on the CGA's 16 colours,
with double frames for windows. Both are 64 bytes and their 16 colours; a program that names one links its copy
from `ooui.lib`, and 0 is the bank's own copy of `UI_HOUSE`. The pointer takes its colours from `TH_POINTER` in
`TH_OVERGROUP`.

## Glyphs

OOUI's font is the console's, copied into OOUI's card memory, with these codes redrawn (`UG_*`); a program may use
them in its own texts on OOUI's layers.

| Code | Name | Glyph |
|---|---|---|
| `$01-$0F` | `UG_VBAR` + *n* | a vertical bar *n*/16 full from the bottom (16/16 is `$DB`); `UG_VBAR` itself is `$00` |
| `$12-$17` | `UG_HBAR1` to `UG_HBAR1` + 5 | a horizontal bar 1/8 to 6/8 full from the left |
| `$1C` | `UG_HBAR7` | 7/8 full (8/8 is `$DB`) |
| `$7F` | `UG_BOX` | a check box, empty |
| `$9B` | `UG_BOXON` | a check box, ticked |
| `$9C` | `UG_RADIO` | a radio button, off |
| `$9D` | `UG_RADIOON` | a radio button, on |
| `$9E` | `UG_FOLDER` | a folder (in the font; the picker doesn't draw it today) |
| `$9F` | `UG_DRIVE` | a drive (the same) |

Code page 437's box drawing (`$B3-$DA`), shades (`$B0-$B2`), blocks (`$DB-$DF`), arrows (`$10`, `$11`,
`$18-$1B`, `$1D-$1F`) and accented letters (`$80-$9A`, `$A0-$A8`) stay as the console has them.

## OOUI.BNK

`OOUI.BNK` is OOUI's code: the file `make -C oodos ooui` makes with `oodos/tools/mkbank.py`, which the demo card
carries on A:, user 0. This is its format, header format 2, which `ui_load` reads and
a later bank keeps.

**The file** is 128-byte records: record 0 the header; then each block's image from a record of its own, in order;
then each block's fixups from a record of its own. The bank built today is 43,136 bytes: 3 blocks, A (the core and
the menus), B (the widgets) and C (the dialogs and the paint's cache).

**The header** (record 0):

| Offset | What |
|---|---|
| +0-2 | `OUB` |
| +3 | the header's format: 2. `ui_load` takes 2 or later; a later format only adds fields after these |
| +4 | the interface version, `UI_IFACE` when the bank was built (`ui_load` copies it to `UI_BANKIF`) |
| +5 | the blocks, 1-4 |
| +6-7 | the bytes of `UISTATE` the bank uses, at most the program's `UI_STATE_LEN` |
| +8 | the imports, the import table's count (below) |
| +9 | the calls, the entry table's count; at least the program's |
| +10-41 | four slots of 8 bytes, one a block (0 past the bank's blocks): +0-1 its image's first record, +2-3 the image's length in bytes (1 to `$3000`), +4-5 its fixups' first record, +6-7 its fixups' count (2-byte entries, the steps counted) |
| +42 | the entry table: 3 bytes a call, in the stubs' order: the block (0 the first, to the bank's blocks less 1), the call's address in it (`$C800-$F7FF`). The record has room for 28 |

**A block's image** is the bank's common part (`UICOM`, the same in every block) and then the block's own code and
data, loaded at the block's `$0800`, so the block runs at `$C800-$F7FF` in W3, with common memory above it.

**The fixups** make the image the program's: each is 2 bytes, the step from the last fixup's place (the first's
from the image's start), then its kind:

| Kind | The byte or word at the place |
|---|---|
| `$00` | a byte: plus `UISTATE`'s page, less `$10` (the bank is linked with `UISTATE` at `$1000`) |
| `$01` | a byte: plus OOUI's zero page, less `$10` (linked at `$10`) |
| `$02` | a byte, 1 to the bank's blocks: becomes that block's number (the bank's first block for 1) |
| `$80` + *i* | a word: the word, less (`$4000` + *i* × `$400`), plus import *i*'s value (a routine) |
| `$C0` + *i* | the same, import *i* a variable |
| `$FF` | nothing: a step of 255 more |

<a id="imports"></a>
**The imports** are what the bank takes from the program and OODOS, in this order; `UI_IMPSAT` holds the program's
count (22 today):

| *i* | Import | *i* | Import |
|---|---|---|---|
| 0 | FARCALL (from function 72's block) | 11 | `GX_SPRPOS` |
| 1 | `GX_VALLOC` | 12 | `GX_SPRSHOW` |
| 2 | `GX_VFREE` | 13 | `GX_PALSET` |
| 3 | `GX_VMAP` | 14 | `GX_PALSHOW` |
| 4 | `GX_VCOPY` | 15 | `GX_CONSOLE` |
| 5 | `GX_VFILL` | 16 | `GX_V`, a variable |
| 6 | `GX_LAYER` | 17 | `GX_R`, a variable |
| 7 | `GX_PALOFS` | 18 | `GX_X`, a variable |
| 8 | `GX_SHOW` | 19 | `GX_Y`, a variable |
| 9 | `GX_SPRIMG` | 20 | `GX_A`, a variable |
| 10 | `GX_SPRATTR` | 21 | `GX_C`, a variable |

These are OOLIB's ([chapter 8, "The library"](08-game-services.md#the-library)), linked into the program from
`oolib.lib`: OOUI draws with the program's own copy of OOLIB, so OOUI and the program share its record of the card
memory and of W1.

**What a later bank may do, and a program may rely on** (the interface's rules from OODOS 1.0):

- add calls at the entry table's end, and imports at the import table's end, with the interface version raised; a
  call keeps its number and its meaning;
- add header fields after those above, and records of its own (each image says where it starts);
- keep the fixup kinds as they are;
- add routine imports only: the six variable imports are frozen at OODOS 1.0, and a later bank shares new state
  through calls. A call's import past the program's count is given `UI_NOIMP`; a variable's past it can only be a
  malformed bank, and `ui_load` refuses it (`UX_LOAD`);
- turn off what needs an import past `UISTATE` + `UI_IMPSAT`;
- never need more than 2,048 bytes of `UISTATE`, 4 blocks or 48 imports.

**The bank's own rules,** which `mkbank.py` holds when it builds one: the bank is linked three times with
`UISTATE`, the zero page, the imports and the blocks' numbers at different places, and every byte that moves must be
one fixup of a kind above, with the fixups proved by a third link; no code in one block names another block's
symbol, but through a block's dispatcher (`AENT`, `BENT`, `CENT`, `DENT`), and common code names no block's; no code
segment falls through into another; no unnamed label (a reference through one can't be checked); OOUI's own 8 bytes
of zero page and no other; each block, with the common part, fits `$C800-$F7FF`; and the 65C816 rules hold on the
relocated images. A crossing between blocks keeps A, X, Y, the carry and V, not N and Z.

## What it costs

Records, not promises: each was measured by `test_oodos_ui`, or OO-Amp's tests, when it was built.

- **A call** is a far call: the crossing into a block and back took 322 cycles at U3a.
- **An idle `ui_poll`**, with nothing changed and nothing waiting, draws nothing: 877 cycles on UITEST's screen.
- **A key's change on screen**, OO-Amp's measure: 0.92 frames after speed step S3.
- **`ui_load`** from M: took about 2.1 million cycles at U3a; OO-Amp's start-up spent 17.5 frames in it then.
- **Memory:** the program part (about 1.5 KB with the stubs), `UISTATE` (2 KB), 3 blocks, a card bank.

hw/ooui.md has the measurements, and why the paint costs what it does
([U3b: the outcome](../../hw/ooui.md#u3b-the-outcome), [S3](../../hw/ooui.md#u3b-speed-step-s3-the-faster-paint-pass)).

## Rules for a program

- **It never draws a widget itself,** nor writes OOUI's layers, its card memory, its sprites or its palette groups
  while a session is open and not suspended. To draw on the screen it suspends OOUI (`ui_suspend`), or draws on a
  layer OOUI doesn't use (a session on layer 1 alone, `UO_BASE` 1 and `UO_OVER` `$FF`, leaves layer 0 to the
  program; a canvas shows it through).
- **It polls before it expects OOUI's screen to be seen:** the layers show at the end of the first paint.
- **It reads the event area's queue only through `ui_poll`** while a session is open: `UE_RAW` gives it what OOUI
  doesn't use.
- **It keeps what OOUI reads outside `$4000-$7FFF`,** and writes `UF_DIRTY` and `UW_STATE` never.
- **It leaves the console's card memory and Apple II mode alone,** as every program does.
- **It drains the console's key before it ends.** OOUI reads the keys from the event queue, but the USB card cooks
  them into its KEY register as well, where the CCP would find the last one as its next line's first character;
  UIDEMO reads and drops what is waiting there (function 6) before `ui_close`.

## A program to read: UIDEMO

`UIDEMO.COM`, on the demo card's A:, is a whole OOUI program in about 500 lines,
[`oodos/demo/uidemo.s`](../../oodos/demo/uidemo.s): one window with a menu bar, check boxes, radio buttons, a
slider with a bar that follows it, a list, a text field and buttons; the message box, the file picker and both
themes, by the keyboard and the mouse. `test_oodos_ui`'s `uidemo_on_the_demo_card_by_keys_and_the_mouse` runs it on
the emulator and compares its screen with golden frames. It links as [Linking](#linking) shows. These are parts of
it, in the file's order.

**Starting.** The event area opened (function 80's `FT_OPEN`, 256 bytes), OOLIB's graphics started with it,
`OOUI.BNK` loaded by its default name, and the session opened; then the bar set where the slider starts and the
focus put on the name field. Every refusal ends the program with a message:

<!-- listing: ../../oodos/demo/uidemo.s:46-71 -->
```
start:  lda     #<oblk                  ; the event area (layout 2), for OOLIB and OOUI
        ldx     #>oblk
        ldy     #O_FRAME
        jsr     BDOS
        lda     #<area
        ldx     #>area
        jsr     GX_INIT
        bcs     novid
        jsr     GX_PALINIT
        bcs     novid
        jsr     GX_SPRINIT
        bcs     novid
        lda     #0                      ; A:OOUI.BNK, user 0
        tax
        jsr     ui_load
        bcs     nobnk
        lda     #<oblock
        ldx     #>oblock
        jsr     ui_open
        bcs     novid
        ldy     #H_BAR                  ; the bar where the slider starts
        lda     #VOL0
        ldx     #0
        jsr     ui_setvalue
        lda     #F_NAME                 ; the focus on the field: type a name
        jsr     ui_focus
```


**The poll loop.** `ui_poll` until `UE_NONE`; each event is logged for the test, then acted on. `READY` tells the
test the first paint is done.

<!-- listing: ../../oodos/demo/uidemo.s:73-81 -->
```
loop:   jsr     ui_poll
        cmp     #UE_NONE
        bne     @ev
        lda     #1                      ; drawn
        sta     READY
        bra     loop
@ev:    jsr     log
        jsr     event
        bra     loop
```


**What each event does,** by its code in A and its widget in X; Escape that nothing took is a `UE_KEY` with its
usage in Y:

<!-- listing: ../../oodos/demo/uidemo.s:115-135 -->
```
; What each event does. A the event, X its widget.
event:  cmp     #UE_MENU
        beq     menu
        cmp     #UE_CLICK
        beq     click
        cmp     #UE_CHANGE
        bne     :+
        jmp     change
:       cmp     #UE_SELECT
        bne     :+
        jmp     select
:       cmp     #UE_CLOSE
        beq     close
        cmp     #UE_PICK
        bne     :+
        jmp     picked
:       cmp     #UE_KEY
        bne     @r
        cpy     #U_ESC                  ; Escape that nothing took
        beq     quit
@r:     rts
```


**Quitting.** The key left in the USB card's KEY read and dropped, then `ui_close` and the warm boot:

<!-- listing: ../../oodos/demo/uidemo.s:159-174 -->
```
; The keys OOUI took from the event queue were cooked into the USB card's
; KEY as well, which nothing read while UIDEMO ran: what is left there is
; read and dropped first, or the CCP would take it (the last, Escape say)
; as its next line's first character. Function 6's $FE and $FD: no echo,
; and a NUL is read as any key is.
quit:   lda     #$FE                    ; a key waiting?
        ldy     #C_RAWIO
        jsr     BDOS
        cmp     #0
        beq     @shut
        lda     #$FD                    ; read it, unechoed
        ldy     #C_RAWIO
        jsr     BDOS
        bra     quit
@shut:  jsr     ui_close
        jmp     WBOOT
```


**A change.** The slider's `UE_CHANGE` moves the bar at once, `UV_LIVE` or not; the other widgets' wait for the
change to be done (`UV_LIVE` clear):

<!-- listing: ../../oodos/demo/uidemo.s:206-236 -->
```
; A check box, the group, the slider, the list or the field changed.
change: cpx     #S_VOL
        beq     vol
        lda     UI_EV + UV_FLAGS        ; the rest: only when the change is done
        and     #UV_LIVE
        bne     @r
        cpx     #C_SOUND
        beq     check
        cpx     #C_GRID
        beq     check
        cpx     #G_SPEED
        beq     speed
        cpx     #L_LIST
        beq     planet
        cpx     #F_NAME
        bne     @r
        jmp     name
@r:     rts

; The bar follows the slider, live.
vol:    ldy     #H_BAR
        lda     UI_EV + UV_VALUE
        ldx     UI_EV + UV_VALUE + 1
        jsr     ui_setvalue
        jsr     begin
        lda     #<s_vol
        ldx     #>s_vol
        jsr     add
        lda     UI_EV + UV_VALUE
        jsr     decimal
        jmp     show
```


**The blocks:** `ui_open`'s, with the table's count from `UI_END` and the widgets on layer 0, the menus and dialogs
on layer 1, sprite 0 the pointer; the accelerator table; the message box's; and the picker's, every file, with the
drives, one result:

<!-- listing: ../../oodos/demo/uidemo.s:412-441 -->
```
oblock: .word   area, tab               ; ui_open's block
        .byte   tab_COUNT
        .word   0, keys
        .byte   0, 1                    ; the widgets on layer 0, menus and dialogs on layer 1
        .byte   0, 1, 0                 ; sprite 0 the pointer, the only one; OOUI's mouse
        .word   tab_WIDGETS
.assert * - oblock = UO_LEN, error, "ui_open's block"

; Ctrl+Q quits, Ctrl+O opens a file, F1 is About.
keys:   .byte   U_Q, UK_CTRL, I_QUIT, UA_PRESS
        .byte   U_O, UK_CTRL, B_OPEN, UA_PRESS
        .byte   U_F1, 0, I_ABOUT, UA_PRESS
        .byte   0

mbox:   .word   t_about, t_atitle
        .byte   UM_OK, 0
t_about: .byte  "OOUI, the OO-1's UI toolkit: windows, menus,", 13
        .byte   "buttons, lists, sliders and a file picker,", 13
        .byte   "drawn on the video card's text layers.", 13
        .byte   "The keyboard or the mouse: Tab, Alt, Enter.", 0
t_atitle: .asciiz "About UIDEMO"

pick:   .word   t_ptitle, 0             ; every file
        .byte   UP_DRIVES, 1, $FF       ; the drives (A:-G:, M:), from A:, the current user
        .word   result
        .byte   1, 0
        .word   0, 0, work, NFILES * UP_ELEN
        .byte   0
.assert * - pick = UP_LEN, error, "ui_pick's block"
t_ptitle: .asciiz "Open a file"
```


**The table,** in the layout macros: a desktop, a menu bar with two menus, and the window with its widgets. The
status label's text is a buffer the program rewrites (`ui_settext`):

<!-- listing: ../../oodos/demo/uidemo.s:475-506 -->
```
; The screen: the window in the middle of 80 x 30, the menu bar above it.
        UI_BEGIN   tab
        UI_DESKTOP W_DESK
        UI_MENUBAR W_BARM, W_DESK
        UI_MENU    M_FILE, W_BARM, "&File"
        UI_ITEM    I_ABOUT, M_FILE, "&About...", U_F1, 0, 0
        UI_SEP     I_SEP, M_FILE
        UI_ITEM    I_QUIT, M_FILE, "&Quit", U_Q, UK_CTRL, 0
        UI_MENU    M_VIEW, W_BARM, "&View"
        UI_ITEM    I_THEME, M_VIEW, "&Blue theme", 0, 0, 0
        UI_WINDOW  W_MAIN, W_DESK, 4, 3, 72, 24, "OOUI on the OO-1", UF_CLOSE
        UI_LABEL   L_HEAD, W_MAIN, 0, 0, 0, "Tab moves the focus, Alt+letter opens a menu, Esc quits", UF_CENTRE
        UI_PANEL   P_OPTS, W_MAIN, 1, 2, 22, 4, "Options", UF_FRAME
        UI_CHECK   C_SOUND, P_OPTS, 0, 0, 0, "So&und", 1, 0
        UI_CHECK   C_GRID, P_OPTS, 0, 1, 0, "&Grid", 0, 0
        UI_GROUP   G_SPEED, W_MAIN, 25, 2, 20, 5, "Speed", 1, UF_FRAME
        UI_RADIO   R_SLOW, G_SPEED, 0, 0, 0, "S&low", 0
        UI_RADIO   R_NORM, G_SPEED, 0, 1, 0, "&Normal", 0
        UI_RADIO   R_FAST, G_SPEED, 0, 2, 0, "&Fast", 0
        UI_PANEL   P_LIST, W_MAIN, 47, 2, 22, 12, "Planets", UF_FRAME
        UI_LIST    L_LIST, P_LIST, 0, 0, 0, 0, rows, NROWS, UF_SCROLL
        UI_LABEL   L_VOL, W_MAIN, 1, 8, 8, "Volume", 0
        UI_HSLIDER S_VOL, W_MAIN, 10, 8, 34, 100, VOL0, 5, 0, 0
        UI_LABEL   L_LEVEL, W_MAIN, 1, 10, 8, "Level", 0
        UI_HBAR    H_BAR, W_MAIN, 10, 10, 34, 100, 0
        UI_LABEL   L_NAME, W_MAIN, 1, 12, 8, "Name", 0
        UI_FIELD   F_NAME, W_MAIN, 10, 12, 34, namebuf, NAMELEN, 0
        UI_BUTTON  B_OPEN, W_MAIN, 1, 15, 18, "&Open file...", 0
        UI_BUTTON  B_ABOUT, W_MAIN, 21, 15, 12, "A&bout", 0
        UI_BUTTON  B_QUIT, W_MAIN, 35, 15, 10, "&Quit", 0
        UI_LABEL   L_STAT, W_MAIN, 1, -2, -1, stat, 0
        UI_END     tab
```


**Its memory:** the field's buffer and the status line in `DATA`, the event area, the picker's result and its work
buffer (128 files, 2 KB) in `BSS`, all below `$4000`:

<!-- listing: ../../oodos/demo/uidemo.s:509-526 -->
```
        .data
NAMELEN = 24
namebuf: .res   NAMELEN                 ; the field's text, empty
STATLEN = 64
stat:   .byte   "Ready: try the keyboard and the mouse", 0
        .res    STATLEN - 38
turbo:  .byte   0                       ; 1: the blue theme (UI_TURBO)
READY:  .byte   0
EVN:    .byte   0
oblk:   .byte   FT_OPEN
        .word   area
        .byte   0                       ; 256 bytes

        .bss
EVLOG:  .res    4 * 64
area:   .res    256                     ; the event area
result: .res    UP_ELEN                 ; the picker's answer: one file
work:   .res    NFILES * UP_ELEN
```

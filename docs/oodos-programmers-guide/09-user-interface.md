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
3. **Loads OOUI:** `ui_load`, with A/X 0 for `A:OOUI.BNK`.
4. **Opens a session:** `ui_open`, with a block that names the event area, the table, the theme, the layers and
   the sprites.
5. **Polls:** `ui_poll` until it returns `UE_NONE`, acting on each event; then the program's own work for the
   frame; then polls again. Nothing OOUI draws shows until the first poll.
6. **Closes the session:** `ui_close`, which frees OOUI's card memory and gives the screen back to the console;
   then the program ends by the warm boot. The warm boot frees `OOUI.BNK`'s blocks, and the card memory of a
   program that ends without `ui_close`, and brings the console's screen back
   ([chapter 8, "When the program ends"](08-game-services.md#when-the-program-ends)). The event area stays the
   program's to close.

UIDEMO, at the end of this chapter, does each of these.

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

`ui_load` opens the file (an FCB the program gives, or `A:OOUI.BNK` in user 0), checks its header, allocates a
block of 16 KB for each of the file's blocks (function 55), loads each block's image by DMA
([function 83's](07-function-reference.md#bdos-83) `DM_LOAD`) to the block's `$0800` on, applies its fixups (the
addresses of `UISTATE`, OOUI's zero page, the other blocks and the program's OOLIB routines), zeroes `UISTATE` and
fills the stubs. Its entry, with the calls' below, says what it refuses; the file's format is at the chapter's end.

**The stubs.** Each of the 22 calls the bank serves has a 7-byte stub in the program (`UI_STUB_LEN`), in the order
of `ooui.inc`'s `.global` lines. Before `ui_load` a stub refuses: carry set and A `UX_VERSION`, so a call made too
early goes nowhere. `ui_load` makes each one a `JSR FARCALL`, the block's number, the call's address in it, and an
`RTS`: a call costs a far call, about 320 cycles more than a `JSR` would (measured at U3a by `test_oodos_ui`'s
`what_a_call_and_a_crossing_cost`). `ui_load` itself is the program's own code, not a stub.

**`UI_NOIMP`** is the 6 bytes (`UI_NOIMP_LEN`) after the stubs, at their start plus `UI_STUB_LEN` × 22: `CLD`,
then carry set and A = X = `$FF`, and `RTS`. A later bank may call an OOLIB routine that a program built earlier
doesn't link; `ui_load` points each such call at `UI_NOIMP`, and the bank, which reads the program's count of
imports at `UISTATE` + `UI_IMPSAT`, turns off what needs one it wasn't given.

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
| +16 | `UI_RECT` | 4 | `ui_rect`'s answer: a widget's column, row, width and height on the screen, in cells |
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
  through OOLIB's `GX_VMAP`, which puts the program's card bank in slot 1 and slot 1's window in W1. It returns with
  the decimal flag clear and the interrupt flag as it was.
- **Only in the program's own time:** never from a hook (function 80's frame and tick hooks, function 82's), and
  never from a routine OOUI calls back.
- **Only while OOUI is open,** but for `ui_load`, `ui_open`, `ui_close`, `ui_info`, `ui_theme` and `ui_suspend`.
  The others work on the session's state, which isn't there before `ui_open` or after `ui_close`.
- **No call blocks.** The message box and the picker are put up by one call and answered by an event from
  `ui_poll`, so a program that plays a stream or runs a game keeps its frame.
- **BDOS calls inside OOUI:** `ui_load`'s (functions 15, 16, 32, 55, 57, 72, 73, and 83's `DM_LOAD`); `ui_open`'s
  (80's `FT_INFO`); `ui_open`'s and `ui_resume`'s for the pointer (81's `IN_MOUSE`, 83's `DM_POINTER`); `ui_close`'s (83's
  `DM_POINTER`); `ui_pick`'s (25 and 32, the current drive and user); and inside `ui_poll` the picker's directory
  reads (17, 18, 26, 32, 45, 49, 51 and 52) and the pointer set up when a mouse is plugged in (81, 83). OOLIB's
  graphics calls that OOUI makes use function 83 too.

## Still to come

The handles and the widget table, the calls' entries, the events, the errors, the message box and the picker
(`UP_ADD`, `UP_STAY`), the themes and `OOUI.BNK`'s format follow in this chapter's next parts; until then they are
[hw/ooui.md's](../../hw/ooui.md#the-api). In `UI_EV`, `UV_X` and `UV_Y` mean something only in a canvas's event.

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

## The calls

One entry for each call, in the order of `ooui.inc`'s `.global` lines. Every call but `ui_load` is a stub that
refuses with carry set and A `UX_VERSION` until `ui_load` has filled it; the entries don't repeat that. Every call
changes A, X and Y, unless its Exit says one is kept, and W1 and aperture slot 1, and returns with the decimal flag
clear. A handle is a record's index in the table, 0-239, or one of OOUI's dialogs' (`$F0-$FD`); a handle past the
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
- `UX_TABLE`: `UO_COUNT` is 0 or past 240, or the table breaks a rule of the widget table's (a type of
  `UT_COUNT` or more, a parent at or after its child, an unused record as a parent, a menu not on a menu bar, an
  item or a line not in a menu, a radio button not in a group, a menu, item, line or radio button at the top, a
  record whose parent is a menu bar, a menu, an item or a line but for a menu on a menu bar and an item or a line
  in a menu, a record more than 16 deep).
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

None. A session is open.

#### Exit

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
3. The event area's queue: one entry taken, `EV_QTAIL` moved on. A key goes where keys go (below), the left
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
a finished dialog into its answer. Keys and the mouse are routed as "Keys and the mouse", below, says.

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

- The widget is drawn again at the next paint (also when refused).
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
  choice's below `UW_A`, a list's `$FFFF` (none) kept, and a list with no rows given `$FFFF`. Another type's is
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
- Carry set: it doesn't show (it, or a parent, is hidden; an item of a menu that isn't down; a record more than 16
  deep); `UI_RECT` holds where it would be. A is then not an error code.

#### Refusals

- `UX_HANDLE`: a handle that names no record (carry set, A `UX_HANDLE`, `UI_RECT` unchanged).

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
  session is open it is only kept too, and `ui_open` takes its block's `UO_THEME` in its place.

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

None. A session is open (and suspended).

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

- A modal window of OOUI's (`UI_MSG`), on the overlay, centred: as wide as its widest line or its title and 2
  more, at least 22 columns, 4 more, at most 78; as tall as its lines and 4 more. Its buttons are 10 cells wide on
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
  | +4 | `UP_FLAGS` | `UP_MULTI`, `UP_NEW`, `UP_DRIVES`, `UP_USERS`, `UP_ADD`, `UP_ALL`, `UP_STAY` (the file picker, below) |
  | +5 | `UP_DRIVE` | the drive to start on: 1 A: … 7 G:, 13 M:; 0 the current drive. Another drive starts on A: |
  | +6 | `UP_USER` | the user to start on, 0-15; `$FF` the current user |
  | +7-8 | `UP_RESULT` | the result buffer: `UP_ELEN` (16) bytes an entry |
  | +9 | `UP_ROOM` | its room, in entries, 1-255 |
  | +10 | `UP_CHOSEN` | the entries given (OOUI writes it, at an answer of 0, 1 or 3) |
  | +11-12 | `UP_COLUMN` | a column routine, 0 none (the file picker, below) |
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
- The answer is `UE_PICK` (the file picker, below).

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

## Still to come

The handles and the widget table, the calls' entries, the events, the errors, the message box and the picker
(`UP_ADD`, `UP_STAY`), the themes and `OOUI.BNK`'s format follow in this chapter's next parts; until then they are
[hw/ooui.md's](../../hw/ooui.md#the-api). In `UI_EV`, `UV_X` and `UV_Y` mean something only in a canvas's event.

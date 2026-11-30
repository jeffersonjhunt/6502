# 7 GW-BASIC

Microsoft's GW-BASIC on the OO-1: how to start it, and where it differs from a PC's. This chapter isn't a BASIC
manual. It is written for a reader with one at hand, the IBM Personal Computer BASIC Reference, third edition (May
1984, BASIC 3.0), which is GW-BASIC's specification here: what that manual says, GW-BASIC does, but for what this
chapter lists. A page number (p. 312, or A-8 for an appendix's page) is that manual's printed page.

The design record, for the reasons: [hw/oodos.md, "GW-BASIC"](../../hw/oodos.md#gw-basic); the pass that set
every entry of the manual against the port: [hw/gwbasic-ibm-pass.md](../../hw/gwbasic-ibm-pass.md).

GW-BASIC is ported from Microsoft's 1983 source, released under the MIT licence; `LICENSE.TXT`, beside it on the
card, is that licence. The OO-1's own parts are the OO-1's, under its own MIT licence.

## Starting GW-BASIC

GW-BASIC is two files, `GWBASIC.COM` and `GWBASIC.OVL`. GWBASIC.COM looks for GWBASIC.OVL on the drive it came
from, in the current user number, so keep them together and start GW-BASIC in their user. A card built with
GW-BASIC holds them on A:, user 0, with `LICENSE.TXT` and the demonstration programs
(below). On any other card, copy the two files to it as any others
([chapter 1](01-introduction.md#what-oodos-is)). Then, at the prompt:

```
A>GWBASIC
GW-BASIC for the OO-1
(C) Copyright Microsoft 1982
34773 Bytes free
Ok
```

The bytes free are what a program and its variables have, about 34 KB; `FRE(0)` says how much is left. **SYSTEM**
(p. 339) closes the files and goes back to the prompt.

```
GWBASIC [name] [/F:n] [/S:n] [/C:n] [/M:n]
```

- **name** is a program to load and run at once, as `RUN "name"` would: `GWBASIC TUNE` runs `TUNE.BAS`. The
  heading and the bytes free aren't shown then.
- **The switches** may follow, in any order:

| Switch | On the OO-1 |
|---|---|
| `/F:n` (p. 220) | Read and ignored. Three files may be open, #1 to #3, as with the PC's default; a file's buffer is taken when it is opened, not set aside at the start. |
| `/S:n` (p. 221) | The longest record a random file may have, its LEN, 1 to 32,767; 128 without it. An OPEN with no LEN takes the smaller of 128 and n. |
| `/C:n` (C-3) | Read and ignored. The serial card's receive buffers are OODOS's, 255 bytes a port, and `/C:0` doesn't turn COM1: and COM2: off. |
| `/M:n` (B-5) | The top of BASIC's memory, as `CLEAR ,n` sets it (below). Its second value, the largest block, isn't taken (`/M:n,m` is an error). |

Any other switch, among them `/D` (p. 6), or a number out of range, is an error: GW-BASIC says `Error detected
in command line` and the prompt comes back. `<` and `>`, to take a program's input from a file or send its output
to one (p. 87), aren't there. The other messages that end it before it starts are `GWBASIC.OVL not found`,
`GWBASIC.OVL is damaged`, and `No memory for GW-BASIC's blocks` (below).

**What it takes.** Besides the memory programs run in (the TPA, [chapter 1](01-introduction.md#starting-oodos)),
GW-BASIC takes eight of the 20 blocks of 16 KB that programs can be given, for its own code. On its own screen it
also takes video card memory for its pages, and uses bank 8's RAM for BLOAD and BSAVE of the screen
([below](#memory-def-seg-peek-poke-bload-and-bsave)). The prompt gives everything back. A program that GW-BASIC
CALLs and that asks OODOS for blocks of its own has the twelve left, fewer if anything else has taken some.

## The console and its own screen

GW-BASIC works in one of two modes, chosen as it starts:

- **Its own screen** when the console's output goes to the screen (CRT is in CONOUT:'s devices, as when OODOS
  starts: [DEVICE](05-utilities.md#util-device)) and the video card is there for it: the VGA screen and the USB
  keyboard, as GW-BASIC on a PC has them. It draws on a text layer of its own, 80 x 25, in the console's
  characters, with the full-screen editor, the function keys' line, colours, graphics and sound. The console's
  screen is back as it was at SYSTEM.
- **The console** otherwise: on a machine with no video card, or with CONOUT: sent to the serial line alone
  (`DEVICE CONOUT:=TTY`, before GWBASIC). GW-BASIC then reads and writes through OODOS's console, as any
  program: lines are typed and corrected as at the prompt ([chapter 2](02-command-line.md)), and PRINT's output is
  plain text, for a terminal on the serial line.

In the console, what needs the screen or its keyboard is `Advanced feature`: SCREEN, COLOR, CLS, LOCATE, WIDTH
for the screen, KEY and KEY(n), LCOPY, the graphics (PSET, PRESET, LINE, CIRCLE, PAINT, DRAW, GET and PUT of the
screen, VIEW, WINDOW), SOUND, PLAY and PLAY(n), STICK and STRIG. POS is Illegal function call; POINT, PMAP and
`SCREEN(` are Syntax error, and CSRLIN is read as a variable's name. The rest is as on the screen: files, devices,
COM1: and COM2: (below), DEF SEG, CALL, TIMER and ON TIMER, DATE$ and TIME$, BEEP, and
PEN. ON PLAY(n) and ON STRIG(n) take their line, but never trap.

## The screen

SCREEN 0, 1 and 2 are the manual's (pp. 312-314): text, 320 x 200 in four colours and 640 x 200 in two, a graphics
mode with its one page, the text mode with four pages at 80 columns and eight at 40. The OO-1 adds:

- **Thirty rows.** `WIDTH n,m` (n 40 or 80, m 25 or 30) sets the rows too; the manual's WIDTH takes a width alone
  (pp. 366-367). With 30 rows, LOCATE's row and CSRLIN go to 30. With 25 the text is in the middle of the screen,
  and the bands above and below it are the border, in COLOR's third colour. WIDTH n,30 is Illegal function call in
  SCREEN 1 and 2.
- **`CLS n`** (p. 36 has CLS alone): `CLS 0` clears everything, as CLS does, `CLS 1` the graphics alone and `CLS 2`
  the text alone.
- **SCREEN 10 to 13,** below.

**The text over the graphics.** In a graphics mode the text is a layer of its own over the picture, not drawn into
it: PRINT doesn't rub out pixels, POINT doesn't see the text, the text scrolls by itself, and `PRINT CHR$(12)`
clears the text alone. CLS clears both. `SCREEN(row,col)` in a graphics mode is the text's character where there
is one, else 0 if a pixel under the cell is lit (p. 311).

**COLOR in the text mode** (pp. 38-41) takes 0 to 255 for each of its three values and keeps their low bits: the
foreground's five (0-15, and 16-31 blinking), the background's three (0-7) and the border's four (0-15). `COLOR
1,7,`, ending in a comma, sets the colours and then says Missing operand. **A colour past a graphics mode's last**
(PSET's, LINE's, CIRCLE's, PAINT's) is the last colour: 3 in SCREEN 1, 1 in SCREEN 2.

**The function keys' line** is the text's last row, 25 or 30. It is part of DEF SEG's screen page
([below](#memory-def-seg-peek-poke-bload-and-bsave)): a POKE there shows until the line is drawn again, by KEY,
CLS, WIDTH or a change of page.

PALETTE and PALETTE USING aren't in BASIC 3.0, and aren't here: the word is Syntax error.

### SCREEN 10 to 13: the OO-1's modes

The manual's SCREEN takes 0 to 2 (p. 312). SCREEN 10, 11, 12 and 13 are the OO-1's own, for its video card:

| SCREEN | Pixels | Colours | Text | `COLOR` | Page, for DEF SEG `&H8000` |
|---|---|---|---|---|---|
| 10 | 256 x 240, each shown as 2 x 2, in the middle | 256, the fixed palette below | 40 x 30 | `COLOR [background]` | 61,440 bytes: 256 a row, a byte a pixel |
| 11 | 512 x 480, in the middle | 16, SCREEN 0's | 80 x 30 | `COLOR [background]` | its first 64 KB: rows 0-255, 256 bytes a row, two pixels a byte |
| 12 | 640 x 480 | 2 | 80 x 30 | none: Illegal function call, as SCREEN 2 | 38,400 bytes: 80 a row, eight pixels a byte |
| 13 | 640 x 480 | 256, SCREEN 10's palette | 80 x 30 | `COLOR [background]` | its first 64 KB: rows 0-63, 1,024 bytes a row, 640 of them shown |

- **SCREEN 10's palette,** SCREEN 13's too, is fixed: colours 0 to 15 are SCREEN 0's sixteen, and 16 to 255 a
  set of 6 reds, 8 greens and 5 blues, colour 16 + 40 x r + 5 x g + b for red r 0-5, green g 0-7 and blue b
  0-4, from black (16) to white (255).
- **`COLOR [background]`** sets the colour behind every pixel of colour 0 to one of SCREEN 0's sixteen; a second
  value is Illegal function call.
- **The default colour** (PSET's, LINE's, DRAW's, the text's) is the mode's last: 255, 15, 1 and 255. The aspect
  of a circle is 1, since the pixels are square. CLS and a change of mode put the graphics cursor in the middle:
  (128,120), (256,240), (320,240) and (320,240).
- **One page each:** `SCREEN 10,,1` is Illegal function call. The burst value is passed over.
- **WIDTH:** 30 rows only. WIDTH 80 in SCREEN 10 is SCREEN 11, and WIDTH 40 in SCREEN 11 SCREEN 10, as WIDTH
  changes SCREEN 1 and 2; SCREEN 12 and 13 take WIDTH 80 alone. SCREEN 0 after any of them has 25 rows.
- **Beside the picture,** where SCREEN 10 and 11 leave the screen's sides (the text's columns 1-4 and 37-40 in 10,
  1-8 and 73-80 in 11), text shows over the background, and `SCREEN(` reads a blank there.
- **Each mode's memory** on the video card is taken when it is first used and kept until SYSTEM. If the card has
  no room, the SCREEN is Illegal function call.

**SCREEN 13 isn't later BASICs' SCREEN 13.** Microsoft's later BASICs (QuickBASIC, QBasic) used SCREEN 13 for 320 x
200 in 256 colours. Here it is 640 x 480, so a program written for them draws in the screen's top left quarter.
SCREEN 13 needs the video card's bitmap 640 layer, which is proposed: it runs on the emulator
([Technical Reference, chapter 6](../oo1-technical-reference/06-video.md#bitmap-640-and-direct-640)).

## Memory: DEF SEG, PEEK, POKE, BLOAD and BSAVE

DEF SEG's segment, times 16, plus the offset is an address in the OO-1's 1 MB (20 bits), as on a PC, wrapping at
1 MB; DEF SEG alone, and CLEAR, make the segment 0 (pp. 62, 33). But the OO-1's memory isn't a PC's, so the
segments a PC program uses mean other things here:

- **Segment 0, below `&HC000`,** is the memory GW-BASIC runs in: its own code, the program and its variables. A
  PEEK of VARPTR's address reads the variable, as on a PC. `PEEK(&H449)` and the PC's other fixed places are only
  GW-BASIC's own bytes.
- **The screen is `DEF SEG=&H8000`, not `&HB800`.** Segments `&H8000` to `&H8FFF` are the current screen's page on
  the video card (the active page in SCREEN 0), byte k at offset k, as far as the page reaches; past it, and in
  the console, Illegal function call. `&HB800` and `&HB000` are ordinary RAM here (bank B), which a POKE changes
  without showing anything. So a PC listing's `DEF SEG=&HB800` must be changed to `&H8000`, and
  `DEF SEG=&H8000: BSAVE "PIC",0,&H9600` saves a SCREEN 12 picture.
- **The page's layout:**
  - **SCREEN 0:** the PC's: a cell's character, then its attribute, 160 bytes a row at 80 columns, 80 at 40. It
    reaches 4,096 bytes with 25 rows (2,048 at 40 columns), the PC's page, whose last 96 (48) bytes are the band
    below the text; with 30 rows, the whole text, 4,800 bytes (2,400).
  - **SCREEN 1 and 2:** the PC's 16 KB: the even rows from 0, the odd rows from `&H2000`, 80 bytes a row, the
    leftmost pixel in a byte's high bits. The unused bytes `&H1F40-&H1FFF` and `&H3F40-&H3FFF` are kept as
    memory. The text over the graphics isn't in it.
  - **SCREEN 10 to 13:** the table above.
- **Other memory** (the blocks a program may have, banks 9 to B): PEEK, POKE, BLOAD and BSAVE reach it by its
  address. OODOS's own memory isn't GW-BASIC's: a PEEK there gives what OODOS lets a program read, else 0, and a
  POKE is Illegal function call. Bank 8 (segments `&H8000` to `&H8FFF`) is the screen's page alone: past the page,
  a PEEK or a POKE there is Illegal function call.
- **BLOAD and BSAVE** move a run of bytes in one piece from the 20-bit address on, not wrapping inside the
  segment as the 8086 does. A run that passes the 1 MB's end, meets bank 8 outside the page or meets OODOS's
  memory is refused whole (Illegal function call), and BSAVE then writes no file. They take disk files only: a
  device's name is Bad file mode. A BLOAD to the screen of a file shorter than its header says stops at the first
  ^Z of its last record, since a CP/M file is whole records of 128 bytes.

## Graphics

PSET, PRESET, POINT, LINE, CIRCLE, PAINT, DRAW, GET, PUT, VIEW, WINDOW and PMAP are the manual's (pp. 28-31, 72-77,
115-117, 155-159, 236-245, 256-260, 277-285, 356-361, 370-374). Where it leaves the detail open:

- **A line off the screen** is clipped on its own slope (p. 159): only its pixels on the screen are drawn. So are a
  B box's sides, and a BF box wholly off one edge draws nothing.
- **VIEW:** CLS in a viewport clears the viewport alone and leaves the text. With VIEW SCREEN, a WINDOW maps onto
  the viewport where it is, and PMAP's physical values (functions 0 and 1) are the screen's. Taking VIEW SCREEN's
  corner off a point that leaves the integers' range is Overflow, and nothing is drawn.
- **LINE's style** (pp. 156-158) starts at the style's bit 15 at each statement's first point; a B box takes the
  style on round its four sides, and a clipped line counts from the start it was given.
- **PAINT's tile** (pp. 237-243): with no background given, the background is CHR$(0), so a tile with three bytes
  of 0 in a row, or all of it 0, is Illegal function call. PAINT from a point off the screen paints nothing, but
  moves the graphics cursor there.
- **CIRCLE's** and DRAW's pixels are the 1983 source's, which can differ by a pixel from another GW-BASIC's.
  DRAW's C past the mode's last colour is the last.
- **GET and PUT** (pp. 115-117, 281-285) keep the manual's array format at every mode's bits a pixel (8, 4, 1).
  `PUT (x,y),array,` with a comma and no action is Syntax error.
- **PEN:** the OO-1 has no light pen. PEN ON, OFF and STOP are taken, ON PEN's line too, but it never traps; PEN(n)
  is Illegal function call unless PEN is ON, and then 0 (pp. 247-249).

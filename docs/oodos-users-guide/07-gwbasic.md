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
from, in the current user number, so keep them together and start GW-BASIC in their user. The demo card
([chapter 1](01-introduction.md#the-demo-card)) holds them on A:, user 0, with `LICENSE.TXT` and the demonstration
programs ([below](#programs-to-try)). On any other card, copy the two files to it as any others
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
| `/C:n` (pp. 170, 175, C-4) | Read and ignored. The serial card's receive buffers are OODOS's, 255 bytes a port, and `/C:0` doesn't turn COM1: and COM2: off. |
| `/M:n` (B-5) | The top of BASIC's memory, as `CLEAR ,n` sets it ([below](#call-calls-and-usr)). Its second value, the largest block, isn't taken (`/M:n,m` is an error). |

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
COM1: and COM2: ([below](#com1-com2-and-lpt1)), DEF SEG, CALL, TIMER and ON TIMER, DATE$ and TIME$, BEEP, and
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
foreground's five (0-15, and 16-31 blinking), the background's four, of which the low three show (0-7), and the
border's four (0-15). `COLOR 1,7,`, ending in a comma, sets the colours and then says Missing operand. **A colour
past a graphics mode's last** (PSET's, LINE's, CIRCLE's, PAINT's) is the last colour: 3 in SCREEN 1, 1 in SCREEN
2.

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
- **Other memory:** the blocks programs are given (in banks 1 to 5), and banks 9 to B, RAM that no one allocates:
  PEEK, POKE, BLOAD and BSAVE reach them by their address. **GW-BASIC's own eight blocks are among them,** and
  nothing keeps a POKE or a BLOAD out of them: one there can break GW-BASIC. OODOS's own memory isn't GW-BASIC's:
  a PEEK there gives what OODOS lets a program read, else 0, and a POKE is Illegal function call. Bank 8 (segments
  `&H8000` to `&H8FFF`) is the screen's page alone: past the page, a PEEK or a POKE there is Illegal function call.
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
- **GET and PUT** (pp. 115-117, 281-285) keep the manual's array format at every mode's bits a pixel: 2 and 1 in
  SCREEN 1 and 2, as the manual has them, and 8, 4, 1 and 8 in SCREEN 10 to 13. `PUT (x,y),array,` with a comma
  and no action is Syntax error.
- **PEN:** the OO-1 has no light pen. PEN ON, OFF and STOP are taken, ON PEN's line too, but it never traps; PEN(n)
  is Illegal function call unless PEN is ON, and then 0 (pp. 247-249).

## Sound

SOUND, PLAY and BEEP play on the sound card's tone generator, one voice, as a PC's one speaker (pp. 10, 250-255,
323-325). With no sound card, SOUND and PLAY are Illegal function call.

- **SOUND's** frequency is 37 to 32,767 Hz; past 20,000 Hz the note is a rest. Its length, .0015 to 65,535, is in
  the PC's clock ticks, 18.2 a second, taken as 54,925 microseconds each.
- **PLAY** is the manual's language; P0 is Illegal function call, as are the numbers past each command's range.
  MN and MS shorten a note within its length rather than adding a pause after it.
- **In MF** (music foreground) a PLAY or SOUND ends as its last note starts to sound. **In MB** (background) the
  program goes on while up to 32 notes wait. **PLAY(n)** is the notes waiting with the one sounding, 32 at most,
  and 0 in MF. **ON PLAY(n)** traps as that count falls from n to n - 1.
- **BEEP**, and PRINT CHR$(7), sound 800 Hz for a quarter of a second at once, over any music, and the program
  waits for it.
- STOP and END leave background music playing, for CONT; ^C stops it, and so do RUN and SYSTEM.

## The keyboard, the controllers and the clock

On its own screen GW-BASIC reads the USB keyboard as a PC's, with a US layout:

- **INKEY$** gives the PC's codes (Appendix D, D-6 to D-7): a character, or CHR$(0) and a scan code for the keys
  with none (the cursor keys, Home, End, Ins, Del, Page Up and Down, F1 to F10 with Shift, Ctrl and Alt, Alt with a
  letter, a digit, - or =). Alt with the keypad's digits doesn't yet type a character's code (D-1): the keypad
  gives its digits ([not in this release](#not-in-this-release)).
- **Caps Lock** is on when GW-BASIC starts, and its light shows it. A key held repeats after half a second, 30
  times a second.
- **The function keys** F1 to F10 type their texts (KEY, pp. 142-147) as they are pressed; a text that doesn't fit
  what is waiting to be read is dropped whole, and a key with no text gives its code. With Shift, Ctrl or Alt they
  give their codes. Alt with a letter gives its code, not a BASIC word. On the emulator's page, where a browser
  may keep a function key for itself (F5, say) and a Mac has no Ins, the strip under the screen on Display sends F1
  to F10 and Ins, a Shift-, Ctrl- or Alt-click giving them with that key (on a Mac, Ctrl-click is the system's
  right click); there F6 is GW-BASIC's, and Ctrl+F6, or the strip's Leave, takes the keyboard off the screen.
- **The editor** is the PC's full-screen one, Esc clearing the line.
- **KEY 15 to 20** (pp. 142-148, E-1) trap the key and shift state they are given; Num Lock is ignored, as the
  OO-1's keypad always gives digits. ^C is never one of them.
- **^C breaks** a program, as Ctrl-Break does on a PC. The Pause (Break) key isn't GW-BASIC's: it goes to the ROM's
  monitor, as everywhere under OODOS, so it can stop a GW-BASIC that has hung.
- **STICK** (p. 329) reads the game port's controllers from 0 to 255 on each axis, where a PC's joystick reads
  about 1 to 200. **STRIG** (pp. 334-336) reads their buttons, as the manual says.

**TIMER** (p. 344) is the seconds since midnight, counted to the millisecond, so the difference of two TIMERs is
the time between them. It is a single precision number, though, which holds the millisecond only until 16,384 s
(4:33 in the morning); after that its steps are 1/512 s, from 32,768 s (9:06) 1/256 s, and from 65,536 s (18:12)
1/128 s, about 8 ms. TIMER takes its base, the clock's time against OODOS's millisecond counter, by waiting for the
clock's next second: up to a second, once at the session's first TIMER, and again at the first TIMER after the
clock is set (TIME$=, DATE$=, or another program), after midnight, or when the two have drifted apart.
**DATE$** (p. 57) takes only the years 2000 to 2099, in four digits; the manual's 1980 to 1999, and a year of two
digits, are Illegal function call, as the OO-1's clock holds no other. Setting **TIME$** or DATE$ sets the
clock's seconds to 0 (pp. 342-343).

## Files and drives

Files are OODOS's: drives A: to P:, names of 8 characters and a type of 3, in the current user number
([chapter 3](03-drives-and-files.md)). A name with no type gets `.BAS` where the manual says so (LOAD, SAVE, RUN,
CHAIN, MERGE, BLOAD, BSAVE). Up to three files are open at once, #1 to #3.

- **A name too long:** one of more than 8 characters with no type runs on into the type (`ABCDEFGHI` is
  `ABCDEFGH.I`); a long name with a type is Bad file name.
- **SYS files** (SET's `[SYS]`) are left alone: FILES doesn't list them, KILL and NAME don't find them, and OPEN
  for input says File not found, for output Path/file access error.
- **FILES** (p. 102) prints a heading, the drive's root as `A:\` (OODOS has no directories), the names, then the
  bytes free on the drive.
- **CHDIR, MKDIR and RMDIR** (pp. 23, 189, 301): there are no directories. CHDIR to `\`, `.` or `""` is done;
  any other CHDIR, and RMDIR, is Path not found; MKDIR is Path/file access error.
- **Records.** A random file's LEN is 1 to /S:'s value; its records are 1 to 16,777,215 (pp. 113, 279), but a
  file's bytes can't pass 32 MB, and a drive fills long before: Disk full at the drive's size, 8 MB or 32 MB. LOF
  (p. 175) is the file's length in bytes, OODOS keeping each file's count of bytes in its last record.
- **APPEND** adds after the file's last byte, as that count says.
- **ERDEV and ERDEV$** (pp. 91-93): ERDEV is the code of OODOS's last physical error (1 to 9,
  [the Programmer's Guide, appendix A](../oodos-programmers-guide/appendix-a-errors.md#physical-errors)) and ERDEV$
  the drive it was on, `A:` to `P:`; 0 and "" before any.

## COM1, COM2 and LPT1

`COM1:` and `COM2:` are the serial card's two ports, TTY and TTY2 to OODOS ([DEVICE](05-utilities.md#util-device)),
and `LPT1:` is its printer port, LST:.

- **OPEN "COM1:..."** (pp. 226-231, C-1 to C-9) sets the port's line from its options, as the manual says: a plain
  `OPEN "COM1:" AS #1` is 300 baud, 7 data bits, even parity, 1 stop bit. The speeds are 75, 110, 150, 300, 600,
  1200, 1800, 2400, 4800, 9600 and 19200; any other is Bad file name. 4 data bits, and 1.5 stop bits with 6 to 8
  data bits, are Illegal function call (the card can't give them). PE is Bad file name (not in this release), and
  so is a CS, DS or CD time past 65,535.
- **While COM1: is open, the serial line isn't the console's:** TTY is out of CON: until the CLOSE, so what comes on
  the line is the program's. Where that would leave CON: with no device (CON: on TTY alone, as GW-BASIC in the
  console has it), OPEN "COM1:" is Device unavailable. COM2: likewise takes TTY2 out of CON:.
- **What comes in waits** in OODOS's buffer, 255 bytes a port, while the program is busy. LOC is the bytes waiting,
  LOF the room left.
- **ON COM(n)** traps when bytes arrive, not while they wait: a trap taken and returned from, with bytes still
  waiting, doesn't trap again until more come. A burst of exactly 256 bytes between two statements isn't seen, and
  with the trap on before the OPEN, the bytes that come as the line is set up aren't trapped until more come.
- **The line's errors:** bytes lost (the buffer full, or the chip's overrun) are Communication buffer overflow
  (69); a framing error or a break, Device I/O error (57); DSR or CD lost while reading, with DS or CD given,
  Device fault (25); a watched line (CTS, DSR or CD) down at the OPEN or at a write past its time, Device timeout
  (24). An error is raised at a read within 16 bytes of it, and the bad byte isn't marked; parity errors aren't
  looked for. A line lost between two writes and back by the next isn't seen at all; one still down at the next
  write is waited for, then Device timeout.
- **LPT1:**, LPRINT and LLIST go to LST:. While a printer is busy GW-BASIC waits; with none connected, what is sent
  is dropped. LPOS(0) and LPOS(1) are LPT1:'s position (p. 178); LPT2: and LPT3: aren't there (their LPOS is 1, and
  OPEN is Device unavailable).

## CALL, CALLS and USR

CALL, CALLS and USR run machine code (pp. 17, 346-350, Appendix B). On a PC that is 8086 code; here it is 6502
code, and these are its rules.

**The address** is DEF SEG's segment times 16 plus the offset (CALL's variable, or what DEF USR set), the 20-bit
address PEEK takes, wrapping at 1 MB. It must be below `&H0C000`, in the CPU's own memory; anywhere else (the
I/O page, GW-BASIC's own blocks, another bank, the screen) is Illegal function call, and nothing runs. Under
segment 0, the default, the offset is the address. The routine is entered by JSR.

**Where to put it.** Memory below `&HC000` is GW-BASIC's: its code, the program, the variables and the strings.
Two places keep a routine still:

- **Above BASIC's memory.** `CLEAR ,n` (p. 32) makes n the top of what BASIC uses, and what is above it, up to
  the top of the memory programs have, is left alone: after `CLEAR ,&HA000`, a routine POKEd or BLOADed at `&HA000`
  stays there.
- **In an integer array,** POKEd or BLOADed at VARPTR of its first element. An array moves up whenever a new
  simple variable is made, so make every variable first, then take the address. A CALL whose list makes a new
  simple variable after an array element is Illegal function call, since the element's address would be stale.

A CALL to any other address below `&HC000` runs whatever is there, GW-BASIC's own code and variables included,
and can stop GW-BASIC or OODOS, as a wrong CALL can stop a PC. A CALL typed at `Ok` while a protected program
(`SAVE ,P`) is loaded is Illegal function call.

This program puts INC M% and RTS (`$EE`, M%'s address, `$60`) in A%() and calls it:

```
10 M%=0: Q=VARPTR(M%): DIM A%(3): P=VARPTR(A%(0))
20 POKE P,&HEE: POKE P+1,Q-256*INT(Q/256): POKE P+2,INT(Q/256): POKE P+3,&H60
30 CALL P: PRINT M%
```

It prints 1.

### CALL and CALLS

`CALL name[(variable, ...)]`, name a numeric variable holding the offset. The routine starts with:

| Register | Holds |
|---|---|
| A | the number of variables in the list, 0 if there is none |
| X, Y | the list's address, low and high byte |

The list is on GW-BASIC's own stack, an entry for each variable in CALL's order, the first at the list's address.
Each entry is the variable's address as VARPTR gives it, 2 bytes, low first: a number's first byte (an integer
is 2 bytes, low first; a single 4 and a double 8, in Microsoft's binary format, as on a PC), or a string's
descriptor (3 bytes: its length, then its characters' address, low first). **CALLS** is the same, but each entry
is 4 bytes, the offset and then the segment, which is always 0.

**USR.** `DEF USR[n]=offset` (n 0 to 9) sets where `USR[n](x)` runs; CLEAR forgets every DEF USR, RUN keeps them
(p. 33). The routine starts with:

| Register or byte | Holds |
|---|---|
| A | x's type: 2 an integer, 3 a string, 4 a single, 8 a double |
| X | `$2C`, where x is in the zero page: an integer at `$2C-$2D`, a single at `$2C-$2F`, a double at `$28-$2F` |
| `$00-$01` | for a string, its descriptor's address |

It leaves its result in the same place, and the result's type in `$1B` if that isn't x's. A USR never defined
is Illegal function call, and so is the offset `&HFFFF` under any segment, since it marks one never defined.

**What a routine may do.** CALL's, CALLS's and USR's routines alike:

- may change A, X, Y and the flags, the zero page's `$00-$0F`, and `$28-$30` (and USR's `$1B`);
- must keep the rest of `$00-$EF` as they found it, and leave `$F0-$FF` (the RSXs'), the memory windows and the
  interrupt vectors alone;
- return by RTS, with D clear and I as it was;
- may call OODOS's functions (`JSR $0203`), as a program does ([the Programmer's
  Guide](../oodos-programmers-guide/02-system-interface.md)), and keep to its rules for programs;
- have at least 64 bytes of the 6502's stack below them.

**WAIT, OUT and INP** (pp. 362, 234, 129) are Illegal function call. The OO-1's hardware is OODOS's, reached
through its functions, and a CALLed routine keeps to that too.

## The differences, in one table

Every place the OO-1's GW-BASIC knowingly differs from the manual, or decides what the manual leaves open, with
the reason in a few words. The sections above say more about most of them; the record of each is in
[hw/oodos.md](../../hw/oodos.md#the-sub-phases), and the pass that checked them against the manual, entry by entry,
in [hw/gwbasic-ibm-pass.md](../../hw/gwbasic-ibm-pass.md).

| Statement | Page | On the OO-1 | Why |
|---|---|---|---|
| The command line | 170, 220-221, B-5, C-4 | /F: and /C: read and ignored; /S: up to 32,767; /M:'s second value not taken | three files, and OODOS's serial buffers |
| File names | — | CP/M's: 8 characters and a type of 3; a long name with no type runs into the type; SYS files left alone | OODOS's files |
| BLOAD, BSAVE | 11, 15 | the run is linear from the 20-bit address, not wrapped in its segment; refused whole where it meets OODOS's memory or bank 8 past the screen; disk files only; a short file to the screen ends at its last record's first ^Z | the OO-1's memory; CP/M's files are whole records |
| CALL, CALLS | 17, B-1 to B-29 | 6502 code below `&H0C000`, by the convention above | the OO-1's CPU |
| CHAIN | 20-22 | a CHAIN without MERGE keeps OPTION BASE | the source's; the manual names only MERGE |
| CHDIR, MKDIR, RMDIR | 23, 189, 301 | only the root: CHDIR to it is done, the rest Path not found or Path/file access error | OODOS has no directories |
| CIRCLE | 28-31 | its pixels, and a negative radius, the 1983 source's | the manual is silent |
| CLEAR | 32-33 | m sets how much of GW-BASIC's fixed 512-byte stack is used, and doesn't shorten BASIC's memory | the stack has a fixed place |
| COLOR (text) | 38-41 | values past 31 and 15 keep their low bits | the manual is silent on what they show |
| COMMON | 47 | the 1983 source's in the cases the manual leaves open | the manual is silent |
| DATE$ | 57 | the years 2000-2099 alone, in four digits; a set makes the clock's seconds 0 | the OO-1's clock |
| DEF SEG, PEEK, POKE | 62, 246, 260 | segments name the OO-1's memory: the screen at `&H8000`, not `&HB800`; OODOS's memory read as 0 or refused | the OO-1's memory |
| DEF USR, USR | 66, 346-350 | 6502 code below `&H0C000`; the offset `&HFFFF` refused | the OO-1's CPU |
| DRAW | 72-77 | C past the last colour is the last; TA's arithmetic and rounding the OO-1's | the manual is silent |
| ERDEV, ERDEV$ | 91-93 | OODOS's physical error and its drive | no PC devices |
| FILES | 102 | a heading `A:\` and the bytes free | no directories |
| GET, PUT (files) | 113, 279 | records to 16,777,215, within 32 MB; a drive fills first | CP/M 3's largest file |
| GET (graphics) | 115-117 | the 1983 source's where the manual is silent (an element given, a corner off the screen) | the manual is silent |
| INPUT #, LINE INPUT #, INPUT$ | 133, 161, 135 | from a file opened for output or append, Input past end (62) | the manual's A-11, chosen |
| INP, OUT, WAIT | 129, 234, 362 | Illegal function call | the hardware is OODOS's |
| INKEY$ and the editor's keys | D-1 | Alt with the keypad's digits gives the digits, not a character's code: after 1.0 | the keypad always gives digits; not built yet |
| KEY 15-20 | 142-148, E-1 | Num Lock ignored | the keypad always gives digits |
| LINE | 155-159 | the style from bit 15 at each statement; a B box takes it on round its sides | the manual is silent |
| LPOS | 178 | LPOS(2) and LPOS(3) are 1, past 3 Illegal function call | no LPT2: or LPT3: |
| ON COM(n) | 198 | traps when bytes arrive; a burst of exactly 256 between statements, or bytes at the OPEN with the trap already on, not trapped | OODOS counts the bytes |
| ON ERROR | 201, A-8, A-13 | a division by zero and an overflow in floating point are trapped (ERR 11 and 6), where the manual says they can't be | the 1983 source's, kept |
| ON PEN, PEN | 209, 247-249 | ON PEN never traps; PEN(n) is 0 while PEN is ON | no light pen |
| OPEN | 220-223 | LEN past /S:'s value Illegal function call | the most a record may be |
| OPEN "COM | 226-231, C-9 | speeds to 19,200; 4 data bits, and 1.5 stop bits with 6-8, Illegal function call; PE Bad file name; an error raised within 16 bytes, the byte unmarked; a line lost between writes seen only if still down at the next (Device timeout, not Device fault) | the serial card and OODOS's buffer |
| PAINT | 236-245 | the tile's background CHR$(0) when none is given; off the screen, the cursor moves | the manual is silent |
| PLAY | 250-254 | P0 Illegal function call; MN and MS shorten the note in place | one voice, a note at a time |
| PLAY(n) | 255 | counts the note sounding with those waiting | the manual is silent |
| PMAP, WINDOW | 256, 370-374 | the way back from a pixel to the window is the OO-1's, chosen for accuracy | the manual is silent |
| PSET, PRESET and the other graphics | 277 | a colour past the mode's last is the last | the manual is silent |
| PUT (graphics) | 281-285 | a comma with no action after it is Syntax error | the manual's form |
| RANDOMIZE, RND | 286-287, 303-305 | the 1983 source's generator: a seed gives the same numbers each time, but not those printed on p. 287 | the source's, kept |
| SCREEN, WIDTH, CLS, COLOR | 36, 43, 312, 366 | SCREEN 10-13, `WIDTH n,m`, row 30, `CLS n`, `COLOR [background]`: the OO-1's own, past the manual | the OO-1's video card |
| SOUND | 323-325 | past 20,000 Hz a rest; a tick 54,925 microseconds | the sound card's tone generator |
| STRING$ | 337 | of a null string, Illegal function call | the source's |
| TIME$ | 342-343 | a set makes the seconds 0 | the OO-1's clock |
| VIEW | 356-361 | RUN, CLEAR, NEW and a change of mode end VIEW and WINDOW; CLS in a viewport leaves the text; VIEW SCREEN with WINDOW as above | the manual is silent |

## Not in this release

These wait for a later GW-BASIC, after OODOS 1.0:

- DELETE of a line to the program's end (`DELETE 100-`, p. 68);
- /D, and with it double-precision ATN, COS, EXP, LOG, SIN, SQR and TAN (pp. 6, 50, 98, 177, 322, 328, 341):
  they are single precision;
- `<` and `>` on the command line, and EOF(0) (p. 87);
- /M:'s second value, the largest block (B-5);
- Ctrl-PrtSc, the screen echoed to the printer;
- a character typed by its code, Alt with the keypad's digits (D-1);
- OPEN "COM..."'s PE, parity checking (pp. 226-232);
- IOCTL and IOCTL$ (pp. 139-141), and installed device drivers;
- SHELL (pp. 317-321), ENVIRON and ENVIRON$ (pp. 81-86): OODOS has no interface for them.

Cassette BASIC's statements (MOTOR, CAS1:) aren't the OO-1's, as they aren't Advanced BASIC's.

## Programs to try

These are in the OO-1's sources, in `basic/`, and the demo card has them on A: beside it
(`FRACTALGFX.BAS` as `FRACTALG.BAS`). Each runs from its name: `GWBASIC TUNE`, or `RUN "TUNE"` at `Ok`.

| Program | What it does | Needs |
|---|---|---|
| `ADDBIG.BAS` | adds two numbers of any length, as strings | |
| `CPI.BAS` | points on the unit circle, stepping by pi | |
| `FIB.BAS`, `SUPERFIB.BAS` | the Fibonacci numbers, to 255 and to 1,200 terms, as long as they get | |
| `FRACTAL.BAS` | the Mandelbrot set in characters | |
| `FRACTALG.BAS` | the Mandelbrot set in SCREEN 1; any key stops it | the screen |
| `INTEREST.BAS` | a loan's payments | |
| `LIFE.BAS`, `LIFEGFX.BAS` | Conway's Life, in SCREEN 0 and in SCREEN 1; any key stops it | the screen |
| `MONTEPI.BAS` | pi by random points | |
| `PI.BAS` | the digits of pi, by a spigot | |
| `SUNSET13.BAS` | a sunset in SCREEN 13 | the screen; SCREEN 13 (the emulator) |
| `TUNE.BAS` | a tune of our own, by PLAY | the sound card |

Two were written for the OO-1. TUNE plays four phrases in music foreground, each PLAY waiting for its notes:

<!-- listing: ../../basic/tune.bas -->
```
10 REM TUNE.BAS: a short tune of our own for PLAY, on the OO-1's sound card
20 REM Four phrases in music foreground (MF): each PLAY waits for its notes.
30 REM The notes are PLAY's language: a letter a note, > and < an octave up or down,
40 REM a number after a note its length (4 a quarter, 2 a half; L8 sets eighths).
50 CLS: PRINT "TUNE: four phrases, each up an arpeggio and down again"
60 PLAY "MF T132 O4 L8"
70 FOR P=1 TO 4
80 READ A$: PRINT "Phrase";P;": ";A$
90 PLAY A$
100 NEXT P
110 PRINT "The end."
120 END
130 DATA "C E G > C < B G E4", "D F A > D < C A F4"
140 DATA "E G B > E < D B G4", "C G E C < G > C2"
```

SUNSET13 draws in SCREEN 13, with colours from its fixed palette, then waits for a key. It turns the function keys'
line off first (KEY OFF), since that line is the text's last row, 30, over the sea, and on again (KEY ON) back in
SCREEN 0:

<!-- listing: ../../basic/sunset13.bas -->
```
10 REM SUNSET13.BAS: a picture in SCREEN 13, the OO-1's 640 x 480 in 256 colours
20 REM SCREEN 13 has SCREEN 10's palette: 0-15 the CGA colours, then colour
30 REM 16 + 40*R + 5*G + B for red 0-5, green 0-7 and blue 0-4.
40 REM A sky in twelve bands, a sun on the horizon, the sea and the sun's path on it.
50 KEY OFF: SCREEN 13: CLS
60 FOR K=0 TO 11
70 R=K\2: G=K MOD 2+K\4: B=4-K\3
80 LINE (0,K*25)-(639,K*25+24),16+40*R+5*G+B,BF
90 NEXT K
100 CIRCLE (320,300),80,252: PAINT (320,260),252,252
110 FOR K=0 TO 8
120 LINE (0,300+K*20)-(639,319+K*20),16+5*(2-K\4)+4-K\3,BF
130 NEXT K
140 FOR K=0 TO 8
150 W=64-K*7: LINE (320-W,306+K*20)-(320+W,309+K*20),252,BF
160 NEXT K
170 LOCATE 2,32: PRINT "Sunset, SCREEN 13"
180 LOCATE 29,26: PRINT "Press a key for the text screen";
190 A$=INPUT$(1)
200 SCREEN 0: WIDTH 80: KEY ON: END
```

Both run in `test_gwbasic_demos`, from a card built as above, so what is shown here is what is tested.

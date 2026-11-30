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
(below). The prompt gives everything back. A program that GW-BASIC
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

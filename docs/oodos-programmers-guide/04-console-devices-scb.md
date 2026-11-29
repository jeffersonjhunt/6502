# 4 Console, devices and the SCB

The console and the other character devices, the System Control Block, direct BIOS calls, and the date and time.

The design record, for the reasons: [hw/oodos.md, "BIOS"](../../hw/oodos.md#bios), ["Real-time
clock"](../../hw/oodos.md#real-time-clock).

## Console modes

The console is CON:, the screen and keyboard and the serial line together by default. A program reads and writes
it through the BDOS's console functions:

| Function | What |
|---|---|
| [1](07-function-reference.md#bdos-1) | read a key, echoed |
| [2](07-function-reference.md#bdos-2) | write a character |
| [6](07-function-reference.md#bdos-6) | read or write with none of the BDOS's handling |
| [9](07-function-reference.md#bdos-9) | write a string, to the delimiter |
| [10](07-function-reference.md#bdos-10) | read an edited line |
| [11](07-function-reference.md#bdos-11) | is a key waiting? |
| [111](07-function-reference.md#bdos-111) | write a block of characters |

Between them the BDOS handles a few keys for the program ([appendix E](appendix-e-control-characters.md)): ^S stops
the output until ^Q, ^P turns printer echo on and off while the output is stopped or in a line function 10 reads
(anywhere else it is dropped), and ^C ends the program at a line's start or while the output is stopped. Before
each character 2, 9 and 111 write, the BDOS looks at the keyboard, unless a key is kept already; a key that isn't
one of these is kept, one, for the next read. While one is kept the BDOS doesn't look again, so a ^S typed after it
isn't seen until a read takes the kept key. The warm boot doesn't drop it, so a key typed during a program's output
reaches the next program or the prompt, typed ahead.

**The console mode** (function [109](07-function-reference.md#bdos-109), the SCB's word at `$33`) changes that. Its
bits:

- **Bit 0, ^C only:** function 11 reports a ^C and nothing else. It reads the waiting keys, drops the others and
  keeps the ^C for the next read. A program that writes for a long time and wants ^C to stop it (DIR and TYPE do)
  sets bit 0 and calls 11 now and then.
- **Bit 1, no ^S, ^Q or ^P:** functions 1, 2, 9, 11 and 111 don't look for them. 1 returns them as keys; 11 is the
  BIOS's status and reads nothing; the output functions don't look at the keyboard at all. For a program that
  takes every key itself, an editor or a game.
- **Bit 2, raw output:** 2, 9 and 111 don't expand tabs and don't echo to the printer.
- **Bit 3, no ^C:** a ^C doesn't end the program. At a line's start (function 10) it is a character of the line;
  after a ^S it rings the bell, as any key but ^Q and ^P does there.

The other bits are kept and not looked at (8 and 9 are for an RSX that redirects the console, GET's with phase 5b). The CCP sets the mode to 0
at each warm boot, so a program starts with all of the handling and needn't put the mode back.

Function 6 is the way past all of it: `$FF`, `$FE` and `$FD` read with no handling (taking a kept key first), and a
character written by 6 goes out as it is, its column not counted.

**The column.** The SCB keeps the console's column (`$1B`): each character from `$20` up (DEL and `$80`-`$FF`
too) that 1, 2, 9, 10 and 111 send counts one, BS takes it back one, CR sets it to 0, and the other control
characters leave it. A tab goes to the next column that is a multiple of 8. Function 10 lays its
line out by it and by the width (`$1A`, the width less one: 79 for 80 columns).

## The output delimiter

[Function 9](07-function-reference.md#bdos-9) writes a string to its delimiter, `$` unless function
[110](07-function-reference.md#bdos-110) has changed it. A program that has to print a `$` sets another delimiter
(a 0, say) or writes with function 111, whose block has a length and no delimiter. The CCP sets the delimiter back
to `$` at each warm boot.

## Character devices and DEVTBL

The BIOS has four character devices, in its device table (DEVTBL). The serial card's TL16C552A has two serial ports
and a printer port (since OODOS 0.23); the other device is the screen and keyboard:

| Device | What | Input | Output |
|---|---|---|---|
| 0 CRT | the video card's 80 × 30 text screen and the USB keyboard | yes | yes |
| 1 TTY | the serial card's COM1, 19,200 baud unless DEVICE sets another rate; RTS/CTS flow control | yes | yes |
| 2 LPT | the serial card's printer port (a parallel port) | no | yes |
| 3 TTY2 | the serial card's COM2, 19,200 baud unless DEVICE sets another rate; no flow control | yes | yes |

The logical devices are the SCB's five vectors, a word each, one bit a device: bit 15 CRT, bit 14 TTY, bit 13 LPT,
bit 12 TTY2. Bits 11–0 name no device.

| SCB | Vector | Cold boot |
|---|---|---|
| `$22` | CON: input | CRT and TTY |
| `$24` | CON: output | CRT and TTY |
| `$26` | AUX: input | TTY |
| `$28` | AUX: output | TTY |
| `$2A` | LST: output | LPT |

Output goes to every device of the vector. Input comes from the first of its devices that has a character, so
CON: reads the keyboard and COM1 both; a vector with no device that has input (none, or LPT alone) reads ^Z at once.
TTY is in CON: and AUX: alike: function 3 and the console read the same line, and a character goes to whichever asks
first. Status is "a character waits" for input from any of the devices, and "ready" for output when all of them are:
CRT, TTY and TTY2 always say ready (TTY and TTY2 wait in the output itself while their transmit FIFO is full, or
while flow control holds them), and LPT says ready unless a printer that can take a byte is busy and it hasn't given
up on it: ready too with no serial card, or no printer that can take a byte (below).

- **TTY** sends the screen's VT52 codes as ANSI ([appendix E](appendix-e-control-characters.md)), so a terminal on
  COM1 shows what the screen does. With flow control on (the default for COM1) it sends a byte only while CTS is
  asserted, when DSR says a far end is connected; with DSR low (no cable, or a 3-wire one) CTS isn't waited for.
- **TTY2** is raw: what a program writes goes out as it is. Flow control is off for COM2 by default; function 85
  turns it on.
- **LPT** writes a byte to the printer port and strobes it. With no serial card, or no printer that can take a byte
  (off line, out of paper or in error, or a cable with nothing at its end), the byte is dropped at once. While the
  printer says it is busy LPT waits, at most about a second; then it drops the byte, and drops the next ones at
  once while the printer stays busy, until one finds it ready. So no printer hangs a program. It has no input.
- The line of TTY and TTY2 is 8 data bits, no parity and 1 stop bit, at the rate their DEVTBL entries give.
  `DEVICE TTY [9600]` (or `TTY2`) sets a rate, one of CP/M 3's codes, 1 for 50 baud to 15 for 19,200; the BIOS's
  DEVINI programs it, and each warm boot puts the line back as DEVTBL has it. [Function
  85](07-function-reference.md#bdos-85) sets any divisor, a format and the flow control for the running program.

The user moves the devices with DEVICE ([User's Guide](../oodos-users-guide/05-utilities.md)). A program can set
the vectors with function 49, and read DEVTBL by function 50: the BIOS's DEVTBL returns the table's address in the
system's memory, where the program copies it from with MOVE (XMOVE from bank 0 to bank 1, below). The table is CP/M
3's: an entry of 8 bytes for each device, in the order above, the name (6 characters, blank-padded), the mode (bit 0
input, bit 1 output, bit 2 the rate can be set, bit 3 serial: CRT `$03`, TTY and TTY2 `$0F`, LPT `$02`) and the baud
rate's code (15 for 19,200; 0 for none); then a 0 byte, where the next name would start, ends it. A program walks
the entries to that 0 and doesn't assume four: a later OODOS may add a device at the end, with the next vector bit
down (bit 11). Today's four and the 0 are 33 bytes. The layout, the 0 that ends it, and each device's number and
bit keep their meaning from OODOS 1.0 on. (DEVICE copies 32 bytes and shows four devices at most: a limit of the
utility, not of the table.)

## The serial line's receive buffer

Since OODOS 0.15 TTY's input is buffered, and since OODOS 0.23 TTY2's too. OODOS's interrupt takes each byte from
the serial card as it comes and keeps it in a ring of 255 bytes for each port, so a byte that arrives while the
program is busy elsewhere waits for it. Functions 3 and 7 read COM1's ring through TTY: 7 says whether a byte waits,
3 takes the next, in the order they came. So does the console, through TTY in CON:, and TTY2 reads COM2's.

- **When the ring is nearly full** OODOS holds the sender back, with flow control on (RTS/CTS: on by default for
  COM1, off for COM2; function 85 turns it on or off for either): it drops RTS when the ring has 48 bytes of room
  left, and raises it again once 128 are free. **When the ring is full** OODOS takes no more: the next bytes stay in
  the chip's 16-byte FIFO, and the port's receiver is stopped until the program reads one. Nothing in the ring is
  written over. Bytes that keep coming while the receiver is stopped, from a sender that doesn't honour RTS, are lost
  in the chip, and counted. Read the line often enough, or ask [function 85](07-function-reference.md#bdos-85) how
  full it is.
- **At each program's end** the warm boot empties the rings, so what a sender still sends as a program ends never
  reaches the CCP as command lines. A program that wants the bytes reads them before it ends.
- **The console shares the line.** CON: reads TTY too, by default, and the BDOS looks at the console before each
  character it prints (for ^S and ^C), so a program that prints while bytes wait on AUX: can have the console take
  some of them as keys. A program that uses AUX: for data takes TTY out of CONIN: while it runs, with function 49 on
  SCB `$22` (the vector's bit 14 cleared; `$8000`, CRT alone, is the usual value), and puts the vector back before
  it ends. At the prompt, `DEVICE CONIN:=CRT` does the same. COM2, out of CON: unless DEVICE puts it there, has no
  such sharing.
- **The event area's +13** (`EV_RXCNT`) counts the bytes COM1's ring takes while an event area is open, modulo
  256, and +14 (`EV_RXCNT2`) COM2's ([chapter 8](08-game-services.md#the-serial-line)): a program that compares one
  with the value it saw last knows a byte came, with no BDOS call.
- **What it costs** (OODOS 0.23, `test_oodos_serial`): a stream costs the interrupt 107.2 cycles a byte (137.2 with
  an event area open); nothing while the line is quiet. A stream at
  19,200 baud, 1,920 bytes a second, takes under 3% of the CPU.

## Direct BIOS calls: function 50

A program calls the BIOS only through [function 50](07-function-reference.md#bdos-50): the BIOS's jump table, at
`$F800` in common memory, is the BDOS's, and works only with the system's windows. Function 50 takes a parameter
block: the BIOS function, its A, X and Y, and two words.

The BIOS's entries are CP/M 3's, in CP/M 3's order, with the registers mapped as the BDOS's are: a byte in A, a word
in A and X, MOVE's other two words in the block's +4-5 and +6-7.

| No. | Entry | Takes | Returns |
|---|---|---|---|
| 0 | BOOT | refused by function 50: A = X = `$FF` | |
| 1 | WBOOT | | the warm boot: doesn't return |
| 2 | CONST | | A = `$FF` a key waits, 0 none |
| 3 | CONIN | | A = the key, waited for |
| 4 | CONOUT | A = the character | |
| 5 | LIST | A | |
| 6 | AUXOUT | A | |
| 7 | AUXIN | | A |
| 8 | HOME | | track 0 |
| 9 | SELDSK | A = the drive (0-15); X bit 0: 1 if selected before, 0 reads the card's units again | A/X = its DPH, 0 for no such drive |
| 10 | SETTRK | A/X = the track | |
| 11 | SETSEC | A/X = the sector, of 512 bytes | |
| 12 | SETDMA | A/X = the buffer | |
| 13 | READ | | A = 0, or 1 an error |
| 14 | WRITE | A = CP/M's deblocking code | A = 0, 1 an error, 2 read-only |
| 15 | LISTST | | A = `$FF` ready, 0 not |
| 16 | SECTRN | A/X = the sector, +4-5 the table | A/X = the sector: there is no translation |
| 17 | CONOST | | A = `$FF` ready, 0 not |
| 18 | AUXIST | | A |
| 19 | AUXOST | | A |
| 20 | DEVTBL | | A/X = the character device table |
| 21 | DEVINI | A = the device | |
| 22 | DRVTBL | | A/X = the drive table, 16 DPHs |
| 23 | MULTIO | A = the count | A = 0: READ and WRITE still take one sector |
| 24 | FLUSH | | A = 0: nothing is held back |
| 25 | MOVE | A/X = the count, +4-5 the source, +6-7 the destination | A/X = the destination + the count; A = X = `$FF` if nothing moved |
| 26 | TIME | A = 0 the clock into the SCB, `$FF` the SCB into the clock | |
| 27 | SELMEM | A = the bank MOVE copies within | |
| 28 | SETBNK | A = the bank of SETDMA's buffer | |
| 29 | XMOVE | A = the source's bank, X = the destination's | for the next MOVE only |

**Banks.** Bank 0 is the system's view, bank 1 the program's own memory, as the BDOS's stub saw its windows. Any
other bank is taken as 0, but XMOVE's may also be `$80` + the top four bits of a physical address, for a MOVE to
or from physical memory. The warm boot sets SETBNK's and SELMEM's banks back to 0 and drops a pending XMOVE, so
what one program sets doesn't reach the next. A program that reads a sector into its own buffer says SETBNK 1
first; one that copies a table out of the BIOS says XMOVE 0, 1, then MOVE.

**The drive tables.** DRVTBL's table is 16 words, the address of a DPH for each drive, A: to P:, 0 for one that
isn't there; SELDSK returns one of those addresses. A DPH is CP/M 3's 25 bytes: OODOS sets +0–1 (XLT) to 0, no
translation, and +12–13 to the drive's DPB, the 17 bytes [function 31](07-function-reference.md#bdos-31) gives; the
rest is 0, or the BDOS's own. Like DEVTBL's, these layouts keep their meaning from OODOS 1.0 on; a program reads them
and writes none.

**What isn't memory:** an address in the I/O hole, in a window on flash, or a destination in a read-only window
has no physical address. READ and WRITE return 1 and MOVE moves nothing and returns `$FFFF`. A MOVE can also end
at `$FFFF`; function 50 doesn't pass MOVE's carry on, so a program tells the two apart by its destination plus its
count.

**The drives.** After a function 50, the BDOS selects its own drive again before its next sector, so a program's
SELDSK can't send the BDOS's reads elsewhere. A program that reads and writes sectors itself (INITDIR does)
bypasses the BDOS's buffers: it resets the drive with function 37 before, which writes its buffers back and
drops them, and again after, so the BDOS reads what the program wrote.

## The System Control Block

The SCB is 100 bytes of the system's state at CP/M 3's offsets: the console's width and column, the vectors, the
console mode, the delimiter, the DMA address, the current drive and user, the error mode, the date and time, and
the rest. [Appendix C](appendix-c-scb.md) has every field.

A program reads and sets a field with [function 49](07-function-reference.md#bdos-49). The SCB is in the system's
memory, not the program's, so 49 is the only way to it. It is where the BDOS keeps that state, with no second
copy, so a set takes effect at once: setting the DMA address is function 26, the drive 14 (unchecked), the user 32,
the error mode 45, and so on. Every byte may be set; setting one the BDOS uses for itself is the program's
responsibility.

Two fields are ours, in bytes CP/M 3 reserves: `$17`, function 47's request to the CCP, and `$18`, whose bit 7
is SETDEF's display mode and bits 0-1 its search order (0 COM, 1 COM then SUB, 2 SUB then COM, 3 SUB). The current drive and user at `$3E` and `$44` are the BDOS's; the CCP keeps its own and
makes them current again at each warm boot, so a program's change of drive or user lasts until it ends (unless
it chains with function 47's `$FF`).

## Date and time

The time is kept by the DS3231 on the CPU card, through the north bridge, with a battery to keep it running. OODOS
reads it for every date stamp and for function 105, into the SCB.

A date and time is a DAT, CP/M 3's, 4 bytes:

| Offset | What |
|---|---|
| +0-1 | the day: 1 January 1978 is day 1 |
| +2 | the hour, BCD (`$00`-`$23`) |
| +3 | the minute, BCD |

- **[Function 105](07-function-reference.md#bdos-105)** fills a DAT and returns the seconds, BCD, in A. A clock past
  2155 reads as no time: A = X = `$FF`.
- **[Function 104](07-function-reference.md#bdos-104)** sets the clock from a DAT, the seconds 0.
- **The SCB** holds the date and time as last read (`$58`-`$5C`: the day, the hour, the minute, the second). A
  program may read them by function 49, but they are only as fresh as the last read; 105 reads the clock.

The clock keeps 2000-2199, and OODOS's day numbers reach 2155: a date outside 2000-2155 doesn't set it. Leap years
are every fourth, 2100 among them, in both the clock and OODOS, so the two always agree. The user sets the time with
DATE ([User's Guide](../oodos-users-guide/05-utilities.md)).

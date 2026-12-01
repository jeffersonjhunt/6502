# 5 Memory and banking

The 1 MB beyond a program's 64 KB: 16 KB blocks, allocating them, calling code in them, and reading and writing
records anywhere in physical memory.

The design record, for the reasons: [hw/oodos.md, "Banking"](../../hw/oodos.md#banking), ["Memory: CP/M-86's
functions"](../../hw/oodos.md#memory-cpm-86s-functions), ["Far calls"](../../hw/oodos.md#far-calls).

## Blocks

The OO-1 has 1 MB of memory, 64 blocks of 16 KB, numbered 0 to 63; four blocks make a 64 KB bank, so bank 1 is
blocks 4–7. The CPU sees 64 KB at a time through four windows of 16 KB, each mapped to a block by the north bridge:
W0 `$0000–$3FFF`, W1 `$4000–$7FFF`, W2 `$8000–$BFFF` and W3 `$C000–$FFFF`, with the I/O hole at `$C000–$C7FF` always
in front of W3.

While a program runs, W0–W2 hold blocks 0–2, its 48 KB, and W3 holds block 62: OODOS's resident code in the code
window, `$C800–$F7FF`, and common memory at `$F800–$FFFF`. The windows belong to OODOS: a program doesn't write the
window registers ([AGENTS.md](../../AGENTS.md)). It reaches the rest of memory by the functions in this chapter. The
one exception is OOLIB's: its linked library may put an allocated block, a block of banks 9–B or the video card's
aperture slot 1 in W1 (writing `NB_WIN1`, and since interface version 12 `NB_WIN1H` with it), under
[the W1 contract](#the-w1-contract).

| Blocks | Bank | What |
|---|---|---|
| 0–2 | 0 | the program: zero page, stack, base page and TPA |
| 3 | 0 | not allocated by 53–58; a DMA segment may reach it |
| 4–23 | 1–5 | the blocks programs allocate (53–58): 20 blocks, 320 KB |
| 24–31 | 6–7 | OODOS's: the directory hashes, the sector buffers, the Disk II's block (30), the system block |
| 32 | 8 | RAM; while AP8 is set (OODOS's default), the video card's aperture, slot 0: the console's card memory, OODOS's (since OODOS 0.9, revision 2: [below](#video-memory-on-revision-2)) |
| 33 | 8 | RAM; while AP8 is set, the aperture's slot 1: the program's card memory, through OOLIB |
| 34–35 | 8 | RAM; while AP8 is set, the aperture's slots 2 and 3, OODOS's. After `DM_BANK8` (since OODOS 0.11, B7) blocks 32–47 are all the program's RAM |
| 36–47 | 9–B | ordinary RAM, the running program's (not allocated by 53–58); OOLIB stages its asset loads in `$BF000–$BFFFF` unless the program moves `GX_STAGE` |
| 48–55 | C–D | M:, the RAM disk |
| 56–57 | E | not allocated; a DMA segment may reach them (Apple II mode copies the IIe ROM into bank E each time it starts) |
| 58–59 | E | OODOS's: its media block (the sound and video drivers) and its CCP's block (since OODOS 0.19, OOLIB interface 19) |
| 60–63 | F | the BDOS, the BIOS, OODOS's resident block, and the ROM BIOS's copy |

The design record has the layout and why: [hw/oodos.md, "Banking"](../../hw/oodos.md#banking).

## Allocating memory

CP/M 3 has no memory manager, so OODOS takes CP/M-86's, functions 51–58, and hands out its 20 blocks in banks 1–5.

The functions take a memory control block, an MCB, of 5 bytes at A/X:

| Offset | Name | What |
|---|---|---|
| +0–1 | M_BASE | the first paragraph (a 16-byte step: the physical address ÷ 16) |
| +2–3 | M_LENGTH | the length, in paragraphs |
| +4 | M_EXT | 53 and 54: 1 if a free block is left; 57: `$FF` frees everything |

Memory comes in whole blocks of 1,024 paragraphs. A length is rounded up to whole blocks, and one returned is a
multiple of 1,024. A base must be a block's first paragraph in banks 1–5: `$1000`, `$1400`, and so on to `$5C00`.

- [53 MC_MAX](07-function-reference.md#bdos-53): the longest free run, at most the length, allocated.
- [54 MC_ABSMAX](07-function-reference.md#bdos-54): the same, starting at the base.
- [55 MC_ALLOC](07-function-reference.md#bdos-55): the length, the lowest free run that has it.
- [56 MC_ABSALLOC](07-function-reference.md#bdos-56): the length at the base, all of it free.
- [57 MC_FREE](07-function-reference.md#bdos-57): an allocation, or its top part from a later block to its end.
- [58 MC_ALLFREE](07-function-reference.md#bdos-58): everything.

Each returns A = 0 when it is done, and A = `$FF` with X = 0 when there is no memory to give or the MCB asks for what
can't be (a length of 0, a base that isn't a block's). A = X = `$FF` is an MCB in the I/O hole; the MCB is read
whole before anything changes, so nothing has.

The blocks belong to the running program. The warm boot frees them all, as function 58 does, so a program that
ends any way leaks nothing; nothing allocated survives into the next program.

To use a block, a program reads and writes it through the DMA segment (51) or BIOS function 50's MOVE, or calls code
in it with FARCALL (below).

## A program that takes many blocks

The 20 blocks are the running program's, and whatever runs inside it shares them: an overlay it loads
([function 59](07-function-reference.md#bdos-59)), a library that allocates blocks of its own, a routine it calls
from its data, an RSX. OODOS keeps no owner for a block, only whether it is allocated, and the warm boot frees them
all, an RSX's too, whatever its remove flag says.

Some programs take many of them:

- **GW-BASIC** takes eight, a block for each of its far-called parts, by [function 55](07-function-reference.md#bdos-55)
  at its start (`No memory for GW-BASIC's blocks` if it can't have them). With a DMA controller it also makes bank
  8, `$80000–$8FFFF`, its RAM (OOLIB's `GX_BANK8`, function 83's `DM_BANK8`), where it stages BLOAD's and BSAVE's runs
  to and from its screen. That leaves twelve blocks, fewer if anything else has taken some
  ([the User's Guide, chapter 7](../oodos-users-guide/07-gwbasic.md#starting-gw-basic)).
- **A program that uses OOUI** takes 1 to 4 more for `OOUI.BNK` (3 for the bank built today), by function 55 at
  `ui_load`, until the warm boot ([chapter 9](09-user-interface.md#blocks-card-memory-and-sprites)).

So code that runs inside another program, a routine called by GW-BASIC's CALL or USR, an overlay or an RSX:

- **allocates what it can get:** [function 53](07-function-reference.md#bdos-53), `MC_MAX`, asks for the most it
  could use and allocates the largest free run up to that; function 55 asks for an exact length. Either may answer
  A = `$FF`, X = 0, nothing free: the code takes that as its own refusal (its own error, or doing without), not as
  its host's.
- **frees only what it allocated**, by [function 57](07-function-reference.md#bdos-57) with that allocation's base;
  never by function 58, or 57 with M_EXT `$FF`, which free its host's blocks too.
- **knows that what it keeps stays taken** until its host ends, whatever it is: GW-BASIC doesn't free a CALLed
  routine's blocks at its next RUN or CLEAR.

Banks 9–B, blocks 36–47, aren't handed out by functions 53–58 at all. They are the running program's RAM by
convention, so code inside another program shares them with it: GW-BASIC's PEEK, POKE, BLOAD and BSAVE reach them by
their address, and OOLIB stages its asset loads in `$BF000–$BFFFF` unless the program moves `GX_STAGE`. Bank 8, once
the host has called `GX_BANK8`, is the same: GW-BASIC's.

## OODOS's own functions: 72-74

Functions from 72 are OODOS's own, a range no Digital Research system uses
([hw/oodos.md, "OODOS's own"](../../hw/oodos.md#oodoss-own)).

- **[72 O_VERSION](07-function-reference.md#bdos-72)** fills 10 bytes at A/X: OODOS's version (+0 major, +1 minor),
  its BIOS's interface version (+2, +3: 1.0 since OODOS 1.0), the memory fitted in KB (+4–5: 1,024), the memory programs may allocate in KB (+6–7: 320, the
  total, not what is free now) and FARCALL's address (+8–9), which also comes back in A/X. Function 12 returns
  CP/M 3's `$0031`, the same on every system; 72 is how a program knows it runs on OODOS, and which.
- **[73 O_PHYSADDR](07-function-reference.md#bdos-73)** turns one of the program's CPU addresses into its physical
  address, a paragraph and an offset ([below](#physical-addresses)).
- **[74 O_MOUNT](07-function-reference.md#bdos-74)** mounts an image file on the card as B:–G:, or unmounts one, as a
  line of `DRIVES.TXT` does at boot.

75 (O_ROM), leaving OODOS for the ROM's monitor or Apple II mode, is OODOS's too; the CCP's WOZMON and APPLE2 use it.
So is [76 (O_SECTOR)](07-function-reference.md#bdos-76), an Apple disk's DOS 3.3 sector, which DOS33 uses; and 77
(the ROM BIOS's version) and 78 (the random source). 80–85 are OOLIB's service areas
([chapter 8](08-game-services.md)).

## Function numbers

Each number keeps its meaning. What they are:

| Numbers | What |
|---|---|
| 0–60, 98–112, 152 | CP/M 3's, but for 51–58, CP/M-86's memory functions ([chapter 7](07-function-reference.md)) |
| 72–78 | OODOS's own |
| 80–83, 85 | OOLIB's service areas: function 80 + n has bit n of `FT_INFO`'s X ([chapter 8](08-game-services.md#asking-what-there-is)) |
| 79, 84 | reserved for OODOS: 84, with `FT_INFO`'s bit 4, for the OO-AP's service area |
| 86–97 | OODOS's reserve, unassigned: where its later functions go |
| 61–71, 113–151 | unassigned |
| 153–255 | reserved |

A number with no function returns A = X = `$FF`, reserved or not. A later group of OODOS's takes one number, its
functions that number's operations (as 80–85 have them), not a run of numbers.

## Far calls: FARCALL

Code in an allocated block runs in W3's code window, `$C800–$F7FF`. A program calls it through FARCALL, a routine in
common memory whose address function 72 returns. A call is three bytes after the `JSR`:

```
        jsr     FARCALL         ; the address from function 72
        .byte   20              ; the block, for W3
        .word   $C800           ; the address to call in it
```

FARCALL maps the block into W3, calls the address, and maps the caller's block back when the code returns with
`RTS`. A, X, Y and the flags reach the code as the caller left them, and come back as the code left them. The old
block is kept on the 6502's stack, so code in one block may far call another. The program's own memory,
`$0000–$BFFF`, stays mapped throughout. `test_oodos_sys` measures a far call at 281 cycles more than a `JSR` and
its `RTS`.

The block needs no common memory of its own. FARCALL itself, the BDOS's entry and the interrupt entry are at
`$F800–$FFFF`, and since OODOS 0.16 (interface 17) that is the north bridge's common hole: OODOS's 2 KB whatever block
W3 holds ([the Technical Reference, chapter 11](../oo1-technical-reference/11-north-bridge-and-rtc.md#the-common-hole)).
So a block from 53–56 can be far called as it is, and W3 shows a block's `$C800–$F7FF` only, its own top 2 KB being
plain RAM reached through W0–W2 or DMA.

FARCALL is all there is: function 72's +8–9 is its address, and no table of other routines comes with it. A program
reaches physical memory by the DMA segment, function 50's MOVE, or [function 83](07-function-reference.md#bdos-83).

## The DMA segment

Function [51 F_DMASEG](07-function-reference.md#bdos-51) sets a DMA segment, a paragraph, as CP/M-86 does. With one
set, the records the disk functions move (17 and 18's directory record, and the records of 20, 21, 33, 34 and 40)
go to and from physical memory at the segment × 16 + the DMA address, not the program's CPU address. So a program
can read a file straight into an allocated block, or into banks 9–B. Function
[52 F_DMAGET](07-function-reference.md#bdos-52) returns the DMA address and the segment.

`$FFFF` is no segment: the DMA address is then a CPU address, as in CP/M 3. It is the default, and the warm boot sets
it back, so a segment never reaches the next program. Function 13 sets the DMA address back to `$0280` and keeps the
segment.

The segment is for those records only. FCBs, console strings and buffers, function 46's answer and the passwords
read from the DMA buffer are always CPU addresses.

A segment may reach any RAM but OODOS's own: banks 0–5, 8–B and E. Banks 6–7, C–D (M:) and F, and anything past
`$FFFFF`, are refused, and so is a record that would run past a DMA address of `$FFFF`. A refused record is A = X =
`$FF` with nothing done, checked before the first record of a multi-sector call. A record through a segment costs
238 cycles more than one to a CPU address: a buffered record on M: by function 33, 8,176 cycles against 7,938, as
`test_oodos_sys` measures. While AP8 is set for the program, a record read into an aperture window that shows
OODOS's card memory, slot 0's `$80000–$83FFF` or slots 2 and 3's `$88000–$8FFFF`, is refused too
([below](#video-memory-on-revision-2)); after `DM_BANK8` bank 8 is the program's RAM and is not. For a
file into memory, [function 83's](07-function-reference.md#bdos-83) `DM_LOAD` is the faster way: whole sectors
straight from the SD card; and into card memory, `DM_MOVE` (since OODOS 0.22, interface 21), the file straight to the
card's data port ([below](#the-lent-buffer)).

## Physical addresses

A physical address is 20 bits, `$00000–$FFFFF`. OODOS writes one as a paragraph and an offset, as an 8086 does: the
paragraph × 16 + the offset, the offset 0 to 15. A block's first paragraph is its number × 1,024.

Function [73 O_PHYSADDR](07-function-reference.md#bdos-73) gives the physical address of one of the program's CPU
addresses, through the windows it has when it calls: `$0000–$BFFF` in blocks 0–2, and `$C800–$FFFF` in W3's block.
The paragraph suits function 51 and the offset function 26, so the two name the same byte; a program that programs a
device's DMA itself needs the address too.

What has no physical address is refused, A = X = `$FF`: the I/O hole, `$C000–$C7FF`, a window on flash, and
(since OODOS 0.11, interface version 12) an address in W1 while W1 shows the aperture at `$E00000`, its WIN1H not
0, which a 20-bit paragraph can't hold. OODOS's own conversions (MOVE, XMOVE, a DMA segment, function 83's
addresses) refuse such an address the same way rather than take it for RAM block 1. Every
function that takes an address treats the I/O hole the same way: a function stops at a program address there and
returns A = X = `$FF`.

The BDOS reaches a program's memory two ways, both through the windows the BDOS entry saved. Records, FCBs and other
blocks move by their physical addresses with the DMA controller (the BIOS's MOVE and XMOVE). Strings and parameter
blocks read or written a byte at a time (function 9's string, 10's line, the blocks of 49, 50, 72, 104, 105 and 152, the
MCBs, among others) are reached by mapping the program's block into the BDOS's own W2 for each byte. Neither changes the
program's windows.

## The W1 contract

OOLIB is OODOS's own extension, there so that programs don't go around the rules; where it does what a program may
not, OODOS says so here, as part of the interface, and checks it by version. From OOLIB's interface version 4
([function 80's](07-function-reference.md#bdos-80) `FT_INFO`, OODOS 0.5), **OOLIB may write W1** (`NB_WIN1`,
`$C681`) with any block [function 83's](07-function-reference.md#bdos-83) `DM_INFO` puts in its W1 map. From
interface version 8 (OODOS 0.9) that is block 1, the blocks the program has allocated, block
33 (aperture slot 1's window) and blocks 36–47 (banks 9–B); never 32, 34 or 35, the windows of OODOS's slots
while AP8 is set (after `DM_BANK8` they are the program's RAM, and in the map). And
**OOLIB may write `SLOT1`** (`VIDEO_SLOT1`, `$C4B2`) with any of the program's card banks, 16–111, so that
block 33 shows the card memory it draws in. OODOS keeps W1 and `SLOT1`:

- **across a BDOS call:** the entry reads W1 itself and puts that value back, and the BDOS reaches the program's
  `$4000–$7FFF` through it (a record read there lands in the mapped block);
- **across an interrupt:** the dispatcher borrows W1 for the event area and puts back what it found;
- **in a hook:** a hook runs with the windows the program had when it set it (W1 among them), and the program's are
  put back after;
- **at the warm boot:** block 1 goes back, whatever W1 had, and slot 1 goes to card bank 16 (`VM_PROG_BANK`), the
  program's first.

A single `STA NB_WIN1` can't be split by an interrupt, and costs 4 cycles against about 450 for a BDOS call, which
matters to a draw that crosses blocks. That holds while WIN1H stays 0; from interface version 12 a map may be two
writes (below). The library asks `FT_INFO` at its start (`GX_INIT`) and writes W1 only if function 83 is there
(`OA_DMA`), `DM_INFO` gives it a map and there is a video card: it doesn't compare the version.
A change to the contract comes with a new version. Only W1: W2 and W3 stay OODOS's (`$0203` jumps to
`$BFFD` in block 2; FARCALL's block is mapped in W3, under the common hole).

**Interface version 12** (since OODOS 0.11, B7: the north bridge's WIN1H). After the program's `GX_BANK8`,
which asks for function 83's `DM_BANK8`, **OOLIB may write `NB_WIN1H`** (`$C6A1`) too: slot 1 is then WIN1H `$0E`
with WIN1 1, the aperture's own place at `$E04000`, and every other block of the map is WIN1H 0. OOLIB writes WIN1H
first, then WIN1, and goes back by WIN1H 0, then the block. A map is then two writes, which an interrupt can split;
the dispatcher, the BDOS entry and the hooks save WIN1H with W1, run OODOS with it 0 and put back both as they found
them, so a split does no harm. A program that never calls `GX_BANK8` keeps WIN1H 0 and the rules above exactly.

While another block is in W1, the program's own `$4000–$7FFF` is out of its reach, and of the BDOS's: its code, its
event area, the FCBs and parameter blocks it passes, and what it draws from stay in `$0300–$3FFF` or `$8000–$BFFC`.
A hook that draws maps W1 itself. One that maps it through OOLIB ends with `GX_W1BACK` (since OODOS 0.11, B7): the
hook shares the program's copy of the library, and with it the library's note of what W1 holds, which still names the
hook's map after OODOS has put the program's W1 back. `GX_W1BACK` always writes block 1 and leaves the note there.
**After `GX_BANK8`, a hook must not map W1 through OOLIB.** The note would then say WIN1H 0 while OODOS has put
the program's `$0E` back, and the hook can fire between any two of the program's instructions, so no order of the
program's own calls protects it; a hook's `GX_VMAP` would also move slot 1's bank (the card's SLOT1 register), which
nothing puts back. A `GX_BANK8` program draws from its main loop, not from a hook
([chapter 8](08-game-services.md#hooks)).
A program that doesn't use OOLIB keeps the old rule: the windows are OODOS's.

## Video memory on revision 2

Since OODOS 0.9, OODOS and OOLIB are built for revision 2 of the video card (its ID `$92`), from interface version 8:
the card draws from 2 MB of its own memory instead of banks 8–B
([the Technical Reference, chapter 6](../oo1-technical-reference/06-video.md#revision-2-card-memory)). With no video
card, OODOS has no console screen and the card operations are refused. For a program:

- **Banks 8–B.** While the north bridge's AP8 is set, as OODOS leaves it, bank 8, blocks 32–35, is the card's
  aperture: four 16 KB slots, each showing a 16 KB card bank that its slot register chooses. Slot 0 (block 32)
  always shows card bank 0, the console's; slots 2 and 3 (blocks 34 and 35) are OODOS's, borrowed inside function
  83's calls: both by `DM_VCOPY`, and slot 3 by `DM_MOVE` for a file into video memory (since OODOS 0.22), each put
  back before the call returns; slot 1 (block 33) is the program's, through OOLIB. The aperture's own place is `$E00000` (since OODOS 0.11, B7), where OODOS's console and `DM_VCOPY` reach it. A program that calls function 83's
  `DM_BANK8` (through OOLIB's `GX_BANK8`) has bank 8 as RAM too, until the warm boot sets AP8 again, and reaches
  slot 1 at `$E04000`, WIN1H `$0E` with block 1. Banks 9–B, blocks
  36–47, are ordinary RAM, the running program's as video memory was: in the W1 map, reachable by DMA segments and
  function 83, but not handed out by functions 53–58.
- **Card memory.** Its addresses are 24 bits, `$000000–$1FFFFF`, not physical addresses. OODOS owns
  `$000000–$03FFFF` (the console's palette at `$000000`, its font at `$000400` and its text at `$002000`, what units
  0–12 were, and the rest kept) and Apple II mode's `$1C0000–$1FFFFF`. A program has `$040000–$1BFFFF`, 1.5 MB, card
  banks 16–111, which it allocates through OOLIB ([chapter 8](08-game-services.md#video-memory)); the warm boot takes
  it all back, as it does the blocks. A program may read OODOS's part (a card source of function 83) but never write
  it. `oodos/include/vmem.inc` names the parts.
- **Reaching it.** The CPU reaches the program's card memory through slot 1 in W1, under the W1 contract
  ([above](#the-w1-contract)); in bulk, function 83's card operations (`DM_VWRITE`, `DM_VREAD`, `DM_VFILL`,
  `DM_VCOPY`) go through the card's data port or the borrowed slots, by DMA. A program writes neither `NB_WIN1` nor
  any slot register itself, nor the port's registers (`PADDR`, `PDATA`, `PSTEP`, `PCTL`), which are OODOS's: OOLIB
  writes `NB_WIN1`, `NB_WIN1H` and `SLOT1` alone.
- **What is refused.** While AP8 is set for the program, no physical destination of function 83, and no record
  read through a DMA segment, may touch `$80000–$83FFF` or `$88000–$8FFFF`, the windows of OODOS's slots; after
  `DM_BANK8` bank 8 is the program's RAM and these are allowed. No card destination may leave the program's
  part. The card operations need the DMA controller.

[`oodos/include/vmem.inc`](../../oodos/include/vmem.inc), which `oolib.inc` includes, names card memory's parts
and units and the windows that show it:

| Name | Value | What |
|---|---|---|
| `VM_OODOS` | `$000000` | OODOS's part of card memory starts |
| `VM_PALETTE` | `$000000` | the console's palette, 512 bytes |
| `VM_FONT` | `$000400` | the console's font, 4 KB: 256 characters of 16 bytes |
| `VM_TEXT` | `$002000` | the console's 80 × 30 text, a character and an attribute a cell |
| `VM_CONSOLE_END` | `$003400` | past the console's units 0–12 (the rest to `VM_PROG` is kept for OODOS) |
| `VM_PROG` | `$040000` | the program's part starts, handed out by OOLIB |
| `VM_PROG_END` | `$1C0000` | past the program's part |
| `VM_APPLE` | `$1C0000` | Apple II mode's part starts, never a program's |
| `VM_APPLE_END` | `$200000` | past it: the end of a 2 MB card |
| `VM_PAGE` | 256 | a card page, the unit the card's base registers count in |
| `VM_BANK` | `$4000` | a card bank, 16 KB: what an aperture slot shows |
| `VM_UNIT` | 1,024 | OOLIB's allocation grain: four card pages |
| `VM_PROG_PAGE` | `$0400` | the program's first card page |
| `VM_PROG_PAGES` | 6,144 | the program's card pages |
| `VM_PROG_BANK` | 16 | the program's first card bank (its banks are 16–111) |
| `VM_PROG_BANKS` | 96 | the program's card banks |
| `VM_UNITS` | 1,536 | the program's allocation units: `GX_VALLOC`'s map has a bit each |
| `VM_SLOT` | 1 | the aperture slot OOLIB maps, `SLOT1` |
| `VM_SLOT_BLOCK` | 33 | its window's block while AP8 is set: physical `$84000–$87FFF` |
| `VM_SLOT_CPU` | `$4000` | where W1 shows it to the CPU |
| `VM_APERTURE` | `$80000` | the aperture while AP8 is set: slot n's window at `$80000` + n × `$4000` |
| `VM_APER_E0` | `$E00000` | the aperture's own address (since OODOS 0.11, B7) |
| `VM_SLOT_H` | `$0E` | the WINnH value that reaches it: slot n's window is WINnH `$0E` with block n |
| `VM_SLOT_W1` | 1 | so slot 1's in W1, after `DM_BANK8`, is WIN1H `$0E` (`VM_SLOT_H`) with block 1 (`$E04000`) |

## The lent buffer

Since OODOS 0.22 (interface 21) the transfer framework ([function 83's](07-function-reference.md#bdos-83)
`DM_MOVE`, and [function 82's](07-function-reference.md#bdos-82) loads from a file) moves some data through a
buffer the program lends for the call: a file to the sound card, video memory or another file to a file. OODOS
keeps no buffer of its own and nothing of the program's after the call. The program names it in the call's block,
its physical address ([function 73](07-function-reference.md#bdos-73)) and its size in 512-byte sectors, and it is
checked as a physical destination is:

- 1–8 sectors: 8 (4 KB) takes the SD card's longest reads, one READ of 8 sectors a buffer's worth;
- at an even address, so every DMA piece through it starts on a word on both sides;
- memory a DMA segment may reach ([function 51](07-function-reference.md#bdos-51)), and no aperture window that
  shows OODOS's card memory (above);
- not over an FCB the call reads or writes, whose bytes the call changes as it goes.

A buffer that fails any of these is refused, nothing done. A path that needs no buffer (RAM, a file to RAM or to
video memory, RAM or video to video) never reads it.

The rest of this chapter (allocation, FARCALL, the DMA segment, physical addresses) is unchanged. A program tells
the revisions apart by OOLIB's interface version ([function 80's](07-function-reference.md#bdos-80) `FT_INFO`, 8)
and `DM_INFO`'s A, the card's memory (0 with no video card).

# OODOS's memory: where it goes, and what could move out

*Measured 2026-11-27 from main 341194eb (OODOS 0.18): `make -C oodos/sys sizes` and the link map.*

**Done (2026-11-27, branch feat/subsystems, OODOS 0.19):** the subsystems step, as decided below:
the Disk II's driver in block 30, sound and video in a media block (58), the CCP, its DIAG, the loader and cold
boot in the CCP's block (59), the drivers' own variables with them. Block 61 went from 788 bytes free to 11,358,
block 62's window from 192 to 10,303, SYSBSS from 26 to 166; block 60 has 542, common memory 25. The figures
below are the measurement that led to it; [hw/oodos.md](oodos.md#oodos-019-the-subsystems-step) has the result.

**Decided (the owner, 2026-11-27, "use your recommendations"):** a driver-block mechanism with the Disk II first
(choice 1 below), then sound and video in driver blocks, then the CCP, DIAG and the loader in a block of their own
mapped while no program runs; at the start of the roadmap's phase 2. The Disk II's smart native mode stays a
hardware option; native O:/P: stay.

## Why it is tight

On each call, the stub in common memory switches the CPU's four 16 KB windows to the system's view:

| Window | CPU addresses | The system's view |
|---|---|---|
| W0 | `$0000–$3FFF` | block 31: the system's zero page, stack, variables, buffers |
| W1 | `$4000–$7FFF` | block 60: the BDOS |
| W2 | `$8000–$BFFF` | block 61: the BIOS |
| W3 | `$C800–$F7FF` | block 62: resident code and the CCP (12 KB; `$C000–$C7FF` is I/O) |
| hole | `$F800–$FFFF` | common memory, 2 KB, there whatever W3 holds |

Code can call other code directly only when both are mapped at once, so OODOS's code must fit W1, W2, W3 and the
hole: about 44 KB of addresses, however much RAM the machine has. The layout was set when OODOS was CP/M 3 and its
disks. Since then each phase has added resident code:
- the Disk II and its Apple-disk drives;
- OOLIB's clocks and events;
- the sound device driver;
- video;
- serial buffering;
- the RSX/PRL loader;
- DIAG.

The overflow area for the BDOS (BDOS2) is in block 62, which is full too.

## How full each part is

| Part | Size | Used | Free |
|---|---|---|---|
| System zero page (block 31 `$00–$FF`) | 256 | 240, plus 16 for the program's state during a call | 0 |
| System variables, SYSBSS (block 31 `$0300–$07FF`) | 1,280 | 1,254 | 26 |
| BDOS (block 60) | 16,384 | 16,099 | 285 |
| BIOS (block 61) | 16,384 | 15,596, 100 of them page alignment for Disk II's loops | 788 |
| Resident code and CCP (block 62 `$C800–$F7FF`) | 12,288 | 10,781 code, 1,315 variables | 192 |
| Common memory (`$F800–$FFFF`) | 2,048 | 1,987 | 61 |

**Not tight:**
- **A program's memory:** 48,381 bytes, `$0300–$BFFC`.
- **Physical RAM:** 1 MB.
- **OODOS's data blocks:** blocks 24–30, and block 31 above `$0F00`, have spare pages.

## Where the bytes go

| Part | By source file (bytes) |
|---|---|
| BDOS, block 60 | file functions 4,579 · disks and directories 3,429 · system functions 2,132 · memory functions 1,723 · BDOS core 1,541 · extra functions 1,040 · interrupts and clocks 838 · sound's BDOS side 380 · input 294 · serial 143 |
| BIOS, block 61 | **Disk II 4,278** · BIOS core (SD, M:, drives, track buffers) 4,252 · **sound 3,654** · **video 2,565** · console text 747 |
| Block 62 | **CCP 5,137 + DIAG 527 + 1,010 buffers** · **loader 2,165 + 303 buffers** · input 1,429 · **cold boot 985** · interrupts 264 · serial 172 · common 102 |
| Common memory | stub, far calls, jump table 1,243 · interrupt entries and dispatch 653 · BIOS entries 85 |
| System zero page | BDOS 78 · BIOS 57 · disk 32 · file 25 · cold boot 24 · memory 9 · console 7 · extras 5 · interrupts 3 |
| SYSBSS | BDOS 498 · BIOS 314 · sound 91 · video 78 · interrupts 77 · memory 51 · extras 49 · input 35 · system 25 · Disk II 25 · others 11 |

In bold, about 19 KB of code and 1.3 KB of buffers that could live somewhere else.

## Where code can live: the choices there are

| Place | What it is today | Fits |
|---|---|---|
| **The kernel** (blocks 60–62, the hole) | everything above | what every call or interrupt needs, always mapped |
| **A driver block** | none yet. OOUI already works this way for programs: its code sits in a block of its own, far-called. The interrupt dispatcher reaches block 61 by mapping it into W2 for the call (`CALL61`). | a driver that is called often but not on every path. RAM costs nothing; the price is a window switch a call |
| **A transient** | none in OODOS; CP/M 3 loads its CCP from disk at each warm boot | code that runs only between programs, or once |
| **A library linked into the program** | OOLIB's graphics, music and player code (`oodos/lib`) | work for one program that owns no shared hardware |
| **An RSX** | the TPA's top, below the BDOS entry | intercepting BDOS calls for one program; not drivers |
| **The card's firmware** | the sound card (its own processor, tunes, streams, mixing); the SD card (an RP2350) | work the card can do without the CPU |

**Why the drivers aren't RSXs (TSRs).** An RSX sits at the top of the program's memory, so every driver loaded that
way takes bytes from the program. It is also mapped only while the program's windows are, and it is loaded with
each program. The sound and video drivers serve interrupts as well as calls:
- the sound card's events, including NEED for the stream's next buffer;
- channel 2's end of block;
- the vertical blank's copies and the pointer sprite.

An interrupt can come with any program running, or none, so those handlers must be in system memory the dispatcher
can map. A driver block meets that; an RSX doesn't.

**Why they are OODOS's at all, and not OOLIB's linked library.** OODOS owns the sound card, the DMA channels and
the video card's port (AGENTS.md), so one owner arbitrates them: claims, the frame's copies against a program's
copies, the stream against the console's bell. That is about who drives the hardware, not where the bytes sit. A
driver can be OODOS's and still live in a block of its own.

## The Disk II

**Why its driver is in system memory.**
- The card is a clone of Apple's Disk II controller: a CPLD with Apple's two PROMs and the 2 MHz sequencer, kept
  exact so that Apple II mode runs Apple software unchanged (hw/design.md, "Disk II controller clone"). That card
  only assembles bits into bytes. The 6-and-2 encoding, the address and data fields, the checksums, the interleave
  and the write timing are all software's.
- Apple's own DOS does that work on the Apple, and OODOS's driver does the same in native mode.
- Writing must hold the disk's timing to the cycle: a byte every 224 CPU cycles, in loops that stay inside one page,
  with interrupts and DMA off.
- So the CPU does the work, and the code must be mapped while it runs.

**What its native use is.** O: and P: read and write Apple disks in the drive without moving the image to the SD
card: a copier, or a native utility for DOS 3.3 and ProDOS disks (hw/design.md). The SD card already mounts the
same images as files, so this is a convenience, not a need. Its 4,278 bytes are resident whether or not a Disk II
is fitted.

**The choices:**
1. **A driver block (software only).** The driver moves into a block of its own and is mapped in for each O:/P:
   call. The cost is a window switch per call, nothing next to a disk's 30 KB/s; its loops keep their page
   alignment in the new block. It frees about 4.3 KB of block 61. With no Disk II fitted, nothing is loaded.
2. **A smart native mode on the card (hardware).** The card gains a microcontroller (an RP2350, like the SD
   card's) that does the encoding in native mode and offers sector commands and DMA, much as the SD card does, while
   Apple mode stays the exact clone. The OODOS driver then shrinks to a few hundred bytes. The cost: the card is no
   longer just a CPLD clone, two paths share the drive, and the board has to be designed and checked.
3. **No native Disk II.** O: and P: go away. The drive is for Apple II mode only, and the images go through the SD
   card. This frees the 4.3 KB, the track and directory buffers in blocks 29–30, and two of the BDOS's drive slots.
   It is a removal of a working feature, so it is the owner's call.

## The sound and video drivers

**Sound (3,654 + 380 + 91 bytes).**
- What it does: function 82's 34 operations (checking each one's parameters and building the card's command
  record), the reply wait, the claims, the stream's two buffers sent on NEED, the event area's sound part, the bell
  and the beep, and the boot's parts.
- The card's firmware already does the heavy work (tunes, the mixer, MP3, the store). What is left is the host side
  of a command protocol.
- **Could live in a driver block:** yes. Its handlers are already reached by a W2 borrow (`CALL61`); a driver block
  is the same borrow of another block.
- **Could shrink on the card:** some. More checking could go to the firmware, which already refuses bad records
  (SN_REFUSED), so OODOS could pass more records through as they are.

**Video (2,565 + 78 bytes).**
- What it does: function 83's 13 operations, the frame's four copy slots and the pointer sprite at each vertical
  blank, and the port and aperture rules that keep a program out of OODOS's card memory.
- **Could live in a driver block:** yes, the same way.
- **Could move to the card:** little. On the new bus a card is not a bus master; the CPU card's controller does
  every DMA, so the host has to program each copy.

## Block 62's movable parts

- **The CCP (5,137, DIAG's 527, 1,010 of buffers)** runs only at the prompt, between programs. It could be a
  transient, loaded into the TPA at each warm boot as CP/M 3 does (about 5 ms at today's load speed), or sit in a
  block of its own mapped into W3 while no program runs.
- **The loader (2,165 + 303)** runs only to start a program, so it can go with the CCP.
- **Cold boot (985)** runs once. Its bytes can be given back after boot, as buffer space.

## What could be freed, roughly

| Move | Freed |
|---|---|
| Disk II to a driver block (or off the CPU, choice 2 or 3) | ~4.3 KB in block 61 |
| Sound and video to driver blocks | ~6.2 KB in block 61, ~170 B of SYSBSS |
| The CCP, DIAG and the loader out of resident memory | ~7.8 KB code and ~1.3 KB buffers in block 62 |
| Cold boot's bytes reused after boot | ~1 KB in block 62 |
| North bridge revision 4's stages 1–2 (the owner's A3) | part of the ~1.8 KB of interrupt code, in block 60, block 62 and common |
| DMA revision 3 (A3's stage 3) | built in OODOS 0.21 (with WIDE): block 62's code 57 bytes smaller, block 58's 34, block 61's 4 larger (the cold boot's master enable and DMAGO's piece by parity against the saves gone), 2 bytes of RESBSS freed; the transfer framework then costs about 0.6-1 KB (the spec's estimate; as built in OODOS 0.22 block 62's code 2,961 bytes more, F1's DMAGO in it, and blocks 58 and 61 745 and 188 less: [oodos.md](oodos.md#oodos-022-the-transfer-framework)) |

Zero page doesn't grow this way. The drivers share the system's zero page pointers, and moving code doesn't free
any of them.

## What it costs

- **A window switch per driver call:** tens of cycles. The handlers already pay it today, through `CALL61`.
- **The shared helpers.** `PGET`/`PPUT` and `CALL61` name block 61 directly and must take the driver's block from
  a variable instead. Driver code that calls the BIOS core (DMAGO and its neighbours) needs those helpers mapped
  with it. That cross-calling is the real engineering work, and the reason to move one driver first and measure.
- **The boot and the card image:** OODOS.SYS gains segments for the driver blocks. A missing card loads no driver
  block.
- **Tests:** the handler-cost pins move by the switch's cycles, as records.

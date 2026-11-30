# DIAG and SYSINFO: the OO-1's diagnostics and system information #

Nov 13, 2026 · @Jefferson

**Status: built: the ROM's diagnostics since BIOS 0.14, with `DIAG` at `A>` and SYSINFO, released in OODOS 0.10
(2026-11-14; D3a to D3c). Plan 2, the owner's revision of 2026-11-13: every diagnostic in the ROM. Approved
(2026-11-14, the owner), after review LL1–LL5, with questions P2-1 to P2-7 [decided as recommended](#plan2-questions);
D3a started from this.** [Plan 2](#plan-2) is the plan from here on. D1 (the library and
SYSINFO) is merged and stays as built. D2 (DIAG.COM) was built on `feat/diag-d2` and **doesn't merge**: under
OODOS it grew to 22 KB, half of it OODOS's way round the hardware, and still couldn't reach OODOS's memory, the
console's card memory or a DMA channel of its own; so the owner put all of it in the ROM, where the core owns the
machine, and `DIAG` at `A>` only drops into it. D2's record is kept ([D2: as built](#d2-as-built)), and its code is
the source D3 carries forward.

*Plan 1's status (approved 2026-11-13, the owner, after review round 1):* the owner's decisions of 2026-11-13
(below) and [answers](#the-owners-answers) to questions 1–9 stood, answer 1 amended by the review (CC6), answer 2
replaced by the owner's option A (the prompt), review round 1's findings CC1–CC6 fixed in place. The sections after
plan 2 are plan 1's, kept as the record; each says where plan 2 replaces it.

Every register and ID named here was checked against [`backplane.inc`](../backplane/bios/backplane.inc) and the
emulator's devices (`emulator/components/devices/`), the reference until there is hardware; plan 2's again on
2026-11-13 (main 3562a9e). Where the real hardware's behaviour isn't known, this says so.


## Goals ##

Two system tools that share their code through a linked library:

1. **DIAG**, a diagnostics program in the dead-test style: it finds each card, checks what the card does, and
   tests memory. (Plan 2: it is all in the ROM, and `DIAG` at `A>` drops into it.)
2. **SYSINFO**, which lists what is installed: the cards and their revisions, memory, the clock speed measured,
   the peripherals connected, the firmware's versions.


## The owner's decisions (2026-11-13) ##

**The redesign (2026-11-13, the owner), which replaces the first two decisions below:**

- **The diagnostics live in the ROM only.** D3's core grows into all of them: the no-RAM stages, every memory test
  over all of RAM (OODOS's memory included, since OODOS isn't running) and every card test. It is entered three
  ways: switch 19 up at reset, confirmed by CONT or `Y` within 5 s (as decided); `C812R` at the monitor, with its
  `Y` prompt; and `DIAG` at `A>`, which confirms and then drops into the core, "kind of like how we load Apple2 or
  WozMon", and doesn't come back: the machine boots again afterwards, as it must after Apple II mode.
- **DIAG.COM as built in D2 doesn't merge;** `feat/diag-d2` is kept as the source to carry forward.
- **Safe by default no longer applies:** the ROM owns the machine. Answer 5 stands: the ROM never writes the SD
  card, so the card tests are read-only and `/WRITE` goes.
- **SYSINFO stays under OODOS,** as merged in D1. Answer 1's exception now covers SYSINFO alone, and whatever the
  DIAG launcher needs.
- **Unchanged:** the CONT entry, the flash for the core (block 23, or more blocks), BIOS 0.14, serial ID `$61`.

*Plan 1's decisions, as they were:*

- **Diagnostics run in two places.** *(Replaced by the redesign: all in the ROM.)*
  - **A ROM core in the BIOS**, dead-test style. It runs with no working RAM assumed, so it can find a bad bank
    that would keep OODOS from booting. It reports on the screen, on the serial line and on the front panel's
    lights. It is entered by a `C8xxR` command, and by a front-panel hold at power-on.
  - **`DIAG.COM` under OODOS**, for the deeper card tests: video, sound, SD, USB, serial, RTC, DMA and the north
    bridge.
- **Safe by default.** *(No longer applies: the ROM owns the machine.)* Under OODOS the default tests are
  non-destructive: RAM that OODOS doesn't own, card memory outside the console's, and registers and loopbacks it
  can put back. Destructive tests (all of RAM, writing an SD card) run only from the ROM core, or with an explicit
  option and a confirmation.
- **The shared code is a linked ca65 library,** `oohw.lib`: card discovery by module ID, revision and register
  probes, clock measurement, report formatting. It adds no OODOS or OOLIB interface, so the rule that interfaces only
  grow isn't touched. *(Stands: SYSINFO links it under OODOS, and the ROM builds it into each of its blocks, [plan
  2](#plan2-rom-space).)*


<a id="plan-2"></a>
## Plan 2: every diagnostic in the ROM ##

**Approved (2026-11-14, the owner),** with review LL1–LL5's findings folded in and P2-1 to P2-7 decided as
recommended. This section is the plan from here on;
where it and plan 1's sections after it differ, it wins. What it keeps of plan 1 it names; what it doesn't name is
replaced.

**Kept from plan 1:** the [card discovery](#card-discovery) rule and CC5's double read; the reset's
[prompt](#the-rom-core) (switch 19, CONT or `Y` within 5 s, nothing written before the confirmation); `C812R` and
its `Y` prompt; the core's signature check; stages 0–2 in the no-RAM style; the [memory test
algorithms](#the-memory-tests); the [lights](#the-rom-core); BIOS 0.14; [SYSINFO](#sysinfo) and the library's
OODOS build, as D1 built them.

**Replaced:** [DIAG.COM](#diagcom) and the safe-by-default rules; plan 1's [ROM space](#rom-space) (one block, 23);
its stages 7–12; its [interfaces](#the-interfaces-it-touches) (now the launcher's too); its [D3](#d3-the-rom-core-and-bios-014),
split into D3a–D3c below; answer 7 (`WOZMON`, then `C812R`), replaced by `DIAG` at `A>`.


<a id="plan2-stages"></a>
### Stages and order ###

One program, entered as plan 1's core was, from the no-RAM stages out to every card. Each stage needs only what the
ones before it proved; a stage whose card isn't there says `SKIP` and the run goes on.

| Stage | Flash block | What | Needs | No RAM? |
|---|---|---|---|---|
| 0 | 23 | SEI, CLD; every card made quiet by macros, as the BIOS's QUIET does it (every DMA channel aborted and STATUS cleared; the SD card's command abandoned and SD_IEN off; USB_IEN, VIDEO_IEN, SOUND_IEN and CONSOLE_IEN off; the 6510 stopped and the SIDs silent; on sound revision 2 the stream flushed and the ES5503 frozen; the VIA's IER off; the clock's TIE off); W3 on flash block 31 and VEC on block 23; the lights on, DISPLAY `$00` (stage 0); the 6551 at 19,200 baud; the screen, if the video card is `$92` (plan 1's stage 0) | the CPU, the north bridge, the flash | yes |
| 1 | 23 | the flash's sums: blocks 21–31 (plan 1's stage 1, two more blocks) | stage 0 | yes |
| 2 | 23 | zero page and stack (plan 1's stage 2) | stage 0 | yes |
| 3 | 23 | the CPU (CC1's XBA test: a W65C02S, not a 65C816); the data lines, walking 1s and 0s at each RAM module's first block (0, 16, 36, 48) | stage 2 | |
| 4 | 23 | the address lines and the blocks: every RAM block tagged, then all read back | stage 3 | |
| 5 | 23 | address in address over every RAM block | stage 4 | |
| 6 | 23 | the march, background `$00` (full: four) | stage 5 | |
| 7 | 22 | the north bridge and the clock | stage 6 | |
| 8 | 22 | DMA, every channel driven directly | stage 6 | |
| 9 | 22 | the video card | stages 6, 8 | |
| 10 | 22 | the sound card, revision 3, by its command records (*the 6510 program loaded by the core until 2026-11-24*) | stages 6, 7, 8 | |
| 11 | 21 | storage, read-only: the SD card; the Disk II by its ID alone | stages 6, 8 | |
| 12 | 21 | USB and the game port; the serial card and the VIA; the front panel | stage 7 | |
| 13 | 21 | the interactive tests (switch 16 at the switch-19 and `C812R` entries, `DIAG [ASK]` from `A>`): `SKIP` otherwise | stages 9, 10, 12 | |
| 14 | 21 | the summary; the loop, or the end | | |

**Every RAM block** means all 60 with video revision 2 (bank 8, blocks 32–35, is the card's aperture and is tested
as card memory in stage 9), 64 with revision 1. *Since B7 (2026-11-17, BIOS 0.17, proposed):* on a revision 2 north
bridge (ID `$D2`) the run clears MAP's AP8 first, so bank 8 is RAM and every RAM block is all 64, whatever video card
is fitted ([below](#b7-dg_aper-and-the-64-blocks)). Entered from `A>`, that includes all of OODOS's: block 31 (its zero
page, stack and SCB), 48–55 (M:, which every start empties anyway), 60–63 (the BDOS, its BIOS, the resident code
and the ROM's RAM copy). Nothing in RAM is kept; the boot afterwards copies the BIOS into block 63 again and OODOS
loads afresh from the card.

**What the core never does:** write `NB_MODE` (APPLE is undone only by a hard reset), touch the Disk II's switches
(they move its stepper and motor), write the SD card (answer 5), or write through a flash window. Plan 1's stage 10
wrote through one to see that nothing changed; a write that reaches the SST39SF040 is a step of one of its command
sequences, so the core sends none. Its read-only check is a write through an `NB_RO` window onto RAM (stage 7).


<a id="plan2-rom-space"></a>
### The flash: blocks 21–23 ###

The flash now (BIOS 0.13, unchanged since plan 1 measured it at 8877ba7): blocks 0–23 erased (384 KB); 24–28 the
splash's wave image; 29 the video demo; 30 the font; 31 the BIOS, with 7,632 bytes free.

**Decided (2026-11-14, the owner, [P2-3](#plan2-questions)): the diagnostics take blocks 21, 22 and 23; 0–20 stay erased
(336 KB).** The BIOS's blocks (24–31) and its jump table stay where they are. `bios.cfg`'s `PAD` becomes
`$0000–$53FFF` (21 blocks), followed by three areas, `DIAG21`, `DIAG22` and `DIAG23`, each at `$8000`, `$4000`
long, so `bios.rom` stays 512 KB with nothing else moved. *Since B5 (2026-11-16, [design.md](design.md#b5-as-built)):*
blocks 0–5 are the Apple IIe images and their character sets, written only by the BIOS's flash update; 6–20 stay
erased, and the diagnostics' blocks are unchanged.

**Sizes,** estimated from D2's map (DIAG.COM's own code 12,120 bytes and its text 6,170; the library's modules
2.4 KB; the 6510 program 799 bytes), plan 1's core, and what changes in the ROM (no claims, event queue, W1
contract or ^C; direct DMA, sound and screen instead):

| Block | Holds | Estimate |
|---|---|---|
| 23 | the header and gate (below); the reset's prompt 0.3 KB; stages 0–2 by macros 1.45 KB, stage 0's quiet included; the console (screen, serial, lights, keys, the form) 1.2 KB; stages 3–6 and the window mapping 1.5 KB; the library's memory and report modules 1.6 KB; text 0.8 KB; the sums 64 bytes; the end and Break 0.2 KB | about 7.1 KB |
| 22 | the header and gate; the console 1.2 KB; the library's report, memory, port, clock and RTC modules 2.0 KB; the north bridge and clock 1.2 KB, DMA 1.6 KB, video 1.35 KB, sound 1.45 KB; text 2.1 KB; the 6510 program 0.8 KB | about 11.7 KB |
| 21 | the header and gate; the console 1.2 KB; the library's report, probe, names and IDENTIFY modules 1.6 KB; SD 0.9 KB, USB 0.8 KB, serial 0.45 KB, panel 0.6 KB, the interactive tests' prompts 0.5 KB, the summary and the end 0.4 KB; text 1.4 KB | about 7.9 KB |
| 31 | the BIOS's part: P3's breakpoint cleared (LL1, about 25 bytes), the reset's switch and signature checks, `C812R`'s prompt, `$C815`'s check of its token, the way back to the monitor | about 0.22 KB more |

About 27 KB in 48 KB, 21 KB to grow in. **Why three blocks, not two:** each block carries its own console and
report routines (below), so blocks 21 and 22 in one would be about 17 KB, over the 16 KB a block holds.

**How code in three blocks runs: in W2, one block at a time, through a gate.** All three are seen at
`$8000–$BFFF` through W2, as plan 1's block 23 was: W0 is the core's zero page and stack, W1 the block under test,
W3 the BIOS's flash block. Only one is mapped at a time, so code can't call into another block: switching W2 takes
the caller out from under itself. So every block starts with the same header:

| Address | Bytes | What |
|---|---|---|
| `$8000` | 8 | `OOHWDIAG`, the signature the BIOS and the hand-offs check |
| `$8008` | 1 | the block's place: 0 for block 23, 1 for 22, 2 for 21 |
| `$8009` | 1 | the build's version, the same in all three, so a flash written in parts is seen |
| `$800A` | 6 | **the gate:** `STA NB_WIN2`, then `JMP ($8010,X)` |
| `$8010` | 16 | this block's entries, eight words |
| `$8020` | 5 | **the Break stub:** `LDA #$D7` (flash block 23, read-only), `STA NB_WIN2`; block 23 goes on at `$8025` to its handler |

The gate's bytes are the same in every block, so after its `STA NB_WIN2` the next fetch, the `JMP ($8010,X)`,
comes from the block just mapped and takes that block's entry X (the W65C02S's `JMP (abs,X)`). It needs no RAM.
A hand-off is `LDA #NB_ROM | NB_RO | 22` (`$D6`), `LDX #entry`, `JMP $800A`. Before it the caller reads the next block's
signature and version through W1, so a flash with that block erased, or from another build, is said (`STAGES 7-10:
NOT IN THE FLASH`) and passed over, never jumped into. The BIOS enters block 23 the same way from block 31 (it runs
in W3, so it needs no gate: it maps W2 and jumps through `$8010,X`).

The stages hand on in order: block 23 runs 0–6 and hands to 22; 22 runs 7–10 and hands to 21; 21 runs 11–14 and,
for the loop, hands back to 23's stage 3. No block calls another's code. What the run keeps (the switches and the
options, the pass, each stage's result and counts, the first failure for the lights, the chosen W0 block) is at
fixed addresses in the core's zero page, named by one include, `diag.inc`, which all three blocks assemble with.

**Break (NMI) and BRK.** VEC stays on block 23 while the core runs, so a vector is read from block 23's end
whichever block W2 holds. Its NMI and IRQ vectors are `$8020`, the Break stub, which is the same in every block:
it maps block 23 into W2, and block 23 goes on at `$8025` to plan 1's handler: `BREAK` on the screen and the
serial line, then the end as a key would (below). It doesn't RTI: the stack may be the one thing that is bad.

**One link, the library in each block.** `bios.rom` stays one ld65 link, so the core names the BIOS's labels
(`BOOT`, `MONBOOT`, below) and the BIOS the core's. Each block's unit (`diag23.s`, `diag22.s`, `diag21.s`) includes
the library's sources it needs, built with `-D OOHW_ROM`, which turns their `.export`s off: so each block has its
own copy under its own names, and ld65 never sees a name twice. The library's state that must cross a hand-off
(`HW_TALLY`, the failure) is at `diag.inc`'s fixed addresses under `OOHW_ROM`, not in a BSS of its own. The copies
cost about 3 KB of flash and nothing else. *Considered and not chosen:* one copy in block 23, called from the
others by a far call that maps W2 and back (it needs RAM, and every string a caller passes is in the caller's
block, out of sight once W2 changes, so each would be copied to RAM first); and the card tests copied into RAM and
run there (W0 and W1 are the tests' own).

**The sums:** `romsum.py`'s table, at block 23's end (before the vectors), covers blocks 21–31; stage 1 sums
176 KB, about 0.2 s.


<a id="plan2-card-tests"></a>
### The card tests, as ROM tests ###

D2's tests ([the table](#diagcom), [as built](#d2-as-built)), with what changes now that nothing belongs to OODOS.
Each card is found by [`HW_PROBE`'s rule](#card-discovery); a card that isn't there makes its stage `SKIP`. The
names are D2's where the test is the same.

**Stage 7, the north bridge and the clock.** Interrupts are off for the whole run, so every measurement polls. *Since
BIOS 0.26 (the 8.18 MHz switch, 2026-11-28) the clock is checked against `HZ` (backplane.inc, 8,181,818), the
frame against `FRAME`, (HZ × 84 + 2517) / 5035 (136,499), and every wait the stages count in cycles is derived from
`HZ` (MSFW 819 passes, RNGW 218, the sound card's 13 and 32 units, `DG_1S`, `DG_9S`, `DG_30S`, the prompt's 43
wraps); the figures below are 7.16 MHz's, as they were measured.*

| Test | Plan 2 | From D2 |
|---|---|---|
| NB1 | ID `$Dx`; STATUS bits 4–7 equal the ID's revision | as D2 |
| NB2 | the window bits: stage 4 has tagged every block through W1; here W0's bits too, a tagged block mapped into W0 for a few instructions with no stack used, then W0 put back | D2's through `GX_BLOCK` |
| NB3 | IRQL and IRQH: with every card quiet, every bit 1; then a line that works: channel 3's terminal count with MODE's IRQ bit pulls IRQH bit 0 to 0, and clearing STATUS lets it go | D2 only read the lines |
| NB4 | the RTC: BUSY clears within 1 ms; SEC steps by one a second; LOST clear (a warning: the time must be set) | as D2 |
| NB5 | the CPU clock against the DS3231: PHI2 cycles between two changes of `NB_SEC`, by VIA timer 1, free-running (the core's own now), and its wraps | D2 used timer 2 under OODOS's tick |
| NB6 | the CPU clock against the video frame: cycles over 60 frames, STATUS's vertical blank polled | D2 counted OODOS's frame interrupts, which other interrupts could hold off |
| NB7 | WAIT0–3 and VEC written and read back, then put back (WAIT3 read first: [the options](#plan2-launcher) from `A>`) | plan 1's stage 10 |
| NB8 | a write through an `NB_RO` window onto a tested RAM block leaves it as it was | plan 1's stage 10, less the flash write |

NB4's three seconds and NB5's measurement share their changes of `NB_SEC`, about 3 s in all. How polling SEC meets
the bridge's own I²C reads on real hardware is still unknown (plan 1's stage 11).

**Stage 8, DMA,** driven directly: every channel is the core's, with no function 82 or 83 between.

| Test | Plan 2 | From D2 |
|---|---|---|
| D1 | ID `$81`; each channel's ADDR, COUNT, MODE and DEST written with two patterns and read back; CONTROL's burst bits. *B2: ID `$82`, each channel through SELECT 0–7, CARD among them ([B2](#b2-dma-revision-2)). BIOS 0.24: ID `$83`, each channel's block, then the blocks apart ([the ROM BIOS 0.24](#the-rom-bios-024-dma-revision-3))* | D2 read the ID alone |
| D2 | channel 3, memory to memory with HOLD: every RAM block filled with a pattern but W0's first 512 bytes, the CPU checks it (960 KB, about 1.9 s) | D2 filled 2 KB |
| D3 | channel 3: a copy between two blocks, up, and down with MODE's DEC bit (bit 4; `backplane.inc` gains `DMA_DEC`). *B4: a word pass for D8–D15, a WIDE copy of one parity checked by the CPU, is a later item with a later BIOS, 0.17 or after (0.16 is B5's) ([B4](#b4-16-bit-transfers))* | as D2, and down too |
| D4 | D2's fill of 2 KB timed by VIA timer 2: 2 cycles a byte | as D2, less the call's cost |
| D5 | STATUS's terminal count; ABORT part way through a copy, COUNT reads what was left | plan 1's stage 7 |

D2's D5 (the SD card's DMA), D6 (the video port's) and D7 (the sound card's) move to their cards' stages, after
those cards' own memory is tested.

**Stage 9, the video card** (revision 2; revision 1 is listed and skipped, as BIOS 0.13 doesn't drive it). All of
card memory is the core's, the console's and Apple II mode's parts too; the screen is drawn again at the end.

| Test | Plan 2 | From D2 |
|---|---|---|
| V1 | ID `$92`; MEMSIZE reported (32 on a 2 MB card) | D2 asked at least 28 |
| V2 | every register that reads back as written ([video-rev2.md](video-rev2.md)'s map), with layer 1 off, in one vertical blank, then put back | D2 only those a program may write |
| V3 | the beam: LINE goes 0–524, a vertical blank every 119,437 cycles ± 0.1% | as D2, polled |
| V4 | card memory, all of it to MEMSIZE: block 32 (slot 0) in W1, SLOT0 stepped over each 16 KB card bank, address in address (full: the march); 2 MB in about 9.7 s (32 s) | D2: the program's 1.5 MB through slot 1 |
| V5 | a card address past MEMSIZE reads `$FF` and drops a write | D2 left it to the ROM |
| V6 | the port against the aperture: 64 KB written through PDATA read through the aperture, and the reverse, with PSTEP 1 and stepping down (`VIDEO_PCTL_DOWN`) | D2's V4 |
| V7 | channel 1: 4 KB into card memory through the port (PCTL's DRQ) and back (PCTL's FROM) into a tested RAM block; the aperture agrees | D2's D6 |
| V8 (interactive) | the test card on layer 1 (colour bars, a grid): Y or N | D2's V6 |

**Stage 10, the sound card** (revision 3, the card as a device, since BIOS 0.21; rewritten 2026-11-24 by the sound
device's build, unit S19). No claim: the card is the core's. The stage drives the card only by its command records
(`diagsnd.inc`): a record into CMD once STATUS's CMDRDY says there is room, its REPLY read back from EVT, any other
event met on the way read and dropped, every wait timed by the VIA's timer 2, with interrupts off throughout. The
card is reset first (CTRL's RESET), and at the end its store is emptied (FREEALL) and it is reset again, so the boot
finds it as a power-on leaves it but for its clock. A card of another revision is `NOT KNOWN TO THIS BUILD`.

| Test | Plan 2, as built for revision 3 | Fails when |
|---|---|---|
| S1 | ID `$A3`, then STATUS's READY within 250 ms | READY doesn't come: `NOT READY WITHIN 250 MS`, and S2-S6 `SKIP` |
| S2 | IDENTIFY: the card type `$A3`, and MEMSIZE, FEATURES and the firmware's version as the card's registers say; the line shows the firmware, MEMSIZE and FEATURES | no reply in 100 ms; a refusal (its error); another card type; a reply that disagrees with MEMSIZE, FEATURES or FWVER |
| S3 | SELFTEST of the store, wave RAM, the SIDs and the codec's loop (bits 0-3) | a part fails: each one named on the line after (`THE STORE`, `WAVE RAM`, `THE SIDS`, `THE CODEC'S LOOP`) |
| S4 | channel 2: 4 KB of a pattern from W0 into DATA (a sample's load into slot 0, CTRL's DRQ on), then CHECKSUM: the card's CRC-32 of what came against the host's of what was sent (the common CRC-32) | no DMA controller: `SKIP`; the channel never reaching its terminal count; a load that never ends (a byte lost on the way: closed by XFERABORT, and the bytes that came said); the CRCs differing (both shown) |
| S5 | the event path: with IEN's EVT on, a NOP's REPLY pulls the card's line (IRQH bit 2 low); once it is read, the line lets go; IEN 0 after | no reply; IRQH bit 2 high with an event waiting; low with the events read |
| S6 | a short raw PCM stream: 4 KB of silence at 8,000 Hz, 8 bits mono: playing once its 100 ms are buffered, its frames played counting 8,000 a second within 0.5% over 1,835,008 cycles of timer 2 (2,051 frames), then ended once STREAM_END's data has played out | not playing; the frames off the rate; not ended |
| S10 (interactive) | the card's own sounds by command: a music block's one note on a SID voice (the A at 440 Hz, a triangle, half a second), then a sample effect on the ES5503 (a 256-byte square wave, looped, 220 Hz, half a second); the sample slot freed after: Y or N | the card not taking its records: `THE CARD DIDN'T TAKE ITS RECORDS`; an N |

*Revision 3's stage replaces revision 2's (2026-11-24):* the host's walks of the card's 64 KB RAM and of wave RAM, the
6510 program `card6510.s` (its start byte, the mailbox echo, the sum, the SIDs' OSC3 and ENV3) and revision 2's
registers went with the card's register model; the card tests its own memories (S3) and DMA is checked by the card's
CRC (S4). `/FULL` adds nothing to stage 10. Revision 1 and 2 cards are no longer driven ([sound-rev2.md](sound-rev2.md)
has revision 2's record).

**Stage 11, storage, read-only** (answer 5: nothing is written to the SD card).

| Test | Plan 2 | From D2 |
|---|---|---|
| SD1 | ID `$71`; STATUS's PRESENT and READY | as D2 |
| SD2 | `IDENTIFY`: the type 1–3, the size not 0, the FAT flag | as D2 (`HW_SD_ID`) |
| SD3 | LBA 0 of unit 0, the card itself, read by the CPU through DATA and again by channel 0 into a tested block: the two agree | D2's D5 read DIAG.COM's records two ways |
| SD4 | read speed: 64 KB from unit 0 by channel 0, timed: `INFO`, KB a second. *B4: SD3 and SD4 stay bytes, as the card's DATA does; a word reading beside SD4's, if the card comes to take words, is a later item with a later BIOS, 0.17 or after ([B4](#b4-16-bit-transfers))* | D2's SD3 through `DM_LOAD` |
| DK1 | the Disk II: ID `$C1`, and nothing else | as D2 |

D2's SD4 (`/WRITE`, a file on A: written, read back and erased) goes with DIAG.COM.

**Stage 12, USB, serial and the panel.**

| Test | Plan 2 | From D2 |
|---|---|---|
| U1 | ID `$B1`; DEVICES: `INFO` | as D2 |
| U2 | the paddles settle: PTRIG, then PADDLE0–3 read twice, 20 ms apart | D2 read OODOS's event area |
| SR1 | the serial card's ID `$61`; no card: `SKIP` (BIOS 0.25: the TL16C552A modelled, the stand-in gone) | as D2 |
| SR2 | the VIA's timers: timer 2 across a 1,000-cycle loop less across none; timer 1 likewise | D2 timer 2 only |
| SR4 | COM2 in its internal loopback at 115,200, 256 bytes, then COM2 put back; COM1 is the console's line (built, BIOS 0.25) | as D2 |
| P1 | ID `$E1`; the switches and HALT/ENABLE shown: `INFO` | as D2 |
| P2 | a walking bit on DISPLAY, 0.2 s a step: `INFO` (interactive: Y or N) | as D2; nothing to put back but the stage's own code |

**Stage 13, the interactive tests,** only with switch 16 up (at the switch-19 and `C812R` entries) or `DIAG [ASK]`
(from `A>`): V8 and S10 above; U3, a key on the USB
keyboard (USB_KEY polled); U4, the mouse moved and each button pressed (MBTN, MX and MY), and each paddle button
(USB_GAME); U5, the speaker toggled at 1 kHz by the CPU through USB_SPKR (there is no `SN_BEEP`): Y or N; SR3, each
joystick direction and fire on both ports (the VIA's ports A and B, their DDRs left as inputs); and P3, the
breakpoint, as D2 built it (armed, then RETURN, then the read that halts until CONT; STATUS's HIT, LADDR and LDATA
checked; BPCTRL 0 and HIT cleared). In the ROM, CC3's ^C can't happen; Break goes to the core's handler, which puts
BPCTRL back as every way out does. A reset during P3 keeps BPADDR and BPCTRL
([chapter 12](../docs/oo1-technical-reference/12-front-panel.md#reset)), and the next program to read that address
would halt. **So the BIOS's RESET turns off P3's breakpoint, and only P3's** (review LL1, the owner's option B,
2026-11-14): when `CONSOLE_ID` reads `$E1` (the switch check's double read, CC5) and BPADDR (R/W, kept through
/RESET) holds P3's address, `$BD1A5`, it writes BPCTRL 0, first thing, before anything touches RAM. Any other
breakpoint is left armed, so chapter 12's "a breakpoint set before START catches an address in the boot" still
holds, and the panel loses nothing (an earlier form of LL1 cleared every breakpoint at reset, which would have
taken that away; option B doesn't). It costs about 25 bytes in block 31 (three compares of BPADDR's bytes with
immediates and the `STZ`), part of D3a's BIOS changes.

**P3's address: physical `$BD1A5`,** RAM block 47 (`$BC000–$BFFFF`, RAM C's last block, in bank B) at offset
`$11A5`. A user setting a breakpoint is likely to pick a round address, an entry point, or something in the BIOS,
OODOS or a program's TPA as the CPU sees it (blocks 0–2, 31, 60–63); this is none of those. Bank B is a program's
under OODOS's interface 8 (functions 53–58 and the banked TPA), and neither the BIOS's boot nor OODOS's cold boot
is expected to reach it, by the CPU or by DMA (the BIOS's scroll buffer is `$FC000–$FC7FF`); that isn't checked yet,
and D3b checks it with the emulator's bus trace of a boot to `A>`. Since RESET clears it anyway, a boot that did
read it would only lose the guarantee that P3's address is otherwise idle, not halt. P3 arms it only if stage 6 passed block 47, and says `SKIP`
otherwise. **The limitation, documented in chapter 12 and chapter 15:** a user's own breakpoint at `$BD1A5` is turned
off at every reset with the console card fitted; at any other address it is kept, as now.


<a id="plan2-memory"></a>
### Memory tests: all of RAM ###

The algorithms are plan 1's ([The memory tests](#the-memory-tests)): walking 1s and 0s, the address tags, address
in address (about 33 cycles a byte for both passes), March C− (about 109 cycles a byte a background), and the DMA
fill. What plan 2 changes is the range: all of it, from every entry.

| Module | Blocks | Physical | Size |
|---|---|---|---|
| RAM A | 0–15 | `$00000–$3FFFF` | 256 KB |
| RAM B | 16–31 | `$40000–$7FFFF` | 256 KB |
| RAM C | 36–47 (32–35 are bank 8, the video card's aperture, with revision 2 while AP8 is set; RAM C's since B7 with it clear) | `$90000–$BFFFF` | 192 KB |
| RAM D | 48–63 | `$C0000–$FFFFF` | 256 KB |

960 KB with video revision 2 while AP8 is set; 1,024 KB with revision 1, or since B7 with AP8 clear (bank 8 is then
RAM C's). Block 63's first 2 KB, under the I/O
hole when the CPU reaches the block through W3, is plain RAM through W1. W0's block is tested through W1 too, its
first 512 bytes last, from another block that passed (plan 1's rule). A module that isn't there fails all its blocks
alike and is named once ("RAM B (blocks 16–31): not answering").

**Time on the real 7.16 MHz** (7,159,090 cycles a second; counted from the instructions, so estimates; the cards'
wait states on real hardware aren't known, except the aperture's, which has none):

| What | Size | Address in address | March, 1 background | 4 backgrounds |
|---|---|---|---|---|
| a zero page and stack candidate (stage 2) | 512 B | | 8 ms (`$00`, `$55`) | |
| the flash's sums (stage 1) | 176 KB | about 0.2 s | | |
| all RAM, video revision 2 | 960 KB | 4.5 s | 15.0 s | 60 s |
| all RAM, revision 1 | 1,024 KB | 4.8 s | 16.0 s | 64 s |
| DMA fill and check of every RAM block (D2) | 960 KB | 1.9 s | | |
| video card memory (V4) | 2,048 KB | 9.7 s | 32 s | |
| the sound card's RAM through RAMDATA (S2) | 64 KB | 0.3 s | 1.0 s | |
| wave RAM through DOCDATA (S8) | 128 KB | 0.6 s | 2.0 s | |

**A quick run was planned at about 40 s:** the memory 19.5 s, DMA 2 s, video 10 s, sound 2 s, the clock 3 s, the
panel's lights 1.6 s, the rest under a second each (the SD card's read speed on real hardware isn't known). **A full
run (switch 18, or `DIAG [FULL]` from `A>`) under 2 minutes:** the march with four backgrounds adding 45 s, the march
on card memory 22 s, on the sound card's RAM and wave RAM 2 s. **As built (D3b-2, accepted 2026-11-14; corrected in
D3c): a quick run is 56.5 s on the emulator, a full run 165.9 s,** from CONT to the keys' line: stages 1–6 about
28 s (the serial line's pace and stage 6's own test of W0's first 512 bytes included), NB5's and NB6's three windows
each about 7 s together, V4's 2 MB about 10 s, P2 1.6 s ([D3b: as built](#d3b-as-built)). With DMA revision 2 (B2)
the quick run measured 56.5 s again and the full run 165.6 s ([B2](#b2-dma-revision-2)). The loop (switch 17, at the switch-19 and `C812R` entries only) repeats from stage 3 at the same
cost a pass. `test_bios_diag` reports the emulator's time for a quick run against this table.


<a id="plan2-output"></a>
### Output, the end, and the way back ###

**The screen** is plan 1's fixed form, a line a stage, filled in as each ends, with the first failure's detail
under its stage; **the serial line** (19,200 baud, 8-N-1, as the BIOS sets it) gets the same stage lines and,
under each, a line a test in D2's style (name, dots, `PASS`, `FAIL`, `SKIP` with its reason, `INFO`), so a terminal
has the whole report. With no video card it is serial only; with no console card there are no lights.

```
OO-1 ROM DIAGNOSTICS 0.1          BIOS 0.14         PASS 1         QUICK
 1  FLASH BLOCKS 21-31 ..................................... PASS
 2  ZERO PAGE AND STACK: BLOCK 0 ........................... PASS
 3  CPU W65C02S; DATA LINES, RAM A B C D ................... PASS
 4  ADDRESS LINES, 60 BLOCKS ............................... PASS
 5  ADDRESS IN ADDRESS, 960 KB ............................. PASS
 6  MARCH, 960 KB, BACKGROUND 00 ........................... FAIL
      BLOCK 41 +0123 (A4123): READ 08, WROTE 00, BIT 3
 7  NORTH BRIDGE; CLOCK 7159090 HZ ......................... PASS
 8  DMA, 4 CHANNELS ........................................ PASS
 9  VIDEO $92, 2048 KB ..................................... PASS
10  SOUND CARD ............................................ PASS
11  SD $71 (READ ONLY), DISK II $C1 ........................ PASS
12  USB $B1, SERIAL (NO ID), PANEL $E1 ..................... PASS
13  INTERACTIVE: SWITCH 16 OR DIAG [ASK] ..................... SKIP
RESULT: 1 FAILED                                        LIGHTS C1
CONT OR RETURN: BOOT        EXAM OR ESC: MONITOR
```

**The lights** (DISPLAY, with CTRL's bit 3 set; plan 1's codes, the stages renumbered):

| Lights | Meaning |
|---|---|
| `$A5` | the reset's prompt, waiting for CONT or `Y` (at most 6 s) |
| `$00`–`$0E` | stage n running |
| `$FF`, steady | the end: everything passed |
| `$C0` + n, steady | the end: n stages failed |
| `$80` + n, then the block, then the bits wrong, 0.5 s each, round again | stage n failed so that the core can't go on: stage 1's block 23 (its own code), or stage 2 with no block left for a zero page and stack. It stays so until a reset |

**The summary** is the `RESULT` line: the stages failed, the tests passed, failed, skipped and measured (D2's
count), and the pass with the loop.

**How the run ends.** With switch 17 down, the core waits for a key: on the serial line or the USB keyboard, or on
the panel CONT or EXAM (latched in KEYS while the CPU runs, as the prompt's CONT is; ignored at LOCK). Then it puts
back what it changed to the values /RESET leaves (plan 1's list: SLOT0–3 0–3, PSTEP 1, PCTL 0; DMA CONTROL `$70`;
the sound card's CTRL with RUN off; the VIA (review LL4): ACR 0, timer 1 stopped (a one-shot that has run out,
with ACR 0), IFR cleared and IER off, so the timers NB5, S9 and SR2 ran leave nothing behind; WAIT0–3 0, which also
clears the options; BPCTRL 0 if P3 armed it; DISPLAY 0 and CTRL 0; W0–W2 on blocks 0–2; VEC on flash block 31),
and:

- **CONT, RETURN or any other key: the boot,** at the BIOS's `BOOT`, just past the reset's switch check: the BIOS
  copied into block 63, the splash, then the SD card's `/BOOT.BIN`, which on the OODOS card is OODOS. So from `A>`
  the machine comes back to `A>` as after a power-on, and a key during the splash is the monitor, as always.
- **EXAM or Esc: the monitor,** at a new label, `MONBOOT`, after the BIOS's copy into block 63 and the greeting,
  with no splash and no SD boot (decided, [P2-5](#plan2-questions)). The copy is needed: all of RAM was rewritten,
  block 63 included, and the monitor, Break and OODOS's way back to the ROM all run from that copy.

Switch 17 loops without a key or a confirmation, counting passes; a key ends the loop after the pass under way.
After a fatal failure it never ends. With switch 19 still up the next hard reset shows the prompt again, and passes
on to the boot after 5 s.


<a id="plan2-launcher"></a>
### The DIAG launcher at `A>` ###

**How WOZMON and APPLE2 are built today** (checked: `oodos/sys/ccp.s`, `bdos.s`, `common.s`): both are CCP
built-ins (the `BINAMES` table), and both call function 75, `O_ROM`, with A = 0 or 1. Function 75 writes the
changed buffers back (`CHANGED`, `FLUSHD`, as function 48), then leaves: A = 0 through `NMI`'s tramp (the Disk II's
write mode and motor off, the DMA controller's master enable put back if a Disk II write had it off, W0 on the
system block, then W3 and VEC on block 63 and the ROM's Break); A = 1 through `ROMAPPLE` (SEI, `CLKOFF`, W0–W2 on
blocks 0–2, S `$FF`, then a tramp that puts W3 and VEC on block 63 and jumps to `$C806`). For A = 1 it first checks
the cartridge through W2 (on flash block 32) and returns A = `$FF` with X = `$FD`, `$FE` or `$FF` if something is
missing, and OODOS goes on.

**The options:**

- **(a) A small `DIAG.COM`** (about 0.5 KB): it asks `Y`, writes the buffers back with function 48, then does the
  leaving itself: SEI, the cards' interrupt enables and the VIA's IER off, W0–W2 on blocks 0–2, and a tramp that
  puts W3 and VEC on block 63 and jumps to `$C815`. **No OODOS change.** But it writes W3, VEC, the VIA's IER and the
  cards' enables from a program, all of which AGENTS.md keeps for OODOS, so answer 1's exception must grow to cover
  them; it repeats what `NMI` and `ROMAPPLE` know of OODOS's own state (the Disk II's write flag, the DMA master),
  or leaves it to the core; it can't see whether the flash holds the core without writing a window (W2 onto block
  23), so it would trust function 77's ROM version (0.14 or later), which a flash with only block 31 rewritten
  would get wrong; and it is a file the card must have. (WOZMON's own way out can't be reused: function 75 with
  A = 0 doesn't return.)
- **(b) A CCP built-in, `DIAG`,** like WOZMON and APPLE2, which is how those are built. It needs (c) underneath, or
  the CCP doing 75's work itself.
- **(c) Function 75 with A = 2,** the diagnostics: as A = 1 does for the IIe ROM, OODOS first looks for the core
  (block 23's signature and its entry table's version, through W2, put back on `BIOS_BLOCK` after) and returns
  A = `$FF`, X = `$FC` if it isn't there, and OODOS goes on; otherwise it writes the buffers back and leaves as
  `ROMAPPLE` does, its tramp jumping to `$C815` with A = `$A5` and Y = `$5A` (the token) and X the options. **An OODOS change.**

**Decided (2026-11-14, the owner, [P2-1](#plan2-questions)): (b) on (c), the built-in `DIAG` calling function
75 with A = 2, OODOS interface 10.** It is the owner's "like Apple2 or WozMon" exactly; OODOS leaves the machine itself, as it already does two
ways; no program writes a window, a vector or an interrupt enable, so answer 1's exception narrows to SYSINFO alone
(the owner's decision); and it is in OODOS.SYS, on every card, with no file. *Alternative:* (a), with no OODOS
change, at the cost above.

**What (b) on (c) costs:**

- **OODOS:** in the BDOS, function 75's A = 2 (the signature check reuses A = 1's look through W2; `ROMAPPLE`'s
  tramp takes its target and A and X instead of a fixed `$C806`), about 60 bytes; in the CCP, the built-in (its
  name, the prompt, the tail's words, three messages), about 150. **It is an interface addition:** a new value of
  A for an existing function, so OOLIB's interface version, which marks OODOS's own additions too (EE3), goes from
  9 to 10, and 75's entry in the Programmer's Guide gets the value with a Since line naming interface 10 (EE1). An
  OODOS before 10 answers 75 with A = 2 as any other A: A = X = `$FF`, and goes on, so a program can tell.
- **The cards** are made again (OODOS.SYS changes), and test_oodos_utils_rom gains DIAG's cases.
- **The User's Guide:** `DIAG` in chapter 4, with WOZMON and APPLE2.

**The built-in.** `DIAG`, `DIAG [FULL]`, `DIAG [ASK]`, `DIAG [FULL,ASK]` (the utilities' option form, chapter 4).
From `A>` the options are only what is typed (review LL3): the panel's switches 16, 17 and 18 apply to the switch-19
reset entry and `C812R` alone, so a switch left up from LOAD ADRS can't change a run asked for at `A>`, and there is
no loop from `A>`. It prints what will happen (OODOS stops,
all of memory is tested and overwritten, M:'s files are lost, the machine boots again at the end) and asks for
`Y`; any other key is `A>` again with nothing changed. Then function 75 with A = 2 and X the options (bit 0 full,
bit 1 interactive). If the flash has no core, it says so (`No diagnostics in the ROM: BIOS 0.14 or later`), the
return code `$FF00`, and OODOS goes on.

**What OODOS puts back or shuts down before the jump** (as `ROMAPPLE` and `NMI` do between them):

- the changed buffers written back (75 does it first for every A); a file left open isn't closed, as for 0 and 1;
- interrupts: SEI, then `CLKOFF` (the VIA's timer 1 interrupt, the video card's, the USB card's and the sound
  card's enables off);
- the Disk II: its write mode and motor off, and the DMA controller's master enable put back if a write had it off
  (`NMI`'s first lines);
- the windows: W0–W2 on RAM blocks 0–2, S `$FF`; the tramp puts W3 and VEC on block 63, the ROM's copy, and jumps to
  `$C815` there with A = `$A5`, Y = `$5A` and X the options.

What OODOS needn't do, because the core does it at stage 0 for every entry (`C812R` and the reset need it too):
stop the DMA channels (channel 1's vertical-blank copies and channel 2's sound stop with their interrupts anyway),
reset the sound card (CTRL's RESET; before revision 3, its 6510 stopped and its parts silenced), put back the video card's state. Nothing OODOS keeps in RAM
matters: all of it is overwritten, and OODOS boots afresh after.

**`$C815`, the entry for a program** (decided, [P2-2](#plan2-questions)): the jump table's last spare. With the
two-byte token, A = `$A5` and Y = `$5A` (review LL2: the monitor's `R` leaves A and Y as they happen to be, and one
byte could match by chance), it takes X as the options (bit 0 full, bit 1 interactive), maps W2 on block 23 after
the signature check, and enters at stage 0 with no prompt: OODOS has asked already. With anything else in A or Y it
is `$C812`, prompt and all, so `C815R` typed at the monitor still asks. The options go to stage 3 through WAIT3,
because nothing else survives stages 0–2, which keep every register busy and trust no RAM: bit 0 (module C's wait
states, the Disk II's, which the core never accesses but for its ID) says "from a program, the switches don't
count" (LL3), and bits 6 and 7 (module F's, which no card answers) are full and interactive. Wait states are
reserved for turbo and do nothing at ÷2 ([design.md](design.md#north-bridge-registers)); every /RESET clears WAIT3,
so the reset and `C812R` entries find it 0 and read the switches. NB7 reads the options before it tests WAIT0–3.
(Accepted by the owner, 2026-11-14. **To revisit if turbo ever gives wait states a meaning:** a wait state on the
Disk II or module F would then slow those accesses during stages 0–2, harmless to the result but no longer free,
and turbo's own use of WAIT3 could clash with the flag.)
**Later entries:** with `$C815` taken the table has no spare left, so any entry after it goes through one
dispatching entry (a number in a register), which the table's next growth would add (LL5). *Built in B5 (BIOS 0.16,
2026-11-16, [design.md](design.md#b5-as-built)):* `$C818`, the ninth and last entry, with a two-byte token like
`$C815`'s, Y = `$5A` and X = `$A0` + the function, A its argument; `$A1` is Apple II mode with image A, `$A0` the
flash update (the menu's alone in B5), `$A2–$AF` reserved.


<a id="plan2-faults"></a>
### The emulator's faults ###

D2's test-only faults ([answer 8](#the-owners-answers)) carry into the ROM's suite, `test_bios_diag`:

- **`FaultyMemory`** (a device mapped over a range after the machine is built, forwarding to the RAM under it but
  forcing a bit or aliasing an address line; DMA sees it too, through the same mappings) moves from
  `test_oodos_diag.cpp` on `feat/diag-d2` into a shared test header, `emulator/test/host/fault_devices.h`, with D1's
  `FloatingBus` (CC5, now in `test_oodos_sysinfo.cpp`) beside it. Over RAM it fails stages 3–6 and D2; over bank 8 it
  makes the aperture and the port disagree (V6). No emulator code changes.
- **`SoundCard::set_ram_fault()`,** compiled only with `EMU_FAULT_HOOKS` (the native build and its tests, never the
  WebUI's), moves with D3b as D2 built it, with its own case in `test_sound`. The host's RAMDATA path (S2) and the
  6510 (S6) see it alike. It is the one emulator change, so D3b runs `test_sound` under the sanitizers.
- **Nothing new:** a missing card is the machine's text without its line; a damaged flash is a copy of `bios.rom`
  through `MachineOptions::rom_override` (a byte changed, a block blanked).


<a id="plan2-what-moves"></a>
### What moves from feat/diag-d2 ###

Nothing is merged or cherry-picked in this step. In D3a and D3b, each piece is taken from `feat/diag-d2`'s tip
(4fdc4f2) as said, so main never gets DIAG.COM or its build:

| Piece | How | When |
|---|---|---|
| `backplane/oohw/hwmem.s` (walking 1s and 0s, the tags, address in address, March C−), `hwline.s` (the report lines), and `oohw.inc`'s D2 additions | moved file by file (`git checkout 4fdc4f2 -- path`), then given the `OOHW_ROM` build | D3a |
| `backplane/oohw/hwport.s` (address in address through a port) | moved file by file, then `OOHW_ROM` | D3b |
| `backplane/oohw/card6510.s` and `card6510.cfg` | moved file by file; the BIOS's Makefile assembles it and block 22 includes the binary (*removed 2026-11-24 with revision 3's stage 10, BIOS 0.21: the card's firmware tests itself*) | D3b |
| `diag.s`'s card tests, NB1–P3 | re-done in place in `diag22.s` and `diag21.s`, with D2's code as the reference: every OODOS and OOLIB call in them changes | D3b |
| `FaultyMemory` | moved into `fault_devices.h` | D3a |
| the SoundCard hook: `sound_card.h`, `sound_card.cpp`, `devices/CMakeLists.txt`'s `EMU_FAULT_HOOKS`, `test_sound`'s case | moved file by file (the hunks, as main may have moved on) | D3b |
| `test_oodos_diag`'s cases | re-done as `test_bios_diag`'s, each with its must-fail fault | D3a, D3b |
| `oodos/utils/diag.s`, `oodos/cfg/diag.cfg`, the Makefile's DIAG rules, `golden/diag.txt`, the User's Guide's DIAG utility entry | not moved | |

`feat/diag-d2` is kept until D3b merges (decided, [P2-6](#plan2-questions)).


<a id="plan2-phases"></a>
### Sub-phases ###

Three branches, merged in order, each with the gate `tools/check.sh changed main`, the quick tier and `make -C
docs check`. Each reads its part of the books again at its start and adds its "as built" here.

#### D3a: the core, its entries, the memory tests ####

- **What:** `bios.s` (BPCTRL 0 at RESET with the console card fitted, LL1; the reset's switch and signature
  checks; `$C812`'s prompt; `$C815`'s two-byte token and WAIT3; the
  `BOOT` and `MONBOOT` labels; the greeting `BACKPLANE BIOS 0.14`); `bios.cfg` (`PAD` 0–20, `DIAG21`–`DIAG23`); the
  Makefile (the three units, the library's ROM build, `romsum.py` after ld65); `backplane/bios/diag.inc`;
  `diag23.s` (the header and gate, the prompt, stages 0–6, the end and its put-back, Break); `diag22.s` and
  `diag21.s` with their headers and gates and the hand-offs, stages 7–13 each `SKIP` ("D3b"), and stage 14, so a run
  is whole from the start; `hwmem.s` and `hwline.s` from D2; `fault_devices.h`; `test_bios_diag`. `make -C docs check`
  holds chapter 3's listings to `bios.s`, so D3a updates those listings; the books' new text is D3c's.
- **Size:** block 23 about 7.1 KB of 16; blocks 22 and 21 about 2.5 KB each (the header, the console, the report);
  block 31 about 0.22 KB more of its 7,632 free bytes (LL1's compare and clear, about 25 bytes, included).
- **Tests,** `test_bios_diag`, on `backplane.machine` with the console card's switches set before the reset; each
  must-fail case is seen failing once on a copy with its one fault put in, and the report says which:
  - the prompt (plan 1's cases): CONT, `Y` on the serial line and on the USB keyboard enter; no answer boots within
    about 6 s with RAM as the test filled it; `N` boots at once; CONT pressed before the reset doesn't count; START
    at the prompt is a hard reset and the prompt again; switch 19 down, no prompt;
  - `C812R` with `N`, then `Y`; `C815R` with A not `$A5` asks as `$C812` does; **`C815R` typed at the monitor with
    A = `$A5` (Y not `$5A`) still asks** (LL2's must-fail: it fails with Y left unchecked); `$C815` with the token and
    X = 1 runs full (the form says `FULL`); with the token and switches 16–18 up, the run is quick and not
    interactive, as X says (LL3);
  - **LL1's must-fail cases:** a reset during P3 (the breakpoint armed on `$BD1A5`): the boot must reach OODOS's `A>`
    and BPCTRL reads 0 (it fails with RESET's BPCTRL write left out: the next run's P3, or a program using block 47,
    halts); and **a user's breakpoint on another address the boot reads** (a byte of the BIOS's copy in block 63),
    then a reset: the machine must still halt there, with STATUS's HIT set (it fails if RESET clears BPCTRL without
    comparing BPADDR, LL1's first form); and P3 runs after both;
  - the put-back (LL4): after a run, ACR, IER and IFR read 0 and timer 1 is still;
  - golden serial output of a good quick run (`emulator/test/host/golden/romdiag.txt`), the screen's text read from
    card memory, DISPLAY `$FF`; then a key boots (the greeting, the SD card's boot), Esc is the monitor (and block 63
    holds the BIOS again: `C809R` answers);
  - the faults: a stuck bit in block 0's first 512 bytes (W0 moves to block 1, stage 6 reports block 0); a stuck bit
    in block 41 (stage 6); **a stuck bit in block 62, OODOS's resident block** (stage 6: plan 2 tests OODOS's
    memory); an address line aliased (stage 4 names the line); every RAM block bad (`$82`, the block, the bits,
    sampled over time); RAM B's line left out ("not answering"); a byte of block 30 changed in a copy of `bios.rom`
    (stage 1 fails block 30); block 22 blanked (stages 7–10 "NOT IN THE FLASH", and the run still ends); block 21
    blanked (LL5: stages 11–14 "NOT IN THE FLASH"; block 22 ends the run itself, with the summary and the way back,
    so the core still ends rather than jumping into erased flash); block 23
    blanked (`NO DIAGNOSTICS IN THE FLASH`, then the boot); no video card (serial only); no console card (no lights;
    the BIOS boots as now);
  - CC5's floating bus: no Disk II found;
  - the time of a quick run in emulated cycles, against [the table](#plan2-memory);
  - `test_bios`, `test_bios_sd`, `test_rom_boot`, `test_apple`, `test_iie`, `test_oodos_apple`, `test_oodos_utils_rom`:
    unchanged and passing.
- **Test map:** `backplane/bios/` and `backplane/oohw/` are mapped already (`bios docs web`; `bios oodos docs`);
  `test_bios_diag.cpp` is `self`. New rules: `emulator/test/host/fault_devices.h  test_bios_diag test_oodos_sysinfo`
  and `emulator/test/host/golden/romdiag*  test_bios_diag`, above the general ones. The suite's labels in
  `EMU_TEST_LABELS`: `bios bridge console video sound es5503 sid usb dma sd rtc backplane` (test_bios's, and `rtc`).
- **Moves:** `hwmem.s`, `hwline.s` and `oohw.inc`'s additions file by file; `FaultyMemory` into the header. No
  emulator code changes, so no sanitizer run beyond the gate's.

<a id="d3a-as-built"></a>
#### D3a: as built (2026-11-14) ####

**Built** on `feat/diag-d3a`, for the owner's review. What differs from the plan above, and why:

- **Sizes.** Block 23 is 7,215 bytes (the core 6,494, the library's memory tests 721), against the plan's 7.1 KB;
  blocks 22 and 21 are their frames, 1,463 and 1,447 bytes (the header, the console, the end). Block 31 grew by 335
  bytes (`$E229` to `$E378`, 7,297 bytes still free), not about 220: `$C812`'s question and the "no diagnostics"
  message are text, and `GREET` became a subroutine for the two ways back. LL1's compare and clear is 25 bytes, as
  planned.
- **Times on the emulator,** at 7,159,090 Hz, from CONT (or `$C815`) to the keys' line: **a quick run 27.9 s, a full
  run 90.7 s,** with stages 7–13 `SKIP` until D3b. The plan's table gave 19.5 s for the memory alone; the rest is the
  serial line's pace (each character waits 3,840 cycles, as ECHO does) and stage 6's own test of W0's first 512 bytes.
  The prompt, unanswered, waits 5.97 s.
- **The library is linked into block 23 as objects** (`hw-hwmem.o`, `hw-hwzp.o`, assembled with `OOHW_ROM`), not
  included as source per block: in D3a only block 23 calls it. D3b, whose blocks 22 and 21 need their own copies,
  gives each block's copy its own names (the exports a block-specific prefix under `OOHW_ROM`). The library's
  segments are named by macro now (`OOHW_CODE` and the rest, oohw.inc); SYSINFO.COM is byte for byte as before.
  `hwline.s` and `hwport.s` are moved from `feat/diag-d2` but not linked yet: D3b's.
- **The console is the core's own** (`diagcon.inc`, included by each block, nothing exported): a stage's line, its
  details, the result and the keys. The screen's form puts stage n on row n + 2 and **only the run's first failure's
  detail, on row 18,** not under its stage as the plan's sample has it: rows can't move once later stages have
  written theirs. The serial line has every detail, in order.
- **Stage 1 keeps its failure in WAIT3's bit 1** (module C's second wait-state bit, as bit 0 is the program's flag):
  stages 1 and 2 have no RAM and every register busy. Stage 3 reads WAIT3 and clears it.
- **Stage 2 says FAIL** when a block before the one it chose failed (block 0's first 512 bytes bad: `BLOCK 1`, FAIL),
  though the run goes on.
- **Stage 4's tags are the core's own** (`TAGW`, `TAGC` in diag23.s), not oohw's `HW_TAGW` and `HW_TAGC`: W0's block's
  first 512 bytes can't be written while they are the zero page and stack, so its tags below `+$200` are left out.
  What a wrong tag says is named: a line (`ADDRESS LINE A5`), two lines, or two blocks as one.
- **A module that doesn't answer** (a write of 0 reads `$FF` at its first block) is named once, `RAM B (BLOCKS
  16-31): NOT ANSWERING`, and its blocks are left out of stages 4–6.
- **An erased block 21 or 22 fails stage 1 too** (its sum), as it should: the tests expect it.
- **CC5's floating-bus case moves to D3b,** with card discovery (`HW_PROBE`), which D3a's stages don't do.
- **The books:** only what `make -C docs check` holds to the code (chapter 3's, 4's and 7's listings of `bios.s`), the
  entry table's `$C812` and `$C815` rows (*proposed*), and the greeting's version in the books' samples (0.14); the
  rest of the books is D3c's. Their other mentions of "BIOS 0.13" describe what that BIOS does, which 0.14 does too,
  and are left to D3c. `oodos/sys/cold.s`'s comment naming 0.13 is OODOS's, left alone (no OODOS change).

**The expectations changed, in kind** (BIOS 0.13 to 0.14, approved with the plan): every wait for the greeting
`BACKPLANE BIOS 0.13` (`oodos_rig.h`, test_bios, test_bios_sd, test_session, test_oodos_boot, test_oodos_model,
test_oodos_e2e, the WebUI's e2e specs, `wasm-port.test.ts`, `apps/web/test/boot.mjs`); SYSINFO's six golden reports'
`ROM BIOS 0.13` and its function-77 case's `ROM BIOS 0.13`; function 77's `ROMV 00 0D` to `00 0E`; the WebUI's
`built-in 0.13`. No other expectation changed.

**The tests** (`test_bios_diag`, 23 cases, about 5 minutes alone): each must-fail case was seen to fail on a build with
its one fault put in:

| Case | The fault that made it fail |
|---|---|
| a good quick run, golden (`golden/romdiag.txt`) | a stage line's dots one column short |
| the prompt unanswered: the boot within 5-6 s, RAM untouched | the prompt waiting 20 changes of SEC |
| C815R at the monitor with A = `$A5` still asks (LL2) | `$C815` not checking Y |
| a program's options, whatever the switches (LL3) | a program's entry reading the switches anyway |
| the VIA put back (LL4) | the VIA left out of the put-back |
| block 21 blanked: block 22 ends the run (LL5) | block 22 handing to block 21 unchecked |
| a reset during P3: the boot reaches `A>`, and the core reads `$BD1A5` unhalted (LL1) | RESET's BPCTRL write left out |
| a user's breakpoint on a byte the boot reads still halts it (LL1) | BPCTRL cleared without comparing BPADDR |
| stuck bits in blocks 41 and 62 (OODOS's): stage 6 | `HW_MARCH` returning at once |
| a stuck bit in block 0's first 512 bytes: W0 on block 1, stage 5 | stage 2's march left out; `HW_AIAC` returning at once |
| an aliased address line: `ADDRESS LINE A5` | stage 4's check left out |
| RAM B left out: not answering | stage 3's absent module taken as there |
| a byte of flash block 30 changed: stage 1 | stage 1's compare left out |
| block 23 blanked: `NO DIAGNOSTICS IN THE FLASH`, then the boot | the signature check skipped |
| every RAM block bad: `$82`, the block, the bits | stage 2's fatal end not showing the bits |

The other cases (CONT, Y on serial and USB, N, CONT before the reset, START, switch 19 down, C812R, Esc's monitor,
block 22 blanked, no video card, no console card, a full run's time) pass on the built ROM.

<a id="d3a-review"></a>
**D3a's review, MM1–MM14 (2026-11-14), fixed as the owner decided** (Q1, block 31's growth, and Q2, only the run's
first failure's detail on the screen's row 18, accepted). Each real bug has a test that was seen failing on the ROM
before its fix (`7a763b7`) and passing after:

- **MM1, Esc booted:** ENDRUN read the key back from W0's block after PUTBACK had moved W0. PUTBACK no longer moves
  W0; the BIOS's BOOT does, as it always did. The test has OODOS's card in the slot: Esc reaches the monitor, never
  `A>`; RETURN and CONT reach `A>`.
- **MM2, W0 proved:** stage 2's 512-byte march couldn't see another address landing on W0's zero page and stack. Its
  candidate is now proved too, with no RAM (`PROVEW0`): canaries in its first 512 bytes, 512 bytes written at its own
  `+$200` to `+$2000` (A9–A13) and in each block one block line away (A14–A19), and a canary changed rejects it. Stage
  4 first finds any block that answers as W0's (`ALIASW0`: a byte at `+$07` written through W1), says `BLOCK nn ANSWERS
  AS BLOCK ww, W0'S: NOT TESTED`, and keeps it out of stages 4–6. FaultyMemory gains `fault_redirect` (one block
  answering as another). Tests: A9 stuck on RAM A (W0 goes to block 16), A18 stuck so RAM B answers as RAM A (W0 to
  block 36), block 40 answering as block 0, all to the result.
- **MM3, fixed ways back:** the core's ways back are trampolines at `$FFF4` (`JMP BOOT`) and `$FFF7` (`JMP MONBOOT`),
  under the vectors and outside the jump table, held there by ld65 asserts (`DG_TBOOT`, `DG_TMON`). Block 23's header
  records the BIOS it was linked with at `$801C` (major, minor; `BIOS_VMAJ`, `BIOS_VMIN`); RESET and CHKSIG check the
  signature, `DG_VERSION` and that. Test: each byte changed in a copy of `bios.rom` is "no diagnostics".
- **MM4:** both builds link to `bios.rom.tmp` and rename it only after `romsum.py` succeeds (the Makefile also has
  `.DELETE_ON_ERROR`); `romsum.py` finds `SUMLO` and `SUMHI` in the label file.
- **MM5:** the prompt counts the clock chip's seconds by RTCCTL's TICK, six of them, and its own polls too (about
  5,170 cycles each, wraps counted in S): about 7 s with no second says `THE CLOCK CHIP DIDN'T TICK: 7 S COUNTED BY
  THE CPU` and boots. Test with TICK held clear: 7.04 s.
- **MM6:** the prompt puts VEC on block 23 first, so Break there is the stub's: `BREAK`, then the boot (as no). Test.
- **MM7:** the blocks stage 2 passed over are marked failed in DG_BAD on every pass, so none is W0's spare.
- **MM8:** stage 3's "not answering" reads twice, as CC5 does.
- **MM9:** `$C815` with no diagnostics in the flash returns, carry set, W2 as it was (CHKSIG keeps W2); `$C812` never
  returns. Test: a program at `$0300` calls `$C815` with block 23 blanked.
- **MM10:** `$C812` and the prompt clear WAIT3 first; hw/design.md says the diagnostics own WAIT3 and zero every wait
  state on the way out. Test: a program's bits left in WAIT3 don't change `C812R`'s run.
- **MM11, the missing cases:** a two-pass loop and a key ending it; Break in stage 5 and in block 22; a cross-block
  alias (`BLOCKS 10 AND 20 ANSWER AS ONE`); `$C815` with block 23 blanked; WAIT0–3 read back 0 after a run; CONT
  pressed after the reset, before the prompt reads KEYS; the VIA's IER enabled in the middle of a run, cleared by the
  end's put-back alone (stage 0's quiet comes before it).
- **MM12:** one PUTBACKM (diag.inc), with the 6510 stop, for Break and the end alike.
- **MM13:** *proposed* lines in the Technical Reference's chapter 3 (the switch-19 prompt) and chapter 12 (BPCTRL
  cleared at reset only for `$BD1A5`).
- **MM14:** the header prints the pass as 16 bits (`PUTDEC16`).

**After the review:** block 23 is 7,966 bytes (the core 7,245, the library 721), blocks 22 and 21 1,532 and 1,516;
block 31 has grown by 399 bytes in all (its code to `$E3B2`, and the trampolines' 6 bytes at `$FFF4`), 7,233 bytes
still free. A quick run is 28.0 s, a full run 91.2 s, the prompt 5.97 s (7.04 s by the CPU's count with no clock).
`test_bios_diag` has 36 cases, about 9 minutes alone; every must-fail case above, and the review's (W0's proof and
the W0 alias check left out, the prompt's KEYS discard left out, the loop not looping, the end's PUTBACK left out,
the BIOS's check of block 23 skipped), was seen failing again on the fixed code with its one fault put in.

**D3a's review, round 2, NN1–NN5 (2026-11-14), fixed as the owner decided:**

- **NN1:** stage 2's proof of W0 keeps its in-block probes (A9–A13) and drops the block-line ones (A14–A19): with half
  of RAM answering as the other half they rejected every block (FATAL2). ALIASW0, in stage 4, finds a block
  answering as W0's. Test: A18 stuck on every module (video revision 1) finds block 0 and reports block 16 as W0's.
  The earlier A18 case (RAM B alone answering as RAM A) now has W0 on block 0, not 36, and reports block 16 as W0's:
  its expectations changed with NN1.
- **NN2:** stage 3 counts a module absent when its two reads of a written 0 are both `$FF` or differ (a floating
  bus): its blocks aren't tested and no data line is blamed. Test with a floating bus over RAM B's space.
- **NN3:** `$C815` with no diagnostics returns A, X, Y and W2 as they were, carry set. Test: W2 on block 5 before the
  call, A, X, Y, P and W2 kept after.
- **NN4:** the BIOS's version is set once (diag.inc's `BIOS_VMAJ`, `BIOS_VMIN`): the greeting, the diagnostics'
  header line and block 23's `DG_LINKED` are made from it. Diagnostics of another build get their own message, `THE
  DIAGNOSTICS IN THE FLASH ARE ANOTHER BUILD'S: WRITE THE FLASH AGAIN`; no signature is still `NO DIAGNOSTICS IN THE
  FLASH`. The version-mismatch case's expectation changed with it.
- **NN5:** the unused `skipvia` label is gone; new cases for MM7 (a block stage 2 passed over, good afterwards, is
  never W0's spare), the 6510 stopped by Break's put-back, and a pass count above 255 (`PASS 300`).

Each new case was seen failing (NN1, NN2 and NN4's on the ROM of `06839a1`; NN3's and NN5's on a build with their
code reverted) and passing on the fix. Sizes after: block 23 7,758 bytes (the core 7,037, the library 721); block 31
has grown by 486 bytes in all (its code to `$E409`, and the trampolines' 6), 7,146 bytes free.

**The final check (2026-11-14), NNN1, accepted by the owner.** A module that is fitted but has D0 open floats that bit
alone, so its two reads differ and NN2's rule reports it "not answering", its blocks left out, where an open data
line is the fault. Stage 3 still fails, so nothing passes that shouldn't; only the fault's name is wrong. Calling a
module absent only when its reads are the bytes last fetched would fix it on the emulator, but what a real floating
bus reads back is unknown, and on the board that rule could report a missing module as a data-line fault again.
Revisit with a real board.

**SYSINFO's clock, after D3a's review (2026-11-14, the owner's option B).** BIOS 0.14's new timing put an OODOS
interrupt at the end of SYSINFO's one-second window in one case (7,159,411 Hz, outside the 0.002% check), so
`HW_CLOCK` (hwclock.s) now takes three windows back to back and keeps the middle count. Anything that makes a
window's last change be seen late makes that window too long and the next, which starts at the same change, too
short by as much; with one change disturbed the middle of three is the undisturbed window. The first form kept the
window whose two ends' poll gaps were least, but on the emulator a burst of USB interrupts just before a window's
end deflated the window by about 2,000 cycles with the polls' gaps unchanged, so the choice is by the counts. The
video frame's measurement has the same exposure (a handler that holds off the vertical blank's makes the frame
counter's change late) and takes the same three windows. The tolerances stay (0.002%, 0.01%). The test,
`an_interrupt_at_a_windows_end_is_kept_out_of_the_clock`, puts 48 USB events in 2,000 cycles before the first
window's end of each measurement: three windows read 7,159,092 and 7,159,126 Hz; a build keeping the first window
alone reads 7,161,054 and 7,160,746 and fails both checks. Each SYSINFO run of its SYSTEM section takes about
4 s more of the machine's time (two more seconds of each measurement); test_oodos_sysinfo is 17 s alone. The cards
are made again (SYSINFO.COM changed), and the utilities' build now depends on backplane/oohw, which it didn't.

*B5 (2026-11-16, the owner's answers to two build stops; [design.md](design.md#b5-as-built)):* the middle of three
didn't hold on BIOS 0.16's layout. OODOS's millisecond handler (timer 1, 230–370 cycles a run) has a period of 7,159
cycles, which slides about 90 cycles a second against the clock chip's second, so on some layouts it sat at every
second's change for the whole measurement. The old pass read timer 2 at its start and the watched byte 115 cycles
later, and stamped a change with the pass that saw it: the handler taken between that read and the poll left the
stamp before the change, taken after the poll it put the stamp after the handler. On U5's ROM the four changes went
early, late, early, early, two windows of three out by 250–500 cycles and the middle one with them: 7,159,342 Hz,
outside the 0.002% check, which the owner kept. Now each 42-cycle pass reads the timer, then the byte, and keeps the
reading while the byte is unchanged; a change is stamped with the last unchanged pass's reading, before the change
whatever interrupt comes next, and its gap runs from there to a reading just after the poll that saw it (79 cycles
with no interrupt, the change 11–53 cycles after its stamp). With the stamps alone the middle of three still failed
the interrupt test (a USB burst at one change, the millisecond handler at another: 7,159,270 Hz), so HW_CLOCK keeps,
of the six pairs of its four changes, the one whose bigger gap over the windows between them is least (the wider of
equals), and gives that span over its windows. Checked on U5's ROM padded by every count from 1 to 31: every case
passes, the clock chip within -95 to +58 cycles of 7,159,090 (the -95 is the millisecond handler at every change),
the frame -34 to +13. A new test, `an_interrupt_after_the_last_poll_before_a_change_is_kept_out_of_the_clock`, reads
7,159,017 Hz, where the old HW_CLOCK reads 7,170,533 and fails. V3's frame check is now 119,437 ± 80 cycles, a gap on
either side (the owner's approved expectation change). Block 22's BSS has 4 bytes left. The diagnostics' NB5 and NB6
link the same HW_CLOCK, so ROM blocks 21–22 and their sums change with it; no stage's text changed.

#### D3b: the card tests ####

- **What:** `diag22.s` (stages 7–10), `diag21.s` (11–13), `hwport.s` and `card6510.s` from D2, `DMA_DEC` in
  `backplane.inc`, the SoundCard hook; `test_bios_diag`'s card cases.
- **Size:** block 22 about 11.7 KB, block 21 about 7.9 KB.
- **Must-fail cases** (each seen failing once):
  - a stuck bit in the sound card's RAM (the hook): S2 names the card address and bit (the fault that makes it
    fail: S2's check pass left out);
  - an aperture fault (`FaultyMemory` over block 33): V6 (V6's compare left out);
  - a stuck bit in a RAM block under DMA: D2 names it as stage 6 did (the CPU's check after the fill left out);
  - DMA's down copy (MODE's DEC not set: D3 must fail);
  - the 6510 program not loaded (its start byte never comes: S4 fails within 0.5 s, and S5–S7 `SKIP`);
  - no sound card: stage 10 `SKIP`; no DMA controller line: stage 8 `SKIP`, and V7, S3 and SD3 `SKIP` with it;
  - **SD read-only:** the card's image compared byte for byte before and after a full run (shown failing with one
    write to the card added);
  - the clock: a wrong frame constant (119,000 cycles) fails NB6, as D1's case did for `HW_CLOCK`;
  - P3: the read halts the CPU, CONT goes on; Break during P3 leaves BPCTRL 0.
- **Test map:** `emulator/components/devices/` sound files are mapped already; the `EMU_FAULT_HOOKS` line is in
  `devices/CMakeLists.txt` (`all`). The emulator change runs `test_sound` and `test_sound_doc` under the
  sanitizers, at `-j4`.
- **Moves:** `hwport.s`, `card6510.s` and `.cfg`, and the hook's hunks file by file; the card tests re-done in place.

<a id="d3b-as-built"></a>
#### D3b: as built (2026-11-14) ####

**Built** on `feat/diag-d3b`, for the owner's review. What differs from the plan above, and why:

- **Sizes.** Block 22 is 13,233 bytes, against the plan's about 11.7 KB (its own console and report, the library's
  probe, clock, numbers, memory and port modules, the 6510's program, 345 bytes, and the four stages' text: each
  test's line is its own words); block 21 8,048 bytes, against about 7.9 KB. Block 23 grew by 101 bytes to 7,859 (the
  tests' counts zeroed each pass, P3's breakpoint in the put-back, the serial line's mute bit, `INFO`); block 31 is
  as D3a left it (code to `$E409`, 7,146 bytes free).
- **Times on the emulator,** at 7,159,090 Hz, from CONT to the keys' line: **a quick run 56.5 s, a full run 165.9
  s,** against the plan's about 40 s and under 2 minutes. Stages 7-13 add about 28 s to D3a's 28.0 s: NB5's and
  NB6's measurements (three windows each, about 7 s together), V4's 2 MB (about 10 s), D2's 960 KB, P2's 1.6 s, and
  the serial line's pace for some 2,500 more characters.
- **The library in each block.** `oohw.inc` with `OOHW_BLK` (22 or 21) gives every name the block's number
  (`HW22_CLOCK`) and puts the module in that block's segments, so the one link holds three copies; the BIOS's
  Makefile and `roms.cmake` assemble each block's (`hw22-*.o`, `hw21-*.o`). Block 22 takes `hwprobe`, `hwclock`,
  `hwfmt`, `hwmem`, `hwport`; block 21 `hwprobe`, `hwclock` (for `HW_DIV`), `hwfmt`, `hwsdid`. Their zero page and
  variables share `$60-$FF` and `$0148-$01D7` of W0's block (one block runs at a time), so their stack is 40 bytes
  (`$01D8-$01FF`), enough for their deepest call. The tests' counts (`DG_TALLY`) are at `$50` (diag.inc); blocks 22
  and 21 read block 23's `SKIPS` by its name. `hwline.s`'s report isn't used: the report is the core's
  (`diagtest.inc`, below), so `DG_COL` is the one column.
- **The report** (`diagtest.inc`, in blocks 22 and 21). A card stage's line goes on the screen's row when it starts,
  with the serial line muted for it (`DG_MUTE`, DG_SCR bit 5, which `PUTC` now honours); then a line a test on the
  serial line, its result at column 60 with the stage lines' (`PASS`, `FAIL`, `SKIP` with why on the line under it,
  `INFO` for a measurement), a failure's detail under it; then the stage's line again on the serial line with its
  result, and the result on the screen's row. So on the serial line a stage's tests come before its own line, not
  after. A stage is `FAIL` if any test is, `SKIP` if its card isn't there (or, for 11 and 12, if every test was
  skipped). Stage 14's line, `TESTS: n PASSED, n FAILED, n SKIPPED, n MEASURED`, is on the screen's row 19 and the
  serial line before `RESULT`. While V4-V7 have card memory the screen is off: a first failure there gets the
  serial line only, and the next gets row 18.
- **NB5 and NB6 use the library's `HW_CLOCK`, timer 2,** not timer 1 free-running as the plan has it: the same
  measurement as SYSINFO's, three windows back to back and the middle kept, which needs no interrupt and the core
  owns the VIA anyway. NB4's three seconds are NB5's: SEC must have stepped four times, by one each (BCD), across
  the measurement. NB6 checks the cycles of 60 frames against 60 x 119,437 within 0.1% and gives them as Hz
  (`HW_FRAMEHZ`) on its line. S9's rate is against timer 2 too, which NB5 holds to the DS3231.
- **NB2** tags every tested block at `+$3FF0` (its number and complement) through W1, then maps each into W0 with
  the block in Y and W0's own in X, no RAM in between. **NB3**'s working line is a 16-byte copy on channel 3 with
  MODE's IRQ bit. **NB7** writes `$55` and `$AA` (wait states slow the modules for a few instructions).
- **D2 fills and checks the blocks stages 3-6 failed too,** so a fault under DMA is named as stage 6 named it (the
  plan's must-fail case can't be seen otherwise); but not a block that answers as W0's block (`ASW0`, the check stage
  4's `ALIASW0` makes, asked again because stage 6 moved W0): its fill would land on the zero page and stack, which
  the A18 cases did until it was added. Such a block is said (`BLOCK nn ANSWERS AS BLOCK ww, W0'S: NOT FILLED`) and
  kept out of what follows (`SKIPS`). **D4** is a fill of 2,049 bytes less one of 1 (4,096 cycles exactly on the
  emulator); **D5**'s abort is with a burst of one byte (`CONTROL` `$01`; on revision 2, B2, `$07`, the master with SELECT 3,
  since `$01` alone would put the window on channel 0), so the CPU runs between the bytes.
- **V2** is 41 registers (CTRL, BORDER, IEN, PALBASE, SPRBASE, both layers', SLOT0-3, PADDR, PSTEP, PCTL) in one
  vertical blank. **V4** steps slot 0 over all 128 banks; **V6** uses all four slots (W1 on blocks 32-35, as
  /RESET leaves SLOT0-3), so an aperture fault in block 33 fails V6 and not V4. The screen's text is kept in W0's
  block before V4 and drawn again, with the font and the palette, after V7.
- **Full runs of S2 and S8 write and check address in address twice, the second with the key complemented,** not the
  march: a port that steps itself on each access can't read and then write one cell without its address written
  again for each byte. V4's full run adds the march (background `$00`). *A question for the owner (D3b-3).*
- **The 6510's program** has no RAM test (`C65_TEST` gone, as the plan allowed): 345 bytes at `$0200-$03FF`. *(Removed 2026-11-24, with `card6510.cfg`, by the sound device's unit S19: revision 3's stage 10 drives the card by its records, [above](#plan2-card-tests).)*
- **Stage 11.** An empty SD slot is `INFO` (`NO CARD IN THE SLOT`) and SD2-SD4 aren't run. SD4 reads 128 sectors by
  channel 0 into four tested blocks in a row (not W0's) and gives KB a second (`INFO`; 6,214 on the emulator, 5,829 on
  DMA revision 2, B2: 19 cycles for each 16 bytes, the takeover, the poll and the CPU's cycle). Its
  channel runs in bursts of 16 bytes (`CONTROL` `$41`, SELECT 0 on revision 2): with longer bursts the CPU's three reads of timer 2 (high,
  low, high) are more than 256 cycles apart, its high byte always changes between them, and the count is lost (with
  64-byte bursts it read 2,820 cycles for 64 KB).
- **Stage 12.** SR2 times timer 2, then timer 1 (one-shot, ACR 0), each across a 1,000-cycle loop less across none,
  within 4 cycles. SR4 sends 0-255 through COM2 in loopback and reads each back (since BIOS 0.25; before it,
  `NO TL16C552A CARD`). P2 walks a bit across the lights, 0.2 s a step; interactive, it asks.
- **Stage 13** (switch 16, or a program's bit 1): V8, the test card on layer 1 (80 x 30 text: eight background
  colours in bars of ten columns, a grid of `-`, `|` and `+` every five rows and ten columns) with the display on
  layer 1 alone; S10, a tone on SID A and SID B written by the host (the 6510 stopped) and on the ES5503 (a 256-byte
  square wave in wave RAM's first page, oscillator 0), 0.5 s each; U3, U4 (the mouse moved, its buttons 0 and 1, the
  game port's buttons 0 and 1), U5 (2,000 toggles of SPKR, about 3,580 cycles apart), SR3 (each of the five lines
  on both joystick ports seen low); P3. A question's answer is `Y`; Esc on the terminal skips U3, U4 and SR3, and
  30 s with nothing fails them.
- **The test card** (V8) is text on layer 1 at card `$3400`, after layer 0's.
- **P3 and Break.** `PUTBACKM` (Break's and the end's) writes BPCTRL 0 and clears HIT when the console card is
  there and BPADDR holds P3's `$BD1A5`, as the BIOS's RESET does (LL1); any other breakpoint is kept.
- **The bus trace** (the plan's open item): a boot to OODOS's `A>` makes no access to `$BD1A5`, the CPU's or DMA's
  (`a_boot_to_a_prompt_never_touches_p3s_address`).
- **CC5's floating bus with card discovery:** with no Disk II line and a floating bus in its block, `HW_PROBE`'s two
  reads differ and DK1 says `NO CARD`.
- **`backplane.inc`** gains `DMA_DEC` and `DMA_CH0`.

**The expectations changed** (D3b replaces D3a's `SKIP` stages, which those expectations held): `golden/romdiag.txt`
(the card stages' lines; NB5's, NB6's, V3's, D5's and S9's measured numbers masked, each held in bounds by
`the_card_stages_pass_on_a_good_machine_with_their_measurements_in_bounds`); the golden case's time bound (10-40 s
to 30-75 s), its row 9 (stage 7 `PASS`) and row 15 (stage 13 `SKIP`); block 22 blanked (block 21's stages run, where
D3a's said `NOT IN THIS BUILD YET`); block 21 blanked (stage 10 `PASS`, not `SKIP`); a stuck bit in block 0's first
512 bytes (lights `$C4`, not `$C3`: D2 fails block 0 too) and in blocks 41 and 62 (`RESULT: 2 FAILED`, not 1: D2 fails
block 62's bit). No other expectation changed. SR4's words were chosen so the `$C815` case's check for ` LOOP`
still holds.

**The tests** (`test_bios_diag`, 52 cases): each D3b must-fail case was seen to fail on a build with its one
fault put in, and to pass without it:

| Case | The fault that made it fail |
|---|---|
| a stuck bit in the sound card's RAM (`set_ram_fault`): S2 names `CARD RAM $5678`, bit 2 | S2's check pass left out |
| an aperture fault in block 33: V6 fails, V4 passes | V6's compare through the aperture left out |
| a stuck bit in block 41 under DMA: D2 names it as stage 6 does | D2's check by the CPU left out |
| DMA's copy down (the good machine's D3) | MODE's DEC not set |
| the 6510's program not starting: S4 fails after 0.5 s, S5-S7 `SKIP` | S4 not waiting for the start byte |
| no sound card: stage 10 `SKIP`; no DMA line: stage 8, V7, S3, SD3, SD4 `SKIP` | `HAVEDMA` answering yes |
| a full run leaves the SD card's image as it was | one write of LBA 0 added to SD3 |
| the clock by the video frame (the good machine's NB6) | the frame constant 119,000 cycles |
| the interactive tests: P3's read halts the CPU, CONT goes on | P3 arming a fetch, not a read |
| Break during P3: BPCTRL 0 after | the put-back's BPCTRL write left out |
| CC5's floating bus: DK1 `NO CARD` | `HW_PROBE`'s second read made absolute |

The other new cases (the good machine's card stages with an SD card, the bus trace) pass on the built ROM.
`test_sound`'s hook case is D2's.

<a id="d3b-questions"></a>
**D3b's questions for the owner:**

- **D3b-1, block 22's size:** 13,233 bytes, about 13% over the plan's 11.7 KB, with 3,151 bytes left in the block.
  *Recommended:* accept; the overrun is the tests' own words on the serial line. *Alternative:* shorten the test
  lines' text (about 1 KB).
- **D3b-2, a quick run's time:** 56.5 s on the emulator, against the plan's about 40 s (a full run 165.9 s, under
  3 minutes, not under 2). *Recommended:* accept, the table in [memory tests](#plan2-memory) to say so in D3c.
  *Alternative:* NB5 and NB6 from one window each, not three (about 4 s less), as the plan first had it.
- **D3b-3, the full runs of S2 and S8:** address in address twice, the second with the key complemented, not the
  march the plan names. *Recommended:* accept. *Alternative:* a march through the port, RAMADDR or DOCADDR written
  again for each byte's read and write (about 3 s more on a full run).
- **D3b-4, D2 and the blocks stages 3-6 failed:** D2 fills and checks them too (the plan's must-fail case needs it),
  so a bad RAM block fails stage 8 as well and two of D3a's expectations changed (above). *Recommended:* accept.
  *Alternative:* D2 only over the blocks that passed, the must-fail case then a fault that only DMA sees, which the
  emulator's FaultyMemory can't make.

**D3b's review, round 1, P1-P6 (2026-11-14), fixed as the owner decided** (D3b-1 to D3b-4 and the changed
expectations accepted). Each fix's test was seen failing on the round's tip (`1e3c0ef`) and passing after:

- **P1, Break left cards running:** `QUIETM` (every card quiet, stage 0's) moves to `diag.inc` and starts `PUTBACKM`,
  so Break and the end alike abort DMA and clear its modes, abandon a busy SD command, silence the SIDs, flush the
  stream and stop the ES5503 before the boot. Tests: Break in S10's first tone (SID A's volume and gate were `$0F`
  and 1 at BOOT, now 0); Break during SD4's transfer (channel 0's MODE was left 1 at BOOT, now 0; the boot reaches
  `A>`).
- **P2, a card that stays busy:** `SDREAD` writes no command when `SDIDLE` finds the card busy and fails the test;
  every busy path goes through `SDSTUCK` (CTRL's RESET, which abandons the command and writes nothing, and channel 0
  aborted). Test: STATUS's BUSY held on from SD3 (three commands were written into the busy card, and no RESET) and
  from SD4 (no RESET); the card's image stays clean.
- **P3, D2:** a failed block whose `+$3FF0` holds another block's tag (NB2's: of two blocks that answer as one, the
  last written) answers as that block, and isn't filled or checked (`ASALIAS`, into `SKIPS`): filling it wrote over
  the other, and D2 named a block from another's fill. The block it skips is the lower one of an aliased pair, the one
  stage 4 fails (every stage writes in ascending order, so the higher block's writes land last and it reads right);
  a failed higher block answering as a lower one can't arise. Every faulty block is
  now marked failed, the first eight named. Tests: block 20 answering as block 10 (D2 named block 10 from block 20's
  fill); ten blocks going bad after stage 6 (D3 took the unmarked ninth and tenth and failed).
- **P4:** the good machine's case checks V3's frame, S9 within 2 of 2,051 frames, and D5's bytes left between 4,081
  and 4,095. V3 measures one frame itself, by HW_CLOCK (the final check's PP1: a first form gave NB6's 60 frames / 60,
  which only repeated NB6's check); its poll's grain, about 80 cycles, makes a frame read long by up to a pass, so the
  case holds it to 119,437-119,520 (119,460-119,475 in the runs seen). V3's own constant wrong (119,000, with NB6's
  left right) fails stage 9 alone.
- **P5, P6:** DMAWAIT's comment (about 13 ms); `diag.inc`'s stack note to `bios.cfg`'s layout; the block-22-blanked
  case renamed to what it checks.

Sizes after (and the final check's PP1): block 22 13,456 bytes (2,928 free), block 21 8,179, block 23 8,127 (`QUIETM` in each block's put-back),
block 31 unchanged (code to `$E409`).

#### D3c: the launcher and the books ####

- **What:** `oodos/sys/ccp.s` (the `DIAG` built-in), `bdos.s` (75 with A = 2, the interface version 10),
  `common.s` (`ROMAPPLE`'s tramp with a target), `oodos.inc` (`O_ROM`'s comment); the cards made again; AGENTS.md's
  exception narrowed to SYSINFO.COM, its list cut to what SYSINFO reads and writes (the owner's decision); the books
  ([below](#plan2-books)); hw/design.md's Boot (BIOS 0.14, proposed).
- **Size:** about 210 bytes of OODOS; the build says whether OODOS.SYS still fits.
- **Tests,** in `test_oodos_utils_rom` (with WOZMON's and APPLE2's): `DIAG` and `N`: `A>` again, the card's image
  unchanged; `DIAG` and `Y`: the core's first lines on the serial line, then after its run a key and the boot brings
  OODOS's `A>` back; **a file written just before `DIAG` is on the card after the boot** (must fail with the
  write-back left out); a flash without the core (block 23 blanked): "No diagnostics in the ROM", return code
  `$FF00`, and a program's 75 with A = 2 comes back with A = `$FF`, X = `$FC`; `DIAG [FULL]` gives the form's `FULL`.
- **Test map:** `oodos/` and `docs/` are mapped; `test_oodos_utils_rom`'s labels (`oodos bios sd backplane`) cover
  it.

<a id="d3c-as-built"></a>
#### D3c: as built (2026-11-14) ####

**Built** on `feat/diag-d3c`, for the owner's review. What differs from the plan above, and why:

- **The launcher.** `DIAG` is a CCP built-in (`ccp.s`'s `B_DIAG`), calling function 75 with A = 2; `bdos.s`'s
  `F_ROM` looks for the diagnostics first (`DIAGIN`) and `common.s`'s `ROMDIAG` leaves. `DIAGIN` checks block 23's
  signature and the BIOS version it was linked with (`$801C`) against the one the cold boot read from the greeting
  (`ROMVER`, function 77's). `$C815`'s CHKSIG also checks `DG_VERSION` (`$8009`) against the running BIOS's own,
  which OODOS can't know (no OODOS can, for a later ROM), so `DIAGIN` leaves it out; a block 23 with the right
  signature and linked version but another `DG_VERSION` passes OODOS's look and is refused by `$C815`, which then
  returns. So `ROMDIAG` puts `$C800`'s return address on the fresh stack before the jump (review T1): that refusal
  restarts the machine at `$C800`, as `C800R` does, and boots OODOS from the card, rather than returning through
  `$0100`. The message is `No diagnostics for this BIOS in the flash (BIOS 0.14 or later)` (review T6). The answer is
  a line, as ERA's `(Y/N)?` is (`Y` and RETURN), not a single key.
- **`ROMAPPLE` is as it was.** The plan gave its tramp a target; built so, in COMMON, it moved the interrupt
  dispatcher 50 bytes and changed the tick's and the frame's measured costs by a cycle (test_oodos_input's 145,
  test_oodos_video's 145, 199 and 396), expectations no plan named. So `ROMDIAG` has its own tramp (15 of `TRAMP`'s
  16 bytes: W3 and VEC, A = `$A5`, X the options written in, `JMP $C815`; Y = `$5A` set before it), and the new
  code, the CCP's included, is in a new segment, `RES2`, after the rest of block 62's resident code (`sys.cfg`), so
  nothing before it moves but by `BINAMES`'s 7 bytes. `ROMDIAG` also stops the Disk II as `NMI` does.
- **The options** are `[FULL]` and `[ASK]`, either shortened as the utilities' options may be (`[F,A]`), with commas
  or blanks; any other word, or a file, is the command and `?`.
- **Size:** 533 bytes of OODOS, not about 210: the BDOS 75 (block 60 has 1,316 bytes free), `RES2` 451 and
  `BINAMES` 7 (block 62's resident part, with its BSS, ends at `$F5BE`: 577 bytes free), COMMON unchanged. The
  question, `NODIAG` and the option words are 197 bytes of it. **OODOS.SYS fits.**
  After review round 1 (T1's return address, T2's every list, T5's tab, T6's longer message): 564 bytes, `RES2`
  482, block 62's resident part to `$F5DD`, 546 bytes free.
- **The cards** (`oodos.sparse`, `demo.sparse`) are made again.
- **AGENTS.md:** the exception is SYSINFO's alone, its list cut to what `sysinfo.s` and the oohw modules it links
  (`hwprobe`, `hwclock`, `hwrtc`, `hwsdid`, `hwname`, `hwfmt`) read and write; IRQL and IRQH, the console card's
  STATUS, LADDR, LDATA, DISPLAY, CTRL and breakpoint, the sound card's registers, S6 and P3 are gone with DIAG.COM.
- **The books** as listed above, and chapter 6's error table in the User's Guide; the times as built in chapter 15
  and in the [table](#plan2-memory) here. Chapter 13 doesn't change: `$C806`, `apple.s` and `ROMAPPLE` are as they
  were, function 75's A = 1 path is unchanged, the core never writes MODE, and only a hard reset leaves the mode.

**The tests** (`test_oodos_utils_rom`, six new cases, 14 in all, about 35 s alone): each must-fail case was seen
failing on a build of OODOS with its one fault put in, and passing without it:

| Case | The fault that made it fail |
|---|---|
| a record left in a changed buffer by DIAGWB.COM just before 75 is on the card after the boot | the write-back left out for A = 2 (`TYPE` showed `BEFORE`) |
| `DIAG` and `N`: `A>` again, the card's image unchanged | N taken as Y (the diagnostics ran) |
| block 23 erased: the message, `$FF00`, and a program's `FF FC` | `DIAGIN`'s look skipped (`$C815` came back, carry set, into the monitor) |
| `DIAG [FULL]`, `[ASK]`, both, shortened: the run's form | the options not passed (X = 0) |
| `DIAG` and `Y`: the quick run's form, its end, a key boots OODOS from the card again | the tramp jumping to `$C812` (it asked again) |

The sixth, a file or another option is the command and `?`, passes on the built code. DIAGWB.COM
(`oodos/sys/test/diagwb.s`) writes a record of an open file again and calls 75 with A = 2 without closing it, since a
program's end (the warm boot's 48) or a close writes everything back anyway, so the CCP's `DIAG` alone could never
show the write-back missing. Block 23 is erased by a second flash line over it in the machine's text, so
`oodos_rig.h` needn't change.

**Expectations that would change, asked first (D3c-1):** OODOS's interface version 9 to 10, as P2-1 decided, is
seen by test_oodos_clock (`INFO` and `ALIVE` `09 0F`), test_oodos_input (`FINFO`), test_oodos_video (two `09 0F`),
test_oodos_sysinfo (`FINFO 09 0F`; the six golden reports' `OOLIB interface 9`) and, through a patch of `FT_INFOX`'s
`LDA #9`, test_oodos_gfx's and test_oodos_sysinfo's interface-8 cases, which look for the 9. None is changed yet.

**The gate** (`tools/check.sh changed main`, 63 suites): every suite, step and e2e run passes but those five, which
fail on exactly the assertions above. Main moved meanwhile (B0, `aa74787`: hw/design.md and hw/modules.md only);
not merged.

**D3c's review, round 1, T1–T7 (2026-11-14), fixed as the owner decided.** Each fix with a test had it seen failing
on the round's tip (`53ec6af`) first:

- **T1:** `ROMDIAG` leaves `$C800`'s return address on the fresh stack (above). Test: block 23 with another
  `DG_VERSION` (a second flash line over it): `DIAG`, `Y` restarts the machine and the card boots OODOS to `A>`; on
  the tip it ended in the monitor through `$0100`.
- **T2:** `DIAGOPT` goes on to the tail's next `[` at a `]`, so every list is checked: `DIAG [FULL] [LOOP]` is the
  command and `?` (on the tip it asked `(Y/N)?`).
- **T3:** a case with OODOS's `ROMVER` poked to 0.13: the message, `$FF00` and a program's `FF FC`. Seen failing on a
  build with `DIAGIN`'s compare of `$801C` against `ROMVER` removed (the diagnostics ran).
- **T4:** the no-diagnostics case's check of W2 after the call dropped (it couldn't fail: STUBRET puts the caller's
  W2 back on every BDOS return, whatever the call left in it).
- **T5:** a tab separates the option words as a blank does: `DIAG [FULL<tab>ASK]` (on the tip, the command and `?`).
- **T6:** the message is `No diagnostics for this BIOS in the flash (BIOS 0.14 or later)`; the User's Guide's
  chapters 4 and 6 and test_oodos_utils_rom's two checks of it changed with it.
- **T7:** comments: `oodos/Makefile`'s and `tools/test-map.txt`'s oohw notes say SYSINFO alone; hw/design.md's DMA
  note cites `hwprobe.s` for the ID byte's read.

#### B2: DMA revision 2 ####

**Proposed, emulated (2026-11-15).** The bus work's step B2 ([hw/design.md, B2: as built](design.md#b2-as-built))
moves the ROM's DMA tests to revision 2's layout, BIOS 0.15 with them (`BIOS_VMIN` 15; `DG_VERSION` stays 1, so
`DG_LINKED` refuses 0.14's diagnostics beside the new BIOS). B2 rewrites blocks 31, 29, 23, 22 and 21, so the flash
is written whole.

- **The revision checks** (`HAVEDMA`, stage 8's `CARDIS`, `diag21.s`'s SD3 and SD4) take revision 2 through
  `HW_REV`, which with HW_PROBE's rule means `$82` exactly. A revision 1 controller makes stage 8 `SKIP` and NB3, V7,
  S3, SD3 and SD4 say `NO DMA CONTROLLER`.
- **The SELECT rule.** Each stage or test that drives a channel saves CONTROL, selects its channel before the first
  of its registers, and puts CONTROL back on every way out: NB3 (SELECT 3), stage 8, V7's `DMA1GO` (1), S3 (2),
  SDSTUCK, SD3 and SD4 (0). Stage 8 writes SELECT 3 itself after D1, whose loop leaves the window on its last
  channel, and again after D5, which writes CONTROL itself. Without the first, D2–D4 still pass, on channel 0, since
  memory to memory works on any channel; what fails is D5's terminal-count check (`NO TERMINAL COUNT IN STATUS`,
  stage 8 `FAIL`), as the golden run shows (corrected 2026-11-15, the owner's answer 4: the plan had expected D2 to
  fail). D5's burst of one is `$07`. `DMAWAIT` polls `DMA_CTRL`
  under its caller's SELECT.
- **D1** reads the ID, then each channel through SELECT 0–7: ADDR and DEST all 24 bits, COUNT, MODE and CARD (bits
  4–0), each with two patterns; `$03`, `$0B` and `$0D–$0F` must read `$FF`. A channel whose window reads `$FF` at
  every offset and drops a pattern counts as not fitted; any other mix fails, naming the channel and the offset.
  The count is on D1's line, `ID $82; REGISTERS READ BACK ON 4 CHANNELS` in B2 and `ON 8 CHANNELS` since B3, with no
  ROM change (BIOS 0.15). A later diagnostics item (B3, the owner's answer 3): D1 writes and reads back each channel
  alone, so it can't see SELECT's top bit lost, channels 4–7 answering as 0–3; an alias pass (each channel's ADDR
  written with its number, then all eight read) would. Its not-fitted path can no longer run on the emulator, which
  fits eight; B2's golden ran it (answer 4).
  Each CARD goes back to its reset value afterwards, not 0. CONTROL's BURST and SELECT bits are tested both ways with
  the master off, and bit 7 written 1 reads 0.
- **QUIETM** (each block's put-back) stops all eight channels and puts each CARD back, computed (7, 9, A, then none)
  rather than read from a table, since each of its five expansions would need its own; CONTROL is kept in Y.
- **Measured on the emulator (B2's U3):** D4 4,096 cycles, as before (memory to memory never polls); V3 119,460; S9
  2,050; SD4 5,829 KB a second, against 6,214 on revision 1 (`test_bios_diag` holds it above 1,000 and below 6,991);
  a quick run 56.5 s, as before. **A full run 165.6 s** (measured 2026-11-15, the owner's answer 3: 165.9 s on main
  `c4ad400`, the fast preset and the same case, `test_bios_diag`'s
  `c815_with_the_token_runs_a_programs_options_whatever_the_switches`; the card-image case's full run 164.7 s before
  and 164.4 s after). B2 adds a poll cycle a take to SD4, V7 and S3, and D1's channels 4–7, and still the run is
  0.3 s shorter: no bound in the suite times a full run.
- **Sizes after:** block 22 13,723 bytes (2,661 free), block 21 8,236, block 23 8,211, block 31's code to `$E407`
  (`DMA3RUN` dropped). OODOS (still 0.10): block 61's code to `$B74C` (+68), block 62's resident part to `$F5F0`
  (+19), 527 bytes free.

#### B4: 16-bit transfers ####

**Proposed (2026-11-16).** The bus work's step B4 ([hw/design.md, B4: as built](design.md#b4-as-built)) makes CARD's
WIDE live in the emulator: a word a transfer, on D0–D15, where the card takes words. It changes no ROM byte: the
BIOS stays 0.15, and no diagnostic sets WIDE, so every figure above holds (D4 4,096 cycles, SD4 5,829 KB a second).

- **What the diagnostics can't see.** The CPU and every byte cycle use D0–D7, so no stage reaches D8–D15 on real
  hardware: a stuck or crossed line there passes the whole run. That is harmless while no software sets WIDE (the
  owner's answer 8).
- **A later item, with a later BIOS (0.17 or after; 0.16 is B5's),** beside B3's D1 alias pass: a word pass in D3,
  a WIDE copy between two blocks of one parity, checked by the CPU byte for byte, which fails on a D8–D15 line stuck,
  open or crossed; and, if the SD card comes to take words, a word reading beside SD4's byte one. It comes with the
  step that has the ROM and OODOS set WIDE.
- **QUIETM** already writes every CARD whole, so a WIDE left on a channel under the monitor is cleared on the
  diagnostics' way out, as Break clears it.

<a id="plan2-books"></a>
### The books ###

**The Technical Reference:**

- **Chapter 2:** the flash's table: blocks 0–20 erased, 21–23 the diagnostics.
- **Chapter 3:** the entry points' table: `$C812`, the diagnostics after `Y`; `$C815`, the diagnostics for a
  program that has asked already (A = `$A5` and Y = `$5A`, X the options; anything else is `$C812`), the table's last
  spare; "Reset and the flash": switch 19
  and the prompt; the listings of `bios.s` moved with it.
- **A new chapter 15, "Diagnostics"** (decided, P2-7): the
  three entries, the stages, what each tests and never does, the lights, the screen and serial output, the end and
  the way back, the times. Chapter 14 (the emulator's notes) gets its line: the WebUI's panel sets switch 19.
- **Chapter 12:** switches 16–19 as the diagnostics read them (at the switch-19 and `C812R` entries); DISPLAY's
  codes; under Reset, that the BIOS turns the breakpoint off at reset only when BPADDR is P3's `$BD1A5` (LL1), so a
  breakpoint set before START still catches the boot at any other address.
- **Chapter 13, Apple II mode: no change,** checked against plan 2: the core never writes MODE, and nothing changes
  `$C806` or `apple.s`; the two ways into the mode (`C806R`, function 75 with A = 1) are as they were; Ctrl-Reset
  takes the IIe ROM's vector, never the flash's, so it can't reach the switch check; "only a hard reset leaves the
  mode" still holds, and a hard reset with switch 19 up shows the prompt before the boot, which is chapter 3's to
  say. The memory the core overwrites (all of card memory, the IIe's character ROM image at `$1E0000` with it, and
  RAM) is written afresh by `$C806` each time the mode is entered.

**The Programmer's Guide:** function 75's entry gains A = 2 and X = `$FC`, since interface 10.

**The User's Guide:** chapter 4 gains `DIAG`, beside `WOZMON` and `APPLE2` (forms, the prompt, what is lost, the
boot after, the error with no core), and in the chapter's opening list; chapter 2's list of the built-ins too. There is no DIAG utility entry: D2's
goes with DIAG.COM. SYSINFO's entry is as D1 left it.


<a id="plan2-questions"></a>
### Questions for the owner, decided ###

**Decided (2026-11-14, the owner): every one as recommended**, after review LL1–LL5, whose fixes are in place above.
The alternatives are kept for the record.

- **P2-1, the launcher. Decided:** the CCP built-in `DIAG` calling function 75 with A = 2 (OODOS's interface
  version to 10). *Alternative (not chosen):* a small `DIAG.COM` and no OODOS change, with answer 1's exception grown
  to let it write W3, VEC and the interrupt enables.
- **P2-2, `$C815`. Decided:** the jump table's last spare becomes the program's entry: the two-byte token, A = `$A5`
  and Y = `$5A` (LL2), the options in X, no prompt; anything else asks as `$C812` does. Later entries go through one
  dispatching entry (LL5), built in B5 at `$C818`. *Alternative (not chosen):* OODOS jumps to `$C812`, which asks
  a second time.
- **P2-3, the flash. Decided:** blocks 21–23 for the diagnostics (about 27 KB used of 48), 0–20 erased (since B5,
  0–5 the IIe images and sets).
  *Alternative (not chosen):* blocks 20–23, a block spare for a later card's tests.
- **P2-4, the options. Decided:** switch 16 up for the interactive tests (18 full and 17 loop, as before) at the
  switch-19 and `C812R` entries; from `A>`, only what is typed, `DIAG [FULL]` and `DIAG [ASK]` (LL3), carried through
  WAIT3. *Alternative (not chosen):* the panel's switches only.
- **P2-5, the way back. Decided:** both: a key boots (OODOS comes back from the card); Esc or EXAM is the monitor,
  through the new internal label `MONBOOT` after the BIOS's copy, with no splash and no SD boot (not a jump-table
  entry). *Alternative (not chosen):* the boot only.
- **P2-6, `feat/diag-d2`. Decided:** kept until D3b merges, then deleted by the coordinator; its record is
  [D2: as built](#d2-as-built) here. *Alternative (not chosen):* kept for good.
- **P2-7, the books' chapter. Decided:** a new chapter 15, "Diagnostics", in the Technical Reference.
  *Alternative (not chosen):* a section of chapter 3.

**Review LL1–LL5 (2026-11-14), fixed as the owner decided:** LL1, the BIOS's RESET writes BPCTRL 0 with the console
card fitted only when BPADDR is P3's `$BD1A5` (the owner's option B), so other breakpoints keep working
([stage 13](#plan2-card-tests)); LL2, `$C815`'s two-byte token; LL3, the
switches only at the switch-19 and `C812R` entries, typed options at `A>`; LL4, the VIA in the run's put-back; LL5,
D3a's "block 21 blanked" case and the note on later jump-table entries. Each has its must-fail case in D3a.

D2's questions D2-1 (DIAG.COM's size), D2-2 (the cards) and D2-3 (S4's march) are moot with DIAG.COM.


## What the hardware gives ##

Checked against `backplane.inc` and the emulator (2026-11-13, main 8877ba7).

**ID bytes.** Every module with registers has an ID byte at `$C000 + ID × $80 + $7F`: the module ID in the high
nibble, the revision in the low ([design.md](design.md#north-bridge-registers)). An address nothing answers reads
`$FF` in the emulator (`Decoder::UNMAPPED_READ`); on the backplane the data lines' weak pull-ups (for /IACK) should
give `$FF` too, but that isn't measured.

| ID | Module | ID byte | Value now | Equate | Notes |
|---|---|---|---|---|---|
| 0–5 | free (memory by address since B1) | none | | | their I/O blocks `$C000–$C2FF` are unused. The RAM card, ROM A and ROM B answer by address and have no ID: the RAM is found by memory tests alone, and ROM B blank reads `$FF` (B6) |
| 6 | serial, parallel and VIA | `$C37F` | **none defined** | | the TL16C552A card isn't built. The emulator's stand-in 6551 mirrors its four registers through the block, so `$C37F` reads the 6551's control register ([answer 6](#the-owners-answers)). The VIA at `$C340` has no ID of its own |
| 7 | mass storage (SD) | `$C3FF` | `$71` | `SD_ID_V1` | |
| 8 | DMA controller | `$C47F` | `$83` | `DMA_ID_V3` | revision 3 since BIOS 0.24 (revision 2's `$82`, B2, and revision 1's `$81` are taken as no controller) |
| 9 | video | `$C4FF` | `$91`, `$92` | `VIDEO_ID_V1`, `VIDEO_ID_V2` | BIOS 0.13 and OODOS drive revision 2 alone; `backplane.machine` has `rev=2` |
| A | sound | `$C57F` | `$A1`, `$A2` | `SOUND_ID_V1`, `SOUND_ID_V2` | the BIOS takes any `$Ax` (`SOUND_TYPE`) |
| B | USB, game port, speaker | `$C5FF` | `$B1` | `USB_ID_V1` | |
| C | Disk II controller | `$C67F` | `$C1` | `DISK2_ID_V1` | only `$C600–$C60F` are switches; `$C67F` is the ID alone (`disk2_card.h`) |
| D | north bridge (no card) | `$C6FF` | `$D2` (B7; `$D1`, revision 1, the emulator's `revision=1`) | `NB_ID`; the values `NB_ID_V1`, `NB_ID_V2` (and oohw's `HW_NB_ID`, `HW_NB_ID2`) | `BackplaneBridge::ID`, revision 2 by default; STATUS bits 4–7 repeat the revision |
| E | console (front panel) | `$C77F` | `$E1` | `CONSOLE_ID_V1` | |
| F | reserved: the idle bus's ID, never a card's (B6) | | | | nothing is defined at `$C780–$C7FF` |

**Other registers the tools read for SYSINFO,** all plain reads with no side effect in the emulator:

| Register | What it says |
|---|---|
| `NB_STATUS` (`$C686`) | bit 0 booted from RAM (/BOOTSEL), bit 1 the last reset was power-on, bits 4–7 the bridge's revision |
| `NB_RTCCTL` (`$C687`) | `NB_RTC_LOST`: the DS3231's oscillator stopped (OSF), so the time is invalid. This is the nearest thing to a battery flag: the DS3231 has no battery-low bit. `NB_RTC_BUSY` |
| `NB_RTCREG`/`NB_RTCDATA` | the DS3231's temperature (`$11`, `$12`) and aging (`$10`). Writing RTCREG starts an I²C read (BUSY). The emulator's temperature is always 25.00 °C |
| `VIDEO_MEMSIZE` (`$C4BF`) | card memory in 64 KB units: 32 for 2 MB. Card memory past it reads `$FF` and ignores writes ([video-rev2.md](video-rev2.md)) |
| `SOUND_CODECS` (`$C55D`) | revision 2: `$83`, bit 7 an ES5503 (`SOUND_CODEC_DOC`), bits 0–1 raw PCM and MP3. *Gone with revision 3 (2026-11-24, OODOS 0.17): SYSINFO reads no sound register; its SOUND section is function 82's `SN_IDENTIFY` and `SN_INFO`* |
| `USB_DEVICES` (`$C5B2`) | bit 0 a keyboard, bit 1 a mouse, bit 2 a gamepad (reserved) |
| `SD_STATUS` (`$C381`) | `SD_PRESENT`, `SD_READY`, `SD_BUSY` |
| SD `IDENTIFY` (`SD_IDENTIFY`, `$EC`) | one sector: the card's sectors, type (SDSC, SDHC, SDXC), write-protect and FAT-found flags, the firmware's version, a name, and units 1–7 with their sizes, flags and file names (`sd_card.h`) |
| `CONSOLE_SWR`, `CONSOLE_PANEL` | the 20 switches; HALT/ENABLE and S INST/S BUS CYCLE. The keyswitch's LOCK isn't readable |

**Time bases.** The CPU clock can't be measured against itself, so the VIA's timers (which count PHI2) don't
measure it. Two independent ones do:

- **The DS3231's second** (its own 32 kHz crystal, about ±2 ppm). `NB_SEC` changes once a second. In the emulator
  the RTC counts emulated cycles, so a measurement there reads exactly 7,159,090 Hz.
- **The video frame:** 800 × 525 pixel clocks at 25.175 MHz, 16.683 ms, 59.94 Hz; 119,437 CPU cycles at
  7,159,090 Hz (`video_card.h`: `LINE_CLOCKS`, `LINES`, `PIXEL_HZ`). The pixel oscillator's tolerance isn't known
  (a typical crystal oscillator is ±50 ppm).

**What can't be detected,** because the hardware defines no way to: a digital joystick (each switch closes to
ground and pull-ups hold the rest at 1, so an empty port reads as a stick with nothing pressed), a paddle (an
unplugged one is expected to read 255 steadily, but that isn't known), the VIA apart from the serial card, a RAM or
ROM module except by its memory, and the keyswitch's position.


## Card discovery ##

One rule, in the library and the ROM core alike: **a card is fitted when its ID byte's high nibble is its module
ID; its revision is the low nibble.**

- **Only the ID byte is read** to find a card. A card whose ID doesn't match is never touched again: its block
  isn't read or written. Nothing is inferred from side effects (a register that reads back, a mirror, a timing).
- **An empty slot can't be mistaken for a card:** `$FF` has the high nibble `$F`, and module F has no card.
- **A known revision** gets that revision's tests. **An unknown one** (a later card) is listed with its revision,
  and its tests are skipped with "revision n: not known to this DIAG"; nothing past the ID byte is touched.
  Revision 1 of the video card is listed and skipped the same way, since BIOS 0.13 and OODOS no longer drive it.
- **No I/O block without an ID byte is read:** not `$C000–$C2FF` (RAM and ROM modules have none) nor `$C780–$C7FF`.
- **The serial card** is the exception: it has no ID yet. Its `$C37F` is read like any other; a high nibble other
  than 6 is reported as "the stand-in 6551 (no ID register)", and nothing else of the block is touched beyond what
  the console already does. From D1 the card's ID is `$61` ([answer 6](#the-owners-answers)), and a real card is found by the rule.
- **Memory modules** are found by the ROM core's memory tests: a RAM module that isn't there reads `$FF` and drops
  writes in the emulator, so all 16 of its blocks fail the same way, which the core reports as "RAM B (blocks
  16–31): not answering" rather than 16 failures. On the backplane a missing module's reads float to what the
  pull-ups give; that isn't measured. Under OODOS the fitted memory is function 72's figure, not a probe.
- **The CPU (review CC1):** only the ROM core tests it. `$EB` is XBA on a 65C816 and a one-byte, one-cycle NOP on
  the W65C02S (WDC's datasheets; the emulator's W65C02S does the same): `LDA #1`, `XBA`, `LDA #2`, `XBA` leaves
  A = 1 on a 65C816 and 2 on a W65C02S. The OS build can't use it: `oodos/tools/rules.py` gives `$EB` the mode
  `bad` (an undocumented NOP), so the rules gate would fail DIAG's and SYSINFO's builds. SYSINFO names the CPU the
  design has, the W65C02S, and the BIOS isn't gated, so the core keeps the test.
- **Reading an ID byte twice (review CC5).** An empty slot may float, and a floating bus tends to return the last
  byte the CPU fetched, the operand's high byte: `LDA $C67F` on an empty Disk II slot would then read `$C6`, which
  looks like the Disk II at revision 6. So each ID byte is read twice by instructions whose last fetched byte
  differs, and a card is accepted only if both reads agree: `LDA base+$7F` (last fetched byte the address's high
  byte), then `LDA base+$7F-$FF,X` with X = `$FF`. For a module with an even ID (ID byte at `$xx7F`) the second
  read's operand is in the page before and crosses into it, and on the W65C02S the extra cycle of a page crossing
  reads the last instruction byte again (WDC's datasheet), so the bus last held the page before's high byte. For an
  odd ID (`$xxFF`) both reads end on the same high byte, but every such byte is `$Cn` and no odd module is `$C`, so
  a floating read fails the nibble test anyway. Only the Disk II (module C) is at risk, and the second read catches
  it. Whether the backplane floats at all, or the pull-ups give `$FF`, isn't measured.

| Routine | Reads |
|---|---|
| `HW_PROBE` | the ID bytes of modules 6–E, each twice as above, nothing else |
| the core's `CPUTEST` (ROM only) | the XBA sequence above |


## SYSINFO ##

*Plan 2: unchanged, as D1 built it ([D1: as built](#d1-as-built-2026-11-13)).*

`SYSINFO.COM` under OODOS. It writes nothing anywhere but its own TPA and the console, so it is always safe to run.
It prints one report, paged at the console's 30 lines (a key for the next page); `SYSINFO /ALL` prints it without
pausing (for `SUBMIT`, redirection and the tests), and `SYSINFO section` prints one of `SYSTEM`, `CARDS`, `VIDEO`,
`SOUND`, `STORAGE`, `INPUT`, `CLOCK`, `PANEL`.

Where each line comes from:

| Line | Source | Touches the hardware? |
|---|---|---|
| CPU and its clock | the W65C02S, the design's CPU (no opcode test: CC1); `HW_CLOCK` against the DS3231 and against the event area's frame counter (function 80) | VIA timer 2, the program's; `NB_SEC` read |
| ROM BIOS | the word after `BACKPLANE BIOS ` in the ROM's copy in RAM block 63, copied into the TPA by function 83's `DM_COPY` (a physical source may be anything) and searched, as OODOS's boot status does | no |
| OODOS, its BIOS, memory | function 72 (`O_VERSION`) | no |
| OOLIB's interface | function 80's `FT_INFO` | no |
| OOUI.BNK | `A:OOUI.BNK`'s record 0: `'OUB'`, the format, the interface version, the blocks ([ooui.md](ooui.md#u3a-ooui-as-a-banked-library)) | no |
| Memory free | functions 53 and 57 (`MC_MAX`, then `MC_FREE` at once) | no |
| Cards | `HW_PROBE` | ID bytes ([answer 1](#the-owners-answers)) |
| Video | function 83's `DM_INFO` (card memory, the program's pages); `VIDEO_MEMSIZE` agrees | ID, MEMSIZE |
| Sound | function 82's `SN_INFO` (revision, codecs, parts free) | no |
| Storage | the drives from the BIOS's DPBs (functions 14 and 31) and their free space (46); the card from `IDENTIFY` | `IDENTIFY` ([answer 1](#the-owners-answers)) |
| Input | `USB_DEVICES`; the event area's controllers and paddles (function 81, layout 2) | DEVICES |
| Clock | function 105 for the time; `NB_RTCCTL`'s LOST; the temperature through RTCREG | RTCCTL, RTCREG ([answer 1](#the-owners-answers)) |
| Panel | `CONSOLE_SWR`, `CONSOLE_PANEL` | reads |

A sample, from `backplane.machine` (the versions, the SD lines and the time are illustrative; kept as it was when
written, so BIOS 0.15 and interface 10, where B5's build says 0.16 and 11):

```
A>SYSINFO /ALL
OO-1 SYSTEM INFORMATION                                   2026-11-13  14:02:37

SYSTEM
  CPU        W65C02S at 7.159 MHz: 7,159,090 Hz by the clock chip,
             7,159,1xx Hz by the video frame
  ROM BIOS   0.15            OODOS 0.10, its BIOS 0.2     OOLIB interface 10
  OOUI.BNK   A:, format 2, interface 3, 3 blocks
  MEMORY     1,024 KB: 960 KB of RAM and the video card's 64 KB aperture
             for programs: a 47K TPA; banks 1-5, 320 KB (320 KB free);
             banks 9-B, 192 KB
  BOOTED     from the flash, at power-on

CARDS
  ADDR   ID   CARD                            REVISION
  $C300  --   serial: the stand-in 6551 (no ID register)
  $C380  $71  mass storage (SD)               1
  $C400  $82  DMA controller                  2
  $C480  $92  video                           2
  $C500  $A3  sound                           3
  $C580  $B1  USB, game port and speaker      1
  $C600  $C1  Disk II controller              1
  $C680  $D2  north bridge                    2
  $C700  $E1  console (front panel)           1

VIDEO      2,048 KB of card memory (MEMSIZE 32); the program's 1,536 KB
SOUND      revision 3, firmware 1.1 build 1 (image A)
             8,192 KB of store, 8,192 KB free (MEMSIZE 128)
             two SIDs (6581, 6581), the 6510, an ES5503
             raw PCM, MP3, EQ, the vis page
             the tone generator, firmware updates
             (FEATURES $FF, FEATURES2 $07)
             free: tune, stream, music
STORAGE    SD card: SDHC, 7,733,248 sectors (3,776 MB), FAT, firmware 1.0
             unit 1 BOOT.BIN     44 sectors   read-only
             unit 2 OODOS.IMG    16,384 sectors
           drives  A: 8M (7,912K free)   B: 8M   M: 128K
INPUT      USB keyboard, USB mouse
           game port: paddles 127 127 255 255, no button down
           joysticks 1 and 2: nothing pressed (a port can't tell an empty
           socket from an idle stick)
CLOCK      2026-11-13 14:02:37, the oscillator kept time; 25.00 C
PANEL      switches $00000, HALT/ENABLE at ENABLE, S INST
```

**Size:** about 4 KB of code and text, plus the library modules it takes (about 1.2 KB).


## DIAG.COM ##

***Replaced by plan 2 (2026-11-13, the owner's redesign).*** DIAG.COM was built in D2 on `feat/diag-d2` and doesn't
merge: its tests become the ROM's ([the card tests, as ROM tests](#plan2-card-tests)), and `DIAG` at `A>` becomes the
launcher ([the DIAG launcher](#plan2-launcher)). Why: under OODOS it couldn't reach OODOS's memory, the console's
card memory or a DMA channel of its own, and half of its 22 KB was OODOS's way round the hardware (the claims, the
event queue, the W1 contract and a layout around W1's window, ^C, CC3's put-backs). In the ROM each test is the
direct one. This section is plan 1's, kept as the record; D2's as built is [below](#d2-as-built).

`DIAG.COM` under OODOS: `DIAG [area ...] [/FULL] [/I] [/WRITE] [/LOOP] [/?]`.

- **Areas:** `NB`, `MEM`, `DMA`, `VIDEO`, `SOUND`, `SD`, `USB`, `SERIAL`, `DISK2`, `PANEL`; none is all of them.
- **`/FULL`:** the march test with all four backgrounds, and the march on card memory too (below); about three
  times as long. It also runs S6 (all of wave RAM rewritten) and, with `/I`, P3 (the CPU halted), which the
  quick run leaves out (review CC6).
- **`/I`:** the interactive tests, which ask the user to do something (press a key, move the mouse, press CONT).
- **`/WRITE`:** the tests that write the SD card. DIAG says what it will write and asks for `Y` first; any other key
  skips them.
- **`/LOOP`:** run again until a key, with a pass count.
- **The return code** (function 108, `P_CODE`) is the count of failures, 0 for none, so a `SUBMIT` file can test it.

Each test prints one line: its name, then `PASS`, `FAIL`, `SKIP` with the reason, or `INFO` for a measurement with
no limit. A failure adds a line saying what was seen and what was expected. The summary ends the run.

**Memory DIAG may test** (the owner's "RAM that OODOS doesn't own"):

- the TPA from DIAG's end to `$BFFC`, its own;
- the blocks functions 53–58 give it, banks 1–5 (blocks 4–23), as many as are free; each is allocated, tested and
  freed (58 at the end, and the warm boot frees them anyway);
- banks 9–B (blocks 36–47), the running program's under interface 8;
- the video card's program pages, `$040000–$1BFFFF` (1.5 MB), through aperture slot 1 (`GX_VMAP`).

It reaches blocks through W1 with OOLIB's `GX_BLOCK` and card memory with `GX_VMAP`, under the W1 contract, so its
code and data stay in `$0300–$3FFF` (DIAG.COM must stay under about 15 KB) and `$8000–$BFFC`, and `GX_W1BACK` puts
block 1 back. It writes no window itself.

**The tests,** by area:

| Test | What it does | Pass | Fail means |
|---|---|---|---|
| **North bridge** | | | |
| NB1 | ID `$Dx`; STATUS bits 4–7 equal the ID's revision | they agree | the bridge (or the data bus) answers wrong |
| NB2 | `DM_FILL` writes a block's number into the first bytes of each block DIAG may map; `GX_BLOCK` maps each in W1 and reads it back | each block shows its own number | a window bit (A14–A19) stuck or two blocks aliased |
| NB3 | reads IRQL and IRQH 1,000 times over 10 ms (plain reads: the poll the dispatcher makes, which acknowledges nothing) | no bit of a module `HW_PROBE` didn't find is ever 0 | a stuck /IRQ line or an empty slot pulling it |
| NB4 | the RTC: BUSY clears within 1 ms; SEC steps by one each second for 3 s; LOST clear | as said | LOST set: the time must be set (a warning, not a failure) |
| NB5 | the CPU clock against the DS3231 (`HW_CLOCK`) | within 0.1% of `HZ` (8,181,818 Hz; 7,159,090 before BIOS 0.26) | the crystal or the divider |
| NB6 | the CPU clock against the video frame | within 0.1% | the pixel oscillator or the CPU's |
| **Memory** | | | |
| M1 | the TPA, by the CPU: address in address, then the march | no error | a bad cell in blocks 0–2 |
| M2 | the free blocks of banks 1–5: address in address | no error | the block and offset, the bits wrong |
| M3 | the same blocks: the march, background `$00` (`/FULL`: four) | no error | the block and offset, the bits wrong |
| M4 | banks 9–B: M2 and M3 | as M2, M3 | as M2, M3 |
| M5 | the program's card pages through slot 1: address in address (`/FULL`: the march) | no error | the card address, the bits wrong |
| **DMA** (through OODOS's functions: every channel is OODOS's) | | | |
| D1 | ID `$81` | | |
| D2 | channel 3: `DM_FILL` 2 KB of a pattern into a tested block; the CPU reads it | the pattern | the fill path |
| D3 | channel 3: `DM_COPY` 2 KB between two blocks, both directions | the copies agree | the copy path |
| D4 | D2 timed by VIA timer 2 | 2 cycles a byte, give or take the call's own cost | the controller stealing more cycles than it should |
| D5 | channel 0: `DM_LOAD` DIAG.COM's own records into a block; the same records read by `F_READ` (20) into the TPA | they agree | the SD card's DMA path |
| D6 | channel 1: `DM_VWRITE` 4 KB to the program's card pages, `DM_VREAD` it back, and the same bytes read through slot 1 | all three agree | the video port's DMA, or the aperture |
| D7 | channel 2: `SN_LOAD` 4 KB into the card's RAM (6510 claimed); the 6510 sums it and reports the sum | the sums agree | the sound card's DMA path |
| **Video** (revision 2) | | | |
| V1 | ID `$92`; MEMSIZE at least 28 (1.75 MB: the console's and Apple II mode's parts and some of the program's) | | |
| V2 | the registers a program may write ([oolib.md](oolib.md), "The registers a program may write"): BORDER and layer 1's, with layer 1 off, written and read back, then put back, in one vertical blank | each reads back | a register bit |
| V3 | the beam: LINE goes 0–524 and STATUS's vertical blank comes every 119,437 cycles ± 0.1% | | the card's timing |
| V4 | slot 1 against the port: a pattern written through slot 1 and read through the port (`DM_VREAD`), and the reverse | they agree | the aperture's or the port's address decode |
| V5 | past MEMSIZE: the program can't map it, so this is the ROM core's | | |
| V6 (`/I`) | a test card on layer 1 (colour bars, a grid), the user answers Y or N | Y | |
| **Sound** (claims the 6510, the stream and the ES5503; skipped if any is held) | | | |
| S1 | ID `$A1` or `$A2`; `SN_INFO` agrees; CODECS `$83` on revision 2. *Since BIOS 0.21 the ROM's stage 10 drives the card: its S1 reads `$A3`, the only card; `$A1` and `$A2` went with revisions 1 and 2 ([below](#the-rom-bios-021-sound-card-revision-3))* | | |
| S2 | the 6510 test program (below) runs and answers its first byte within 0.5 s | | the 6510, its reset vector, the mailbox to the host |
| S3 | the mailbox both ways: 256 bytes sent with `SN_SEND`, each echoed | all 256 | a mailbox bit |
| S4 | the card's RAM, tested by the 6510 itself, apart from its code and the vectors | no error | the card address and bits, sent back |
| S5 | the SIDs, by the 6510: voice 3's oscillator and envelope read back from OSC3 and ENV3 on SID A and SID B | they change as set | a SID or its address decode |
| S6 (`/FULL`) | revision 2: wave RAM, 128 KB, through DOCDATA with AUTOINC (address in address): every byte of it written, with the ES5503 claimed and its oscillators halted | no error | the wave RAM address and bits |
| S7 | revision 2: a 4 KB raw PCM stream at 8,000 Hz (silence): STATE goes buffering, playing, ended; POS counts 8,000 frames a second ± 0.5% against the DS3231 | | the card's sample clock or its FIFO |
| S8 (`/I`) | a tone on each SID and on the ES5503; Y or N | Y | |
| **Storage** | | | |
| SD1 | ID `$71`; STATUS PRESENT and READY | | |
| SD2 | `IDENTIFY`: the type is 1–3, the size not 0, the FAT flag set (why it can't collide with OODOS: [answer 1](#the-owners-answers)) | | a card the firmware can't read |
| SD3 | read speed: `DM_LOAD` of 64 KB of DIAG.COM (repeated) timed | `INFO`, KB a second | |
| SD4 (`/WRITE`) | a 64 KB file `DIAG$$$.TMP` on A: written with a pattern by `F_WRITE` (21), read back by `F_READ` (20), erased by `F_DELETE` (19) | the same bytes | the write path |
| **USB** | | | |
| U1 | ID `$B1`; DEVICES | `INFO` | |
| U2 | the game port: the paddles settle (each reads the same value twice, 20 ms apart, with the controllers in the event area) | `INFO` with the values | |
| U3 (`/I`) | keys: "press A, then Esc", seen in the event queue | | |
| U4 (`/I`) | the mouse moved and each button pressed; each paddle button | | |
| U5 (`/I`) | the speaker: `SN_BEEP` at 1 kHz; Y or N | | |
| **Serial and VIA** | | | |
| SR1 | the card's ID, `$61`; no card, `SKIP` | | the card's CPLD |
| SR2 | the VIA's timer 2 counts: two reads 1,000 cycles apart differ by 1,000 ± 20 | | the VIA or PHI2 to it |
| SR3 (`/I`) | each joystick direction and fire, on both ports | | a stick or its line |
| SR4 | the TL16C552A (BIOS 0.25): COM2 in its internal loopback (MCR bit 4), 256 bytes, then put back. COM1 is the console and is left alone | | COM2's UART: a bit lost or a byte not back |
| **Disk II** | | | |
| DK1 | ID `$C1`. Nothing else: any access to its switches moves the drive's stepper or motor | | |
| **Front panel** | | | |
| P1 | ID `$E1`; the switches and HALT/ENABLE shown | `INFO` | |
| P2 | the lights: a walking bit on DISPLAY with CTRL's bit 3, 0.2 s a step, then CTRL put back as it was | `INFO` (`/I`: Y or N) | |
| P3 (`/FULL /I`) | the breakpoint: BPADDR a byte in DIAG's TPA (its physical address by function 73), BPCTRL a read that halts; "the CPU will halt: press CONT"; then STATUS's HIT, LADDR and LDATA checked, BPCTRL 0, HIT cleared | they match | the comparator or the latch |

**P2 and P3 can't be left half done (review CC3).** A ^C, or a warm boot, in the middle of either could leave CTRL's
bit 3 set (the lights stuck on DISPLAY) or a breakpoint armed on an address in DIAG's TPA, which would halt the next
program that reads it. So DIAG sets bit 3 of the console mode first (function 109, `C_MODE`: ^C then doesn't end
the program), saves CTRL and BPCTRL, runs the test, puts CTRL and BPCTRL back (BPCTRL 0, STATUS's HIT cleared),
and only then puts the console mode back. Break or a reset in between still can't be caught: Break enters the
monitor, which leaves BPCTRL alone, and a /RESET keeps BPADDR and BPCTRL ([chapter 12](../docs/oo1-technical-reference/12-front-panel.md#reset)),
so the User's Guide's entry for DIAG says to turn the breakpoint off (`C70B: 00` at the monitor) after a P3 that
was broken into.

A sample, quick, with a fault injected at physical `$A1234` bit 3:

```
A>DIAG
OO-1 DIAGNOSTICS 0.1   quick, nothing destroyed   (DIAG /? for the options)

NORTH BRIDGE $D2
  NB1  ID and STATUS agree, revision 2 ......................... PASS
  NB2  W1 shows each of 32 blocks as itself .................... PASS
  NB3  no interrupt line stuck ................................. PASS
  NB4  the clock chip ticks; the time is valid ................. PASS
  NB5  CPU 7,159,090 Hz by the clock chip (+0.000%) ............ PASS
  NB6  CPU 7,159,1xx Hz by the video frame (+0.00x%) ........... PASS
MEMORY
  M1   TPA $5800-$BFFC, 26,620 bytes ........................... PASS
  M2   banks 1-5, 20 blocks, 320 KB: address in address ........ PASS
  M3   banks 1-5: march, background $00 ....................... PASS
  M4   banks 9-B, 12 blocks, 192 KB ............................ FAIL
       block 40 +$1234 ($A1234): read $08, expected $00: bit 3
  M5   card memory $040000-$1BFFFF, 1,536 KB ................... PASS
DMA $81
  ...
SUMMARY  44 tests: 39 passed, 1 failed, 4 skipped (interactive: DIAG /I)
```

**The 6510 test program** (`card6510.s`, about 400 bytes, the card's own code: the 6510's opcodes, assembled by ca65
for the 6502) is shared by DIAG.COM and the ROM core. Loaded at the card's `$0200` with its reset vector, it sends
`$A5` when it starts, then answers commands from the mailbox: echo the next byte; sum a range; test a range of its
RAM (address in address, then the march) and send back the first failing address and bits; set and read back a
SID's voice 3. It never writes `$0000–$01FF` while it runs from them, so its RAM test covers `$0400–$FFF9` and
then its own pages last, from a copy it moves itself to.

**Size:** about 9 KB of code and text, plus the library modules (about 1.6 KB) and OOLIB's `GX_BLOCK` and
`GX_VMAP` with what they pull in.


## The ROM core ##

*Plan 2 keeps this section's entry (the reset's prompt, CONT and `Y`, `C812R`, the signature), its stages 0–6, its
lights and its Break handler, and replaces the rest: where it runs (three blocks, not one), stages 7–12, the switches
(16 is new), the output's sample and how it ends ([plan 2](#plan-2)).*

A dead-test-style core in the flash, which assumes no working RAM until it has tested some.

**Where it runs.** In its own flash block, ROM A block 23, through W2 (`$8000–$BFFF`), so it runs where it is,
copied nowhere ([ROM space](#rom-space)). W3 stays on the flash's block 31, the BIOS, read-only, and VEC is put on block 23 for the core's own vectors. W0 is the
block the core chose for its zero page and stack (stage 2), W1 the block under test.

**How it is entered:**

- **At reset, with switch 19 up, after a confirmation** (decided, [answer 2](#the-owners-answers), the owner's
  option A; it replaces round 1's HALT and LOCK combination: **neither HALT/ENABLE nor the keyswitch is part of the
  entry now**). Switch 19 alone can't be the entry, since it is also A19 of LOAD ADRS and an address of `$80000` or
  more may be left on the switches; so it only asks. The BIOS's RESET checks first thing, before it copies itself
  into RAM: `CONSOLE_ID` is `$E1` (read twice, as [Card discovery](#card-discovery) says) and `CONSOLE_SWR+2`
  bit 3 (switch 19) is set; then the signature (below); then it jumps to the core's **prompt**, in block 23. With
  no console card, switch 19 clear or no signature it boots as now, with no delay.
- **The prompt** shows `DIAGNOSTICS: PRESS CONT OR Y WITHIN 5 S` on the serial line and the screen, and `$A5` on the
  lights. CONT on the panel, or `Y` on the serial line or the USB keyboard, within 5 s enters the core (stage 0 on);
  any other key, or nothing for 5 s, jumps back to the BIOS's `BOOT` and boots as usual. **Nothing is written to
  RAM before the confirmation,** nor to any card but what the prompt shows itself by: the 6551's settings and the
  characters it sends, the video card's font, palette, text and layer 0 (card memory, which the boot's VINIT
  writes again anyway) and the console card's DISPLAY and CTRL's bit 3 (put back to 0 on a normal boot).
- **What the prompt may use: nothing that needs RAM.** RAM isn't trusted yet, and the point of the switch is to
  reach the core when bank 0 or F is bad. So the prompt is written in the no-RAM style of stages 0–2 (macros, no JSR,
  no zero page, no stack), reusing stage 0's screen and serial macros; it doesn't need stages 1–2 first, and
  doing them first would put 0.1 s of flash sums and the zero page search before every such boot, for nothing when
  the answer is no. The 5 s are counted from `NB_SEC`: the last value in Y, the seconds seen in X, A for each
  poll; six changes, so between 5 and 6 s. The keys are polled in the same loop: the 6551's status (a byte
  received), `USB_KEY` (bit 7, the strobe; `Y` is `$D9`, and a lower-case `y` `$F9`, taken too) and `CONSOLE_KEYS`.
- **Why CONT and not START (found in writing it in; CONT decided by the owner, [answer 2](#the-owners-answers)).**
  START can't be read: it isn't a bit in KEYS (those are LOAD ADRS, EXAM, DEP and CONT), it *is* the hard reset,
  through the north bridge ([chapter 12](../docs/oo1-technical-reference/12-front-panel.md#reset)). Pressed at the
  prompt it resets the machine: KEYS, CTRL and the rest are cleared, it leaves Apple II mode if it were on, and the
  boot starts again, which with switch 19 still up is the prompt again, without end. The BIOS can't tell that
  reset from any other (`NB_STATUS` bit 1 only says whether it was a power-on) unless the prompt first wrote a
  marker into a register a reset keeps (the console card's PADDR or BPADDR), which breaks "nothing written before
  the confirmation" and overwrites the user's panel address or breakpoint. **CONT** is in KEYS: a press while the
  CPU runs is latched there (the emulator's `ConsoleCard::apply` sets KEYS for any key, halted or not) and does
  nothing else while running (CONT acts only while halted). KEYS is cleared by every /RESET, so a CONT pressed
  before this reset can't count; the prompt also reads KEYS once at its start, to drop a press during the BIOS's
  first instructions, then watches for bit 3. LOAD ADRS would be latched too, but it copies the switches into
  PADDR as a side effect; EXAM and DEP do nothing while running, but CONT is the panel's "go on". The keyswitch at
  LOCK makes the panel's keys ignored, so then only `Y` enters.
- **`C812R` from the monitor** (decided, [answer 3](#the-owners-answers)): it prints `ALL OF MEMORY WILL BE
  OVERWRITTEN. Y TO GO ON` and waits for `Y`, since a user typing at the monitor may have work in RAM; any other key
  is the monitor again.
- **Either way** the BIOS first checks the core's signature (`OOHWDIAG` at block 23's `$8000`, read through W2), so
  a flash whose block 23 is erased (an older image, a /BOOTSEL boot with the flash erased) prints `NO DIAGNOSTICS IN
  THE FLASH` and goes on booting, or back to the monitor.

**Switches read at its start** (all on the front panel, so a machine with no console card runs the default):

| Switch | Up |
|---|---|
| 19 | at reset: the prompt, then the core if CONT or `Y` confirms it (above) |
| 18 | full: the march with all four backgrounds, and the march on the video card's memory |
| 17 | loop: run again and again, counting passes, until a key |

**Its stages, in order.** Each needs only what the ones before it proved.

| Stage | What | Needs | No RAM? |
|---|---|---|---|
| 0 | SEI, CLD; W3 on flash block 31 (`NB_ROM` \| `NB_RO` \| 31) and VEC on block 23, the core's own vectors (below); the stack pointer `$FF`; lights on (CTRL bit 3), DISPLAY `$01`; the 6551 at 19,200 baud; the screen, if the video card is `$92`: the font from flash block 30 through W1 and the palette, by unrolled loops into PDATA, the text area cleared through the port, layer 0 on | the CPU, the north bridge, the flash | yes |
| 1 | the flash's sums: blocks 23–31, each 16 KB through W1, a 16-bit sum against the table at block 23's end | stage 0 | yes: the sum is in A and Y, X the byte's index, and the block's count in the stack pointer (`TSX`, `INX`, `TXS`: S is a register, and nothing is pushed until stage 3); the loop unrolled a page at a time |
| 2 | zero page and stack: `$4000–$41FF` of block 0 through W1, march with the backgrounds `$00` and `$55` by absolute indexed loads; the first block that passes becomes W0, its `$0000–$01FF` the core's zero page and stack. Block 0 first, then 1, 2 and on, the block's number kept in S as in stage 1 | stage 0 | yes |
| 3 | from here on the core uses JSR and zero page (S set to `$FF` first). The data lines: walking 1s and 0s at the first byte of each RAM module's first block (0, 16, 32 or 36, 48) | stage 2 | |
| 4 | the address lines and blocks: each RAM block's number and its complement written at `+0` and at each power of two to `+$2000`, in every block first, then all read back | stage 3 | |
| 5 | address in address over every RAM block: all written, then all read | stage 4 | |
| 6 | the march, background `$00` (switch 18: four) | stage 5 | |
| 7 | the DMA controller: ID; channel 3's ADDR, COUNT, MODE and DEST written and read back; a HOLD fill of each RAM block read by the CPU; a copy between two blocks up and down (DEC); STATUS's terminal count; ABORT stops a copy part way, COUNT reads what was left | stage 6 | |
| 8 | the video card (`$92`): its memory through the aperture (block 32 in W1, since B7 on `$D2` WIN1H `$0E` with block 0, SLOT0 stepped through each 16 KB card bank to MEMSIZE), address in address (switch 18: the march); 64 KB checked through the port against the aperture; a card address past MEMSIZE reads `$FF`; then the screen is drawn again | stage 6 | |
| 9 | the sound card (`$Ax`): the 6510 stopped (CTRL's RUN off); its RAM through RAMADDR and RAMDATA, address in address and the march; on revision 2 the wave RAM through DOCDATA; then the 6510 test program loaded and run: start byte, mailbox echo, the SIDs | stage 6 | |
| 10 | the other cards by their IDs: SD (STATUS; IDENTIFY; LBA 0 of unit 0 read by the CPU and again by DMA channel 0, the two agree), USB (DEVICES), Disk II (ID only), the panel; the north bridge: WAIT0–3 and VEC written and read back, then put back; a write through a read-only window leaves RAM as it was; a write through a flash window changes nothing | stage 6 | |
| 11 | the clock: cycles between two changes of `NB_SEC`, interrupts off; the video frame the same way. How polling SEC meets the bridge's own I²C reads of the DS3231 on real hardware (a read during the second's refresh) isn't known; the emulator latches whole | stage 3 | |
| 12 | the summary; the loop, or the end | | |

**It never writes `NB_MODE`** (APPLE can't be undone but by a hard reset) and never touches the Disk II's switches.

**Its output.** The screen is a fixed form, a line a stage, filled in as each ends; the serial line gets the same
lines as they are written. A sample, with a stuck bit in block 41:

```
OO-1 ROM DIAGNOSTICS 0.1          BIOS 0.14         PASS 1         QUICK
 1  FLASH BLOCKS 23-31 ..................................... PASS
 2  ZERO PAGE AND STACK: BLOCK 0 ........................... PASS
 3  DATA LINES, RAM A B C D ................................ PASS
 4  ADDRESS LINES, 60 BLOCKS ............................... PASS
 5  ADDRESS IN ADDRESS, 960 KB ............................. PASS
 6  MARCH, 960 KB, BACKGROUND 00 ........................... FAIL
      BLOCK 41 +0123 (A4123): READ 08, WROTE 00, BIT 3
 7  DMA ................................................... PASS
 8  VIDEO CARD MEMORY, 2048 KB ............................. PASS
 9  SOUND CARD RAM 64 KB, WAVE RAM 128 KB, 6510, SIDS ...... PASS
10  SD, USB, DISK II, PANEL, NORTH BRIDGE .................. PASS
11  CLOCK 7159090 HZ BY THE CLOCK CHIP ..................... PASS
RESULT: 1 FAILED                                        LIGHTS C1
A KEY OR LOAD ADRS: BOOT AS USUAL
```

**The lights** (DISPLAY, with CTRL's bit 3 set, for a machine with no screen and no terminal):

| Lights | Meaning |
|---|---|
| `$A5` | the prompt, waiting for CONT or `Y` (at most 6 s) |
| `$01`–`$0B` | stage n running |
| `$FF`, steady | the end: everything passed |
| `$C0` + n, steady | the end: n stages failed (1–63) |
| `$80` + n, then the block number, then the bits wrong, each 0.5 s, round again | stage n failed in a way the core can't go on from: stage 1's block 23 (its own code), or stage 2 with no block left for a zero page and stack. It stays so until a reset |

**How it ends.** With switch 17 down, it waits for a key on the serial line or the USB keyboard, or LOAD ADRS on the
panel (KEYS bit 0: the only key that does anything while the CPU runs; ignored while the keyswitch is at LOCK). It
then puts back what it changed to the values /RESET leaves (SLOT0–3 0–3, PSTEP 1, PCTL 0; DMA CONTROL `$70`; the
sound card's CTRL, RUN off; WAIT0–3 0; DISPLAY 0 and CTRL 0; VEC on flash block 31, `$DF`, so an NMI before the
boot's copy takes the BIOS's own vector, and the boot then points VEC at block 63 as it always does) and jumps to
the BIOS's boot just past the switch check, which copies the BIOS into RAM and boots as usual. With switch 19
still up the next reset shows the prompt again; switch 17 loops without a reset or a confirmation. After a fatal failure it never ends.

Break (NMI) while the core runs would take the flash's own vector, the BIOS's BREAK, which needs RAM. So the core
points VEC at block 23, whose last six bytes are its own vectors, so an NMI or IRQ goes to the core's handler in
W2: it prints `BREAK` and ends as a key would. It doesn't RTI: the stack may be the one thing that is bad.

**Stages 0–2's size.** About 1.3 KB, a little over the first estimate's 1.2 KB: the sum's loop is 64 unrolled
`ADC abs,X` with the carry into Y (6 bytes each, about 400 bytes), its block counter in S and the compare against
the table about 40; stage 2's march, two backgrounds over two pages by absolute indexed loads, about 330; the screen
(the font's 16 pages unrolled, the palette, the clear, the registers) about 200; the messages and their delays
(no JSR: each a macro) about 250; the lights about 60. It fits block 23 with room to spare.

**Size:** about 6.9 KB of the 16 KB block, the prompt's 0.3 KB included (below).


## The memory tests ##

*Plan 2 keeps the algorithms; its [ranges and times](#plan2-memory) replace the table here (DIAG.COM's rows go).*

**Algorithms:**

- **Walking 1s and 0s** (data lines): at one address a module, write `$01`, `$02`, ... `$80`, then `$FE` ... `$7F`,
  reading each back. 16 writes and reads: no time.
- **The address lines and blocks** (stage 4): a tag, the block's number, at `+0` and at each power of two to
  `+$2000` (A0–A13) in all 60 blocks, then all read back. It finds a stuck or shorted address line, a window bit,
  and two blocks that answer as one. No time.
- **Address in address:** each byte written with a value from its address (the low byte, XOR the page, XOR the
  block's number), in every block first, then every block read back, so a write to one block that lands in another
  is seen. About 33 cycles a byte for the two passes.
- **The march** (March C−): ⇕(w0); ⇑(r0, w1); ⇑(r1, w0); ⇓(r0, w1); ⇓(r1, w0); ⇕(r0), with 0 the background and 1
  its complement. It finds stuck bits, transition faults and coupling between cells at different addresses within a
  block. One byte is eight bits at one address, so coupling between bits of a byte needs more backgrounds: `$00`,
  `$55`, `$33` and `$0F` (and their complements) separate every pair of bits. About 109 cycles a byte a
  background: (r, w) elements about 21 each, the w0 and r0 about 11 each.
- **DMA-driven:** the fill (HOLD) writes 2 cycles a byte; the CPU's check reads about 12. A copy is 2 cycles a byte
  each way. These test the controller's path as much as the memory.

**Time on the real 7.16 MHz** (7,159,090 cycles a second; the cycles are counted from the instructions, so these are
estimates; the cards' wait states on the real hardware aren't known, except the video card's aperture, which has
none):

| Range | Size | Address in address | March, 1 background | 4 backgrounds |
|---|---|---|---|---|
| a zero page and stack candidate (no RAM) | 512 B | | 8 ms ($00, $55) | |
| all system RAM, banks 0–7, 9–F (with video revision 2) | 960 KB | 4.5 s | 15.0 s | 60 s |
| the same with revision 1 (bank 8 is RAM C's), or since B7 on a `$D2` bridge (AP8 clear) | 1,024 KB | 4.8 s | 16.0 s | 64 s |
| DIAG.COM: banks 1–5 and 9–B | 512 KB | 2.4 s | 8.0 s | 32 s |
| video card memory, all (the ROM core) | 2,048 KB | 9.7 s | 32 s | |
| video card memory, the program's (DIAG.COM) | 1,536 KB | 7.2 s | 24 s | |
| the sound card's RAM, through RAMDATA (the ROM core) | 64 KB | 0.3 s | 1 s | |
| wave RAM, through DOCDATA | 128 KB | 0.6 s | | |
| the DMA fill and check of every RAM block (stage 7) | 960 KB | 1.9 s | | |

So the ROM core's quick run is about **35 s** and its full run about **2 minutes**; DIAG.COM's quick run about
**20 s**, a little more for OODOS's interrupts (the tick is about 1.4% of the CPU).

**Banks and windows.** The core tests the 60 RAM blocks (64 with video revision 1) through W1, one at a time; W0's
block is tested through W1 too, all but its first 512 bytes, and those last, once the core has moved its zero page
and stack to another block that passed. Bank 8 (blocks 32–35) is the video card's aperture with revision 2: it is
tested as card memory (stage 8), not as RAM. Under OODOS only the blocks above are reached, and only by `GX_BLOCK`.

**Card memory through the aperture.** The ROM core points W1 at block 32 (slot 0's window) and steps SLOT0 over each
16 KB card bank up to MEMSIZE × 4; DIAG.COM uses slot 1 through `GX_VMAP`, its own pages only. The port is checked
against the aperture (both paths must agree) rather than tested separately.

<a id="b7-dg_aper-and-the-64-blocks"></a>
**B7: `DG_APER` and the 64 blocks** (*proposed, 2026-11-17*, BIOS 0.17; the owner's answers to B7's questions 6
and 7, [design.md, B7: as built](design.md#b7-as-built)). On a revision 2 north bridge (ID `$D2`) the core's GO
writes MAP 0 whatever video card is fitted, and `DG_APER` is read from MAP's AP8 after that write, so it is 0: the
RAM stages test all 64 blocks, bank 8 among them, on every machine, the bank `DM_BANK8` now hands to programs. The
video stages reach the aperture at its own place, `$E00000`: `APW1` maps slot *n* with WIN1H `$0E` and block *n*,
and `W1HOME` puts WIN1H 0 and block 1 back. The boot after the run sets MAP back by the BIOS's rule (BOOT2's NBSET:
1 with a revision 2 card, else 0); PUTBACKM is unchanged. On a `$D1` bridge `DG_APER` follows `VIDEO_ID` as before
and bank 8 is passed over while it is the aperture. Stage 7's NB1 takes revision 2 exactly; a `$D1` bridge is `NOT
KNOWN TO THIS BUILD`, SKIP. The run times, re-measured: a quick run 58.7 s (was 56.5), a full run 171.8 s (was
165.6). NB9 (WINnH and MAP read back) waits for a later diagnostics BIOS: renamed NB11 when BIOS 0.20 gave NB9 to the random number chip and NB10 to the timebase (the owner, 2026-11-22, the build plan's question 4); NB12 is the common hole's ([below](#the-rom-bios-020-north-bridge-revision-3)).

**Faults reported** as the block (or card bank), the offset, the physical address, what was read and what was
expected, and the bits that differ. Stage 4's failures name a line ("A13 stuck", "blocks 17 and 21 answer as one");
a whole module failing alike is named as the module.


## The library: oohw.lib ##

*Plan 2: the OODOS build stays for SYSINFO; the ROM build is included as source by each of the three blocks with its
exports off ([the flash](#plan2-rom-space)). DIAG.COM's column below is the record.*

**Where:** `backplane/oohw/` (decided, [answer 9](#the-owners-answers)), its interface `oohw.inc`, since
the ROM core and OODOS programs share it and it is about the hardware, not OODOS. Built twice from the same source:

- **for OODOS:** `make -C oodos` builds `build/oohw.lib` (ar65, each module taken only if used, as `oolib.lib`), with
  `-D OOHW_OS`; its zero page is its own `ZEROPAGE` segment in `$00–$EF`, and it keeps the 65C816 rules (the rules
  gate checks DIAG.COM's and SYSINFO.COM's `CODE`, which includes it);
- **for the ROM:** the BIOS's Makefile assembles the modules the core uses with `-D OOHW_ROM` into block 23's
  segment; their zero page is the core's, at `$00` of the block it put in W0.

The output is the one difference that matters: every routine that prints calls `HW_PUTC` (A a character), which
each side provides: DIAG and SYSINFO with function 2 (`C_WRITE`), the core with its own (the 6551 and the screen
through the port). The ROM's no-RAM stages 0–2 can't share anything: they are macros in the core, with no JSR and
no zero page.

**The routines** (A, X, Y not kept unless said; carry set for an error):

| Routine | What | Returns | ROM core | Size |
|---|---|---|---|---|
| `HW_PROBE` | reads the ID bytes of modules 6–E, each twice (CC5) | `HW_FOUND` (2 bytes, bit n module n), `HW_REV` (16 bytes, the revision or `$FF`) | shared | 80 B |
| `HW_NAME` | A a module ID: its name for the report | A/X the name (a string ended by 0) | shared | 45 B (13 B of code, 32 B of pointers) + 169 B of names (since B7: IDs 0–5 share one "(free)" and F is "(reserved)"; 222 B of names before) |
| `HW_KNOWN` | A a module, X a revision: whether this build has tests for it | carry clear if so | shared | 44 B (33 B of code, 11 B of IDs; since B7, `$D2` known with `$D1`, measured from the listing) |
| `HW_CLOCK` | PHI2 cycles in one DS3231 second, by VIA timer 2 (one-shot, as OODOS leaves the ACR) and its wraps, started and stopped at changes of `NB_SEC` (how the polling meets the bridge's own I²C reads on real hardware is unknown); with `HW_FRAMES` set, over 60 frames of the event area's counter instead | `HW_HZ`, 4 bytes | shared (the core runs it with interrupts off) | 150 B |
| `HW_AIA` | address in address: `HW_PTR` a CPU address, `HW_LEN` the bytes, `HW_KEY` the block's number; a write pass and a check pass, called separately so all blocks are written before any is checked | carry set at the first error, `HW_BAD` its address, `HW_GOT`, `HW_WANT` | shared | 140 B |
| `HW_MARCH` | the march over `HW_PTR`, `HW_LEN` with `HW_BG` the background | as `HW_AIA` | shared | 320 B |
| `HW_WALK` | walking 1s and 0s at `HW_PTR` | as `HW_AIA` | shared | 50 B |
| `HW_PORTAIA` | address in address through a card's data port: `HW_PORT` the port's data register's address, which steps itself (the video card's PDATA, the sound card's RAMDATA or DOCDATA) | as `HW_AIA` | shared | 120 B |
| `HW_HEX2`, `HW_HEX4`, `HW_HEX6` | a byte, a word, a 20- or 24-bit address in hex | printed | shared | 50 B |
| `HW_DEC` | a 32-bit number in decimal, with commas or not | printed | shared | 120 B |
| `HW_LINE` | a test's line: A/X the name, then dots to column 62, then the result (`PASS`, `FAIL`, `SKIP`, `INFO`) | printed; the counts kept in `HW_TALLY` | shared | 90 B |
| `HW_FAULT` | the failure's line from `HW_BAD`, `HW_GOT`, `HW_WANT` and the block or bank | printed | shared | 110 B |
| `HW_SUMMARY` | the counts | printed; A the failures | shared | 70 B |
| `HW_RTC` | the RTC's status and temperature (RTCCTL, RTCREG `$11`–`$12`, waiting on BUSY) | `HW_RTCST` 3 bytes | shared | 70 B |
| `HW_SD_ID` | IDENTIFY into a 512-byte buffer by the CPU through DATA (no DMA), waiting on BUSY with a timeout | carry set on an error, A the card's ERROR | shared ([answer 1](#the-owners-answers)) | 110 B |

About 1.9 KB in all; SYSINFO takes about 1.2 KB of it, DIAG about 1.6 KB, the core about 1.3 KB (not `HW_NAME`'s
long names: it has its own short ones, nor `HW_SD_ID`'s OS timeout).

**What the core can't share:** stages 0–2 (no RAM: macros), the screen without RAM, the window and slot mapping
(the core writes `NB_WIN1` and `SLOT0` itself; DIAG.COM goes through `GX_BLOCK` and `GX_VMAP`), and everything that
calls the BDOS or OOLIB. **What DIAG and SYSINFO can't share with the core:** the destructive parts, which are the
core's alone.


## ROM space ##

*Replaced by plan 2's [flash: blocks 21–23](#plan2-rom-space); the measurement of the flash stands.*

Measured from the current `bios.rom` (BIOS 0.13, main 8877ba7, `ld65 -m`):

| Flash block | Physical | Holds | Free |
|---|---|---|---|
| 0–23 | `$00000–$5FFFF` | nothing: erased | 384 KB |
| 24–28 | `$60000–$73FFF` | the boot splash's wave RAM image, 80 KB | none |
| 29 | `$74000–$77FFF` | the video demo, 9,323 bytes (`$4000–$646A`) | 7,061 bytes |
| 30 | `$78000–$7BFFF` | the font, 4 KB | 12,288 bytes |
| 31 | `$7C000–$7FFFF` | the BIOS: code `$C800–$E229` (6,698 bytes), the vectors; `$C000–$C7FF` of it is under the I/O hole | 7,632 bytes (`$E22A–$FFF9`; review CC2) |

**The core's cost:** about 6.9 KB (the reset's prompt about 0.3 KB, stages 0–2 as macros about 1.3 KB, the screen and its form 1 KB, stages 3–11
about 2.5 KB, the library's modules about 1.3 KB, the 6510 program 0.4 KB), and 64 bytes of sums.

**Options:**

1. **Recommended: its own block, 23,** run through W2. The core has 16 KB, all its own; block 31 grows by about 140
   bytes (the switch check, the signature check, `C812R`'s prompt); block 31's free space stays for the BIOS. It also
   lets the core put VEC on its own block, for its NMI. It is still one image: `bios.cfg` splits its `PAD` area
   (blocks 0–23) into `PAD` (0–22) and `DIAG` (23, at `$8000`), so `bios.rom` is the same 512 KB and nothing else
   in it moves.
2. **In block 31's free 7,632 bytes,** run through W3. It fits, with about 1.1 KB left for the BIOS, and needs no
   block of its own; but the BIOS's room to grow is nearly gone, and the core's no-RAM stages would run in the block
   whose RAM copy C812R would be overwriting (so `C812R` must still go back to the flash first).
3. **In block 30's free 12 KB** after the font, through W2 (`$9000–$BFFF`). It fits, but the font and the core share
   a block, which makes both harder to change.

**The sums** are a 16-bit sum of each block, 23 to 31 (block 23's own without its last page, which holds the table),
written into the table by a small build step after ld65 (`backplane/bios/romsum.py`, run by the BIOS's Makefile),
so a build never ships a wrong table.


## The interfaces it touches ##

*Replaced by plan 2: the BIOS's part grows by `$C815` and `MONBOOT` ([D3a](#d3a-the-core-its-entries-the-memory-tests)),
and OODOS's by function 75 with A = 2 and the `DIAG` built-in, decided (P2-1, [the launcher](#plan2-launcher)).
Apple II mode is still unchanged ([the books](#plan2-books)). Kept as plan 1's record.*

### The BIOS ###

BIOS 0.14. Exactly what changes:

- **`bios.s`:**
  - **RESET** gains the switch check first (about 20 bytes: `CONSOLE_ID` = `$E1` read twice, switch 19), then the
    signature check (about 30 bytes: block 23 in W2, `OOHWDIAG` compared with immediates, W2 back on block 2 if it's
    missing), then a jump to the core's prompt in block 23: about 55 bytes in all, against round 1's 46. Its own
    label after the check, `BOOT`, is where the prompt (on no) and the core (at its end) come back to. No RAM is
    used. The prompt itself (about 300 bytes) is in block 23, not block 31.
  - **The jump table:** the first spare, `$C812`, becomes `JMP DIAG` (C812R's own `Y` prompt, about 80 bytes with
    a key routine, then the signature check and the core at stage 0: it doesn't go through the reset's 5 s prompt,
    and switch 19 plays no part in it); `$C815` stays a spare. **The other entries don't move:** the
    table is eight 3-byte jumps at `$C800–$C817`, and only the spare's target changes.
  - **The greeting:** `BACKPLANE BIOS 0.14`. OODOS's boot status and SYSINFO find the version from it.
- **`bios.cfg`:** `PAD` becomes `$0000–$5BFFF`; a new `DIAG` area, start `$8000`, size `$4000`, and its segment.
- **The Makefile:** the core's objects and the library's ROM build; `romsum.py` after ld65.
- **New:** `backplane/bios/diag.s` (the core), `backplane/oohw/` (the library), `backplane/oohw/card6510.s`.
- **Nothing else moves** in block 31 but the code after RESET, by the check's bytes. Nothing outside the BIOS uses
  an address inside it except through the jump table or `bios.rom.lbl`'s names. The Technical Reference's listings
  of `bios.s` (chapter 3's `bios.s:87-116` and `:51-61`) shift and are updated with it; chapter 2's "0–23 erased"
  becomes "0–22 erased, 23 the diagnostics".
- **QUIET, BREAK, ECHO, the SD boot and the splash are unchanged.**

### OODOS and OOLIB ###

**No change** to OODOS or OOLIB is needed for D1–D3, with answer 1 as decided: the
tools use only existing functions (72, 73, 80–83, 53–58, 105, the file functions), OOLIB's `GX_BLOCK`, `GX_VMAP`
and `GX_W1BACK`, and read the hardware where AGENTS.md asks for the owner's word first ("for what OOLIB doesn't
cover yet, ask before a program touches that hardware"), which [answer 1](#the-owners-answers) gives for these
tools, with the full list. The two things that would have needed OODOS to change, a new information function and
leaving OODOS for the ROM core in one step ([answer 7](#the-owners-answers)), were not chosen.

The tools follow AGENTS.md otherwise: `OODOS_HEADER`, `JMP WBOOT`, oodos.inc's names, the 65C816 rules gate, no
window written but through OOLIB, no interrupt, vector or DMA channel taken (every DMA test goes through 82 and
83), VIA timer 2 only (never ACR, IER, IFR or timer 1), the sound card only as claimed.

### Apple II mode ###

**Unchanged,** as the Technical Reference's [chapter 13](../docs/oo1-technical-reference/13-apple-ii-mode.md) says:

- `C806R` and `apple.s` don't change.
- The switch check runs only on the flash's reset path in native mode. In Apple II mode Ctrl-Reset takes the IIe
  ROM's reset vector through the Apple map, never the flash's, so it can't reach the check; a hard reset leaves
  the mode first, as now.
- Neither tool nor the core ever writes `NB_MODE`. The core overwrites the card memory Apple II mode uses
  (`$1C0000–$1FFFFF`, the character ROM at `$1E0000`), which `C806R` writes afresh each time it enters the mode, and
  system RAM, which nothing may count on after a hard reset in any case.
- `test_apple`, `test_iie` and `test_oodos_apple` run unchanged as D3's gate.


## The plan ##

Three sub-phases, each a branch with its own gate (`tools/check.sh changed main`, the quick tier, `make -C docs
check`), merged in order. Each reads its part of the books again at its start and says here what changed.

### D1: the library and SYSINFO ###

- **What:** `backplane/oohw/` (the OS build: `oohw.lib`, `oohw.inc`), `oodos/utils/sysinfo.s`, the User's Guide's
  entry for SYSINFO (`make -C docs check` holds every utility to one), and the card's `SYSINFO.COM` (`make_card.sh`).
- **Size:** about 900 lines of ca65 (the library about 500, SYSINFO about 400); SYSINFO.COM about 5 KB.
- **Tests:** a new suite, `test_oodos_sysinfo`, on the `CcpRig` with a fixed RTC time (`MachineOptions::rtc_time`):
  - golden output of `SYSINFO /ALL` on `backplane.machine` (`emulator/test/host/golden/sysinfo.txt`, as `ooui.txt` is);
  - a missing card, by the machine's text with its line left out (the sound card, the USB card, the console), and
    a different revision (the sound card's `set_revision(1)`, the video card's `rev=1`): each changes only its
    lines, and the golden files say how;
  - the clock reads exactly 7,159,090 Hz by the DS3231 and within 0.01% by the frame;
  - **the must-fail cases:** a card left out must lose its line and a revision changed must change its line, each
    against the golden file, so a probe that reads the wrong byte fails; and, once while D1 is built, a wrong
    constant in `HW_CLOCK` (a frame of 119,000 cycles, say), which the clock's check must catch. The emulator can't
    run its DS3231 off true, so a slow clock chip can't be shown failing; that stays a hardware check.
- **Test map:** `backplane/oohw/  bios oodos docs` (both builds use it); `oodos/utils/sysinfo.s` is under
  `oodos/`; the suite's label `oodos sd video sound usb rtc console` in `EMU_TEST_LABELS`.

#### D1: as built (2026-11-13) ####

**Built** on `feat/diag-d1`, for the owner's review. What differs from the plan above, and why:

- **The ROM BIOS's version comes from a new function, 77 `O_ROMVER` (D1-1 and EE2, decided below).** The plan had
  SYSINFO copy the greeting out of RAM block 63 by function 83's `DM_COPY`, "a physical source may be anything". The
  Programmer's Guide says a source may be anything *a segment may reach*, and OODOS's code (`oodos/sys/video.s`,
  SRCOK) refuses OODOS's own blocks as a source as well as a destination; block 63 is one. So OODOS gives it: the
  cold boot, which already finds the version for its boot status, keeps it as two numbers (`ROMVER`, `cold.s`), and
  function 77 returns them, the major in A and the minor in X, `$FF $FF` if it found none. Function 72 is as it was
  (a first build grew its block by two bytes behind a marker; the review's EE2 replaced that). A new function is an
  interface addition, so OOLIB's interface version (function 80's `FT_INFO`) goes from 8 to 9, the number marking
  OODOS's own additions too (EE3, hw/oolib.md's question 15); OODOS stays 0.9, and 77's Since line names the
  interface, not an OODOS version (EE1). An OODOS before 9 answers 77 as a function it hasn't, A = X = `$FF`, which
  is also "unknown", so SYSINFO asks `FT_INFO` first and says which. `VERTEST` (`oodos/sys/test/vertest.s`) prints
  `FT_INFO`, 77's answer and 72's block, for test_oodos_sysinfo.
- **The library's routines built in D1:** `HW_PROBE`, `HW_NAME`, `HW_KNOWN`, `HW_CLOCK`, `HW_FRAMEHZ`, `HW_RTC`,
  `HW_SD_ID` and the output (`HW_HEX2`, `HW_HEX4`, `HW_HEX6`, `HW_DEC`), with two the table above hasn't: `HW_PUTS`
  (a 0-ended string, its length in Y) and `HW_DIV` (32 bits by 16, which `HW_DEC`, `HW_FRAMEHZ` and SYSINFO share).
  The memory tests (`HW_AIA`, `HW_MARCH`, `HW_WALK`, `HW_PORTAIA`) and the report lines (`HW_LINE`, `HW_FAULT`,
  `HW_SUMMARY`) are DIAG's, so they come with D2. Each module is a file, `backplane/oohw/hw*.s`; their zero page is
  one pointer, `HW_PTR` (`hwzp.s`). `oohw.inc` is the interface. The library's code is 930 bytes and its names 264,
  about 1.2 KB, as planned.
- **The build:** `oodos/Makefile`'s `OOHW_USERS` (SYSINFO now) are assembled with `backplane/bios` and
  `backplane/oohw` on their include path and linked with `build/oohw.lib`, through the rules gate (3,315
  instructions, no problems) and with no ld65 warning. `make_card.sh` copies `backplane/oohw/` into its container.
- **SYSINFO.COM is 9,704 bytes,** not about 5 KB: `cmd.inc` and `util.inc`, which every utility assembles in, are
  most of the difference.
- **The drives** are selected by function 14 in the error mode that returns errors (45, `$FF`), so a drive that
  isn't is passed over in silence, and their free space is function 46's. O: and P: (the Disk II's) aren't selected,
  so the Disk II's drive never turns for SYSINFO.
- **The clock** can't read exactly 7,159,090 Hz, as the plan's test said: the poll is about 80 cycles, so each edge
  is seen up to a pass late. By the DS3231 it read 7,159,031–7,159,122 Hz in the suite's runs (within 9 ppm), so the
  check is 0.002%; by the video frame 7,159,041–7,159,579 Hz (within 68 ppm: the frame counter is the vertical-blank
  interrupt's, which other interrupts can hold off), so its check is the plan's 0.01%. The golden files hold
  `#,###,### Hz` in their place, `hh:mm:ss` for the time, and `#K free` for the drives' free space (EE6), which
  changes with every file on the card; one exact check of A:'s, worked out from the card's directory, stays.
- **On the demo card too (D1-2, decided below),** with a line in its README; and on the test card, which changes
  OOUI's two picker frames (`u2-pick`, `u2-pick-turbo`: A:'s count and the list's scroll thumb), made again after
  looking at them. `feat/ooui-u3b-land` changes the same frames (OOUI.BNK on A:): whichever merges second makes them
  again.
- **The must-fail cases,** each made to fail once on a copy of the sources (`OODOS_UTILS_DIR`): the frame's
  correction taken out (60 frames counted as a second: 7,166,152 Hz, caught by the 0.01% check in three cases);
  `HW_PROBE`'s second read made absolute like the first (the floating bus then reads as a Disk II at revision 6,
  caught); `HW_PROBE` reading `+$7E` instead of `+$7F` (every card wrong: every golden file differs). The floating
  bus is a test-only device in the suite (answer 8): it answers each read with the byte before the CPU's PC, the
  instruction's last byte, as an empty slot might.

<a id="d1-questions"></a>
**D1's questions, decided (2026-11-13, the owner), as recommended:**

- **D1-1, the ROM BIOS's version:** first decided as function 72's block grown by two bytes; **replaced by the
  review's EE2 (2026-11-13, the owner):** a new function, 77 `O_ROMVER`, with function 72 exactly as it was; the
  interface version raised to 9 (EE3), 77's Since line the interface's (EE1). SYSINFO prints it. Built as above.
- **EE4:** 77's own test: a known version, `$FF $FF` when the cold boot finds no greeting, and SYSINFO on an OODOS
  that reports interface 8, each shown failing on a broken build. **EE5:** the VIA's timer 2 in answer 1's list.
  **EE6:** the drives' free space masked in SYSINFO's golden files, with one exact check of A:'s from the card.
- **D1-2, the demo card:** SYSINFO.COM is on it with the other utilities.
- **The OOUI frames:** made again after looking at them (above).

### D2: DIAG.COM ###

*Built on `feat/diag-d2`; doesn't merge (plan 2). What moves from it, and how: [plan 2](#plan2-what-moves).*

- **What:** `oodos/utils/diag.s`, `backplane/oohw/card6510.s` (built for both), the library's memory and port
  routines, the User's Guide's entry for DIAG, `DIAG.COM` on the card.
- **Size:** about 1,800 lines of ca65 and 250 of the 6510 program; DIAG.COM about 11 KB, under the 15 KB the W1
  contract leaves below `$4000`.
- **Faults the emulator needs** (test-only, in `emulator/test/host/`, [answer 8](#the-owners-answers)):
  - **a bad RAM bit:** a `FaultyMemory` device, mapped over a range after the machine is built (`Machine::bus().map`:
    later mappings win), which forwards to the RAM it covers but forces a bit, or aliases an address line. DMA goes
    through the same mappings (`Decoder::dma_read`, `dma_write`), so DMA sees the fault too. No emulator code
    changes;
  - **a bad card memory bit:** the same device over the aperture's bank 8, so the aperture and the port disagree
    (V4, D6). Card memory itself is inside `VideoCard`, so a fault seen by the port too would need a hook there: not
    needed for D2;
  - **a bad sound card RAM bit:** needs a test-only hook in `SoundCard` (a mask over a byte of its RAM). That is an
    emulator change, run under the sanitizers (`test_sound`), made in D2 ([answer 8](#the-owners-answers)); D3's
    CPU path uses the same hook;
  - **a missing card:** the machine's text without it, as D1.
- **Tests:** `test_oodos_diag`: golden output of `DIAG` on a good machine; a stuck bit in block 40 (M4 fails, return
  code 1, the line names `$A1234` bit 3); a stuck bit in block 8 (M2); an aperture fault (V4); no sound card (S1-S8
  skipped); the sound card claimed by another program first (`SKIP`, "in use"); `/WRITE` answered `N` (nothing on
  the card changed: the image's bytes compared) and `Y` (the file written and erased, the card's free space as
  before); the rules gate on DIAG.COM;
  - **the must-fail case for CC3:** ^C typed while P3 waits for CONT (`DIAG PANEL /FULL /I`), then a test program
    that reads the address P3 armed: it must run to its end without halting, and CTRL's bit 3 must be clear.
- **Test map:** `oodos/utils/diag.s` is under `oodos/`; the suite labelled `oodos sd video sound usb dma rtc console`.

<a id="d2-as-built"></a>
#### D2: as built (2026-11-13), not merged ####

*The record of `feat/diag-d2` (tip 4fdc4f2), copied here because the branch doesn't merge (plan 2). The files it
names are on that branch, not on main.*

**Built** on `feat/diag-d2`, for the owner's review. What differs from the plan above, and why:

- **DIAG.COM is bigger than 15 KB, so it is laid out around W1's window** (`oodos/cfg/diag.cfg`, D2-1 below). Its
  code is 15.3 KB (13.4 KB of it below `$4000`, 2 KB, `CODE2`, at `$8000`) and its strings and tables 6.6 KB:
  about 22 KB and 5,000 lines of ca65, against the plan's 11 KB and 1,800. So its code runs from `$0300` to `$3FFF` and on
  at `$8000`; `$4000–$7FFF`, which OOLIB maps, holds nothing of DIAG's (16 KB of zeros in the file, which is
  40,582 bytes); its data and BSS follow `CODE2`; its buffers are from `$AC00` to `$BFFC`. The W1 contract holds
  (`w1.py`: no segment in the window), and the rules gate checks `CODE` and `CODE2` (`rules.py --code
  CODE,CODE2`). DIAG doesn't include `util.inc` (2.8 KB), which it can't spare: it has its own start, end and
  tail (about 120 bytes).
- **M1 tests two runs,** the TPA DIAG doesn't use: `$4000–$7FFF` and from past its BSS to `$BFFC` (23,036 bytes
  now), not "from DIAG's end".
- **The 6510 program is about 800 bytes** (`card6510.s`, `$0200–$05FF`), not 400: the march, a page at a time, is
  most of it. So the RAM test the host asks for is `$0600–$FFF9` (`C65_FIRST`), and `$D000–$DFFF` is reached as
  RAM meanwhile (the port's bits 0–2 low). Its own pages, `$0000–$05FF`, aren't tested under DIAG (S2 and S3
  exercise them); the ROM core tests the card's RAM through RAMDATA (D3). **S4 is address in address quick, and
  the march too with `/FULL`**: the march at the 6510's 1 MHz is about 8 s. The 6510's answers come through the
  event queue (`EK_SOUND`, a 256-byte layout 2 area), which loses none, not the mailbox's stamp.
- **D6 and V4 read the card back into a tested block,** not a second TPA buffer (room: one 4 KB buffer); **D5
  compares 32 records** (4 KB), not all of DIAG.COM.
- **SR2 is timer 2 across a 1,000-cycle loop less across none:** the emulator holds the CPU on the VIA's
  registers (wait states), so two reads "1,000 cycles apart" by the instructions' count were 1,231 apart. The
  difference takes the reads' own cycles out.
- **S7 measures POS against the millisecond counter** over 400 ms (timer 1, PHI2, which NB5 holds to the DS3231),
  not against the DS3231's second directly: 4 KB at 8,000 Hz plays for half a second. Its first 2 KB must leave the
  stream buffering, the next start it.
- **P3 arms the breakpoint, then waits for RETURN** before its read halts the CPU: so a ^C typed at P3, with the
  breakpoint armed, is what console mode bit 3 is for. With the bit, function 10 gives DIAG the ^C, which puts
  CTRL, BPADDR and BPCTRL back (BPCTRL 0, HIT cleared), then the console mode, and ends (`$FFFE`); without it the
  BDOS's warm boot would leave the breakpoint armed (the must-fail case below). P2 keeps the user's breakpoint as it
  was. A ^C seen at a line's end anywhere else ends DIAG too, giving back the blocks, the sound card's parts, the
  event area, W1 and the panel.
- **DIAG reads W1's map from OOLIB's GX_INIT** (an OODOS of interface 8 and a revision 2 video card): without
  them the blocks can't be mapped, and NB2, M2–M5, D2–D6 and V4 are skipped (`no W1 map`).
- **The report:** a test's result is at column 65, its dots to 64 (`HW_LINE`); `HW_TEST` begins the line, and
  DIAG's `HW_PUTC` counts the column (`HW_COL`). A skip says why in brackets. The summary counts `INFO` lines as
  "measured". An interactive test writes its line, its prompts, then the line again with its result.
- **The library's routines built in D2:** `HW_WALK`, `HW_TAGW`/`HW_TAGC` (stage 4's tags, which DIAG runs on its
  blocks too), `HW_AIAW`/`HW_AIAC` (the plan's `HW_AIA`, its two passes), `HW_MARCH`, `HW_PAIAW`/`HW_PAIAC`
  (`HW_PORTAIA`), `HW_TEST`, `HW_LINE`, `HW_FAULT`, `HW_SUMMARY`. SYSINFO.COM is byte for byte as it was.
- **The emulator's one change** is `SoundCard::set_ram_fault()` (a byte read through a mask by the host, DMA and
  the 6510 alike), compiled only with `EMU_FAULT_HOOKS`, which `devices/CMakeLists.txt` defines for the native
  build with its tests and never for Emscripten's (the WebUI); its own case is in `test_sound`.
- **DIAG.COM is on neither card** (D2-2 below): `make_card.sh` leaves it out, and `test_oodos_boot`'s list of
  the utilities on the cards does too.
- **Time on the emulator:** a quick run of every area is 40.7 s of the machine's time (the plan's estimate was
  about 20 s: NB4's three seconds, NB5's and NB6's measurements, S4, S7 and the 6510's start add to the memory),
  `/FULL` 227 s. On `backplane.machine` every test passes or is skipped: SR1 and SR4 (the stand-in serial card),
  V5 (the ROM core's), and those of `/I`, `/FULL` and `/WRITE` not asked for.

**The tests** (`test_oodos_diag`, 12 cases, about 23 s): each was seen to fail on a copy of the sources with one
fault put in (`OODOS_UTILS_DIR`):

| Case | The fault that made it fail |
|---|---|
| the whole machine, golden (`golden/diag.txt`) | `HW_LINE`'s dots to column 63 |
| a stuck bit in block 40: M4, "block 40 +$1234 ($A1234): read $08, expected $00: bit 3", return code 1 | `HW_MARCH` returning at once |
| a stuck bit in block 8: M2 | `HW_AIAC` returning at once |
| an aperture fault (block 33): V4 | V4's port-to-slot-1 compare left out |
| no sound card: S1–S8 skipped | `sndup` not asking whether the card is there |
| the sound card held by another: "in use" | the claim's refusal not looked at |
| a stuck bit in the sound card's RAM: S4 | the 6510's check pass left out |
| `/WRITE` answered N: the card's image unchanged | the answer not looked at |
| `/WRITE` answered Y: written, read back, erased | the erase left out |
| P3: the read halts the CPU, CONT goes on | the breakpoint on a fetch, not a read |
| CC3: ^C at P3, then SWEEP reads the armed byte and runs to its end | console mode bit 3 not set: the warm boot left BPCTRL `$05`, and SWEEP halted |
| the rules gate on both code segments | (in the case: an RMB put at `CODE2`'s first byte) |

And `test_sound`'s hook case, with the hook made to do nothing.

<a id="d2-questions"></a>
**D2's questions** (moot under plan 2, kept as asked):

- **D2-1, DIAG.COM's size:** laid out around W1's window as above (built), or held to 15 KB below it, which would
  mean leaving tests out (the interactive ones are about 2.5 KB), or an overlay.
- **D2-2, the cards:** DIAG.COM on the demo card (and the test card, which changes `u2-pick`'s and
  `u2-pick-turbo`'s A: count and thumb), or on neither, as now.
- **D2-3, S4's march:** under `/FULL` only (built), or in the quick run too (about 8 s more).

### D3: the ROM core and BIOS 0.14 ###

*Replaced by plan 2's D3a, D3b and D3c ([sub-phases](#plan2-phases)); kept as plan 1's record.*

- **What:** `backplane/bios/diag.s`, the ROM build of the library, `romsum.py`, `bios.s`'s changes, `bios.cfg`'s
  block 23; the Technical Reference's chapter 3 (the entry and `C812R`), chapter 12 (switches 17–19 at reset, the
  lights' codes), chapter 2 (block 23); hw/design.md's Boot (BIOS 0.14, proposed).
- **Size:** about 1,700 lines of ca65 for the core and the prompt; about 140 bytes in block 31; 6.9 KB in block 23.
- **Tests:** `test_bios_diag`, on `backplane.machine` with the console card's switches set before reset:
  - switch 19 up and CONT pressed at the prompt (`ConsoleCard::set_switches`, then `press(CONT)` once the prompt
    is on the serial line): the core runs; golden serial output; the screen's text read from card memory; DISPLAY
    `$FF` at the end; a key boots on as usual (the greeting, then the monitor). The same with `Y` on the serial line,
    and on the USB keyboard;
  - **the must-fail cases for the prompt:** switch 19 up and no answer: the prompt, DISPLAY `$A5`, then the boot as
    usual within about 6 s of emulated time, RAM unchanged (the test fills it with a pattern before the reset and
    compares after the prompt has ended, before the boot writes it); switch 19 up and `N` typed: the boot at once;
    CONT pressed before the reset (KEYS then cleared by it): the prompt still waits; switch 19 up and START pressed
    at the prompt: a hard reset and the prompt again, nothing entered; switch 19 down: no prompt, the boot as now;
  - **for CC5:** a machine with no Disk II line, whose `$C67F` the test makes answer as a floating bus would (a
    test-only device returning the last byte fetched): `HW_PROBE` and the core both find no Disk II;
  - `C812R` with `N`, then `Y`;
  - the faults: a stuck bit in block 0's first 512 bytes (the zero page moves to block 1, and stage 6 reports block
    0), a stuck bit in block 41 (stage 6), every RAM block bad (DISPLAY blinks `$82`, the block, the bits, sampled
    over time), RAM B's line left out of the machine ("RAM B: not answering"), a byte of block 30 changed in a copy
    of `bios.rom` (`MachineOptions::rom_override`: stage 1 fails block 30), no video card (serial only, stage 8
    skipped), no console card (no lights, the switches can't be read: the BIOS boots as now);
  - a block 23 that is erased (a copy of `bios.rom` with it blanked): `NO DIAGNOSTICS IN THE FLASH`, then the boot;
  - the time of a quick run, in emulated cycles, reported in seconds at 7.16 MHz against the table above;
  - `test_bios`, `test_apple`, `test_iie`, `test_oodos_apple`, `test_rom_boot`: unchanged and passing.
- **Test map:** `backplane/bios/` already chooses `bios docs web`; the new suite labelled `bios bridge console video
  sound dma sd usb backplane`, as `test_bios` is.

### Not planned ###

- Testing OODOS's own memory from under OODOS. That is the ROM core's. (Plan 2: nothing is tested under OODOS.)
- The serial card's tests beyond SR4: nothing to test until the TL16C552A card exists.
- The ESP32's bus spy as a test host ([design.md](design.md#boot)): later, using the core's serial output.


## The owner's answers ##

**Decided (2026-11-13, the owner):** questions 1–9 as recommended; question 1 amended by review round 1 (CC6), and question 2
replaced by the owner's option A, the prompt. The alternatives are kept for the record.

**Under plan 2 (the owner's redesign, 2026-11-13):** answer 1's exception covers SYSINFO alone (and whatever the
launcher needs: nothing, with P2-1 decided as the built-in), and D3c narrows AGENTS.md to it; answer 4 becomes
blocks 21–23 (P2-3, decided 2026-11-14); answer 5 stands for the ROM, and `/WRITE` goes with DIAG.COM; answer 7 is replaced by `DIAG`
at `A>` (P2-1, P2-2). Answers 2, 3, 6, 8 and 9 stand.

1. **Hardware DIAG and SYSINFO touch directly under OODOS. Decided: allowed for DIAG and SYSINFO** (plan 2:
   SYSINFO alone), named in
   AGENTS.md as an exception for the system tools (written in D1), with no OODOS change. AGENTS.md otherwise asks
   for the owner's word before a program touches hardware OOLIB doesn't cover. The whole list (CC6):
   - **Reads:** each card's ID byte (twice, CC5); `NB_STATUS`; `NB_RTCCTL`; IRQL and IRQH (NB3: the same poll the
     dispatcher makes, which acknowledges nothing and changes nothing); `VIDEO_MEMSIZE`; `USB_DEVICES`; `SD_STATUS`;
     the console card's SWR, PANEL, STATUS, LADDR and LDATA; `NB_SEC` polled for the clock (its effect on the
     bridge's I²C reads on real hardware unknown, as stage 11 says).
   - **The VIA's timer 2** (EE5, added 2026-11-13): `T2CL` and `T2CH` written and read, for `HW_CLOCK`'s count.
     That changes only IFR's timer 2 flag (a read of `T2CL` clears it), which OODOS doesn't use; never ACR, IER or
     timer 1.
   - **Writes:** RTCREG, to read the DS3231's temperature through RTCDATA (an I²C read; BUSY waited for); SD's
     `IDENTIFY`; the console card's DISPLAY, CTRL's bit 3 (P2), and its breakpoint (P3: BPADDR, BPCTRL, STATUS's
     HIT); and, with the parts claimed through function 82, the sound card's registers as the Programmer's Guide
     allows a claimed part's, S6's included.
   - **S6 (`/FULL`)** writes every byte of the ES5503's 128 KB of wave RAM through DOCDATA. With `SC_DOC` claimed
     the chip and its RAM are DIAG's, and nothing kept there belongs to anyone else (the boot splash's samples are
     loaded at each boot); its oscillators are halted first, and `SN_RELEASE` gives the chip back stopped.
   - **P3 (`/FULL /I`)** halts the CPU until CONT. While it is halted nothing runs: no interrupt is taken, so
     OODOS's 1 kHz tick and the millisecond counter stop (timer 1 runs on, so one tick is taken late and the rest
     of the halt's ticks are lost), the frame counter and any vertical-blank copies miss the frames (DIAG sets none),
     the USB card's event FIFO can fill and drop events, and the sound card plays on by itself. The DS3231 keeps the
     time, so function 105 is right after; the millisecond counter is behind by the halt. On the card RDY holds the
     CPU on the cycle; the emulator stops between instructions.
   - **Why IDENTIFY can't collide with OODOS's driver:** OODOS drives the SD card only inside BDOS and BIOS calls,
     each command waited for until BUSY clears (`oodos/sys/bios.s`), and never from an interrupt: its SD interrupt
     stays off (`SD_IEN` 0, `irq.s`'s DEAFEN) and the dispatcher doesn't serve the card. A program runs only between
     those calls, so when DIAG writes CMD no command of OODOS's is under way. IDENTIFY changes nothing on the card
     (LBA and COUNT stay), DIAG reads DATA by the CPU with CTRL's DMA bit clear and puts CTRL back as it found it,
     and OODOS's next command writes UNIT, LBA, COUNT and CTRL afresh.

   *Alternative (not chosen):* a new OODOS function that returns the IDs, the SD card's identity and the RTC's
   status.
2. **The front-panel entry. Decided (2026-11-13, the owner, option A; it replaces round 1's HALT and LOCK
   combination):** switch 19 up at any reset shows a prompt on the screen and the serial line, with `$A5` on the
   lights; a confirmation within 5 s enters the core, anything else or nothing boots as usual; nothing is written
   before the confirmation. HALT/ENABLE and the keyswitch are no longer part of the entry. Switches 18 and 17
   choose full and loop. **Found in writing it in:** the panel's confirmation can't be START.
   START is the hard reset itself, not a KEYS bit, so pressing it at the prompt resets the machine and shows the
   prompt again; it starts nothing else (a hard reset, which also leaves Apple II mode, as any START does). Telling
   that reset apart would need a marker written into a register a reset keeps, before the confirmation.
   **Decided (2026-11-13, the owner): CONT** on the panel, or `Y` on a keyboard: CONT is latched in KEYS while the CPU runs and does
   nothing else then, and every reset clears KEYS ([How it is entered](#the-rom-core)). *Alternative (not chosen):* LOAD ADRS,
   latched the same way, but it copies the switches into PADDR as it is pressed.
3. **The monitor's entry. Decided:** `$C812` (`C812R`), with the prompt and `Y` before it overwrites memory.
   *Alternative (not chosen):* no prompt.
4. **Where the core lives. Decided:** flash block 23 (plan 2: blocks 21–23 proposed, P2-3), through W2 ([ROM space](#rom-space), option 1).
   *Alternative (not chosen):* block 31's free 7,632 bytes (option 2), which would leave the BIOS about 1.1 KB.
5. **Writing the SD card. Decided:** the ROM core never writes the card (stands under plan 2); DIAG.COM's `/WRITE` writes, reads back and
   erases a 64 KB file on A: after `Y`. *Alternative (not chosen):* a raw test of a user's `/DIAGTEST.BIN`.
6. **The serial card's ID. Decided:** the TL16C552A card's ID is `$61`, written into hw/design.md in D1; the
   emulator's stand-in stays as it is, and the tools say "the stand-in 6551 (no ID register)" for any other value.
   *Alternative (not chosen):* the stand-in answers `$60`.
7. **From OODOS to the core.** *Replaced by plan 2: `DIAG` at `A>` ([the launcher](#plan2-launcher)).* **Decided then:** no OODOS change: `WOZMON`, then `C812R`, as the User's Guide's DIAG entry
   will say. *Alternative (not chosen):* function 75 with A = 2.
8. **The emulator's faults. Decided:** test-only, in `emulator/test/host/`: `FaultyMemory` mapped over a range after
   the machine is built (and, for CC5, a device answering as a floating bus); for the sound card's RAM a test-only
   hook in `SoundCard`, the one emulator change, made in D2. *Alternative (not chosen):* a `fault` line in the
   machine-file language.
9. **Where the library lives. Decided:** `backplane/oohw/`. *Alternative (not chosen):* `oodos/lib/oohw*.s`.

## The ROM BIOS 0.20: north bridge revision 3 ##

Status: **built** (2026-11-22: NB9, NB10 and NB12 in stage 7, Break's TBCTL write). Moved from the two specs as built.

### The timebase and the hole ###

Nothing in the ROM uses a tick before OODOS: the BIOS enables no interrupts. It uses the VIA's timers only in the
diagnostics (SR2 counts both timers across a loop; NB5's `HW_CLOCK` uses timer 2, and the core's own timer 1
free-running), and RTCCTL's TICK only as a polled flag (the launcher's prompt, NB4). All keep working on revision 3.
The changes, beside the random source's (NB9, `$D3` in stage 7, `hwname.s`, the "revision 2 or more" sweep):

- **Break** writes TBCTL `$C0` ([above](design.md#power-on-resets-apple-ii-mode-and-break)).
- **NB10, the timebase** (after NB9), on `$D3` only, else SKIP: MSF sets within 1.1 ms of being cleared, and a read
  doesn't clear it; with MSIE, IRQH bit 5 reads 0 while MSF is set and 1 once it is cleared (polled with I set),
  then MSIE off; MS0-MS3 step by 1,000 ± 1 across one of the DS3231's seconds (two SEC changes) and never go
  backwards across a low-byte carry read through the latch; at each of three SEC changes MSS reads 0 or 1, and never
  more than 999 between them; SYNC set. A FAIL names the step.

### The random number chip ###

- **The revision.** The diagnostics' stage 7 check (`diag22.s`) takes `$D3`, and `hwname.s` names it. Every test of
  NB_ID for exactly `$D2` (WINnH, MAP, AP8, in the BIOS and in OODOS's `crt.s` and `common.s`) becomes "revision 2
  or more": a sweep with its tests, in R2.
- **NB9, the random number chip** (a new check after NB4's clock chip): no `$D3`, SKIP; no CHIP, SKIP ("NO RANDOM
  NUMBER CHIP"); CHIP without LOCKED, FAIL ("NOT LOCKED"); otherwise read 32 bytes and FAIL if they are all one
  value or one 4-byte group repeated; then DRAW, and BUSY must clear and READY return within 150 ms; FAIL on FAULT.

## The ROM BIOS 0.21: sound card revision 3 ##

Status: **built** (2026-11-24: the sound device's units S18 and S19, in branch B). Moved from the card's spec and
build plan as built (hw/future/, removed in the cleanup pass, 2026-11-25); the card is [design.md, "Sound card
revision 3"](design.md#sound-card-revision-3), stage 10 itself [above](#plan2-card-tests), its tests
[hw/testing.md](testing.md#sound-card-revision-3s-tests). The ROM drives revision 3 only (the owner's
[Q12](design.md#the-drafts-questions-decided)); with any other card QUIET leaves it alone and the splash is silent.

- **QUIET** (Break, BRK, the demo's end, START) is one write of CTRL's RESET, with no record and no wait (the owner's
  ruling 5). BIOS 0.20's QUIET zeroed `$C500-$C53C`; on a revision 3 card that would write a `$00` into CMD, the
  start of a record that then swallows the next writer's first bytes, and a Break can land inside OODOS's own
  record. The strobe stops every sound, empties both FIFOs and drops a half-written record. The diagnostics' copy,
  QUIETM, is the same write; OODOS's cold boot strobes it too, before its first record.
- **The splash's BOOTSOUND:** the splash writes CTRL's RESET, waits for READY (250 ms at most, else it runs
  silent), and at the vertical blank its frame 0 begins on sends one BOOTSOUND record (tag `$FE`), its reply not
  waited for ([design.md, "The splash's sound"](design.md#the-splashs-sound)). Both 6510 players (`splash/bootsnd.s`
  and `splash/docsnd.s`), the ES5503 sample copy, the oscillator halt and the 80 KB wave image went: flash blocks
  24-28 (bios.cfg's WAVE) are a fill now. The image and the sequence's tables moved to `tools/sndflash/`, the input of
  `tools/mksndflash.py`.
- **`$C818`'s entries:** X = `$A2` BEEP, 800 Hz (the PC's beep) for A × 10 ms (A = 0: 250 ms; any other pitch is the
  BEEP record itself), and X = `$A3` STOPALL, which still sends the record (the owner's rulings 5 and 6: `$C818`
  gives a function only A). Both go through SNDCALL: no card (the ID not `$A3`), carry set at once; else READY
  awaited (250 ms), CMDRDY (100 ms), the record written whole under SEI (tag `$FF`), its REPLY awaited (100 ms), any
  other record read and dropped; A, X, Y and the windows kept, only the stack used. `$A0` and `$A4-$AF` are still
  refused.
- **The diagnostics' stage 10** drives the card by its records (`diagsnd.inc`): S1-S6 and S10 as [above](#plan2-card-tests).
  The old stage's S2-S8 (the host's walks of the card's RAM and wave RAM, the 6510 program `card6510.s`, the
  mailbox, the SIDs' OSC3 and ENV3) and S10's host writes to the chips went with revision 2's registers; DOCREGS and
  DOCN went from `diag21.s` in the review. The emulator's card faults for its tests: a card that never comes READY,
  a SELFTEST bit, a dropped or corrupted DMA byte, a dead interrupt.
- **`hwname.s`** names `SOUND_ID_V3` and no other sound card.
- **The ROM's console has no bell** (no BEL handling in `video.s`, `wozmon.s`, `bios.s` or `input.s`), so the spec's
  "the monitor's bell calls BEEP" had nothing to change.
- **Room:** ROM block 31 5,007 bytes free before, 8,479 after (the players went; QUIET shrank to one write; the
  sender, BEEP and STOPALL came); block 22 682 before, 1,219 after (D22ZP 67 to 63); block 21 7,891 to 7,713. DIAG
  with BIOS 0.21: a quick run 60.3 s, a full run 171.6 s.

## The ROM BIOS 0.23: north bridge revision 4 ##

Status: **built** (2026-11-27: feat/nb-rev4's R1, R3 and R8). The bridge is [design.md, "The north bridge, revision
4"](design.md#the-north-bridge-revision-4), its tests [hw/testing.md](testing.md#north-bridge-revision-4s-tests).

- **The revision.** Stage 7 (`diag22.s`) takes `$D4` exactly; another revision SKIPs, not known to this build.
  `hwname.s` knows `$D4` (`HW_NB_ID4`), and revision 3's `$D3` is gone from the ROM.
- **Break** (QUIET; the diagnostics' QUIETM): MIRCTL `$40` (the mirror off, MLATE cleared), TBDIV 1 and SHCTL 0, as
  any reset leaves them, beside TBCTL's `$C0`.
- **NB13, the mirror and the divider** (after NB12), interrupts off: TBDIV reads 1; at n = 3, 10 ± 1 MSF in 30 ms;
  at 0, none in 5 ms; DMA channel 7 by its own block (`DMA_B7`, since BIOS 0.24's DMA revision 3; SELECT before
  it: MODE `$42`, COUNT 4, CARD `$0D`) on a tested block's first four bytes with MIRE on: 3 ms on, MS0-MS3 within 1
  and MLATE clear; with MIRE off, written no more. With no revision 3 DMA controller the mirror's half SKIPs. Everything is put back whatever the outcome.
- **NB14, the window shadow** (after NB13), interrupts off: SHBLK, SHW0 and SHW1H read back two patterns (SHW1H bits
  3-0), SHCTL's SHE reads back set and clear; SHEXIT puts SHW0 (a tested block) in W0 a moment and SHW1H in WIN1H.
  The vector fetch itself is left to the bench with the CPLD (the owner's answer 5, 2026-11-27).
- A good run reports 36 tests passed (golden/romdiag.txt, BIOS 0.26).

## The ROM BIOS 0.24: DMA revision 3 ##

Status: **built** (2026-11-27: feat/dma-rev3's D2, the DMA campaign's branch (a)). The controller is [design.md, "The
DMA controller, revision 3"](design.md#the-dma-controller-revision-3): a block of registers per channel, no SELECT,
IEN and ACTIVE.

- **The revision.** `HAVEDMA`, stage 8's `CARDIS`, `diag21.s`'s SD3 and SD4 and NB13 take revision 3 (`$83`) exactly;
  `$82` is now as unknown as any other ID. `hwname.s` knows `DMA_ID_V3`.
- **Break** (QUIET; QUIETM): ABORT and STATUS at their new offsets, IEN cleared, each block's CARD back to its reset
  module (X stepping by `$10`), CONTROL left as it was; MODE is no longer cleared (its interrupt bit is gone).
  LOADRUN writes `DMA_ON` and leaves it on.
- **The SELECT rule's saves** are gone from every test that drives a channel: each writes its channel's block
  (`DMA_ADDR + DMA_Bn`), and `DMAWAIT` takes the block in X. NB3 tests the DMA's line with channel 3's IEN bit.
- **D1** reads each channel's block, 7 down to 0 (`$n0–$nC`; its `$nD–$nF` left alone: the shared registers are
  among them; MODE's bit 7 reads 0), puts each CARD back, then tests the blocks apart: every channel's ADDR written
  with its number, all eight before any is read, so a controller whose channel decode has an address line stuck
  fails, naming the channel (`test_bios_diag`'s `d1_names_a_channel_block_that_answers_for_another`, A6 stuck: CHANNEL
  7, REGISTER `$C470`). Then CONTROL's BURST bits, bits 1–3 and 7 reading 0.
- A good run reports 36 tests passed (golden/romdiag.txt: `D1   ID $83`; BIOS 0.26).


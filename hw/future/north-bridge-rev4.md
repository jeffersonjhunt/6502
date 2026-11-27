# North bridge revision 4: moving IRQ and DMA work into hardware, a staged plan #

*Plan, stages 1-3 before OODOS 1.0 (the owner, 2026-11-27); stage 4 deferred to the 65816.*

The plan moves interrupt and DMA work from OODOS into hardware in four stages, biggest win first: the bridge takes
over the 1 kHz tick, then window switching on interrupt entry, then a simpler DMA register map, with vectored IRQs
deferred.

It follows the pattern of the north bridge revision 3 work: a spec on a `docs/` branch, the owner's answers to its
open questions, numbered units on a `feat/` branch with one commit each, a review round, then the records and the
release.

**Where it sits in the roadmap** ([hw/roadmap.md](../roadmap.md), phase 2). OODOS's subsystems step comes first:
the driver blocks (the Disk II, then sound and video), then the CCP, DIAG and the loader in a block of their own
([hw/roadmap-memory.md](../roadmap-memory.md)). Stages 1 and 2 follow it, then the DMA campaign, which takes in
stage 3.

**No superseded hardware, no version gates** (the owner's rule until 1.0: AGENTS.md, hw/roadmap.md). Revision 4
replaces revision 3. Revision 3's support and tests are removed in the same build, and revision 4 is the only
bridge the ROM, OODOS and the emulator know, named in the commits. Nothing refuses an older bridge, so there is no
refusal path to build or test.

**Version numbers.** OODOS is 0.18 today (`SYS_MINOR`, `oodos/include/system.inc`), the ROM BIOS 0.22 (`BIOS_VMIN`,
`backplane/bios/diag.inc`) and OOLIB's interface 18 (`OOLIB_IFACE`, `oodos/sys/sys.inc`). Other work may ship
first, so this plan names "the next OODOS (0.19 or later)", "the next ROM BIOS (0.23 or later)" and "the next
interface (19 or later)", not fixed numbers.

## Why ##

The starting point, measured by `the_tick_costs_its_measured_cycles` (`emulator/test/host/test_oodos_input.cpp`):
a tick alone costs 143 cycles (142 when this draft was first written, before common memory shrank by 14 bytes).
With a layout-1 event area open it costs 188 cycles, and with layout 2 about 242. Those figures are the test's
records; its checks are ceilings, today's plus 4.

The cycle counts don't depend on the clock; their share of the CPU at 1 kHz scales with it:

| Case | Cycles | At 7,159,000 Hz (today's emulator) | At 8.18 MHz (the design, decided) |
|---|---|---|---|
| A tick alone | 143 | 2.0% | 1.7% |
| A layout-1 area open | 188 | 2.6% | 2.3% |
| A layout-2 area open | 242 | 3.4% | 3.0% |

Of the tick's cycles, only about 20 are real work. The rest is the BRK check (~19), the window bookkeeping (~55),
finding the source (~16) and the exit. That breakdown is from N10 (at 142) and hasn't been taken again.

Most of the arbitration is already in hardware: finding the source is one read of IRQL/IRQH through the /IACK poll,
and DMA priority and the request poll are the controller's. What costs cycles is everything around them.

## Stage 0: the spec (`docs/nb-rev4`) ##

Stage 0 writes and approves the spec before any code changes.

1. **D1.** Write this document out as the spec, laid out like the revision 3 spec: Why, What revision 4 adds, the
   registers, Apple II mode and Break (everything off while AMODE is set), what the bridge's logic grows by,
   Considered and not taken, Risks, and Open questions.
2. **D2.** DMA revision 3 is specified apart from the bridge, in [dma-rev3.md](dma-rev3.md) (stage 3, below).
3. **D3.** Record the owner's answers to the open questions (below), then merge.

## Stage 1: the bridge keeps time (`feat/nb-rev4`, units I1-I9) ##

Stage 1 removes the 1 kHz tick interrupt, which gets back the tick's share in the table above.

1. **I1.** Revision 4's equates and `NB_ID_V4 = $D4`. `NB_ID_V3` and revision 3's support go, in the ROM, OODOS
   and the emulator, named in the commit. (Today nothing in `oodos/sys` compares the bridge's ID with `NB_ID_V3`.)
2. **I2.** In the emulator:
    - the bridge writes MS0-MS3 into the event area by DMA every millisecond, at a physical address OODOS sets
      once (EVBLK plus the offset);
    - a tick-hook down-counter that raises MSF only when the hook is due;
    - new `test_nb_timebase` cases.

   The mirror and the counter are the north bridge's, not the CPU card's (the owner, 2026-11-27; question 3).
3. **I3.** Revision 4 is the emulator's only bridge: revision 3's model and its tests go.
4. **I4.** The next ROM BIOS (0.23 or later): Break turns the new registers off, plus a new NB diagnostic and its
   `test_bios_diag` cases.
5. **I5.** The next OODOS (0.19 or later):
    - CLKINIT, DEAFEN and CLKOFF (`oodos/sys/irq.s`) program the mirror and the counter;
    - TICK shrinks to running the hook, and EVALL and EVDIRTY go;
    - layout 2 keeps a software tick (open question 1).
6. **I6.** Measure the costs and pin them again, as records. `the_tick_costs_its_measured_cycles` goes from 143
   and 188 cycles to no interrupt at all. Re-check the 242-cycle layout-2 case, the tick's ceiling in
   `test_oodos_serial.cpp` (143 + 4) and the serial test's 320-cycle limit for a byte
   (`a_byte_costs_the_dispatcher_320_cycles_at_most_and_no_pass_reaches_a_character_time`).
7. **I7.** The next interface (19 or later) in `FT_INFO`, named in the commit. The event area's layout and the hook
   rules stay as they are. Then AGENTS.md (the new registers are OODOS's, with TBCTL and MS0-MS3) and SYSINFO's
   bridge line.
8. **I8.** The books: the Technical Reference (registers.json) and the Programmer's Guide (function 80), checked
   with `make -C docs check`.
9. **I9.** The owner's review round r1, with C (code) and T (test) findings fixed as their own commits.

## Stage 2: windows switched on interrupt entry (same branch, I10-I14) ##

Stage 2 takes the window bookkeeping, the dispatcher's largest overhead at about 55 cycles, out of every interrupt
that remains.

**It depends on the subsystems step.** That step changes how OODOS names its blocks: `CALL61` and `PGET`/`PPUT`'s
restore take the driver's block from a variable instead of naming block 61. Stage 2 changes the same bookkeeping
from the interrupt's side: IW0 goes, and CALLHOOK and HKBACK (`irq.s`) use the shadow registers; HKBACK also calls
`CALL61` in a debug build, to count the hook's cycles. So stage 2 is written against the subsystems step's code,
after it lands.

1. **I10.** In the emulator, the bridge sees VPB on the vector fetch, saves W0 and WIN1H into shadow registers and
   puts SYS_BLOCK in place. The handler gives them back by writing an exit register just before its RTI.
2. **I11.** The dispatcher drops IW0 and the save/restore code. CALLHOOK and HKBACK use the shadow registers.
3. **I12.** Re-pin the costs, as records. Expect about 45 fewer cycles for each vertical blank, serial byte and
   layout-2 tick.
4. **I13.** The books and records: the spec's text moves into `hw/design.md` and this file is removed, as in N22.
5. **I14.** Release the next OODOS and ROM BIOS, rebuild the cards, update the site.

## Stage 3: DMA revision 3, in the DMA campaign ##

Stage 3 is now part of the DMA campaign, with WIDE and the transfer framework, because all three change the same
controller and the same OODOS code. Its spec is [dma-rev3.md](dma-rev3.md).

Its reason here is simpler code more than cycles: it retires the SELECT rule (`hw/design.md`) and the save and
restore of `DMA_CONTROL` around each SELECT. The draft counted 36 uses of `DMA_CONTROL` in `oodos/sys`. Today there
are 29 instructions (31 lines, with two comments) in six files: bios.s 6, video.s 9, sound.s 6, irq.s 3 (DEAFEN),
disk2.s 3 and common.s 2. Nine of them are saves (`LDA DMA_CONTROL`), each with its restore. The draft's file list
left out irq.s, whose DEAFEN also tests `DMA_ID_V2`: under the no-version-gates rule, the DMA spec removes that
test with revision 2.

## Stage 4, deferred to the 65816: vectored IRQs ##

Deferred to the 65816 work (the owner, 2026-11-27): it saves the fewest cycles (about 30 per interrupt) for the most
risk.

It would need:

- the bridge's own /IACK poll, reusing the DMA controller's DREQ poll;
- vector substitution through VPB;
- a guard against BRK's $00 opcode, since BRK shares the IRQ vector on the 6502 and in 65816 emulation mode;
- the 65816's native IRQ vector at $FFEE.

## Open questions ##

Questions 1, 2 and 5 are the owner's. Question 3 is answered, and question 4 has moved to the DMA spec.

1. **With a layout-2 area open, the joysticks are sampled every tick. Should that keep a 1 kHz software tick, run
   slower, or wait for the USB card's events?**

   Recommendation: keep the 1 kHz software tick for layout 2. The event area's layout and meaning don't change,
   so no program sees a difference, and stage 2 already takes about 45 cycles off it. A slower rate would change
   what layout 2 gives a program. The USB card's events can retire the tick later, once they exist.

2. **Is VPB on the CPU card's side of the bridge in the new backplane design, or does it need a pin?**

   Recommendation: no new pin. The north bridge is on the CPU card (module ID `$D`, `hw/design.md`), beside the
   CPU, and it already uses VPB for its vector rule (VEC). VPB is also on the new bus already, at A47 in
   `hw/modules.md`'s 98-pin draft ("the north bridge's vector rule"). Stage 2 needs nothing new; the owner
   confirms when the pin positions are fixed (phase 7).

3. **Should the hook and the event-area mirror be bridge revision 4, or should they go onto the new CPU card along
   with the DMA controller?**

   Answered (the owner, 2026-11-27): the event-area mirror and the tick hook's counter are the north bridge's.

4. **The DMA register layout** (per-channel registers at a direct address, or a second SELECT for interrupt code)
   has moved to [dma-rev3.md](dma-rev3.md).

5. **Should the vertical blank's frame count stay in software, or should the video card keep its own counter that
   the bridge mirrors into the event area?**

   Recommendation: keep it in software. The frame interrupt stays either way, for the frame hook and the video
   driver's vertical-blank work (VBWORK), so a counter in hardware saves only the few cycles of the count. It
   would add a register to the video card and a second mirror to the bridge. Look at it again with the video
   card's RTL (phase 7).

# North bridge revision 4: moving IRQ and DMA work into hardware, a staged plan #

*Draft plan, 2026-11-27. Nothing is decided or built; the open questions at the end come first.*

The plan moves interrupt and DMA work from OODOS into hardware in four stages, biggest win first: the bridge takes
over the 1 kHz tick, then window switching on interrupt entry, then a simpler DMA register map, with vectored IRQs
deferred.

It follows the pattern of the north bridge revision 3 work: a spec on a `docs/` branch, the owner's answers to its
open questions, numbered units on a `feat/` branch with one commit each, a review round, then the records and the
release.

## Why ##

The starting point, measured by `the_tick_costs_its_measured_cycles`: a tick alone costs 142 cycles, about 2% of
the CPU at 1 kHz (142 x 1000 / 7,159,000). With a layout-1 event area open it costs 188 cycles (about 2.6%), and
with layout 2 about 242 (about 3.4%). Of the 142, only about 20 are real work; the rest is the BRK check (~19), the
window bookkeeping (~55), finding the source (~16) and the exit.

Most of the arbitration is already in hardware: finding the source is one read of IRQL/IRQH through the /IACK poll,
and DMA priority and the request poll are the controller's. What costs cycles is everything around them.

## Stage 0: the spec (`docs/nb-rev4`) ##

Stage 0 writes and approves the spec before any code changes.

1. **D1.** Write this document out as the spec, laid out like the revision 3 spec: Why, What revision 4 adds, the
   registers, Apple II mode and Break (everything off while AMODE is set), what the bridge's logic grows by,
   Considered and not taken, Risks, and Open questions.
2. **D2.** Add a DMA revision 3 section, kept apart from the bridge because the controller moves onto the CPU card
   in the new backplane.
3. **D3.** Record the owner's answers to the open questions (below), then merge.

## Stage 1: the bridge keeps time (`feat/nb-rev4`, units I1-I9) ##

Stage 1 removes the 1 kHz tick interrupt, which gets back about 2-3.4% of the CPU.

1. **I1.** Revision 4's equates and `NB_ID_V4 = $D4`, plus a sweep for every "revision 3 or more" check.
2. **I2.** In the emulator:
    - the bridge writes MS0-MS3 into the event area by DMA every millisecond, at a physical address OODOS sets
      once (EVBLK plus the offset);
    - a tick-hook down-counter that raises MSF only when the hook is due;
    - new `test_nb_timebase` cases.
3. **I3.** Make revision 4 the emulator's default bridge.
4. **I4.** ROM BIOS 0.21: Break turns the new registers off, plus a new NB diagnostic and its `test_bios_diag`
   cases.
5. **I5.** OODOS 0.17:
    - cold boot refuses `$D3` and older bridges;
    - CLKINIT, DEAFEN and CLKOFF program the mirror and the counter;
    - TICK shrinks to running the hook, and EVALL and EVDIRTY go;
    - layout 2 keeps a software tick (open question 1).
6. **I6.** Measure the costs and pin them again. `the_tick_costs_its_measured_cycles` goes from 142 and 188 cycles
   to no interrupt at all. Re-check the 242-cycle layout-2 case and the serial test's 320-cycle limit.
7. **I7.** Interface 18 in `FT_INFO`. The event area's layout and the hook rules stay exactly as they are, under the
   interface-stability rule. Then AGENTS.md (the mirror is OODOS's) and SYSINFO's bridge line.
8. **I8.** The books: the Technical Reference (registers.json) and the Programmer's Guide (function 80), checked
   with `make -C docs check`.
9. **I9.** The owner's review round r1, with C (code) and T (test) findings fixed as their own commits.

## Stage 2: windows switched on interrupt entry (same branch, I10-I14) ##

Stage 2 takes the window bookkeeping, the dispatcher's largest overhead at about 55 cycles, out of every interrupt
that remains.

1. **I10.** In the emulator, the bridge sees VPB on the vector fetch, saves W0 and WIN1H into shadow registers and
   puts SYS_BLOCK in place. The handler gives them back by writing an exit register just before its RTI.
2. **I11.** The dispatcher drops IW0 and the save/restore code. CALLHOOK and HKBACK use the shadow registers.
3. **I12.** Re-pin the costs. Expect about 45 fewer cycles for each vertical blank, serial byte and layout-2 tick.
4. **I13.** The books and records: the spec's text moves into `hw/design.md` and this file is removed, as in N22.
5. **I14.** Release OODOS 0.17 and ROM 0.21, rebuild the cards, update the site.

## Stage 3: DMA revision 3 (`feat/dma-rev3`, units M1-M6) ##

Stage 3 is about simpler code more than cycles: it retires the SELECT rule behind the save/restore pairs around 36
uses of `DMA_CONTROL` in `oodos/sys`.

1. **M1.** Revision 3's ID is `$83`. It adds an IEN register with one bit per channel, and either addresses each
   channel's registers directly or gives interrupt code its own SELECT (open question 4).
2. **M2.** The emulator model, plus a test that an interrupt between a SELECT and the channel's registers can't
   disturb the code it interrupted.
3. **M3.** OODOS: DEAFEN's eight-channel loop becomes a single write, and the save/restore pairs go, file by file
   (bios.s, sound.s, video.s, disk2.s, common.s).
4. **M4.** The SELECT rule in `hw/design.md` is retired or rewritten.
5. **M5.** The books.
6. **M6.** Review round r1, then the release.

## Stage 4, deferred: vectored IRQs ##

Decide this after stages 1-3 are measured: it saves the fewest cycles (about 30 per interrupt) for the most risk.

It would need:

- the bridge's own /IACK poll, reusing the DMA controller's DREQ poll;
- vector substitution through VPB;
- a guard against BRK's $00 opcode, since BRK shares the IRQ vector on the 6502 and in 65816 emulation mode;
- the 65816's native IRQ vector at $FFEE.

It would probably ride on the 65816 work rather than the OO-1.

## Open questions ##

1. With a layout-2 area open, the joysticks are sampled every tick. Should that keep a 1 kHz software tick, run
   slower, or wait for the USB card's events?
2. Is VPB on the CPU card's side of the bridge in the new backplane design, or does it need a pin?
3. Should the hook and the event-area mirror be bridge revision 4, or should they go onto the new CPU card along
   with the DMA controller?
4. For DMA revision 3: per-channel registers with a direct address (that would take the whole `$C400-$C47F` block,
   so the shared registers move), or a second SELECT for interrupt code?
5. Should the vertical blank's frame count stay in software, or should the video card keep its own counter that
   the bridge mirrors into the event area?

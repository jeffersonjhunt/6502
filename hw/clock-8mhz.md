# 8 MHz, the Video Card's Aperture, and 3.3 V RAM #

**The clock: decided (the owner, 2026-11-27): 8.18 MHz is the design. Built (2026-11-28, [the roadmap](roadmap.md),
phase 2, step 6, `feat/clock-818`):** the emulator, the ROM (BIOS 0.26) and OODOS (0.24, OOLIB interface 23) run at
8,181,818 Hz, with the cycle budgets re-pinned once, as records. The emulator's one constant is
`emulator/components/devices/include/oo1_clock.h` (seven OSC clocks in four native cycles), the ROM's and OODOS's
`HZ` in `backplane/bios/backplane.inc`, the page's `NATIVE_HZ` in `machine-port.ts`; `FT_INFO` reports the clock at
+5-8. [What changes where](#what-changes-where) lists the documents' edits, made with it.

**The video aperture's cache with /WAIT, and the 3.3 V RAM card: decided (the owner, 2026-11-27), as the way to
8.18 MHz.** 8.18 MHz needs both: the video card's interleave doesn't fit its cycle, and the 55 ns SRAM of the
earlier plan doesn't either ([the read budget](#the-read-budget-at-818-mhz)). Without them, 8.18 MHz would mean
wait states on memory and on the aperture.

**The open questions are answered** (the owner, 2026-11-27, "recommendations as listed"; [open
questions](#open-questions)); one of them, the I²C address, is still to verify against the datasheets.

*First drafted 2026-11-22 on `docs/backplane-8-slots`, before north bridge revision 3 merged; revised 2026-11-27 for
the owner's decision and for revision 3's timebase.*

Three changes that go together:

1. **Native mode at 8.1818 MHz** (14.31818 MHz × 4/7), exactly 8× the Apple II clock, from a 57.27 MHz master on
   the CPU card. Apple II mode stays cycle-exact. *Decided.*
2. **The video card's aperture** answers reads from a small block-RAM cache and pulls /WAIT on a miss, instead of
   keeping a window of every CPU cycle free in the SDRAM. The card stops depending on the CPU's clock. *Decided.*
3. **The RAM card uses 3.3 V SRAM** (8 ns) behind translators, on the 5 V bus. *Decided.*

The timing figures are estimates. They use design.md's assumed delays ([wait states and the read
budget](design.md#wait-states-and-the-read-budget)): tADS 30 ns, tDSR 10 ns, the north bridge 10 ns, 5 ns a
transceiver, a card's decode 10 ns, lane steering 5 ns. Each part's datasheet and the bench are to check them.

## Goals ##

- More native speed for the cost of one part on the RAM card, and none on the bus's timing rules.
- Apple II mode unchanged: 65 cycles a line, 17,030 a frame, the long cycle kept.
- No wait states on memory or I/O at the new speed.
- Room for later: a W65C816S at about 10 MHz on the same backplane and cards
  ([later: 10.23 MHz and the 65816](#later-1023-mhz-and-the-65816)).

## The clock ##

**Decided (the owner, 2026-11-27): 8.18 MHz is the design.** The parts below (the Si5351, the 4:3 shape, the early
write strobe) are how it is made; each is to check on the bench.

| | Today | 8.18 MHz |
|---|---|---|
| Source | a 14.31818 MHz crystal | an **Si5351A** on the CPU card (25 MHz crystal), one PLL for both outputs |
| Master (to the north bridge's divider) | 14.31818 MHz | **57.2727 MHz** (4 × 14.31818) |
| Native PHI2 | ÷2: 7.15909 MHz, 139.7 ns | **÷7: 8.18182 MHz, 122.2 ns** |
| PHI2 shape | 50%: 69.8 ns high, 69.8 low | **4:3: 69.8 ns high (4 ticks), 52.4 ns low (3 ticks)** |
| Apple II mode | ÷14, every 65th cycle ÷16 | **÷56, every 65th cycle ÷64**: the same cycles to the nanosecond |
| OSC line (B30) | 14.31818 MHz | 14.31818 MHz, the Si5351's second output |

- **The Si5351's settings:** the PLL at 801.818 MHz (25 MHz × (32 + 4/55), exact); output 0 ÷14 = 57.2727 MHz
  to the north bridge; output 1 ÷56 = 14.31818 MHz to OSC. Both come from one PLL with integer dividers, so they
  stay locked to each other, and the Disk II's ÷7 of OSC stays locked to PHI2 as on the Apple.
- **The divider stays synchronous** in the north bridge, on the master. Switching between native and Apple mode
  is still a change of divider at a cycle boundary, with no short pulse and no clock mux. The CPLD counts at
  57.27 MHz (the ATF1508AS-7's counter limit is about twice that: to check).
- **Why 4:3:** the long high phase keeps write timing as it is today (below), and 52.4 ns low is ample for
  tADS (30 ns) and, later, the 65816's bank byte.
- **Write strobes end one master tick early.** The north bridge ends /WE (and any card's write strobe it
  qualifies) 17.5 ns before PHI2 falls, from the master clock. The W65C02S holds write data and address only about
  10 ns after the fall, and a strobe gated by PHI2 reaches the memory later than that through the north bridge
  and the transceivers. Ending it early removes that race, and still leaves about 15 ns of data setup.
- **The W65C02S at 8.18 MHz** is well inside its 5 V rating: 122.2 ns against the 70 ns minimum cycle, 69.8 and
  52.4 ns against the 35 ns minimum high and low.
- **Other parts on PHI2:** the W65C22 VIA and the W65C51 are 14 MHz parts at 5 V; the 4:3 shape is inside their
  pulse-width limits (to check against their sheets).
- **The bridge's timebase doesn't change** (north bridge revision 3, [design.md](design.md#the-timebase)). Its
  1 kHz tick, MS0-MS3 and MSS count OSC, which stays 14.31818 MHz, not PHI2: the tick's 2-in-11 pattern and its
  157,500 OSC clocks in 11 ms hold as they are. What changes is the tick in CPU cycles: about 8,181.8 a millisecond
  (exactly 90,000 in 11 ms), not 7,159.09. **TBSUB** is "OSC clocks since the tick, halved", which equals native
  cycles only at ÷2; at 8.18 MHz it either counts native cycles from the master (0–8,181) or keeps OSC ÷ 2 and stops
  being cycles. **Decided ([open question 6](#open-questions)): TBSUB counts native cycles from the master,
  0–8,181**, so it stays cycles at either clock.
- **Who programs the Si5351 at power-on: nothing (decided, [open question 1](#open-questions)).** Its outputs are
  off until its registers are written, so the part is ordered NVM-programmed (a custom-programmed Si5351A) with the
  settings above, and comes up with both outputs running. The north bridge writes nothing to it and needs no clock
  of its own before the master runs.

## The read budget at 8.18 MHz ##

| Path | 7.16 MHz (today) | **8.18 MHz** |
|---|---|---|
| Memory over the backplane: the slowest access time that fits | 64.7 ns | **47.2 ns** |
| A card's CPLD register read: time to spare | 45 ns | **27.5 ns** |
| ROM A on the CPU card: the slowest access time that fits | 89.7 ns | **72.2 ns** |
| Write data: slack before PHI2 falls | 33 ns | **33 ns** (4:3) |

- **Memory:** no wait states with the 3.3 V RAM card ([below](#the-ram-card-33-v-sram)). The 55 ns parts of
  today's plan don't fit: with them, every memory cycle takes a wait state, which costs more than the clock gains.
- **I/O:** no wait states. 27.5 ns to spare covers the 3.3 V cards' translators (about 5 ns each way).
- **ROM A:** 55 ns flash (SST39SF040-55), still 5 V, no wait states.
- **WAIT0–WAIT3** stay 0 at 8.18 MHz. Slow cards (the RP2350 cards, the serial card) keep pulling /WAIT as now.

## The RAM card: 3.3 V SRAM ##

**Decided (the owner, 2026-11-27): needed for 8.18 MHz, since the 55 ns SRAM doesn't fit.** 5 V SRAM fast enough
for this (10–12 ns, the AS7C4098A kind) is legacy, with few suppliers. 3.3 V SRAM at 8–10 ns (ISSI's
IS61WV family) is plentiful and cheaper. The bus stays 5 V; the card translates.

- **The part (decided, [open question 2](#open-questions)): the card is laid out for the 1M × 16 part**
  (IS61WV102416, 2 MB), **8 ns grade**, so a 65816's larger memory and 10.23 MHz later need no new card. The
  machine's map uses 1 MB of it until then. A 512K × 16 (IS61WV51216) is the whole 1 MB in one chip; whether it
  shares the footprint, and so which part is fitted first, is [open question 10](#open-questions).
- **Address and control in:** A0–A23, /MEM, RWB, /WORD and the byte lane into 3.3 V parts with 5 V-tolerant
  inputs: the card's decode CPLD (an XC9500XL-class part, decided: [open question 4](#open-questions); about 5 ns
  pin to pin, for the decode and the lane steering) and 74LVC245s for the SRAM's address lines. The buffers run in parallel with the decode, so they
  aren't on the critical path.
- **Data:** D0–D15 through a 74LVC16T245 (dual supply: true 5 V levels out to the bus), direction from RWB,
  enabled only on the card's own cycles. As on the video card.
- **The card's read path:** about 4.5 ns more than a 5 V chip driving the bus itself (the data translator), and
  about 5 ns less in the decode with a 5 ns CPLD instead of design.md's assumed 10 ns. The net is about even:
  the 47.2 ns above holds, and the 8 ns part leaves about 37 ns of margin at 8.18 MHz.
- **Unchanged:** the card is plain 16-bit SRAM selected by address, as decided; ROM A stays on the CPU card at
  5 V; byte and word cycles and the lane steering are as B4 has them.
- **Check on the bench:** the 74LVC16T245's turn-on from its enable at 5 V on the B side, and the SRAM's tACE
  through the CPLD's chip select.

## The video card: the aperture cache and /WAIT ##

**Decided (the owner, 2026-11-27): needed for 8.18 MHz, since the interleave doesn't fit.** It replaces
[the interleave](video-card-hw.md#the-interleave-zero-wait-aperture-reads).

**Why the interleave doesn't hold.** video-card-hw.md issues ACTIVE about 30 ns into the cycle, when the address
is valid at the CPU. It still has to cross to the card and be captured there:

| Step | ns from PHI2's fall |
|---|---|
| Address valid at the CPU | 30 |
| The north bridge's window bits (A16–A23 choose the aperture) | 40 |
| The CPU card's driver, the backplane, the card's 74LVC245 | about 51 |
| Captured on the card's 100.7 MHz clock (1–2 ticks) | about 60–70 |
| ACTIVE, 2 clocks, READ, CAS latency 2 | about 110 |
| Captured, out through the FPGA and the 74LVC16T245 | about 124 |
| The backplane, the CPU card's transceiver: **at the CPU** | **about 131** |
| Needed by: 7.16 MHz / 8.18 MHz | 129.7 / 112.2 |

At 7.16 MHz it is within about ±10 ns depending on where the card's clock edges fall: a bench question, not a
guarantee. At 8.18 MHz it is about 20 ns short. And at 8.18 MHz a cycle is about 12.3 card clocks: with about 6
kept for the CPU, an 8-word scanout burst no longer fits in the rest.

**The proposal:**

- **A read cache in block RAM:** 32 lines of 16 bytes (512 bytes; one 8-word SDRAM burst a line), tagged by card
  address. A hit is answered in about one card clock: data on the bus at about 75 ns, zero wait states at 8.18
  MHz and at 10.23. CPU reads of card memory are mostly in order (blits, save-under, scrolling), so a line hits
  about 15 times in 16; scattered single-pixel reads miss.
- **A miss pulls /WAIT** (the 74LVC07A already on the card). The card knows by about 65 ns; the north bridge
  needs RDY by about 112 ns. The arbiter gives a pending miss the next slot after the burst or refresh under way;
  the worst case is about two wait states. The line is then in the cache and the card lets /WAIT go.
- **Tags are card addresses,** not CPU addresses, so changing an aperture slot's mapping needs no flush.
- **Coherence.** Everything that writes card memory goes through the card: the aperture, the port, the Apple
  mirror, and later the draw commands and a copy engine. Each write updates a cached line that holds its address
  (write-update), so a hit is never stale. A miss's fetch waits for the posted writes to that line to drain, or
  merges them, so a write followed by a read of the same byte returns the write.
- **Posted writes stay,** in a FIFO (16–32 entries) that **combines** writes in order into bursts, so a port DMA
  of words costs one burst every 8 words, not a row open each. A full FIFO pulls /WAIT (rare: a CPU writes at most
  once every 4 cycles; a word DMA through the port, once a cycle).
- **The port's read-ahead stays** as it is: DMA reads come from block RAM.
- **No CPU window.** Scanout, refresh, the cache's fills and the FIFO share the SDRAM through the arbiter, not
  in step with PHI2. The card samples PHI2 only to find a bus cycle's edges. **The card no longer depends on the
  CPU's speed:** 7.16, 8.18 or 10.23 MHz, a 6502 or a 65816.
- **Apple II mode:** unchanged. The aperture is inert there; the snoop's writes are posted as now.

**The bandwidth budget, again.** Without the window the SDRAM gives about 170 MB/s (video-card-hw.md's own
figure), about 5.4 KB a line period (31.78 µs): **about 335 fetches of 16 bytes a line**, against 227 today.
Refresh takes about 3 of them, and the CPU's and DMA's traffic, combined into bursts, a few tens at most.

| From video-card-hw.md's table | Fetches a line | Today (227) | With the cache (about 300 left) |
|---|---|---|---|
| Two type 7 layers | 160 | fits | fits |
| Type 7, a tile layer and typical sprites | 159 | fits | fits |
| The worst-case sprites beside type 7 and a tile layer | 255 | **doesn't fit** | fits |

The headroom section's "without the interleave" column (8-bit to 1280×1024, 16-bit to 1080p-class) becomes the
normal case.

**Costs:** about 512 bytes of block RAM and a few hundred LUTs for the cache and the combining FIFO; a wait state
or two on a CPU read that misses.

**The emulator:** today the aperture has no wait states. Modelling the cache's misses (a miss costs the CPU two
cycles) would move tests with cycle budgets that read the aperture at random. **Decided ([open question
3](#open-questions)): the emulator doesn't model the misses until the video card's RTL exists**, and keeps the
aperture at no wait states till then; the RTL gives the real miss pattern to model.

## The backplane at 8.18 MHz ##

With 8 slots (about 16 cm at 20 mm pitch, about 80 pF a line):

- **/WAIT's pull-up: about 470 Ω.** With 1 kΩ the line takes about 55 ns to come back up after a card lets go,
  most of a cycle; 470 Ω makes it about 26 ns. The north bridge samples /WAIT on the master clock, never through
  logic straight to RDY.
- **Series resistors (22–33 Ω) at the drivers** of PHI2, the write strobes and /DMA, with the CPU card at one end
  of the backplane. Full termination isn't needed at this length; the scope says if it is.
- **Grounds:** the draft pin-out's rule (at most four lines between grounds, a ground beside PHI2 and OSC) stands.
- **The expansion bus** (BR0–BR2, possible, not designed) is behind a bridge, and its cards take wait states
  anyway; it doesn't add to the backplane's 8 slots of loading.

## Software ##

Everything that counts PHI2 cycles as time moves from 7,159,090 to **8,181,818 Hz**: delay loops, the cycle
counts in OODOS that stand for a millisecond, the ROM's clock checks, the splash's timing, and in the emulator every
card that turns CPU cycles into real time. **The plan: one `HZ` symbol** in `backplane/bios/backplane.inc` (it
defines none today), the include the ROM and OODOS share (`oodos/sys/sys.inc` includes it) and that `oohw.inc`'s
users reach too, with `sys.inc`'s `TICK_CYCLES` derived from it; and **one constant in the emulator**.

**OODOS reports the native clock (decided, [open question 9](#open-questions)).** Before 1.0, `FT_INFO` gains the
native clock in Hz, as an addition with OOLIB's interface version raised and named, so a program that times itself
by the VIA's timer 1 reads the clock rather than assume it. It goes in with the switch (the roadmap's phase 2, step
6), and the Programmer's Guide's function 80 entry follows.

**What doesn't move.** The bridge's tick, MS0-MS3 and MSS count OSC (above), so OODOS's millisecond counter, its
tick and `FT_CLOCK` keep their rate: the tick no longer reloads a VIA timer. Timer 1 is the program's since revision
3 (AGENTS.md), so a program that paces itself by it counts PHI2 cycles, and its own reloads change. Apple II mode
runs at 1.0205 MHz in both, and the ES5503 keeps its own clock.

**The code that said 7.16 MHz** (found 2026-11-27 by a search for 7159090, 7,159,090, 119318, 7.16 MHz and
7,159; all changed at the switch, 2026-11-28, and `tools/clock_literals.py`, the suite test_clock_literals, now fails
on a clock figure written as a number outside the constants):

| Where | Today | Change at the switch |
|---|---|---|
| `backplane/bios/diag21.s`, `diag22.s` | `HZ = 7159090` in each; diag21's KB-a-second sum by it; diag22's "NOT WITHIN 0.1% OF 7159090" | the shared `HZ` |
| `backplane/oohw/oohw.inc`, `hwclock.s` | 7,159,090 in comments (HW_DEC's example, the measured clocks) | the comments; `HZ` from `backplane.inc` |
| `oodos/utils/sysinfo.s` | " at 7.159 MHz" in a comment; the clock it prints is measured | the comment; the golden outputs move with the measured clock |
| `oodos/sys/sys.inc` | `TICK_CYCLES = 7159`, a tick in whole CPU cycles (the debug build's whole-tick constant, DMAGO's piece's bound) | 8,181, from `HZ` |
| `oodos/sys/disk2.s`, `input.s`, `bios.s` | a millisecond as 7,159 cycles (disk2.s's delay; input.s's and bios.s's comments on a tick's length) | from `HZ` |
| `backplane/bios/sd.s`, `diag23.s`, `flash.s`, `bios.s`, `wozmon.s` | waits and delays timed "at 7.16 MHz" (NOSPLASH's 2 s, the launcher's 0.5 s, the flash poll's 180 ms, SWAIT's millisecond of 256 passes of 28 cycles, WOZMON's 19,200-baud wait of 3,730 cycles) | each recounted at 8.18 MHz: 14% shorter if left as cycles |
| `backplane/bios/backplane.inc` | `NB_TBSUBL`: "native cycles into the millisecond (0-7,159)"; no `HZ` | `HZ`, defined here (7,159,090 until the switch, then 8,181,818); `NB_TBSUBL`'s range 0-8,181, native cycles ([open question 6](#open-questions)) |
| The emulator's cards: ten `NATIVE_HZ = 7'159'090` (`video_card.h`, `usb_card.h`, `sd_card.h`, `flash.h`, `ds3231.h`, `atecc608.h`, `sound_card.h`, `sound_card3.h`, `backplane_bridge.h`, and `disk2_card.cpp`), `tl16c552a.h`'s `UartChannel::CPU_HZ` (the serial card's line timing; it replaced `acia6551.h`'s in phase 2, step 5) and `disk2_card.h`'s `cpu_hz_` member | 7,159,090: **twelve copies, not one constant** | one constant, 8,181,818, that each card reads |
| The emulator's bridge, `backplane_bridge.cpp` | "OSC is 2 × NATIVE_HZ by definition": two OSC clocks a native cycle | seven OSC clocks in four native cycles |
| The emulator's machine and session (`machine.h`, `machine.cpp`, `session.h`), `apps/emu/pacing.h` | "0: 7.16 MHz" in comments | the comments |
| The WebUI (`apps/web/ui/src`: `machine-port.ts`'s `CLOCKS_HZ`, `toolbar.ts`'s `CLOCK_TEXT`, `main.ts`'s and `status-strip.ts`'s label, `wasm-port.ts`), `apps/web/bindings.cpp`'s example | 7,159,090 and "7.16 MHz" | 8,181,818 and "8.18 MHz" |
| Host tests (`emulator/test/host`: `oodos_rig.h` and about thirty suites, `FRAME = 119'318` and others; the SYSINFO goldens), the web tests (`apps/web/test/boot.mjs`, `ui/e2e/panel.spec.ts`, `wasm-port.test.ts`) | 7.16 MHz / 60 a frame, and cycle budgets | 136,364 a frame, from the one constant; budgets re-pinned once, as records |
| The ES5503 (`es5503.h`'s `CLOCK_HZ`, `sound_fw.cpp`'s `DOC_RATE_32`, the splash's `docsamples.py`) | 7,159,090 | **unchanged:** the chip's own clock, as on the IIgs, not the CPU's |
| Apple II mode, the IIe ROMs, `$C019` | 17,030 cycles a frame | unchanged |

## Later: 10.23 MHz and the 65816 ##

Not proposed now; recorded so the choices above don't close it off.

- **The clock:** the north bridge writes the Si5351's PLL to 715.909 MHz (25 MHz × (28 + 7/11)): output 0 ÷10 =
  71.59 MHz, output 1 ÷50 = 14.31818 MHz. PHI2 ÷7 = 10.2273 MHz, Apple ÷70 with ÷80 every 65th cycle. Chosen at
  reset; no other part changes. Today's choice (question 1: an NVM-programmed part that nothing writes) doesn't
  close this off: the 10.23 MHz setting would add the bridge's write at reset, or a part with both settings.
- **The 65816's bank byte** (A16–A23 on D0–D7 while PHI2 is low) comes about 9 ns after the low address, through
  the CPU card's latch, and the read transceiver must turn on one master tick after PHI2 rises (the 65816 drives
  the bank byte about 10 ns into the high phase). VDA and VPA let the north bridge skip wait states on cycles
  that touch nothing.
- **What 10.23 MHz with a 65816 asks of the bus:**

  | Path | 8.18 MHz, 6502 | 10.23 MHz, 65816 |
  |---|---|---|
  | Memory: the slowest access time that fits | 47.2 ns | **about 14 ns: 8 ns SRAM and the 5 ns decode** |
  | A CPLD register read: time to spare | 27.5 ns | **about 3 ns: one I/O wait state, set in the north bridge** |
  | ROM A | 72.2 ns | 47.8 ns: one wait state |

- **So the parts chosen now carry over** if the RAM card takes the 8 ns grade and the 5 ns decode CPLD, and the
  north bridge gains a default I/O wait state (0 at 8.18 MHz, 1 at 10.23). The video card's aperture already
  doesn't care.

## What changes where ##

The documents, when the emulator switches (the clock, the cache and the RAM card are all decided):

| Document | Change |
|---|---|
| design.md, [CPU and clocks](design.md#cpu-and-clocks) | the Si5351 and 57.27 MHz master instead of the 14.31818 MHz crystal; the divider table (÷7 native, ÷56/÷64 Apple); 4:3 PHI2; the early write strobe; the 8.18 MHz read budget. *Today it carries a note of the decision only.* |
| design.md, [north bridge registers](design.md#north-bridge-registers) | MODE's TURBO bit: reserved for the 10.23 MHz setting; the Si5351A is NVM-programmed, so the bridge writes nothing to it; the clock is revision 4's ([open question 8](#open-questions)) |
| design.md, [the timebase](design.md#the-timebase) | the tick in native cycles (about 8,181.8, 90,000 in 11 ms); TBSUB's range and unit |
| design.md, [wait states and the read budget](design.md#wait-states-and-the-read-budget) | the table at 8.18 MHz; 8 ns SRAM; /WAIT's pull-up and its sampling |
| design.md, [one backplane](design.md#one-backplane-the-slots-and-the-reserved-pins) | "a passive bus at 7.16 MHz" becomes 8.18 MHz |
| modules.md | the RAM card's translators; /WAIT's pull-up value; series resistors on the strobes; the passive bus's 7.16 MHz |
| video-card-hw.md | "The interleave" replaced by the cache and /WAIT; the bandwidth budget at about 335 fetches; the headroom section; the "CPU access" row; the turbo note; and the aperture's wait states (zero on a hit, /WAIT on a miss), which the first draft put in video-rev2.md |
| video-rev2.md | **none: it is frozen.** Its aperture text stays as the record; the change goes to video-card-hw.md, above |
| diag.md | stage 7's clock check against `HZ` |
| oodos.md, oolib.md, ooui.md, testing.md | the cycle counts given as a millisecond, a frame or a budget at 7.16 MHz |
| The books: the Technical Reference (chapters 1, 5, 6, 9, 10, 11, 14 and 15 name 7.16 MHz), the Programmer's Guide (chapters 7 and 8), the User's Guide (chapter 4) | 8.18 MHz, with the emulator's switch |

## Open questions ##

**Decided (the owner, 2026-11-27, "recommendations as listed"):** questions 1-9, below. The text above follows
them. Question 10 is new and open.

1. **Who programs the Si5351 at power-on?** Decided: **nothing.** The Si5351A is ordered NVM-programmed with the
   settings above, so its outputs run from power-on and the bridge needs no clock of its own first.
2. **The RAM card's part.** Decided: **laid out for the 1M × 16 part** (IS61WV102416), **8 ns grade**, for a
   65816 and 10.23 MHz later.
3. **Does the emulator model the aperture cache's misses?** Decided: **not until the video card's RTL exists.**
   The aperture keeps no wait states in the emulator till then.
4. **The decode CPLD on the RAM card (and the cards with registers).** Decided: **an XC9500XL-class part**, 3.3 V
   with 5 V-tolerant inputs.
5. **The cache and /WAIT on the video card, and the 3.3 V RAM card.** Decided: **approved as the way to 8.18 MHz**
   with no wait states. Their status in this document is decided.
6. **TBSUB at 8.18 MHz.** Decided: **TBSUB counts native cycles** from the master (0–8,181), as its name in
   `backplane.inc` says. *The emulator (built):* OSC clocks since the tick × 4 ÷ 7, whose highest reading, in the
   cycle holding the next tick, is 8,182: one more than the hardware's counter would show (open, for the owner). North bridge revision 4 carries it
   ([design.md, "The clock in revision 4"](design.md#the-clock-in-revision-4)).
7. **The I²C address.** The Si5351A's usual address is `$60`, and so is the ATECC608B's as shipped; both are on the
   bridge's bus. Decided: **check both datasheets, then order the Si5351A at another address** (`$61`, say), with
   the ATECC608B left as shipped. *To verify against the datasheets:* that the two do clash at `$60`, and which
   other addresses the Si5351A is offered at. An NVM-programmed Si5351A (question 1) still answers on the bus.
8. **Which north bridge revision carries the clock.** Decided: **revision 4.** The divider, the 4:3 shape, the early
   write strobe and the Si5351A are revision 4's hardware, under `$D4`, with no register change for them
   ([design.md, "The clock in revision 4"](design.md#the-clock-in-revision-4)).
9. **Does software ever need to know the clock?** Decided: **OODOS reports the native clock before 1.0,** as an
   addition to `FT_INFO` ([Software](#software)).
10. **Which RAM part is fitted first (new, open).** The card is laid out for the 1M × 16 part (question 2). Does the
    512K × 16 (IS61WV51216, the 1 MB the map uses) share its footprint, and if so which is fitted on the first
    boards? *Recommended:* check the two datasheets' packages; fit the 1M × 16 on the first boards either way, so
    one part is bought and tested and the 65816 needs no rework, with its upper 1 MB unused until then.

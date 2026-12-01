# OO-1 roadmap: to OODOS 1.0 and beyond

*Revised 2026-11-27. The owner's decisions are recorded under [Decided](#decided-and-still-open); the rest is
proposal. Item codes (H1, O2, G1 …) are from [roadmap-inventory.md](roadmap-inventory.md); the owner's items are
A1-A4.*

## The owner's items

| | Item | Where it goes |
|---|---|---|
| **A1** | Load the sound card the way the video card is loaded: storage to RAM by DMA, then RAM to the card by DMA. Could one framework, taking a source and a destination, serve video, sound, the OO-AP and the rest, and save system space? | Phase 2, the DMA campaign |
| **A2** | WIDE: full 16-bit transfers between RAM and DMA devices (storage, video, sound, OO-AP) | Phase 2, the DMA campaign |
| **A3** | Interrupt work moved from the CPU to the north bridge ([design.md, "The north bridge, revision 4"](design.md#the-north-bridge-revision-4); stages 1-2 built, OODOS 0.20) | Phase 2, before the DMA campaign |
| **A4** | The OO-AP ([expansion/ooap-design.md](expansion/ooap-design.md), branch `docs/ooap-gwbasic-formats`) | Phase 1 (its design made to fit the new bus), then its own track |

## Decided, and still open

- **Decided (the owner, 2026-11-27):** OODOS's subsystems step, at the start of phase 2:
  - the driver-block mechanism, Disk II first;
  - then sound and video;
  - then the CCP, DIAG and the loader in a block of their own.
- **Decided (the owner, 2026-11-27, "recommendations as listed"), the seven questions on A1-A4:**
  1. **The transfer framework** is built: an endpoint table, the caller lending the buffer, and each device's call
     keeping its meaning (`SN_TUNE` still "a tune in slot n", taking a file or RAM).
  2. **WIDE** goes on the SD, sound and OO-AP cards; USB and serial stay bytes; and RAM-to-RAM copies use it at once.
  3. **North bridge revision 4's stages 1-3 come before 1.0**; stage 4 (vectored IRQs) comes with the 65816. The
     event-area mirror is the north bridge's.
  4. **8.18 MHz is the design,** and the emulator switches to it before 1.0 (phase 2, step 6), with the cycle
     budgets re-pinned once, as records.
  5. **The OO-AP is a normal card on the new bus:** ID 5, DMA by module ID. A slot or the expansion bus is the
     board design's choice.
  6. **The OO-AP's emulator** runs in parallel after phase 1; its software comes after 1.0.
  7. **`docs/nb-rev4` and `docs/ooap-gwbasic-formats` are pushed to Gitea,** and phase 1's unification is done on
     one branch, `docs/plan-unify`.
- **Decided (the owner, 2026-11-27, "recommendations as listed"):** review round r1's 19 findings on phase 1 were
  fixed as recommended, and the specs' 27 open questions answered as recommended (north-bridge-rev4.md 3,
  clock-8mhz.md 9, the DMA spec 10, the OO-AP's design 5), each recorded in its file's open questions (the DMA
  spec's, built and removed, in [oodos.md](oodos.md#the-dma-campaigns-decisions)).

## The standing rules this roadmap keeps

- **No superseded hardware.** Until 1.0, no support or tests for a revision we have moved past; a replaced
  revision's options, paths and tests go in the same build, named. *Ended at 1.0 (the owner, 2026-11-30): a later
  revision is supported as an addition behind the frozen interface.*
- **No version gates before 1.0.** Versions are reported, never checked. Interfaces change freely before 1.0,
  each change named, and only grow after it. *From 1.0 the freeze in AGENTS.md carries it: OODOS never refuses a
  caller for its version, and every interface change is an addition with its version raised.*
- **Tests guard real failures**; measurement tests are records; cycle pins are ceilings.
- **Each campaign** follows the north bridge revision 3 pattern: a spec on a `docs/` branch, the owner's answers,
  numbered units with one commit each, one review round, the records, the release.

## Phase 1: one coherent set of plans (docs only, now)

**Written 2026-11-27** on `docs/plan-unify`, which merges `docs/roadmap`, `docs/g3-done`, `docs/nb-rev4` and
`docs/ooap-gwbasic-formats`, and four units:

| Unit | Branch | What |
|---|---|---|
| The 8 slots and the clock | `docs/pu-clock` | The 8-slot corrections are re-applied by hand to today's `hw/design.md`, `hw/modules.md` and the Technical Reference's overview. [clock-8mhz.md](clock-8mhz.md) is added: the clock is decided, and the aperture cache and the 3.3 V RAM card are proposed as what 8.18 MHz needs (both decided since, 2026-11-27). `docs/backplane-8-slots` itself isn't merged. |
| North bridge revision 4 | `docs/pu-nbrev4` | north-bridge-rev4.md (its text in [design.md](design.md#the-north-bridge-revision-4) since stages 1-2 were built): the versions renumbered and the figures checked (the tick is 143 cycles now). Revision 3 is removed, not refused. Stage 3 points at the DMA spec. |
| The DMA spec | `docs/pu-dma` | hw/future's DMA spec (built and removed: [design.md](design.md#the-dma-controller-revision-3) and [oodos.md](oodos.md#the-transfer-framework) carry its text), new: revision 3's registers, WIDE per card, the framework (`DM_MOVE`), units M1-M13, tests, risks and open questions. |
| The OO-AP | `docs/pu-ooap` | [ooap-design.md](expansion/ooap-design.md) and its emulator spec, on the new bus: ID 5, DMA by module ID, /WAIT, 8.18 MHz, 5 V. The card's own design is unchanged. |

Then: one review round, the owner's triage, and the merge into main on the owner's word.

## Phase 2: what 1.0 freezes, settled

The order matters. Freed memory comes first, then the DMA work that spends it, then the audit of the result.

1. **T1: test_bios's key sampling** (S). **DONE 2026-11-27** (fix/key-sampling, merged). It removes the "ROM code only at the end" trap before the BIOS work below.
2. **OODOS's subsystems: drivers out of resident memory** **DONE 2026-11-27** (OODOS 0.19, main 11aa0670). (M-L; decided with the owner, 2026-11-27, from
   [roadmap-memory.md](roadmap-memory.md)). **DONE 2026-11-27** (feat/subsystems, OODOS 0.19, OOLIB interface 19:
   functions 51, 82 and 83 no longer reach blocks 58-63; [hw/oodos.md](oodos.md#oodos-019-the-subsystems-step)).
   As planned below. Today block 60 has 285 bytes free, block 61 788, block 62 192 and
   common memory 61. This step frees about 19 KB, and changes no program interface.
   1. **The driver-block mechanism, with the Disk II first.** The helpers that name block 61 today (`CALL61`,
      `PGET`/`PPUT`'s restore) take the driver's block from a variable instead. The Disk II driver goes to a block
      of its own, mapped in for each O:/P: call, and is loaded only if a Disk II is fitted. Its loops keep their
      page alignment. Measure the switch's cost, and bring the moved handler-cost pins to the owner once, as
      records. This frees about 4.3 KB of block 61.
   2. **Sound and video** go into driver blocks the same way, once the Disk II has proved the mechanism. That
      frees about 6.2 KB of block 61.
   3. **The CCP, DIAG and the loader** go into a block of their own, mapped into W3 while no program runs, and
      cold boot's bytes are reused after boot. Nothing is read from the card, so warm boot stays as fast. That
      frees about 8.8 KB of block 62, and its 1.3 KB of buffers.
   - Not the Disk II's other choices: a smart native mode on the card stays on the hardware track (phase 7) as an
     option, and native O:/P: stay.
3. **A3, stages 1-2: the north bridge keeps time and switches the windows on interrupt entry** (M-L). **DONE
   2026-11-27** (feat/nb-rev4, OODOS 0.20, ROM BIOS 0.23, OOLIB interface 20, north bridge `$D4`;
   [design.md](design.md#the-north-bridge-revision-4), [hw/oodos.md](oodos.md#oodos-020-north-bridge-revision-4)). With no hook and no
   layout-2 area there is no tick interrupt at all; a layout-2 tick is 153 cycles (242 before), a frame 192 (231).
   - With no event area or a layout-1 area open, it gains the tick's share of the CPU: about 2% at 7.16 MHz, 1.7%
     at 8.18 MHz (2.6% and 2.3% with layout 1). Layout 2 keeps its 1 kHz software tick for the joysticks, about 45
     cycles cheaper a tick after stage 2.
   - The bridge writes the millisecond count into the event area on DMA channel 7, reserved for it inside the CPU
     card.
   - TICK shrinks to running the hook; EVALL, EVDIRTY and the dispatcher's window bookkeeping leave OODOS's
     resident code. As built only common memory shrinks (25 bytes free to 99); blocks 60 and 62 grow a little, by
     function 80's divider and mirror set-up (542 to 519, 10,303 to 10,120 free).
   - No program interface changes: the event area's layout and the hook rules stay.
4. **The DMA campaign: A1, A2, and A3's stage 3** (L). **DONE 2026-11-28:** branch (a) DMA revision 3 and WIDE (OODOS 0.21, ROM BIOS 0.24, main 13ed7617); branch (b) DM_MOVE (OODOS 0.22, interface 21, main adcfda6d). Left: the SD card's word port (M6), its own branch. This is one campaign, because all three change the same
   controller and the same OODOS code. *Built (2026-11-27/28), but the SD card's word port: branch (a), DMA
   revision 3 and WIDE (OODOS 0.21, BIOS 0.24: [oodos.md](oodos.md#oodos-021-dma-revision-3-and-wide)); branch
   (b), the transfer framework (OODOS 0.22, interface 21: [oodos.md](oodos.md#oodos-022-the-transfer-framework)).
   The SD card's word port (the spec's M6) is a short branch of its own, once the RP2350 card's port is designed;
   channel 0 stays `$07` until then.*
   - **DMA revision 3** on the CPU card: a register block per channel, the SELECT rule retired, and the SELECT
     saves and restores in oodos/sys gone (29 instructions name DMA_CONTROL today, nine of them saves), with every
     DMA_ID_V2 check in the ROM and OODOS.
   - **WIDE in use.** The bus and the controller already move words (B4, emulated), but nothing in the ROM or OODOS
     sets WIDE. The sound card's DATA (revision 3) and the video port already take a word as two bytes, so for them
     WIDE is an OODOS change; the SD card's DATA and the OO-AP's VDATA gain words. USB and serial stay bytes.
     Memory-to-memory copies (DM_COPY) use WIDE at once, whenever the parity allows.
   - **The transfer framework** (A1): `DM_MOVE`, function 83's next operation. A file, RAM or a card's memory to RAM
     or a card's memory. The sound card's tunes, samples, effects and firmware can then load straight from a file,
     and a file goes to video memory straight through a borrowed aperture slot. The engine sits in block 62's
     resident part, which is mapped beside both the BDOS and any driver block. It costs about 0.6-1 KB more than
     the loops it removes; revision 3 frees about 0.25 KB.
   - This is a program interface change, so it belongs before 1.0, when it is free.
5. **H1 + O9: the TL16C552A model and AUX:'s back end on it** (M-L). Then the 6551 stand-in and its tests go.
   **DONE 2026-11-28** on `feat/tl16c552a` (ROM BIOS 0.25, OODOS 0.23, OOLIB interface 22): the chip and the card
   modelled, the backplane switched, COM1's FIFO and RTS/CTS, soft baud, COM2 (TTY2), function 85 laid out afresh,
   LST: on the LPT ([oodos.md, "OODOS 0.23"](oodos.md#oodos-023-the-tl16c552a)).
6. **The clock, 8.18 MHz (decided).** First make it one constant: the emulator's devices have twelve copies of
   7,159,090 (ten `NATIVE_HZ`, `tl16c552a.h`'s `UartChannel::CPU_HZ`, which replaced `acia6551.h`'s, and
   `disk2_card.h`'s `cpu_hz_` member), and more in the
   tests; the ROM has `HZ` in diag21.s and diag22.s; OODOS has `TICK_CYCLES = 7159` and millisecond counts in
   disk2.s, input.s and bios.s; and the WebUI has its own. The ROM's and OODOS's one `HZ` goes in
   `backplane/bios/backplane.inc`. Then switch it, report the native clock in `FT_INFO` (an addition, before 1.0),
   and re-pin the cycle budgets once, as records ([clock-8mhz.md](clock-8mhz.md#software)). Function 15's figures
   (O6) are re-measured with them, and MODE's TURBO bit (H2) becomes reserved for a 10.23 MHz setting.
   **DONE 2026-11-28** on `feat/clock-818` (ROM BIOS 0.26, OODOS 0.24, OOLIB interface 23): one constant each side
   (`oo1_clock.h`; `HZ` in backplane.inc; the page's `NATIVE_HZ`), guarded by test_clock and test_clock_literals;
   native mode at 8,181,818 Hz; `FT_INFO`'s +5-8 the clock; the budgets re-pinned once (no instruction-cycle figure
   moved); O6 re-measured; TURBO reserved for 10.23 MHz ([oodos.md, "OODOS 0.24"](oodos.md#oodos-024-the-818-mhz-clock)).
   Left after it: the TL16C552A's `set_cpu_hz` (a small follow-up, the owner's answer 5); TBSUB's 8,182 against the
   design's 0-8,181 ([clock-8mhz.md](clock-8mhz.md#open-questions), question 6).
7. **O2: the interface audit** (M), last, over what the steps above produced.

## Phase 3: GW-BASIC 7g

These come after phase 2, so ON COM is built once, on the real serial back end.
- G9 first: recount block space.
- G1: ON COM.
- G2: SCREEN 13.
- G3: CALL/CALLS.
- G6: a pass against the IBM manual.
- G4: GWBASIC.COM, .OVL and LICENSE on the cards.

## Phase 4: the books for 1.0

These overlap phase 3.
- The User's Guide's GW-BASIC chapter.
- The Programmer's Guide: chapter 9 (OOUI), the transfer framework's entries, and the blocks note.
- The Technical Reference: chapter 9 on the TL16C552A, DMA revision 3, north bridge revision 4.

## Phase 5: OODOS 1.0

- The site's 1.0 card.
- The F5/F11 key strip.
- The credits.
- The version, and AGENTS.md's declaration of stability.
- The release.

*Built 2026-11-30 on `feat/oodos-1-0` (the owner's answers Q1-Q8, "as recommended";
[hw/oodos.md, "OODOS 1.0"](oodos.md#oodos-10-the-interfaces-frozen)): OODOS 1.0 and function 72's BIOS interface
1.0 (OOLIB 24, `UI_IFACE` 3, ROM BIOS 0.26 unchanged); AGENTS.md's freeze, dated 2026-11-30; the demo card, with
GW-BASIC and its programs, is the 1.0 card; the key strip (F1-F10 and Ins, on Display; Ctrl+F6 leaves the screen
there); the credits and licenses.txt; the GW-BASIC smoke test. The release (R6) follows the merge.*

## The OO-AP track (A4): parallel, after phase 1

The OO-AP's emulator is a device with no OODOS interface, so it can run beside phases 2-5 once its design fits the
new bus. Its milestones are the emulator spec's:
1. the card's registers and vector memory;
2. HLE arithmetic and golden vectors;
3. HLE jobs and DMA by module ID, with WIDE (the controller armed directly; the framework's row, on channel 4,
   after 1.0);
4. the microcode engine;
5. bank 0's microcode.

Its software comes after 1.0, as additions:
- the `ooap` library;
- a BDOS function group;
- GW-BASIC's single-precision floats on the card;
- OO-Amp's FFT.

Milestone 6 (`WOLF.MC`) asks the owner first, as its spec says. After that:
- the FPGA RTL against the emulator's microword trace;
- the FPGA card;
- the discrete card, one board at a time;
- the OO-2 port.

## Phase 6: after 1.0, grow-only

Each item is an addition, with its interface version raised.
- **Speed:** O4 (profile PIP), O3 (direct writes), L1 (OOUI O7-O9), L4, and V1's small part.
- **OOLIB additions**, and O10 (C stdio).
- **GW-BASIC's after-1.0 list** (G7, O13), and G8.
- **The sound firmware's steps:** S1, S2's `fwslots=`, S3 and S4. (S2's WIDE is phase 2's DMA campaign.)
- **The emulator's backlog.**
- **A3's stage 4, vectored IRQs,** with the 65816 work.

O8 (resident memory) limits all of it.

## Phase 7: the hardware track (the owner's, parallel)

1. The pin positions.
2. The 8-slot backplane and the expansion bus.
3. The video card's carrier, then its RTL.
4. The CPU card's CPLD, with the DMA controller and the bridge's revision 4 logic.
5. The RP2350 firmware.
6. The bus spy.
7. An option: a smart native mode on the Disk II card (an RP2350 doing the encoding, Apple mode still
   the exact clone); see [roadmap-memory.md](roadmap-memory.md).
8. The first-board campaign.

## Phase 8: the long horizon

- The native file system.
- The 65C816 and 16 MB, with the 10.23 MHz option in `clock-8mhz.md`.
- The OOUI bitmap backend.
- The card-side blitter and draw commands, which the OO-AP's game work needs too.
- MOD.
- The GPU for OO-2/OO-3.

## A1: one transfer framework, pros and cons

**Today:**
- `DM_LOAD` reads a file's records into any physical address, which includes the video aperture.
- The video card's `DM_VWRITE` and `DM_VREAD` copy between RAM and the card's port.
- The sound card's loads (`SN_TUNE`, `SN_SAMPLE`, `SN_EFFECTS`, `SN_FIRMWARE`, `SN_BUFFER`) take a RAM address, so
  a program first loads the file into RAM itself.
- Each device has its own copy loop, its own channel setup and its own error path.

**A file can't go to a card in one DMA.** A fly-by transfer moves data between memory and one card, so the SD card
can't hand data straight to the sound card. Storage to a card is always storage to a RAM buffer, then the buffer to
the card, a piece at a time. That is the loop the framework would own.

**The framework:** one call naming a source and a destination, each one of:
- a file (an FCB and a record);
- RAM (a physical address);
- a card's memory: video memory, the sound card's store or a slot, the OO-AP's vector memory.

Each card is a row in a table of endpoints. A row says how to set the card up, which DMA channel and module, word
or byte, how to finish a piece, and how to end. One engine chooses the path: memory to memory, fly-by, or through a
buffer.

**Pros:**
- **Simpler code.** One copy loop, one channel setup, one error path. A new device is a table row, not a new
  routine, and the OO-AP's loads come almost free. **It does not save space:** the DMA spec's sizing has the
  engine about 0.6-1 KB larger than the loops it replaces. The space comes from the subsystems step.
- **WIDE once.** The engine decides byte or word per piece, as the controller already does each take, so no driver
  carries its own word rules.
- **One interface to freeze at 1.0,** and one set of books entries and tests, not one per device.
- **Fewer bugs over time.** Today each loop handles its odd head and tail bytes, end of file and busy channel on
  its own.

**Cons:**
- **The devices aren't alike.** The sound card takes data as commands with handshakes (a load is "begin, pieces,
  end", as `SN_FIRMWARE` already shows); the video card needs PSTEP and its port address; the OO-AP has a ring.
  Each endpoint still needs its own code, so the table saves the loop, not everything.
- **The buffer needs RAM.** OODOS's resident memory is nearly full. Recommended: the caller lends the buffer, so
  the framework holds no RAM of its own.
- **One engine, one failure point.** A bug there breaks every device at once, so its tests carry more weight.
- **A generic loop costs a few cycles per piece** against a hand-tuned one. That is small next to the transfers,
  which are 512 bytes or more each.
- **Rework before 1.0.** `DM_LOAD`, `DM_VWRITE`/`DM_VREAD` and the sound loads are replaced or become thin wrappers.
  That is free before 1.0 and expensive after it: another reason it sits in phase 2.

**Recommendation:** build the framework, with an endpoint table and a buffer the caller lends. Keep each device's
meaning in its own call: `SN_TUNE` still says "this is a tune in slot n", and only its data's source widens to "a
file, or RAM". Pre-1.0, remove the duplicate loops it replaces, named in the commits.

## Still for the owner to drop

The first draft's stale items (done or not worth doing). The first five have a place already, marked to match in
the inventory:
- the tone clamp above 24 kHz: closed (the inventory's "Checked and closed");
- function 15's old figures (O6): re-measured once with the clock's re-pin (phase 2, step 6), then dropped if
  nothing is wrong;
- OA_VIDEO's "function 84" (in O2): removed or reserved in the interface audit (phase 2, step 7);
- turbo ÷1 (H2): MODE's TURBO bit becomes reserved for a 10.23 MHz setting at the clock switch (phase 2, step 6);
- the old emulator gaps (H18: Harte's invalid BCD, the Eater keymap, the RDY halt): the emulator's backlog (phase
  6), not worked toward 1.0.

The rest are the owner's call:
- PLAY with SID instruments;
- PLAYSID's run-out note;
- OO-Amp's "revisit on DMA";
- e2e retries;
- the rev 2 video card's "proposed" tag.

The stale branches are deleted (T8).

# OO-1 roadmap: to OODOS 1.0 and beyond (proposal, 2026-11-27)

Item codes are from inventory.md, in the same directory. This is a proposal for the owner; nothing here is decided.

## The owner's standing rules this roadmap keeps

- **No superseded hardware.** Until 1.0 there is no support and no tests for a card or board revision we have
  moved past, or for one that never existed as real hardware. When a revision is replaced, remove its options, paths
  and tests in the same build, and name the removals (memory no-superseded-hardware.md). The 6551 stand-in falls
  under this rule once the TL16C552A model lands.
- **No version gates before 1.0.** There is no "old OODOS", only pre-1.0. Programs and OODOS ship together.
  Versions are reported, never checked. Interfaces change freely before 1.0 and only grow after it (AGENTS.md:67).
- **Tests guard real failures.** A must-fail case stands for a failure the code could really have on the real
  hardware. A reviewer's hypothetical is not enough; contrived findings get docs, not code. Measurement tests are
  records, not guards: bring them to the owner once, plainly. Cycle pins are ceilings (memory test-real-failures.md,
  measurement-tests.md).
- **Testing cost.** Per unit, run only the mapped suites. A branch's gate is `check.sh changed main` plus
  `make -C docs check`. The full tier only for a release whose emulator C++ changed (memory test-tiers.md).
- **Interfaces after 1.0** go to the owner before any break or removal. Prod deploys only on the owner's word, run
  from the main session.

## Phases

**Phase 0: land what's finished (days, now).**
R1, R2 and T7 are done (2026-11-27); B3 on docs/g3-done. T8 is the owner's (deleting branches). Was: T7 and T8 (remove merged
worktrees; the owner decides perf/wasm, builder-on-demand, diag-d2, f3-draft). B3 (mark G3 done; fix the Programmer's
Guide README). These are all S and depend on nothing.

D1 (clean up the plans and docs, starting with docs/backplane-8-slots: 8 MHz, physically 8 slots) belongs here or at the start of Phase 1.

**Phase 1: what 1.0 freezes, settled (1-2 weeks).**
Do this before the last features, so they are built on the frozen shape and not reworked after.
- **H1 + O9: the TL16C552A model and AUX:'s back end on it.** Soft baud, RTS/CTS, INTSTAT. Then the 6551 stand-in
  and its tests are removed (the rule above). This sets function 85's meaning on the real chip before it freezes.
  B4 (Tech Ref chapter 9) goes with it.
- **O2: the interface audit**, with the small meaning questions it turns up: O5 (F_SIZE's user), O7 (banks 9-B
  from 53-58), O11 (SHELL/ENVIRON: settle, or leave out on purpose), and OA_VIDEO's reserved bit. The owner also
  decides here how much 24-bit/65C816 headroom 1.0's records keep (H17, fs.md).
- **The owner on W1's clock**, only the part that matters for 1.0: does the emulated native clock stay 7.16 MHz
  for 1.0? If it changes later, every ms-based figure and cycle budget moves. The rest of W1 (slots, aperture
  cache, 3.3 V RAM) is hardware and can wait.
- **T1: test_bios's key sampling.** It is small, and it removes the "ROM code only at the end" constraint before
  7g's and phase 8's BIOS-touching work.

**Phase 2: GW-BASIC 7g (2-3 weeks).** Deps: phase 1's AUX work for G1 (ON COM can be built on the stand-in, but it
would then be redone).
- G9 first: recount the blocks against the stop lines.
- G1: ON COM(n), LOC/LOF on the buffer, the overflow error, OPEN "COM1:" and TTY.
- G2: SCREEN 13 on bitmap 640.
- G3: CALL (and CALLS).
- G6: one pass against the IBM manual since ibmspec; the owner settles the "Found" items.
- G4: GWBASIC.COM, .OVL and LICENSE.TXT on the cards; the demo programs with expected outputs.

**Phase 3: the books for 1.0 (1-2 weeks, overlapping phase 2).** G5/B1: the User's Guide GW-BASIC chapter and the
Programmer's Guide's blocks note. L2/B2: the Programmer's Guide chapter 9 for OOUI (U5's chapter; the owner decides
whether UIDEMO is the "second app"). B4 if phase 1 hasn't done it. After 1.0 the books are the contract, so these
come before the bump.

**Phase 4: OODOS 1.0 and phase 8 (1 week).** Deps: phases 1-3.
- R4: the site's 1.0 card; the key strip for F5/F11; the credits (Microsoft's copyright, MIT); the smoke test.
- O1: the version, and AGENTS.md's declaration of stability.
- R6: the release (full tier if the emulator's C++ changed, staging, prod on the owner's word). R5 (OO-Amp's card
  in the catalog) can go here if the owner wants it.

**Phase 5: after 1.0, grow-only work (ongoing, any order; each an addition with its interface version raised).**
- Speed: O4 (profile PIP), O3 (direct writes), L1 (OOUI O7-O9), L4 (profile ui_load), V1's small part (DM_VSCROLL).
- OOLIB additions: L5, L6, L8, L9, L10, L7 (a measurement); O10 (C stdio, .PRL in C, OOLIB headers).
- GW-BASIC's after-1.0 list (G7), with O13 for IOCTL. G8.
- Sound firmware steps: S1, S2, S4; S3 against the corpus with each fix's baseline.
- The emulator's backlog: H3, H4, H8, H10.
- O8 is the constraint on all of it. The first new BDOS feature should open BDOS2 room deliberately, not by accident.

**Phase 6: the hardware track (parallel, led by the owner).** The pin positions (H13); W1's slots and aperture
cache (H19 follows); the video card carrier, then its RTL against the golden frames (H11, H12); the CPU card's CPLD
(H14); the RP2350 firmware ports, sound first since sound_fw exists in C++ (H15); the bus spy and BUS_TRACE's review
(H5, W5). Then the first-board campaign (H16), with OO-Amp's HARDWARE-RUN.md and DIAG as its test plan.

**Phase 7: the long horizon.** The native file system (O14, W4), a 65C816 and 16 MB (H17), the OOUI bitmap backend
(L3), the card-side blitter (V1), MOD (S5), the GPU for OO-2/OO-3 (V2), OO-AP (W2).

## The next items, recommended first

1. **Land R1 and clear T7/T8** (S, now). A finished branch sits unmerged, and eleven stale worktrees invite work on
   dead trees. This follows the owner's "land work promptly" rule.
2. **T1, test_bios's key sampling** (S). It is a known trap in the test harness, not the ROM: today any BIOS change
   that moves code 86+ bytes stalls two cases. 7g and phase 8 will touch the BIOS. Fix it once, before that.
3. **H1 + O9, the TL16C552A model and AUX:'s back end** (M-L). It is the last program-facing interface on a stand-in
   that no real OO-1 has. The owner's rule says the stand-in goes. Function 85 and ON COM should freeze on the chip
   the board will have, and with 1.0 they can only grow.
4. **O2, the interface audit** (M). It is the cheapest moment there will be: before 1.0 a change is free, and after
   it every oddity (OA_VIDEO's "not yet" bit, F_SIZE's user, banks 9-B) is permanent or needs the owner.
5. **G1, ON COM(n)** (M). It is a recorded 1.0 gate, unblocked since OODOS 0.15. Build it right after (3) so it is
   built once, on the real back end. If the owner would rather not wait for (3), it can go first on the stand-in.

## Stale or not worth doing (for the owner to drop)

- **A firmware clamp for the tone generator above 24 kHz.** Already handled: BEEP refuses above 20 kHz and music
  entries above 20 kHz are rests (sound_fw.cpp:2323; hw/design.md:2225).
- **Function 15's cycle growth since 3c** (O6). The figures predate fn20's COPY change. Re-measure once, or drop.
- **origin/perf/wasm.** The owner said delete on 2026-11-11 (hw/testing.md Q4); it is still on origin.
- **gh/feat/builder-on-demand.** The AWS builder is retired.
- **origin/wip/gwbasic-f3-draft.** F3 merged as 80a70aa6.
- **feat/diag-d2 (origin and github).** DIAG.COM will never merge; its useful parts went into the ROM build. It is
  kept only as a record.
- **OA_VIDEO / "function 84, video memory (not yet)".** Function 83 does video memory. Drop it, or reserve it
  explicitly in O2.
- **Turbo ÷1 (H2).** Superseded if W1's 8.18 MHz is taken; it isn't modelled anyway.
- **Harte's invalid-BCD cases, the Eater keymap swap and init race, the open-ended RDY halt (H18).** Nothing on the
  OO-1 needs them, and the Eater machine is a side system.
- **PLAY with SID instruments in GW-BASIC.** "Not planned" in the record.
- **PLAYSID's "let the release run out before a new tune".** The device's firmware owns tunes now.
- **"Revisit OO-Amp on OOUI when OOUI loads by DMA".** ui_load already uses DM_LOAD (the memory corrected it).
- **e2e's retry and the port 4173 clash (T9).** The owner said not worth the time; leave as is.
- **The Tech Ref's "proposed" tag on the rev 2 video card (V3).** Rev 2 is the only supported card. Either drop the
  tag or keep it until a board exists; a two-minute decision, not work.
- **The 6551 stand-in itself**, once H1 lands (the owner's rule: remove it, with its tests).

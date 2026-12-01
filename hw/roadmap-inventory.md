# OO-1: everything still open (inventory, 2026-11-27)

Baseline: 6502 main 25b1f761 (OODOS 0.18, BIOS 0.22, sound card rev 3, firmware 1.1), live on the site
(ooe-site main b5a45c1). Read only; nothing changed. Sources: the memory files, hw/*.md, hw/future/*.md, docs/,
the test suites, code comments, the scratchpad's recent records (sound/, cleanup/, s3/, fn20/, ooamp/, release018/,
mp3join/), and git (6502, ooamp, ooe-site).

Fields: **what** / **status** / **deps** (needs -> ; <- needed by) / **size** (S, M, L) / **where** / **1.0?**
(yes = recorded as a 1.0 gate; rec = I recommend it before 1.0, not recorded as a gate; no).

Note: this is the 2026-11-27 baseline, brought up to date for phase 1 (docs/plan-unify) where an entry changed;
[roadmap.md](roadmap.md) is the plan, and overrides an entry here where they differ.

Note: AGENTS.md said interfaces were **free before 1.0, then only grow** (the older wording, "only grow until 1.0",
went first). *Replaced at 1.0 by the freeze (AGENTS.md, "OODOS 1.0's interfaces are stable", 2026-11-30).*

---

## OODOS (14)

**O1. OODOS 1.0 itself.** Raise the version and declare the program interfaces stable (BDOS, OOLIB, ~~FARCALL and
common memory's table, the BIOS jump table~~ (dropped by the freeze, F11: FARCALL is function 72's +8-9, the table at
`$F800` OODOS's; the freeze covers function 50's BIOS numbers instead), UI_IFACE). Status: built 2026-11-30 on `feat/oodos-1-0` (OODOS 1.0,
BIOS interface 1.0; AGENTS.md's freeze, which leaves FARCALL's table and the BIOS jump table out: F11). Deps: -> G1-G5, O2, O11, R4 (7g says 1.0
comes "once the questions left open for 1.0 are settled or left out"); <- R6, every after-1.0 item (grow-only from
then). Size: S (the bump), after its deps. Where: hw/oodos.md:6178-6184, :7937-7940; AGENTS.md's freeze bullet;
memory api-stability.md, sound-device.md. 1.0: is the gate.

**O2. An interface audit before the freeze.** Walk every BDOS function, function 80-85 operation, FARCALL/common
table entry, BIOS jump-table entry and OOUI call once. Remove or reserve what is odd: OA_VIDEO "84, video memory
(not yet)", which function 83 already covers; stale "since interface N" notes. Decide how much 65C816/24-bit headroom
1.0's records keep: hw/future/fs.md lists "the 65C816 interfaces that must widen (block numbers, 20-bit physical
addresses)". Status: not started (my proposal; not in any record). Deps: -> nothing; <- O1. Size: M. Where:
oodos/include/oodos.inc:133; hw/future/fs.md:296-297; hw/design.md:954-994. 1.0: rec (roadmap phase 2, step 7).
After 1.0, every mistake found here can only be added to, never fixed. OA_VIDEO's "function 84" is one of the stale
list's items, handled here. **Done 2026-11-29** (the owner's answers "as recommended"): OODOS 0.25 and OOLIB
interface 24 (`fix/iface-1-0`), OOUI `UI_IFACE` 3 (`fix/ooui-1-0`) and the books (`docs/iface-audit`); `OA_VIDEO`
retired, bit 4 and function 84 reserved for the OO-AP; the decisions and the 1.0 wording for AGENTS.md are in
hw/oodos.md, "OODOS 0.25: the interface audit before 1.0".

**O3. Direct writes for functions 21, 34, 40.** The write side of fn20's direct path. Its hazards: a changed buffer
of the same sector, ZEROBLK, 40's zero fill. Status: deferred ("not now", the owner, 2026-11-26). Deps: none. Size:
M. Where: hw/oodos.md:7263; fn20/decisions.md answer 3. 1.0: no.

**O4. PIP's copy speed.** PIP takes 2.9 s for 32 KB, reading a record a call, and most of that time isn't its
reads. Profile it before giving it a count. Status: not started. Deps: none. Size: S. Where: hw/oodos.md:7263;
fn20/decisions.md answer 4. 1.0: no.

**O5. Function 35 (F_SIZE) uses SCB_USER, not the user the file was found in.** A user-0 SYS file used from
another user may give no size. Check the CP/M 3 meaning first (manuals, read only). Status: backlog. Deps: none.
Size: S. Where: memory oodos-todo.md (backlog line after 19); oodos/sys/bdosfile.s F_SIZE. 1.0: rec (it changes
what a frozen function means). **Decided and done 2026-11-29** (the interface audit, the owner): user 0 if f8' is set,
else the current user, through EXTUSER; built in OODOS 0.25 (`fix/iface-1-0`).

**O6. Function 15 (Open) grew from 5,342 to about 6,700 cycles since 3c; cause unknown.** Status: never looked at.
fn20's COPY change (A) has moved these paths since. Size: S. Where: memory oodos-todo.md item 10 (last bullet).
1.0: no. On the stale list: re-measured once with the clock's re-pin (roadmap phase 2, step 6), then dropped if
nothing is wrong. **Re-measured 2026-11-28** at 8.18 MHz (OODOS 0.24, test_oodos_sys's fstest cases, the least of
the calls): open 7,370 cycles on A: (`oodos-8m`, a directory sector read from the SD card in it, whose latency is
real time: more cycles at 8.18), 3,470 on an `oodos-32m` A:, 3,737 on M:. Nothing found wrong: for the owner to drop.

**O7. Should functions 53-58 hand out banks 9-B now that they are RAM?** Status: open question. Deps: owner
decision. Size: S. Where: hw/oolib.md:1501 (1); memory video-rev2.md. 1.0: rec (it is the meaning of an interface).
**Decided 2026-11-29** (the interface audit, Q4): no; banks 9-B stay the program's unmanaged RAM, and 72's +6-7 stays
320 KB (GX_STAGE, GW-BASIC's far4.s and OO-Amp rely on it).

**O8. OODOS's memory is nearly full.** Free: block 60 285 bytes, block 62 (RES) 192, common memory 61, SYSBSS 26;
*(OODOS 0.23, 2026-11-28: function 85 moved to BDOS2, block 60 145 bytes freer; block 62's code 1,231 bytes fuller
for the serial card's driver)*
zero page full. The next BDOS feature has to go to BDOS2 (block 62) or move code out of block 60. Status: a risk.
Deps: <- O3, O9, G1, anything new in the BDOS. Size: M when it bites. Where: hw/oodos.md:7290-7295. 1.0: no, but
every pre-1.0 item pays for it.

**O9. AUX: / function 85 on the TL16C552A.** Soft baud, RTS/CTS, COM2, LPT. Status: **done 2026-11-28** (OODOS
0.23, interface 22, roadmap phase 2 step 5): the receive buffer on the TL16C552A, function 85 laid out afresh, TTY2,
LST: on the LPT. Deps: -> H1; <- G1's flow
control, B5. Size: M. Where: hw/oodos.md:6505, :6591-6606, :6623; Tech Ref chapter 9. 1.0: rec (function 85 should
freeze on the real chip).

**O10. The C target's next steps.** stdio files, .PRL in C, OOLIB's C headers. Status: not started (Plan C1 merged
2026-11-10). Size: M. Where: memory oodos.md ("Next C steps"); hw/oolib.md question 5. 1.0: no.

**O11. SHELL and ENVIRON/ENVIRON$.** An OODOS interface question raised by GW-BASIC, listed among 7g's questions.
Settle it, or leave it out on purpose. Status: **decided 2026-11-29** (the interface audit, Q5): left out of 1.0
on purpose, with no OODOS interface (recorded in hw/oodos.md's GW-BASIC list). Size: S (the decision). Where: hw/oodos.md:5191. 1.0: yes
(7g's "settled or left out").

**O12. A sound-card load from an open file, through OODOS's buffer.** Status: taken into the DMA campaign
(roadmap phase 2, step 4): the `SN_*` loads take a file as their source, through a buffer the caller lends
(the DMA spec's M8; built in OODOS 0.22: hw/oodos.md, "OODOS 0.22"). Size: M. Where: hw/oodos.md:7228;
hw/design.md:4755-4760 (Q14); hw/oodos.md, "The transfer framework". 1.0: yes (phase 2).

**O13. IOCTL/IOCTL$ and installed device drivers.** GW-BASIC's manual has them; they need OODOS support first.
Status: after 1.0 (the owner, G16). Size: M. Where: hw/oodos.md:5190. 1.0: no.

**O14. The native file system** (directories, metadata, bundles, OO-Single). Nothing is built; 11 open questions.
Status: design draft. Deps: -> the 65C816 decision (H26), a GUI. Size: L. Where: hw/future/fs.md:7, :281-299.
1.0: no.

## GW-BASIC (10)

**G1. ON COM(n) on OODOS's receive buffer.** TRPOLL tests EV_RXCNT. Also LOC and LOF on the buffer, "Com buffer
overflow" from SR_STATUS, and OPEN "COM1:" taking TTY out of CONIN:. Today ON COM(n) and COM(n) ON/OFF/STOP set the
flag, but nothing raises the trap. Status: planned, unblocked since OODOS 0.15 (function 85). Deps: -> function 85
(built), P4 room (G9), H1/O9 (done 2026-11-28: SR_SETLINE for OPEN "COMn:", SR_STATUS's errors for its
overflow and device errors, SR_READ and SR_WRITE for COM2); <- O1. Size: M. Where: hw/oodos.md:6081-6085, :6629-6634, :6475;
oodos/gwbasic/p7/event.s:19, p4/giocom.s:38, p3/gwsts.s:450; ledger.txt:949. 1.0: yes (the owner, 2026-11-21).

**G2. SCREEN 13 on bitmap 640.** Status: planned for 7g. It needs more than a table entry, because modes are picked
by code. Deps: -> video640 (merged). Size: M. Where: hw/oodos.md:5812, :5860-5863, :6458. 1.0: yes.

**G3. CALL (and CALLS) in 7g.** Status: planned ("CALL stays 7g's"). Today CALL and USR reach segment 0 only.
Size: S-M. Where: hw/oodos.md:4409, :6239. 1.0: yes.

**G4. 7g's release files.** GWBASIC.COM, .OVL and LICENSE.TXT on the cards (make_card.sh), and the demo programs
for phase 8, each with its expected output or frame. Status: planned; the catalog's test cards (gwbasic-0.7f2) are
interim. Deps: -> G1-G3; <- R4, O1. Size: S. Where: hw/oodos.md:6178-6184, :6404-6412. 1.0: yes.

**G5. GW-BASIC's books.** The User's Guide chapter (the OO-1's differences: SCREEN 10-13 as OO-1 extensions, the
&H8000 note, the key line on row 25, VIEW SCREEN, the deviations), and the Programmer's Guide's note on the blocks a
program takes. Status: not started. Size: M. Where: hw/oodos.md:6180-6181, :4715, :4828, :5863, :5999. 1.0: yes.

**G6. A last pass against the IBM manual before 1.0.** The audit (ibmspec) predates 7f, F3 and the sound-device
rework. Also settle the remaining "Found, for the owner" items: RANDOMIZE 3/4, and A-8 (division by zero and ON
ERROR). Status: not started. Size: S-M. Where: hw/oodos.md:5178-5181; scratchpad ibmspec/audit.md; memory
gwbasic-source-not-pcbasic.md. 1.0: rec.

**G7. The after-1.0 list from the manual.** DELETE line-; /D double-precision functions; <stdin, >stdout and EOF(0);
/M:'s second value; Ctrl-PrtSc; COM parity (PE); IOCTL; SHELL/ENVIRON. Status: after 1.0 (the owner). Size: L in
all. Where: hw/oodos.md:5182-5191. 1.0: no.

**G8. KEY LIST shows a mid-text CR badly.** A known flaw (7d2 review F3). Size: S. Where: memory gwbasic.md
(2026-11-18 7d2 lines). 1.0: no.

**G9. Block space and the scroll margin.** P4 has had 65-122 bytes free across 7d-F3. Scroll is 13,914 cycles
against a 14,000 cap (13,305 less interrupts), and the space plan has stop lines. Recount before G1-G3. Status: a
risk. Size: M if a move is needed. Where: memory gwbasic.md (space plan, 2026-11-19); hw/oodos.md:5318. 1.0: no
(it gates the 1.0 items' fit).

**G10. Two basic/ programs' REM lines name another vendor's BASIC.** These are the owner's own programs, on the
card. Status: open, the owner's call. Size: S. Where: memory disk-catalog.md (2026-11-23). 1.0: no.

## OOLIB / OOUI (10)

**L1. OOUI S3's leftovers.** O7, POST's thumb list; O8, NEXTFOCUS's pre-test; O9, the list's focus row (OO-Amp's
Tab still draws the playlist whole, about 45,000 cycles). Status: deferred "later". Size: S each. Where:
hw/ooui.md:2245-2246, :2316; s3/decisions.md answer 1. 1.0: no.

**L2. OOUI U5.** The Programmer's Guide chapter 9 (a placeholder today), examples, and a second app on OOUI. UIDEMO
may count as the app; the owner decides. Status: not started. Deps: <- B2. Size: M. Where: hw/ooui.md U5 row
(~703); docs/oodos-programmers-guide/09-user-interface.md:3. 1.0: rec (UI_IFACE freezes at 1.0 with no book of its
own).

**L3. OOUI U4, the bitmap backend and drawing assist.** Optional; "not now". Size: L. Where: hw/ooui.md U4 row;
memory video-rev2.md (2026-11-12). 1.0: no.

**L4. Profiling ui_load.** "A later small phase". Size: S. Where: memory video-rev2.md (2026-11-13 REVERSED). 1.0:
no.

**L5. OODOS saves and restores the mapping state around a hook** (GXCURH:GXCUR, VID_SLOT1), so a GX_BANK8 program's
hook can draw again. Status: a design question; until then the rule is "after GX_BANK8 a hook must not map W1".
Size: M. Where: hw/oolib.md:1536. 1.0: no.

**L6. DM_LOAD straight to card memory**, with no staging buffer. Status: taken into the DMA campaign (roadmap phase
2, step 4): `DM_MOVE`'s file to video memory path, straight into a borrowed aperture slot (the DMA spec's
open question 9, M7; built in OODOS 0.22). Size: M. Where: hw/oolib.md:1501 (3); memory video-rev2.md; hw/oodos.md,
"The transfer framework". 1.0: yes
(phase 2).

**L7. A worst-case sweep of the frame's phase.** The latest copy end (line 505) is sampled, not a worst case.
Status: later work. Size: S-M (a measurement). Where: hw/oolib.md:1019, :1547. 1.0: no.

**L8. Scan-line and collision hooks.** For when a game needs one. Size: M. Where: hw/oolib.md:990. 1.0: no.

**L9. USB gamepads as controller 4.** Needs the USB card model. Size: M. Where: hw/oolib.md:142, :1670; Tech Ref
chapter 8 ("a gamepad: proposed"). 1.0: no.

**L10. OOLIB music, one block a note.** Listed as OOLIB's backlog in 7f's record. Size: S. Where: hw/oodos.md:6100.
1.0: no.

## Hardware and emulator (19)

Emulator:

**H1. A TL16C552A serial card model to replace the 6551 stand-in**, with INTSTAT and COM2/LPT. No real OO-1 has
a 6551. Status: **done 2026-11-28** (`tl16c552a.h`, `serial_card.h`; the backplane's 6551 removed, Eater's kept). Deps: <- O9, B5, G1's flow control. Size: M-L.
Where: hw/design.md:4724-4731; hw/oodos.md:6505; memory no-superseded-hardware.md. 1.0: rec.

**H2. Turbo (÷1, MODE_TURBO): kept, not modelled.** **DONE 2026-11-28** (phase 2, step 6): MODE_TURBO is reserved for
the 10.23 MHz setting (backplane_bridge.h), kept as written. Superseded by the 8.18 MHz clock (decided): at the switch
(roadmap phase 2, step 6) MODE's TURBO bit becomes reserved for a 10.23 MHz setting (hw/clock-8mhz.md, "What
changes where"). Size: S. Where: emulator/components/devices/include/backplane_bridge.h:219; Tech Ref chapter 11.
1.0: no (done with step 6).

**H3. Disk II formats .nib, .d13, .2mg.** Status: backlog. Size: S each. Where:
emulator/docs/EMULATOR_PLAN.md:932-938. 1.0: no.

**H4. The SD card's rest.** The ProDOS block driver for Apple II mode, BIOS SD interrupts (it polls), and the card
kept in the browser between visits. Size: M. Where: EMULATOR_PLAN.md:923-927. 1.0: no.

**H5. The bus spy.** ESP32 firmware, and the owner's review of BUS_TRACE v1 (the emulator defined the format; the
owner hasn't reviewed it). Size: M. Where: memory emulator-refactor.md (Phase 5); emulator/docs/BUS_TRACE.md. 1.0:
no.

**H6. A bus master reaching I/O.** Deferred until needed. Size: S (a rule). Where: hw/design.md:4751. 1.0: no.

**H7. Independent crystals in the emulator.** Later, unapproved. Size: M. Where: memory nb-rev3.md. 1.0: no.

**H8. The Devices tab's north bridge row** (B5's Q19). RTC, timebase and RNG are shown; check whether the windows,
MAP and HOLE are too. Size: S. Where: hw/design.md:4456; emulator/apps/web/ui/src/debugger/devices.ts:337. 1.0: no.

**H9. A WebSocket bridge** (an SPI-writable SWR override from the host). Deferred. Size: M. Where: memory
webui-decisions.md. 1.0: no.

**H10. DIAG's later items.** NB11 (WINnH and MAP read back), the D8-D15 word pass, B3's D1 alias pass, WIDE
adoption. Status: "a later diagnostics BIOS". Size: S-M. Where: hw/diag.md:1699; hw/design.md:4263, :4552;
backplane/bios/diag22.s:768. 1.0: no.

Real hardware (all blocked on boards or the owner):

**H11. The video card's boards.** The carrier's netlist is complete but not arranged or wired by hand. The direct
board is a skeleton. Then the RTL, checked against VideoCard's golden frames. Size: L. Where:
hw/video/README.md:8-10. 1.0: no.

**H12. video-card-hw.md's questions.** (1) Is the module on the carrier the card, or chip-down after? (2) MEMSIZE 128
(8 MB) or 255? Then the "docs to update when accepted": video-rev2 note, design.md, oolib.md, the emulator's 8 MB,
Tech Ref chapter 6. Size: S (decide), M (updates). Where: hw/video-card-hw.md:432-450. 1.0: no.

**H13. The 98-pin connector's pin positions** (B6 draft; the positions are the owner's). Size: M. Where:
hw/modules.md; memory backplane-design.md (B6). 1.0: no.

**H14. The CPU card** (north bridge rev 3 CPLD, DMA, ROM A, clock, DS3231, ATECC608B), the RAM card, and the I/O,
USB and console cards. None is a PCB yet. Size: L. Where: hw/design.md, hw/modules.md. 1.0: no.

**H15. The RP2350 firmware.** The sound device (sound_fw's C++ on the card), the SD card controller, and the USB
card. The firmware-update path is tested only as a path. Size: L. Where: hw/design.md (Sound card rev 3, Storage);
hw/oodos.md:7226. 1.0: no.

**H16. Unknowns the first board answers.** SD 8-sector runs and DM_LOAD untimed on a real card (about 4,100 cycles
held); the SD read speed; the cards' wait states; NB_SEC polling against the bridge's own I2C reads; NNN1 (D0 "not
answering"); whether the video card keeps up with the 640 layers; OO-Amp's HARDWARE-RUN checklist. Size: M (a test
campaign). Where: hw/oodos.md:7294-7296; hw/diag.md:219, :344, :756, :1662; backplane/oohw/hwclock.s:19;
hw/video640.md:50; ~/workspace/ooamp/HARDWARE-RUN.md. 1.0: no.

**H17. A 65C816 and 16 MB.** A note, not a decision. Size: L. Where: hw/design.md:954-994. 1.0: no (but O2 decides
the headroom). **O2 decided (2026-11-29, Q8):** no widening at 1.0; OODOS's records already carry 3-byte addresses
(82, 83, the endpoints), the CP/M-86 forms stay 1 MB, a 65C816 gets new calls in the reserve (86-97) and a native
file system its own group; a 65C816 OODOS is a build of its own and may refuse `OF_NOT816` (F13).

**H18. Old emulator gaps.** Harte's invalid-BCD decimal cases (HARTE_STRICT); the Eater keyboard's #/$ swap and its
2 ms init race; the open-ended RDY halt. Size: S each. Where: memory emulator-refactor.md. 1.0: no. All on the
stale list: kept in the emulator's backlog (roadmap phase 6), not worked toward 1.0.

**H19. Modelling the aperture cache's misses.** Decided (the owner, 2026-11-27): not until the video card's RTL
exists (hw/clock-8mhz.md, open question 3). Deps: -> the video card's RTL (H11). Size: M. Where: hw/clock-8mhz.md,
open question 3. 1.0: no.

## Sound (6)

**S1. The firmware's later steps.** The spec's 6510 map (SID A mirrored over $D400-$D7FF, the second SID where the
header says) and fuller RSID support (VIC-II raster interrupt, CIA 2, NMI samples), each with its own corpus
baseline. Status: none scheduled. Size: L. Where: hw/design.md:4755-4760; EMULATOR_PLAN.md:919-922. 1.0: no.

**S2. WIDE on the DATA port, and a `fwslots=` machine option.** WIDE on the DATA port is taken into the DMA
campaign (roadmap phase 2, step 4; the DMA spec's M5: CARD `$1A`): built in OODOS 0.21 (2026-11-27,
feat/dma-rev3's D4; hw/oodos.md, "OODOS 0.21"). `fwslots=` stays after 1.0 (roadmap
phase 6). Size: S each. Where: hw/design.md:4755-4760; hw/oodos.md:7228-7230. 1.0: yes for WIDE (phase 2); no for
`fwslots=`.

**S3. The SID model's fidelity.** Real values for combined waveforms, DAC nonlinearity, 6581 filter distortion, a
third SID. 148 tunes are known failures in sid_known_failures.txt, and 8 decided flips in
sid_device_known_failures.txt. Size: M-L. Where: EMULATOR_PLAN.md:905-914; emulator/test/host/sid_known_failures.txt,
sid_device_known_failures.txt. 1.0: no.

**S4. Audio in the terminal app, and the card playing on while the CPU is halted.** Size: S-M. Where:
EMULATOR_PLAN.md:911-913. 1.0: no.

**S5. Trackers (MOD): a MOD player on the card's digital path.** No longer through codec 2, which the interface
audit retired (M1, the owner 2026-11-29: a stream's codec is 0 or 1, 2 up unassigned): a command group of the
card's own, with a parts bit (`SN_CLAIM`'s bits 3-7 are refused until then) and the event area's sound part's
reserved +124-127 for its state. Size: L. Where: hw/oolib.md:1649. 1.0: no.

**S6. The sound card's memory size on the real card.** The spec's question; about 2 MB recommended, and OO-Amp's
checklist says a 2-8 MB store. Size: S (decide). Where: memory sound-device.md; ooamp/HARDWARE-RUN.md. 1.0: no.

## Video (3)

**V1. Scrolling on the video card.** A card-side copy engine (blitter) or a scroll that keeps 7d3's linear page, in a
new card revision (video-rev2.md is frozen). Smaller: a leaner DM_VCOPY or a DM_VSCROLL in OODOS (about 3,000
cycles saved). Status: research. Size: M-L (card), S (OODOS). Where: memory oodos-todo.md item 20. 1.0: no.

**V2. The GPU variant** (LVGL on a coprocessor). Parked for OO-2/OO-3; 5 open questions. Size: L. Where:
hw/future/gpu-lvgl.md:5, :109-115. 1.0: no.

**V3. The Technical Reference's "proposed" tag on the rev 2 video card's 13 registers.** Revision 2 is the only card
the BIOS supports. Status: the owner's call, open since 2026-11-13. Size: S. Where:
docs/oo1-technical-reference/README.md:34-38; memory video-rev2.md (H DONE line). 1.0: no.

## Books (4)

**B1. GW-BASIC's chapters.** This is G5. 1.0: yes.

**B2. The Programmer's Guide chapter 9 (OOUI).** This is L2. 1.0: rec.

**B3. DONE on branch docs/g3-done (936c23ab), awaiting merge:** G3 marked done; the Programmer's Guide README fixed. Was:  Chapter 8 (OOLIB) is written for L1-L6, but the Programmer's Guide README still says
"Chapter 8 comes with OOLIB (G3)", and docs/README.md doesn't mark G3 done. docs/tools/unwritten.txt is empty: no
function, command or register is unwritten. Size: S. Where: docs/oodos-programmers-guide/README.md:33-35;
docs/README.md:27-30. 1.0: no.

**B4. Technical Reference chapter 9 (serial)**, rewritten for the TL16C552A when H1 lands. *Unblocked and the
serial part done with H1 (2026-11-28); the clock's part done with step 6 (2026-11-28).* The 8.18 MHz clock
(decided) touches chapters 1, 5, 6, 9, 10, 11, 14 and 15, which name 7.16 MHz (hw/clock-8mhz.md, "What changes
where"), with the emulator's switch. Deps: -> H1, the clock's switch (roadmap phase 2, step 6). Size: M. Where: docs/oo1-technical-reference/README.md row 9.
1.0: rec (with H1).

## Site and release (6)

**R1. DONE 2026-11-27:** fix/card-lifegfx merged (main 341194eb); every basic/ program goes on the card by default.

**R2. DONE 2026-11-27:** the page's old-version notes removed, live on prod (ooe-site a4d3d7a).

**R3. DROPPED (the owner, 2026-11-27):** GitHub is updated daily from the local Gitea by a sync job, so the site's GitHub links are current. (The local `github` remote's refs were simply stale.)

**R4. Phase 8, the website's 1.0 card.** OODOS, GW-BASIC and the demos (all the project's own or MIT). A key strip
for the keys the browser keeps (F5, F11; F1-F12 already map to USB). Credits naming Microsoft's copyright and the MIT
notice. A smoke test: boot, GWBASIC, a demo. Status: built 2026-11-30 on `feat/oodos-1-0`: the demo card holds
GW-BASIC and its programs (the 1.0 card), a key strip of F1-F10 and Ins on Display (F6 GW-BASIC's there, Ctrl+F6
leaves the screen), the credits' three MIT notices and licenses.txt, and the `@smoke` case (GWBASIC, RUN "FIB",
SYSTEM). Deps: -> G4. Size: M. Where:
hw/oodos.md:6404-6418, :7941; emulator/apps/web/ui/src/crt/keyboard.test.ts:34-37. 1.0: yes (7g/8).

**R5. OO-Amp's card in the catalog.** It was kept out during the port. Status: the owner's call. Size: S. Where:
memory ooamp-port.md. 1.0: no.

**R6. The OODOS 1.0 site release.** The full tier if the emulator's C++ changed, staging, rollback drill, and prod
from the main session. Status: next, after `feat/oodos-1-0` merges (the quick tier: no emulator C++ changed).
Deps: -> O1, R4. Size: M. Where: memory ooe-site-emulator.md, test-tiers.md. 1.0: is its
release.

## Tests and tooling (9)

**T1. DONE 2026-11-27 (fix/key-sampling, e5022b27):** the five harnesses serve the console once 64 cycles have
passed since the last service, not by the count's phase; the "ROM code goes at the ROM's end" rule is retired
(hw/testing.md, "Fixed 2026-11-27"). Was: test_bios's key sampling. Board::run services the console only when
`cycles % 64 <= 7`, so a monitor loop whose period misses that window never gets its keys. Until it is fixed, ROM
code goes at the ROM's end. Fix: sample by elapsed cycles. Status: known, "to fix later as its own item" (the
owner's answer 12). Size: S. Where: hw/testing.md:258-266. 1.0: no, but it constrains every BIOS change.

**T2. Committed cards go stale and fail test_oodos_boot at gates.** This was seen in S3's gate 1, the OO-Amp X-branch
and nb-rev3; the workaround rule is "rebuild with make_card.sh and log it". Make the cards a build product, or
check them in one step. Size: S-M. Where: s3/build-log.md (Gate 1); ooamp/build-log-x.md; memory nb-rev3.md. 1.0:
no.

**T3. Deriving the web inputs by hand (H1).** Size: S-M. Where: hw/testing.md:250. 1.0: no.

**T4. Line coverage between emu and the other suites (K7).** Size: M. Where: hw/testing.md:254. 1.0: no.

**T5. Sanitizer speed: build dev at -O1, or let tests skip the splash.** Offered, none taken. Size: S. Where:
hw/testing.md:532-540. 1.0: no.

**T6. The 8-sector run cap is held by review, not a test.** Accepted. Size: S. Where: hw/oodos.md:7296. 1.0: no.

**T7. DONE 2026-11-27:** the nine worktrees of merged branches removed (branches kept); main-gate kept for gating main.

**T8. DONE 2026-11-27 (the owner's word):** perf/wasm, wip/gwbasic-f3-draft and feat/diag-d2 deleted on Gitea and locally; the stale gh/feat/builder-on-demand ref removed. GitHub's copy of feat/diag-d2 stays until the mirror job prunes it. Was: origin/perf/wasm (the owner said delete, 2026-11-11); gh/feat/builder-on-demand
(the AWS builder is retired); origin and github feat/diag-d2 (kept as a record; DIAG.COM won't merge);
origin/wip/gwbasic-f3-draft (F3 merged 80a70aa6). Size: S. Where: `git branch -r --no-merged origin/main`;
hw/testing.md Q4. 1.0: no.

**T9. e2e.** retries: 1 is still in the Playwright config, and two runs at once clash on port 4173. The owner: not
worth the time. Size: S. Where: memory oodos-todo.md item 9. 1.0: no.

## The owner's own design work (5)

**W1. docs/backplane-8-slots** (f2c4e6c7, 2026-11-22, cut from 2818ad37, before north bridge rev 3 merged): 8 slots;
native at 8.18 MHz (14.31818 x 4/7) from an Si5351A; the video aperture as a block-RAM cache that pulls /WAIT on a
miss; 3.3 V RAM. Status: folded in by phase 1 (docs/pu-clock, on docs/plan-unify): the 8-slot corrections
re-applied by hand to design.md, modules.md and the Technical Reference's overview, and hw/clock-8mhz.md added; the
branch itself isn't merged. The clock is decided (the owner, 2026-11-27), and so are the cache, the 3.3 V RAM card
and the clock's open questions (2026-11-27, "recommendations as listed"). Deps: <- H2, H19, B4, every ms/cycle
figure at the emulator's switch (roadmap phase 2, step 6). Size: L. 1.0: yes, the switch (phase 2, step 6): **built
2026-11-28** on `feat/clock-818` (the video card's cache and the RAM card are hardware, for the boards).

**W2. hw/expansion/: OO-AP** (ooap-design.md, ooap-emulator-spec.md). Now the owner's item A4 and tracked: made to
fit the new bus in phase 1 (docs/pu-ooap), its open questions on the bus answered (2026-11-27); its emulator runs
in parallel after phase 1, its software after 1.0. video-card-hw.md ties its FPGA family to OO-AP's. 1.0: no.

**W3. The pin positions and PCB work** (H11, H13, H14). The video KiCad sheets are KiCad's once arranged by hand
(no more generator runs).

**W4. fs.md's open questions** (O14): volume naming, character set, icons, Finder info, crash safety, block sizes,
partition map, running programs from it, 65C816 widening, the RP2350 command set.

**W5. BUS_TRACE v1** (H5), waiting for the owner's review since 2026-10-19.

---

## Checked and closed (no longer open)

- **The tone generator above 24 kHz.** Closed. BEEP refuses above 20,000 Hz (sound_fw.cpp:2323, TONE_TOP_HZ),
  and a music tone or frequency entry above 20,000 Hz is a rest (hw/design.md:2225-2227, cleanup answer 1).
  Streams don't use the tone generator, so nothing aliases there.
- **The cleanup pass's items 1-7**: merged 5de41a5a. Its "found for later" revision-1 paths in common.s are gone.
- **The 44.1 kHz stream acceptance** (sound rev 2's item 4): met in L3.
- **Load-to-memory by DMA** (todo 19 / OOLIB Q13): DM_LOAD, L4.
- **The common memory copy in blocks**: closed by the north bridge's hole (OODOS 0.16).
- **QUIET leaving the VIA's IER and CONSOLE_ISR** (todo 13): bios.s:613-615 writes both now.
- **The RNG**: the ATECC608B and function 78 (rev 3); the SID noise seed is removed.
- **unwritten.txt**: empty.

## Counts

OODOS 14, GW-BASIC 10, OOLIB/OOUI 10, hardware/emulator 19 (10 emulator, 9 real hardware), sound 6, video 3,
books 4 (2 shared with G5/L2), site/release 6, tests/tooling 9, the owner's design work 5 (3 cross-referenced).
86 entries in all. Recorded 1.0 gates: O1, O11, G1-G5, R4, B1 (=G5), R6; and, taken into phase 2 on 2026-11-27,
O12, L6, S2's WIDE and W1's clock switch. Recommended before 1.0: O2, O5, O7, O9,
H1, G6, L2/B2, B4.

## Added 2026-11-27 (the owner)

**D1. Clean up the plans and docs.** The docs/backplane-8-slots branch was pushed by another agent before it was
done, and wasn't intended. It may hold good material: the clock raised to 8 MHz (8.18), and the guideline that the
backplane physically has 8 slots. Review it, fold what is right into hw/design.md and hw/modules.md (which moved on
with north bridge rev 3), and retire the branch. Then sweep hw/ for other plans and drafts that are stale or were
never really decided. Size: M. Where: origin/docs/backplane-8-slots f2c4e6c7. 1.0: the clock decision does.
Status: the 8-slot fold is done (phase 1, docs/pu-clock: see W1); retiring the branch and the sweep of hw/ are
still to do.

More roadmap items are coming from the owner, one at a time.

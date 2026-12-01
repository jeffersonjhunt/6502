# Writing code for the OO-1

Read this before writing a program, a driver or a test for the OO-1. It is short on purpose: the books in
[docs/](docs/README.md) are the reference, and [hw/](hw/) is the design record behind them.

## Which book

- **A program under OODOS** (a `.COM` or `.PRL` on the card): the
  [OODOS Programmer's Guide](docs/oodos-programmers-guide/README.md). Each BDOS function is an entry,
  `07-function-reference.md#bdos-N`; [docs/index/functions.json](docs/index/functions.json) lists them all with
  their anchors.
- **The BIOS, a driver, OOLIB, or code on the bare machine or in ROM:** the
  [OO-1 Technical Reference](docs/oo1-technical-reference/README.md); every register that an equate in
  [`backplane.inc`](backplane/bios/backplane.inc) names is in [docs/index/registers.json](docs/index/registers.json).
- **What a user types at `A>`:** the [OODOS User's Guide](docs/oodos-users-guide/README.md).
- **Why something is the way it is:** [hw/oodos.md](hw/oodos.md), [hw/design.md](hw/design.md),
  [hw/oolib.md](hw/oolib.md).

The books are written ([docs/README.md](docs/README.md#phases)). For the interfaces OODOS 1.0 froze (below), the
book is the reference: where the code and an entry differ, the entry says what the call does, and making the code do
it is a fix; an entry that is plainly a slip goes to the owner, not quietly to the code. For what the freeze doesn't
cover (OODOS.SYS's internals, system.inc, the ROM's entries, the Technical Reference's registers, the emulator,
cycle timing), go to hw/ and the code, and trust the code; where an entry isn't written, [docs/tools/unwritten.txt](docs/tools/unwritten.txt) says so.

## The rules that matter most

- **Call the BDOS as [`oodos.inc`](oodos/include/oodos.inc) says:** `JSR BDOS` (`$0203`), the function in Y, a byte
  in A, a word in A (low) and X (high); the result in A, or A and X. Y isn't kept; the flags come back as they were
  before the call, with D clear, so test A, not the flags. Use oodos.inc's names (`C_WRITESTR`), not bare numbers.
- **A program is a `.COM` (or `.PRL`) file on the card, not ROM.** It starts with `OODOS_HEADER`, runs at `$0300`,
  and ends with `JMP WBOOT`. Its zero page is `$00-$EF`; `$F0-$FF` is the RSXs'.
- **Don't take over what OODOS owns:** interrupts and the vectors, the DMA channels, the north bridge's windows,
  its common hole (HOLE), its timebase (TBCTL, MS0-MS3, TBSUB, MSS, and revision 4's MIRCTL, TBDIVL-TBDIVH and the shadow's SHCTL-SHEXIT) and its random number registers (RNGST, RNGCNT,
  RNGDATA, `$19-$1B`: a program asks function 78), the sound card (revision 3, the only one OODOS drives: drive it
  through function 82 only), the VIA's IER and IFR, and its ACR but for
  timer 1's mode bits (7-6), and the serial card's UARTs (the TL16C552A's IER, MCR and FCR, and its receive, RBR,
  LSR and IIR, on both ports; the card's INTSTAT): a program reads AUX: by functions 3 and 7, and asks function 85
  for the rest (the owner, 2026-11-21). **Timer 1 is the program's, polled** (the owner, 2026-11-21): its counter,
  its latches, ACR's bits 7-6 (the rest of ACR kept as read) and its IFR flag, never its IER bit. **`$F800-$FFFF` is common memory whatever W3 holds** (OODOS 0.16's common hole, the owner,
  2026-11-22): a program never writes there, and a far-called block needs no copy of it. The one exception to the windows is OOLIB's: its linked library maps W1 itself (a video block
  or one the program allocated), under the W1 contract (OOLIB interface 4,
  [the Programmer's Guide, chapter 5](docs/oodos-programmers-guide/05-memory-and-banking.md#the-w1-contract)); a
  program draws through OOLIB, not by writing `NB_WIN1` or `NB_WIN1H` itself, and keeps its code and data out of
  `$4000-$7FFF` meanwhile. The console's video memory, units 0-12, is OODOS's. Go through OOLIB
  ([hw/oolib.md](hw/oolib.md), phase G3) for the screen, sound, timing and input; for what it doesn't cover yet,
  ask before a program touches that hardware.
- **The system tool's exception** (the owner's, 2026-11-13: [hw/diag.md, answer 1](hw/diag.md#the-owners-answers);
  narrowed to SYSINFO by the owner, 2026-11-14: [plan 2, P2-1](hw/diag.md#plan2-questions), since the diagnostics
  are all in the ROM and `DIAG` at `A>` is OODOS's own, function 75). One program, and no other, may touch the
  hardware below directly under OODOS: `SYSINFO.COM`, built from `oodos/utils/sysinfo.s` with `backplane/oohw/`. No
  other program, RSX or library may claim it, by name or by copying its code; anything else still asks first, as
  above. The list, cut to what SYSINFO reads and writes:
  - **Reads:** each card's ID byte (twice, CC5); `NB_STATUS`; `NB_RTCCTL`; `NB_MAP` (its AP8, to say what bank 8
    is); `VIDEO_MEMSIZE`; `USB_DEVICES`; the SD card's ID and `SD_STATUS`;
    the console card's SWR and PANEL; `NB_SEC` polled for the clock (how that meets the bridge's own I²C reads on
    real hardware is unknown, as `hwclock.s` says).
  - **The VIA's timer 2** (EE5): `T2CL` and `T2CH` written and read, for `HW_CLOCK`'s count. That changes only
    IFR's timer 2 flag (a read of `T2CL` clears it), which OODOS doesn't use; never ACR, IER or timer 1.
  - **Writes:** RTCREG, to read the DS3231's temperature through RTCDATA (an I²C read; BUSY waited for); and the SD
    card's `IDENTIFY` (UNIT 0, CTRL cleared for it and put back, CMD, then 512 bytes of DATA, its ERROR read on a
    failure).
  - **Why IDENTIFY can't collide with OODOS's driver:** OODOS drives the SD card only inside BDOS and BIOS calls,
    each command waited for until BUSY clears (`oodos/sys/bios.s`), and never from an interrupt: its SD interrupt
    stays off (`SD_IEN` 0, `irq.s`'s DEAFEN) and the dispatcher doesn't serve the card. A program runs only between
    those calls, so when SYSINFO writes CMD no command of OODOS's is under way. IDENTIFY changes nothing on the card
    (LBA and COUNT stay), SYSINFO reads DATA by the CPU with CTRL's DMA bit clear and puts CTRL back as it found it,
    and OODOS's next command writes UNIT, LBA, COUNT and CTRL afresh.
- **Keep to the 65C816 rules:** the build checks them (`oodos/tools/rules.py`) and fails a program that breaks them
  ([hw/oodos.md](hw/oodos.md#rules-for-programs-the-65c816)).
- **OODOS 1.0's interfaces are stable** (the owner, 2026-12-01; the wording agreed in
  [hw/oodos.md, "Frozen at 1.0"](hw/oodos.md#frozen-at-10-the-wording-for-agentsmd-phase-5)). From 1.0 the
  interfaces below only grow, and the books are their reference: where the code and an entry differ, the entry says
  what the call does, and making the call do it is a fix, not a change. An addition (a function, an operation, a
  flag, an endpoint or event kind, or a meaning given to a byte reserved at 1.0) comes with its version raised and
  its entry in the books. Every existing call keeps its number, registers, arguments, results, record layouts and
  meaning. A block OODOS reads or fills is never read or written past its 1.0 length; a longer one is a new
  operation. A reserved byte or bit is 0 both ways until it is given a meaning. Programs ignore event kinds and flag
  bits they don't know. A number with no function still returns A = X = `$FF`. Function 82's later groups take the
  numbers after its last. Anything that would break an existing caller, or remove anything, goes to the owner first,
  named, with why. OODOS never refuses a caller for its version: a program detects an addition by the version that
  brought it (`>=`, never `=`), or by the operation's `$FF`. The versions an addition raises are `FT_INFO`'s A
  (OOLIB's interface), function 72's +2-3 (function 50's BIOS interface), `UI_IFACE` (OOUI's calls) and `UI_BANKIF`
  (the loaded `OOUI.BNK`'s, its +4).

  **It covers:**
  - the BDOS functions 0-60, 72-85, 98-112 and 152, with the calling convention, the entries and the unassigned and
    reserved numbers;
  - OOLIB's 80, 81, 82, 83 and 85, and OODOS's 78 (the random source), with FT_INFO's fields, the OA_, FC_ and FK_
    bits, the event-area layouts 1 and 2 (2 final), the EQ_ events, the EK_ and SK_ kinds, the hook rules, the W1
    contract, the endpoints and the lent buffer;
  - function 82's records (`SN_IDENTIFY`, `SN_TSTATUS`, `SN_TINFO`, `SN_MSTATUS`, `SN_VIS`, `SN_SIDREGS`,
    `SN_LEVELS`) and the `SK_` codes, which are OODOS's interface whatever the card's firmware: a later firmware
    keeps them, or OODOS translates;
  - FARCALL's calling sequence via 72's +8-9, and `$F800-$FFFF` as OODOS's;
  - function 50's BIOS numbers 0-29, their registers and their returns: DEVTBL's table (8-byte entries ended by a 0
    name byte: a program walks to the 0 and never assumes four, and a later OODOS may add a device at the end, with
    the next vector bit down), DRVTBL's 16 words and SELDSK's DPHs (the table at `$F800` itself is OODOS's);
  - OOUI: `UI_IFACE`'s calls, ooui.inc's records, events and errors, the `OOUI.BNK` format, and OOUI's OOLIB imports;
  - OOLIB's linked library as a source API;
  - the program formats: the 16-byte header, `.PRL`, the RSX prefix and table, overlays, the base page, the zero
    page split and the 65C816 rules;
  - the error codes and modes, the SCB offsets, the control characters (BEL ringing the sound card's bell), VT52
    (ANSI on serial), the device names and vector bits, and the version reports (12, 72, 77, `FT_INFO`,
    `SN_IDENTIFY`, `OOUI.BNK`'s +4).

  **It doesn't cover:** OODOS.SYS's segments, system.inc, cycle timing, the ROM BIOS's entries, or the emulator.
- **The sound card is revision 3 (`$A3`)**: the card OODOS 1.0 drives, and the ROM, OODOS, OOLIB and the emulator
  drive no other. A program reaches the card through function 82 alone, and writes none of its registers. (The rule
  "no support or tests for a revision that has been replaced", the owner's of 2026-11-24, ended at 1.0, the owner,
  2026-11-30: a later revision is supported as an addition behind function 82, which doesn't change.)
- **No Digital Research text or code,** in programs, tests or books. Write from the meaning, in our own words.
  The CP/M 3 Programmer's Guide and User's Guide are on the owner's machine, outside the repo and read-only, in
  `~/workspace/references/cpm3/` (PDF and text): read them for what CP/M 3 does, and never copy or closely
  paraphrase their text into the repo or the site.

## Building and testing a program

- **Includes:** [`oodos/include/oodos.inc`](oodos/include/oodos.inc) (the header, the base page, the function
  numbers), [`oodos/include/cmd.inc`](oodos/include/cmd.inc) (console helpers for commands). Hardware:
  [`backplane/bios/backplane.inc`](backplane/bios/backplane.inc).
- **Link configs:** [`oodos/cfg/com.cfg`](oodos/cfg/com.cfg) for a `.COM`, [`oodos/cfg/prl.cfg`](oodos/cfg/prl.cfg)
  for a `.PRL`.
- **Build** with oodos's Makefile, which runs the rules gate and fails on any ld65 warning:
  `make -C oodos SRC=$PWD/myprog PROGRAMS=name BUILD=$PWD/build $PWD/build/name.com`. Name the target: without it,
  make builds `all`, which is every utility and a `.PRL` too. Don't give a program a utility's name (one of
  `oodos/utils/*.s`): the Makefile builds the utility instead. [docs/examples/](docs/examples/) does the same for
  the books' examples ([its Makefile](docs/examples/Makefile)).
- **Test** on the emulator with the rig in
  [`emulator/test/host/oodos_rig.h`](emulator/test/host/oodos_rig.h): `CcpRig` boots OODOS.SYS, `put_m()` puts a
  `.COM` on `M:`, and `cmd("m:name")` types it at the prompt and returns what it printed.
  [`test_docs_examples.cpp`](emulator/test/host/test_docs_examples.cpp) is the smallest suite that does this.
- **A program in a book** goes in [docs/examples/](docs/examples/) with its expected output, and the book shows it
  with a listing marker; `make -C docs check` holds the two together ([docs/README.md](docs/README.md#examples)).

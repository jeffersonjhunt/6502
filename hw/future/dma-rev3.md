# DMA revision 3, WIDE in use, and the transfer framework #

*Decided (the owner, 2026-11-27, "recommendations as listed"): the spec as written, its ten open questions answered
as recommended ([Open questions](#open-questions)). The units are to build.*

This is the roadmap's phase 2, step 4 ([roadmap.md](../roadmap.md)): the owner's items A1 (one transfer framework)
and A2 (WIDE), and north bridge revision 4's stage 3, DMA revision 3
([design.md, "The north bridge, revision 4"](../design.md#the-north-bridge-revision-4), whose stages 1 and 2 are
built). It is one campaign because all
three change the same controller and the same OODOS code. It is laid out like the north bridge revision 3 spec:
Why, What changes, memory, tests, units, Considered and not taken, Risks, and Open questions.

**The owner's decisions (2026-11-27)** this spec carries out:
1. **The transfer framework is built.** One engine. A source and a destination, each a file (an FCB and a record),
   RAM (a physical address) or a card's memory (video memory, the sound card's store or a slot, the OO-AP's vector
   memory). Each card is a row in an endpoint table. The caller lends the bounce buffer, so OODOS holds no RAM for
   it. Each device's call keeps its meaning: `SN_TUNE` still means "a tune in slot n", and its data's source widens
   to a file or RAM. Before 1.0 the duplicate copy loops it replaces are removed, named.
2. **WIDE** goes on the SD card's DATA, the sound card's DMA port and the OO-AP's VDATA. USB and serial stay bytes.
   The video port already takes a word as two PDATA accesses. RAM-to-RAM copies (`DM_COPY`) use WIDE at once,
   whenever the parity allows.
3. **DMA revision 3:** per-channel enables, and the SELECT rule retired. The controller is on the CPU card.
4. **The order:** before OODOS 1.0, after the OODOS subsystems step (driver blocks) and north bridge revision 4's
   stages 1-2. The framework's code goes where the subsystems step makes room.
5. **No superseded hardware, no version gates before 1.0.** DMA revision 2's support and tests go when revision 3
   lands. Interfaces change freely before 1.0, each change named.

## Why ##

**Today** (main 341194eb, OODOS 0.18):
- **Two facts set the shape.** A fly-by transfer moves data between memory and *one* card, so the SD card can't
  hand data straight to the sound card: a file to a card is always the file to a RAM buffer, then the buffer to
  the card, a piece at a time. And on the new bus no card is a bus master: the CPU card's controller does every
  DMA ([design.md, "The new bus"](../design.md#the-new-bus-memory-by-address-dma-by-module-id-one-backplane)).
- **Which channel does what** (`backplane.inc`'s `DMA_CH*`, the CARD values at reset):

  | Channel | CARD | Used by |
  |---|---|---|
  | 0 | `$07`, the SD card | `SDIO`/`SDION` (bios.s): a sector, or `DM_LOAD`'s runs of up to 8 sectors (`RDRUN`), demand mode, straight to the physical address |
  | 1 | `$09`, the video port | `PORTRUN`/`PORTLOOP` (video.s: `DM_VWRITE`, `DM_VREAD`, `DM_VFILL`, `DM_VFILLW`) and the frame handler's four copy slots and the pointer (`VBWORK`) |
  | 2 | `$0A`, the sound card | `DMALOAD` and `PIECE` (sound.s): `SN_TUNE`, `SN_SAMPLE`, `SN_EFFECTS`, `SN_MUSIC`, `SN_FIRMWARE`, and the stream's buffers on NEED, from the interrupt |
  | 3 | `$08`, none | `DMAGO` (bios.s): memory to memory for `DM_COPY`, `DM_FILL`, `DM_VCOPY` (through aperture slots 2 and 3), M:, and the console's scroll and erase (crt.s) |
  | 4-7 | `$08` | nothing; `DMAWARM` stops them at each warm boot |

- **Channels 4 and 7, from this plan on:**
  - **Channel 4 is the OO-AP's** ([open question 6](#open-questions), decided): its row in the transfer framework,
    with the OO-AP's software after 1.0. Until then nothing uses it, and `DMAWARM` stops it as now.
  - **Channel 7 is reserved for the north bridge's millisecond mirror** (north bridge revision 4, stage 1,
    [design.md](../design.md#the-millisecond-mirror)). The bridge needs a way to write MS0-MS3 into the event area each
    millisecond, and on the new bus the CPU card's controller does every DMA, so the mirror is one of its channels
    rather than a second bus master with an arbitration of its own. Channel 7 is the lowest priority, so the mirror
    never delays the SD card, video or sound. It is **internal to the CPU card:** the bridge's request and grant are
    lines between the bridge and the controller on the card, not /DREQ and the module poll, and on the bus the grant
    is a write to memory at the channel's ADDR. OODOS programs it whole at each `FT_OPEN` (ADDR the event area's
    physical address plus EV_MS, COUNT 4, AUTO: the area's address is known only at the open, and Break's abort
    stops the channel; the owner's answer 2, 2026-11-27) and owns it; `DMAWARM` leaves it armed, the framework's table never
    names it, and no program touches it.

- **Four copy loops, each with its own pieces:**
  - `DMAGO`: blocks of `DMA_CHUNK` = 2,048 bytes, 2 cycles a byte, asserted under a tick (`DMA_CHUNK * 2 + 400 <
    TICK_CYCLES`);
  - `PORTPIECES` (assembled twice, as `PORTRUN` at PSTEP 1 and `PORTLOOP` at PSTEP 2): `PORT_PIECE` = 2,048 bytes,
    each piece masked (`SEI`), the port's PADDR, PSTEP and PCTL set again for each, so the frame handler's copies
    can come between pieces;
  - sound.s's `PIECE`: `CHUNK` = 4,096 bytes, demand mode, the card asking only while its landing buffer has room;
  - bdosfile.s's `LOADGO`: up to 8 whole sectors a step straight to the destination, and a record at a time through
    a BDOS buffer (`GETBUF`, then `B_MOVE`) when a record doesn't start a sector.
- **Each has its own checks:** video.s's `DSTOK`, `SRCOK` and `CDSTOK` (a physical destination a DMA segment may
  reach and not one of OODOS's aperture windows; a card destination in the program's part, `$040000-$1BFFFF`), and
  sound.s's own `SRCOK` (51's segment, 64 KB at a time).
- **A sound load takes RAM only.** A program reads a `.sid` into RAM itself, then calls `SN_TUNE`.
- **The SELECT rule.** Revision 2's channel registers sit behind one window that CONTROL's SELECT points
  ([design.md, "The DMA controller, revision 2"](../design.md#the-dma-controller-revision-2)), so every user saves
  CONTROL, sets SELECT and puts CONTROL back, interrupt code included. In oodos/sys that is 29 instructions that
  name `DMA_CONTROL` (bios.s 6, video.s 9, sound.s 6, irq.s 3, disk2.s 3, common.s 2), nine of them saves, each
  with its restore: `SDION`, `DMAGO`, `PORTPIECES`, `VBWORK`, `DMAWARM`, `C2STOP`, `PIECE`, `DEAFEN`, and the Disk
  II's write loop, which saves CONTROL to turn the master enable off (`D2DMAS`). DEAFEN visits all eight channels
  through SELECT to clear each MODE's interrupt bit. The ROM has its own uses (backplane/bios: sd.s, video.s,
  apple.s, demo.s, bios.s, and the diagnostics).
- **WIDE is built and unused.** The bus and the controller move words (B4, emulated:
  [B4: as built](../design.md#b4-as-built)); nothing in the ROM or OODOS sets it, and `DMAWARM` clears it on every
  channel at each warm boot. Of the cards, the video port takes a word as two PDATA accesses, and sound card
  revision 3's DATA already takes a word grant as two bytes in order (`SoundCard3::dack_write_word`; design.md,
  "Sound card revision 3", "Transfers and DMA"). The SD card's DATA, the USB card and the serial card take bytes.

**What the campaign buys:**
- **Simpler, safer code:** no shared window, so an interrupt can't meet a channel half set, and no rule to keep.
- **Speed:** a word a cycle halves the cycles of every bulk transfer that can use it: a 64 KB copy from 131,073
  cycles to 65,537 (measured in B4), a frame's 1,024 bytes of slot copies from 1,024 cycles to 512, a sound load's
  pieces from 4,096 cycles to 2,048.
- **One interface for loads,** to freeze at 1.0: a file goes to any card without the program staging it in RAM,
  and a new card (the OO-AP) is a table row, not a new loop.

## What changes ##

### The controller, revision 3 ###

**Identity:** module ID `0x8`, its block `$C400-$C47F` as now, ID byte `$83` at `$7F`. On the CPU card, beside the
north bridge (decided 2026-11-14). Its transfers, modes, the request poll, the grant cycle, demand mode's release
rule, TC, BURST and WIDE's rules are revision 2's, unchanged. Only the register map and the interrupt enable change.

**Revision 4's open question 4, answered.** Two ways to retire the SELECT rule:

**Option A (decided): a block per channel, the shared registers in the spare bytes.** Channel n's registers are
at `$C400 + $10 × n`, at the offsets revision 2's window has now. Each channel's window uses only `$0-$C`, so its
`$D-$F` are spare: 24 bytes in all, and the shared registers fit in them. The ID stays at `$7F`, the last byte of
every card's block, and CONTROL stays at `$7E`.

| Offset | Name | Access | Purpose |
|---|---|---|---|
| `$n0`-`$n2` | ADDR | read/write | channel n's address, 24 bits, as revision 2's |
| `$n4`-`$n5` | COUNT | read/write | as revision 2's |
| `$n6` | MODE | read/write | as revision 2's, but bit 7 (IRQ) is gone: it reads 0, and IEN replaces it |
| `$n7` | CTRL | read/write | as revision 2's: ENABLE, REQ |
| `$n8`-`$nA` | DEST | read/write | as revision 2's |
| `$nC` | CARD | read/write | as revision 2's: MODULE, WIDE |
| `$0D` | STATUS | read; write 1 to clear | as revision 2's `$10` |
| `$0E` | ABORT | write | as revision 2's `$11` |
| `$0F` | REQ | read | as revision 2's `$12` |
| `$1D` | IEN | read/write | bit n: channel n's terminal count interrupts. The controller pulls /IRQ while STATUS AND IEN isn't 0. 0 at reset |
| `$1E` | ACTIVE | read | bit n: channel n's ENABLE, all eight in one read |
| `$7E` | CONTROL | read/write | bit 0 master enable, bits 4-6 BURST, as revision 2's. Bits 1-3 and 7 read 0: no SELECT. Resets to `$70` |
| `$7F` | ID | read | `$83` |
| `$n3`, `$nB`, the other `$nD`-`$nF` | | | reserved: read `$FF`, writes ignored |

- **What it costs:**
  - Every DMA equate in `backplane.inc` changes: per-channel names, or a base and an index (`STA DMA_ADDR,X` with X
    = 16 × the channel).
  - Every DMA user in the ROM and OODOS is touched once. They are touched anyway, for the new ID.
  - The CPLD chooses the channel from A4-A6 instead of from SELECT: the same multiplexer, a different select input.
    The SELECT register goes. The logic is the same or smaller.
  - It takes the whole block, as revision 4's question says, but the shared registers fit in the spare bytes, so
    nothing moves out of the block.
- **What it gives:**
  - No state is shared between main code and interrupt code. Writing channel 1's registers can't disturb code that
    was setting channel 0's.
  - The nine saves and their restores go, except the Disk II's master-enable save (it isn't about SELECT).
  - DEAFEN's eight-channel loop becomes one write of IEN.
  - DMAWARM's loop indexes the channels directly.
  - ACTIVE answers "is the channel busy" in one read, which the framework uses.

**Option B: a second SELECT for interrupt code.** CONTROL gains a second 3-bit field, and the block a second window
(say `$20-$2F`) that it points. Main code uses window A and interrupt code window B.
- **What it costs:** a second multiplexer and register in the CPLD, a little. The software change is smaller:
  offsets stay, and interrupt code uses other names.
- **What it keeps:** a rule. Interrupt code must use window B and main code window A, and nothing checks that. Two
  pieces of main code that interleave (DMAGO called from the console's output inside a BDOS copy) still share
  window A. It moves the rule rather than retiring it, and DEAFEN still loops.

**Decided: option A** ([open question 1](#open-questions)). The owner asked for the rule to be retired, and only
option A does that.

**Per-channel enables.** IEN is the per-channel interrupt enable, and ACTIVE shows the per-channel ENABLE bits
together. CTRL's ENABLE stays each channel's own. The master enable stays in CONTROL, for Apple II mode and the
Disk II's write loop.

**Apple II mode and Break** are as revision 2's: the master enable is off and the controller idle. /RESET clears
IEN, puts CONTROL at `$70` and each CARD at its reset value with WIDE 0.

### WIDE, card by card ###

| Card, register | Today | Revision 3's campaign |
|---|---|---|
| RAM to RAM, channel 3 | bytes (CARD `$08`) | CARD `$18` at once. The controller already moves bytes when the parity differs, and decides each take |
| The SD card's DATA, channel 0 | bytes | a word port: the card takes a word grant as two bytes of its sector buffer, the even one first, and still takes byte grants (an odd head or tail). CARD `$17`. Needs the RP2350 card's word port designed (B4 left it "a later step of its own"), and the emulator's `dack_read_word`/`dack_write_word` |
| The video card's port, PDATA, channel 1 | the card takes words; OODOS sets bytes | CARD `$19` for copies (the frame's slots, `DM_VWRITE`, `DM_VREAD`). Fills are unchanged: HOLD moves bytes, WIDE or not |
| The sound card's DATA, channel 2 | the card takes words (revision 3); OODOS sets bytes | CARD `$1A`, for loads and the stream's buffers. No card change |
| The OO-AP's VDATA | not built | a word grant is two VDATA accesses in order, each stepping VADDR, as the video port does. With the OO-AP's emulator (its milestone 3) |
| The USB card, the serial card | bytes | bytes. WIDE stays 0 on any channel naming module B or 6 |

- **DMAWARM** puts OODOS's own values back at each warm boot (`$17`, `$19`, `$1A`, `$18` on channels 0-3; `$08` on
  4-6; channel 7, the bridge's mirror, left armed as FT_OPEN set it), so a program that changed a CARD can't hand the next program a wrong width. Until the SD card's word port
  exists, channel 0 stays `$07`.
- **A WIDE card takes any mix of byte and word grants.** The controller moves an odd head and an odd last byte as
  bytes, so a transfer from an odd address, or of an odd length, reaches the card as a byte, words, a byte. Each
  word card's documentation says so.
- **Pieces are sized by cycles, not bytes** ([open question 10](#open-questions), decided). Today's pieces each
  hold the CPU for about 2,048-4,096 cycles, and the latency guarantees rest on that: the frame's copies end inside
  the vertical blank, the serial line's receive keeps up. With WIDE a piece of the same cycles carries twice the
  bytes. One rule, with two bounds, replaces `DMA_CHUNK`, `PORT_PIECE` and `CHUNK`:
  - **a masked piece holds the CPU 2,048 cycles at most**, as `PORT_PIECE` does now: each piece to the video port on
    channel 1, and a file into a borrowed aperture slot, which run with interrupts off. That is 2 KB fly-by in
    bytes or 4 KB in words. Keeping today's bound keeps today's worst-case delay before the vertical blank's
    handler runs its four slot copies, which inventory L7 says isn't swept for its worst phase;
  - **an unmasked piece holds the CPU 4,096 cycles at most**: 4 KB fly-by in bytes or 8 KB in words, and 2 KB memory
    to memory in bytes or 4 KB in words.

  The bounds don't depend on the clock, so they stand at 8.18 MHz too.

### The transfer framework ###

**One call, one engine.** The engine takes a source, a destination and a length, chooses a path, and runs it a
piece at a time. The endpoint table holds what differs between devices.

#### The call ####

**Decided: a new operation of function 83, `DM_MOVE` (13; `DM_OPS` becomes 14)** ([open question
2](#open-questions)). Function 83 is already "DMA
and loading": `DM_LOAD`, its physical and card address rules, its refusals and OOLIB's `OA_DMA` are what the
framework needs, and no new function number has to be documented, reported in `FT_INFO` and frozen.

`DM_MOVE`'s block:

| Bytes | Meaning |
|---|---|
| +0 | `DM_MOVE` |
| +1-3 | the length in bytes (0 refused) |
| +4-9 | the source, an endpoint (below) |
| +10-15 | the destination, an endpoint |
| +16-18 | the lent buffer's physical address (read only when the path needs one) |
| +19 | its size in 512-byte sectors, 1-8 |

**An endpoint** is 6 bytes: a kind, then 5 bytes by kind. Bytes a kind doesn't use aren't read.

| Kind | Name | +1-5 | As a source | As a destination |
|---|---|---|---|---|
| 0 | `EP_RAM` | +1-3 a physical address | yes | yes |
| 1 | `EP_FILE` | +1-2 an open FCB, +3-5 its first record | yes | yes |
| 2 | `EP_VIDEO` | +1-3 a card address | anywhere in the fitted memory | the program's part only |
| 3 | `EP_SOUND` | none: only an `SN_*` load names it, never `DM_MOVE` | no | yes |
| 4 | `EP_OOAP` | +1-3 a vector memory address | reserved: the row comes with the OO-AP's software, on channel 4 | reserved |

**Results**, as `DM_LOAD`'s are now: A = 0, done; 1, the file ended first (a record past its end, or a block never
written); 3 or 6 as function 33 gives them; a write's errors as function 34 gives them; `$FE` busy (a channel the
path needs is running, nothing done); `$FF` refused (a bad kind, a range, a buffer missing or bad, no controller,
or a piece that didn't end). +1-3 is rewritten with the bytes moved.

#### The endpoint table ####

One row a kind, about 12 bytes:

| Field | Bytes | Meaning |
|---|---|---|
| kind | 1 | `EP_*` |
| flags | 1 | may be a source, may be a destination; memory-like (reachable as physical memory through a window); takes words; a claim the caller must hold (the sound card's parts) |
| channel | 1 | its DMA channel (0 SD, 1 video, 2 sound, 4 the OO-AP: [open question 6](#open-questions), decided). Never 7, the bridge's mirror |
| CARD | 1 | its CARD value: MODULE and WIDE |
| block | 1 | the driver block that holds its routines (after the subsystems step) |
| check | 2 | the range check: an address in what the program may reach; the length fits |
| arm | 2 | the card's side set for one piece. Video: PADDR, PSTEP, PCTL. The OO-AP: VADDR. Sound: nothing, the transfer is open |
| close | 2 | the end. Video: PCTL 0. Sound: wait for XFERDONE, or XFERABORT on a failure |

RAM and the file have rows too, with no card. The row's routines are the driver's own code, in the driver's block,
reached by the driver-block call. The engine owns the loop, the pieces, the channel's programming, the busy test and
the error path.

#### The paths ####

| From → to | Path |
|---|---|
| RAM → RAM | memory to memory, channel 3, WIDE (today's `DMAGO`) |
| RAM ↔ a card's port | fly-by on the card's channel, demand mode, each piece armed and masked |
| a file → RAM | today's `LOADGO`: whole sectors straight to the destination on channel 0, other records through a BDOS buffer |
| a file → a port card (sound, the OO-AP, video by its port) | the SD card to the lent buffer on channel 0, then the buffer to the card on its channel, a piece at a time |
| a file → video memory | straight on channel 0 into an aperture slot the engine borrows, masked, a 16 KB bank at a time, as `DM_VCOPY` borrows slots 2 and 3 now: one cycle a byte and no buffer ([open question 9](#open-questions), decided) |
| video → video | memory to memory through two borrowed slots (today's `DM_VCOPY`) |
| a card → RAM | fly-by, card to memory |
| RAM or a card → a file | the BDOS's random write, through its buffers ([open question 5](#open-questions), decided) |
| a card → a card, a file → a file | through the lent buffer |

#### The buffer rule ####

- The caller lends it on each call that needs one ([open question 4](#open-questions), decided), so OODOS keeps no
  buffer and no state for it between calls.
- It is the program's RAM, checked as a destination is: memory a DMA segment may reach (51), not an aperture window
  that shows OODOS's card memory, and not overlapping the source or the destination.
- Its address is even, so every piece is word-aligned on both sides of the buffer.
- 1-8 sectors; 8 (4 KB) runs the SD card's full 8-sector reads.
- A path that needs no buffer never reads +16-19. A path that needs one and has none is refused, nothing done.

#### End of file ####

- **The length is the caller's, in bytes.** CP/M files are counted in records, and a `.sid` of 3,001 bytes fills 24
  of them. The engine reads the records the length needs and sends exactly the length on; the rest of the last
  record is dropped. A program finds a file's length as it does now (function 35 and the last record's byte count,
  or the file's own header).
- **A file that ends first:**
  - to RAM or video memory, the bytes before the end stay, +1-3 says how many, and A = 1, as `DM_LOAD`;
  - to the sound card, the card's open transfer is closed (XFERABORT) and A = 1, so nothing half-loaded is left
    and the next load finds no transfer open (as review C4's fix does for a piece that never ends).

#### Busy channels ####

- Before it starts, the engine reads ACTIVE for the channels the path needs, and the drivers' own flags: channel
  2's stream (`C2ON`, `SDPEND`). If one is busy, A = `$FE` and nothing is done: no record read, no command sent.
- Channel 1 is shared with the frame handler: each piece to the port is masked and armed again, as `PORTPIECES` is
  now, so the handler's copies come between pieces and never meet the port half set.
- Channels 0 and 3 are used only in the BDOS's time, never by an interrupt, so they are never busy at the start of
  a call.

#### The odd head and tail ####

- **On a fly-by or a memory-to-memory transfer, the controller does it:** with WIDE, an odd start and an odd last
  byte go as byte cycles. The cards take both (above).
- **On the file side, the engine does it:** a record that doesn't start a sector goes through the BDOS's buffer, as
  `LDBUF` does now, and the bytes past the length are dropped.
- **Memory to memory with different parities** moves bytes; the controller decides. No software copies a byte to
  line up the parity.
- **Overlapping copies** (`DM_FILL`'s copy forward by 1, crt.s's `FILL` by 2) keep working under WIDE: the
  distance 1 differs in parity, so it moves bytes; the distance 2 repeats the cell a word at a time, as long as the
  controller writes each word before it reads the next. That is a hardware requirement, and a test.

### How SN_* and DM_* change ###

**Function 82's loads** (`SN_TUNE`, `SN_SAMPLE`, `SN_EFFECTS`, `SN_MUSIC`, `SN_FIRMWARE`) keep their meaning and
their commands, but their blocks change layout. Each one's 3-byte physical address becomes a 6-byte source
endpoint, `EP_RAM` or `EP_FILE`, in the same place, so every field after it moves 3 bytes on; the lent buffer's 4
bytes (+0-2 its physical address, +3 its size in sectors, read only for a file) follow the last field. Layouts are
free to change before 1.0: M8 names each change in its commit, raises OOLIB's interface version, and updates
`oodos.inc` and the books.

| Operation | Today (`oodos.inc`) | After M8 |
|---|---|---|
| `SN_FIRMWARE` | +1-3 the address, +4-6 the length, +7 the step (0 a piece, 1 begin, 2 commit), +8-11 the image's length (begin) | +1-6 the source, +7-9 the length, +10 the step, +11-14 the image's length (begin), +15-18 the buffer |
| `SN_TUNE` | +1-3 the address, +4-6 the length, +7 the slot | +1-6 the source, +7-9 the length, +10 the slot, +11-14 the buffer |
| `SN_SAMPLE` | +1 the slot, +2-4 the address, +5-7 the length, +8 the flags, +9-10 the rate, +11-13 the loop's start, +14-16 its end | +1 the slot, +2-7 the source, +8-10 the length, +11 the flags, +12-13 the rate, +14-16 the loop's start, +17-19 its end, +20-23 the buffer |
| `SN_EFFECTS` | +1 the first effect, +2-4 the address, +5-7 the length | +1 the first effect, +2-7 the source, +8-10 the length, +11-14 the buffer |
| `SN_MUSIC` | +1 the slot, +2-4 the address, +5-7 the length, +8 the flags | +1 the slot, +2-7 the source, +8-10 the length, +11 the flags, +12-15 the buffer |

The record is sent, the engine moves the data with `EP_SOUND` as the destination, and the row's close waits for
XFERDONE. `DMALOAD` goes. `SN_BUFFER` (the
stream) stays RAM only: it is paced by the card's NEED, from the interrupt. `PIECE` stays as the stream's sender and
gains WIDE.

**Function 83:**
- **`DM_MOVE`** is added (13).
- **`DM_LOAD`, `DM_COPY`, `DM_VWRITE`, `DM_VREAD`, `DM_VCOPY`** keep their blocks and become thin shorthands: each
  fills two endpoints and calls the engine ([open question 3](#open-questions), decided). About thirty sources call them today
  (OOLIB's `gx*`, `mu.s` and `sid.s`, GW-BASIC, OOUI's loader, PLAYSID, SNDFW, the tests).
- **Loops removed:** `PORTPIECES` (`PORTRUN`, `PORTLOOP`), `VPIECE`, sound.s's `DMALOAD` and its `SRCOK`. One set of
  checks replaces video.s's and sound.s's.
- **`DM_FILL`, `DM_VFILL`, `DM_VFILLW`** stay: fills aren't transfers. They run through the engine's RAM and port
  paths with a held source.
- **`DM_INFO`** is unchanged: OOLIB's interface version reports the framework, and `DM_INFO` doesn't ([open
  question 8](#open-questions), decided).

**OOLIB's interface version** is raised once, for `DM_MOVE` and the widened `SN_*` blocks, named in the commit, and
the books follow.

## Memory: what it frees and costs ##

From today's link (main 341194eb; `make -C oodos/sys sizes`), the routines' sizes:

| Today | Bytes | After |
|---|---|---|
| `PORTRUN` + `PORTLOOP` + `PORTGO` (video.s) | 184 + 199 + 42 | the engine's card path, about 200; `PORTGO` stays |
| `VPIECE` (video.s) | 132 | the video row's bank limit, about 60 |
| `DMALOAD`, `LOAD`'s transfer part, sound.s's `SRCOK` | 77 + about 40 + 64 | the sound row's close, about 40 |
| `LOADGO` to `LDADV` (block 60) | about 530 | stays, as the file side |
| `DMAGO` + `DMA3W` (bios.s) | 152 + 32 | stays, as the memory path; CARD `$18` set once |
| The nine CONTROL saves and restores | about 12 each | gone, but the Disk II's |
| `DEAFEN` (irq.s) | 131 | about 30: one IEN write |
| `DMAWARM`'s channel loop | about 60 | about 35 |

Estimated net:
- **Revision 3 frees about 0.25 KB:** about 100 bytes of saves, 100 of DEAFEN, 25 of DMAWARM, spread over blocks 61
  and 62.
- **The framework costs about 0.6-1 KB more than it removes:** the engine's dispatch and paths (700-900 bytes), the
  table (12 bytes a row, five rows), the file-destination path (about 300) and the `SN_*` source parsing (about 80),
  against about 0.6 KB of loops and checks removed. Its gain is the interface, file-to-card loads with no staging in
  the program, and the next device costing a row and two short routines instead of a 300-byte loop.
- **Variables:** about 16 bytes of engine state. Not in SYSBSS, which has 26 bytes free: in the engine's own block's
  variables. Its zero page is today's `SRCP`, `DSTP` and `DCOUNT`.
- **WIDE costs nothing:** a CARD value.

**Where the engine goes.** **Decided: block 62's resident part** ([open question 7](#open-questions)), in the room the subsystems step's third part
frees (the CCP, DIAG and the loader out: about 8.8 KB). After the subsystems step a driver's block is mapped into W2
for its calls, so block 61 isn't mapped while the sound or video driver runs. Block 62, in W3, is mapped alongside
both:
- block 60 in W1, where the file side (`LOADGO`) must stay, since it uses the BDOS's positioning and buffers;
- and whichever driver block is in W2, where the rows' routines are.

So the engine in block 62 can call the file side and each row directly, and maps a row's block into W2 for its arm
and close, as the driver-block mechanism does. `DMAGO` and `SDION` move to block 62 with it, since every path uses
channel 0 or 3. crt.s's console, in block 61's core today, calls `DMAGO` for its scroll and erase and reaches it in
block 62 the same way. The other places:
- block 61's core: it is unmapped while a driver block holds W2;
- a driver block of its own: every load would switch twice;
- common memory: 61 bytes free.

## Tests that guard real failures ##

Each is a failure the real machine could have. None is for revision 2, and none is a hypothetical a reviewer
imagined. The cycle figures are records, pinned once, not guards.

**The controller (test_dma, on revision 3 only):**
- **Each channel's block reaches only its channel:** ADDR, COUNT, MODE, CTRL, DEST and CARD written on channel n and
  read back on n, the other seven unchanged. A CPLD with A4-A6 miswired fails it.
- **An interrupt between two register writes:** main code sets channel 0's ADDR, a handler programs and runs
  channel 1, then main code finishes channel 0 and runs it. Both transfers land right. This is the failure SELECT
  made possible.
- **IEN:** a channel's terminal count interrupts only with its IEN bit set, STATUS records it either way, and the
  interrupt ends when STATUS's bit is cleared.
- **ACTIVE** follows each channel's ENABLE as it starts and ends.
- **/RESET** clears IEN and WIDE, and puts CONTROL at `$70` (the old `card_resets_to_todays_wiring`, on the new
  map).
- **The overlapping copy:** a copy forward by 2 under WIDE repeats the first word through the destination (crt.s's
  `FILL`), and one forward by 1 repeats the first byte (`DM_FILL`). A controller that reads ahead fails it.
- **Channel 7, the bridge's mirror:** a 4,096-cycle piece on channel 3 running when the millisecond falls due holds
  the mirror back; its write lands when the piece ends, inside the millisecond, with the count right. Channels 0-6
  are granted ahead of it. A controller that let channel 7 take the bus in the middle of a held block, or a
  `DMAWARM` that stopped it, fails it.

**WIDE on the cards:**
- **The SD card:** sectors to an odd destination and of an odd count of bytes on a WIDE channel land byte for byte
  (an odd head, words, an odd tail), and a word's lanes in order. A swapped lane or a card that refuses byte grants
  fails it.
- **The sound card:** a `.sid` from an odd address, of an odd length, on CARD `$1A`, with XFERDONE good and the
  tune's header read right.
- **The video port:** a frame's four slots with WIDE land as with bytes, and the latest end of the frame's copies
  stays inside the blank (the existing test_oodos_video case, with its records updated), with a masked port piece of
  the full 2,048 cycles under way when the blank begins.
- **The warm boot:** a program's WIDE on a USB or serial channel, or a cleared WIDE on channel 3, is put back to
  OODOS's values.

**The framework (test_oodos_video, test_oodos_sound, a new test_oodos_move):**
- **A file to the sound card:** `SN_TUNE` from a file whose length isn't a whole number of records sends exactly the
  length (the card's XFERDONE good; one byte too many is `E_DATA` on the real card).
- **A file that ends first** returns 1 with the card's transfer closed, and the next load works.
- **Busy:** `SN_TUNE` from a file while the stream's buffer moves on channel 2 returns `SN_BUSY`, with no record read
  and the FCB unchanged.
- **The buffer refused** when it overlaps the destination, is odd, lies in OODOS's memory, or lies in an aperture
  window that shows OODOS's card memory. Without the check a program's bad buffer overwrites OODOS.
- **A file to video memory** in pieces, with the frame's copies running: every piece lands where its card address
  says. Dropping the arm for each piece fails it, because the frame handler moves PADDR between pieces.
- **The shorthands:** `DM_LOAD`, `DM_COPY`, `DM_VWRITE`, `DM_VREAD` and `DM_VCOPY` give the same bytes and results
  as before on the existing cases, which stay.
- **RAM to a file and back** compare byte for byte, a partial last record included.

**The ROM** (test_bios_sd, test_bios_diag): the SD boot on revision 3, and Break leaving the controller idle. The
diagnostics' DMA cases are rewritten for revision 3's map.

**Records, re-pinned once:** the 64 KB copy (65,537 cycles), `DM_LOAD`'s 114,761, the frame costs, SD4 and the
handler costs. They are brought to the owner once, plainly, as records.

## Units ##

On `feat/dma-rev3`, one commit each, after the subsystems step and north bridge revision 4's stages 1-2 are merged.

1. **M1. The equates:** `backplane.inc`'s revision 3 map, `DMA_ID_V3 = $83`, IEN and ACTIVE; revision 2's names go.
2. **M2. The emulator:** `dma_controller.h` 0.5.0, revision 3 only; revision 2's SELECT window goes, and with it its
   test cases. test_dma moves to the new map, with the controller cases above. So do any OO-AP DMA tests that have
   landed by then (`test_ooap_dma`, from the OO-AP track's milestone 3, which arms the controller directly): moved
   to the new map, not removed. Channel 7's internal request from the bridge is carried over from north bridge
   revision 4's stage 1.
3. **M3. The ROM BIOS:** sd.s, video.s, apple.s, demo.s and bios.s on revision 3. Their `DMA_ID_V2` checks become
   `DMA_ID_V3`, and an ID of `$82` is no controller, as `$81` is now. The diagnostics' DMA tests (diag.inc, diag21.s,
   diag22.s) are rewritten. The BIOS version is raised. SYSINFO's list of known ID bytes
   (`backplane/oohw/hwname.s`, `known:`, which names `DMA_ID_V2`) takes `DMA_ID_V3`, and SYSINFO's golden outputs
   move with it, so SYSINFO doesn't report revision 3 as an unknown card.
4. **M4. OODOS on revision 3, file by file:**
   - the nine CONTROL saves and restores go: bios.s (`SDION`, `DMAGO`), video.s (`PORTPIECES`, `VBWORK`,
     `DMAWARM`), sound.s (`C2STOP`, `PIECE`) and irq.s (`DEAFEN`);
   - the Disk II's master-enable save stays (disk2.s, common.s), written for a CONTROL with no SELECT;
   - DEAFEN's loop becomes one IEN write, keeping channel 2's bit while the stream runs;
   - FT_OPEN's MIRON programs channel 7 (the bridge's mirror) at its revision 3 address (DMAWARM's loop already
     stops 4-6 only, since OODOS 0.20);
   - MODE's IRQ bit becomes IEN in `PIECE`, `BSTART` and the stream's set-up;
   - the `DMA_ID_V2` checks become `DMA_ID_V3`: cold.s, crt.s, bdos.s, irq.s (DEAFEN's), sound.s, and video.s (five).
     Cold boot takes any other ID as no controller.
5. **M5. WIDE where the cards take it:** channel 3 (`DMAGO`'s CARD `$18`), channel 1 (`$19` for copies) and channel 2
   (`$1A`), set in DMAWARM's table. The piece rule by cycles replaces `DMA_CHUNK`, `PORT_PIECE` and `CHUNK`: 2,048
   cycles for a masked piece, 4,096 for an unmasked one, each with its assert. The records are re-pinned.
6. **M6. The SD card's word port:** the spec's text in design.md (beside "16-bit transfers"), the emulator's
   `SdCard` word hooks, test_sd cases, and channel 0's CARD `$17` in OODOS and the ROM.
7. **M7. The engine and the table:** RAM, file (read) and video rows, and `DM_MOVE`, in block 62. `DM_LOAD`,
   `DM_COPY`, `DM_VWRITE`, `DM_VREAD` and `DM_VCOPY` become shorthands. `PORTPIECES` and `VPIECE` are removed, named.
8. **M8. The sound row:** the `SN_*` loads take a source endpoint and a buffer. `DMALOAD` and sound.s's `SRCOK` are
   removed, named. Their callers are updated (OOLIB's `sid.s` and `mu.s`, PLAYSID, SNDFW, the tests). OOLIB's
   interface version is raised.
9. **M9. Files as destinations:** RAM, video and card sources to a file, through the BDOS's write.
10. **M10. The books:** the Programmer's Guide's entries for functions
    [82](../../docs/oodos-programmers-guide/07-function-reference.md#bdos-82) and
    [83](../../docs/oodos-programmers-guide/07-function-reference.md#bdos-83); the Technical Reference's DMA
    chapter and `registers.json`; `make -C docs check`.
11. **M11. The records:** design.md's revision 2 section becomes revision 3's, the SELECT rule is retired in its
    text, the B4 table's card rows are brought up to date, and this file is removed, as N22 did. **Before it is
    removed,** every link to it is repointed to the design.md section its text moved into: a search of hw/ and docs/
    for `dma-rev3.md` (today hw/roadmap.md, hw/roadmap-memory.md, hw/expansion/ooap-design.md and
    hw/expansion/ooap-emulator-spec.md; north-bridge-rev4.md was removed when its stages 1 and 2 were built). The OO-AP track runs in
    parallel and keeps its links, so nothing may be left pointing at the removed file.
12. **M12. Review round r1**, its C and T findings fixed as their own commits.
13. **M13. The release:** OODOS, the ROM, the cards and the site.

The OO-AP's row (`EP_OOAP`, channel 4, [open question 6](#open-questions), decided; VDATA with WIDE) is not a unit
here. It comes with the OO-AP's software after 1.0, as an addition with its interface version raised. Its emulator
models the word grant in its milestone 3, by module ID, with the tests arming the controller directly.

## Considered and not taken ##

- **A second SELECT for interrupt code:** option B above. It moves the rule rather than retiring it.
- **Card to card in one DMA:** a fly-by transfer serves one card, and no card is a bus master. It would need two
  cards answering in one cycle, or a card that masters the bus: neither is in the new bus's design.
- **A buffer of OODOS's own:** resident memory is the limit (SYSBSS 26 bytes free). The caller lends it.
- **A buffer lent once per program** (an operation to register it): it saves 4 bytes in each block, but holds state
  between calls, and a program that reuses that RAM by mistake corrupts its next load silently.
- **Transfers that run on after the call returns:** every load today is synchronous. An asynchronous engine needs
  completion events and claims on the buffer. The stream already covers the paced case.
- **A stream from a file:** the stream is paced by NEED from the interrupt, and reading a file from the interrupt
  isn't possible (the BDOS isn't re-entrant). The program feeds `SN_BUFFER` from the file, as now.
- **Removing `DM_LOAD`, `DM_VWRITE` and the rest at once:** about thirty sources call them. Kept as shorthands, they
  cost a few bytes each; see open question 3.
- **WIDE on USB and serial:** their data is a byte at a time, and the owner decided they stay bytes.
- **Moving the engine to the card's firmware:** the cards aren't bus masters, so the host programs every DMA.

## Risks ##

- **One engine, one failure point.** A fault in the engine breaks every device's loads. Its tests weigh more, and the
  shorthands' existing cases are kept to catch it.
- **The driver-block calls per piece.** Arming a row in another block costs a window switch a piece, tens of cycles
  against 2,048-8,192 bytes. It is measured in M7, as records.
- **The SD card's word port is new hardware.** The RP2350 card must take mixed byte and word grants at the bus's
  speed. M6 can slip without holding up the rest: channel 0 stays `$07` until it lands.
- **North bridge revision 4's mirror.** The bridge writes the millisecond count into the event area every
  millisecond on channel 7, the controller's lowest priority ([above](#why)). It is granted as any channel is: a
  held block or demand piece on another channel runs to its end (or its BURST limit) first. The piece rule (4,096
  cycles at most, under a millisecond at 7.16 or 8.18 MHz) keeps that wait under one millisecond, so the mirror is
  late by at most a piece and never misses a millisecond. North bridge revision 4's stage 1 tests check it on
  revision 2's controller, and test_dma's channel 7 case on revision 3's.
- **The rows' code in driver blocks** depends on the subsystems step's mechanism being settled first; the order in
  decision 4 covers it.
- **OO-Amp is read-only.** If it calls the `SN_*` loads by their old blocks, it breaks until its owner updates it.
  M8 checks its sources first and names what it finds.

## Open questions ##

**Decided (the owner, 2026-11-27, "recommendations as listed"):** all ten, as recommended. The text above follows
them.

1. **Revision 3's map: a block per channel (A) or a second SELECT (B)?** Decided: **A**, a 16-byte register block
   per channel, with the shared registers in the channels' spare bytes, CONTROL at `$7E` and the ID at `$7F`.
   SELECT is retired.
2. **The call: an operation of function 83 (`DM_MOVE`) or a function of its own (84 is free)?** Decided:
   **`DM_MOVE`, function 83's operation 13.** It is DMA and loading, with 83's rules, and needs no new function to
   freeze.
3. **Keep `DM_LOAD`, `DM_COPY`, `DM_VWRITE`, `DM_VREAD` and `DM_VCOPY` as shorthands, or remove them for `DM_MOVE`?**
   Decided: **keep them**, as thin shorthands into the engine. Their loops go; their meaning is the device call, as
   `SN_TUNE`'s is; and about thirty sources use them.
4. **The buffer: lent on each call (in the block) or registered once per program?** Decided: **lent on each call**.
   It needs no state, and a bad buffer is refused at the call that uses it.
5. **A file as a destination: through the BDOS's random write, or a direct path for whole sectors?** Decided:
   **the BDOS's random write** (as function 34 with a DMA segment), measured. A direct write of whole allocated
   sectors on channel 0 comes only if a measured need arises.
6. **The OO-AP's channel: 4, or 3 shared with the memory copies?** Decided: **channel 4.** Revision 3 has eight
   live channels; 4-6 are free, and 7 is the bridge's mirror. [ooap-design.md](../expansion/ooap-design.md) says the
   same.
7. **Where the engine lives: block 62's resident part, block 61's core, or a driver block of its own?** Decided:
   **block 62's resident part**, with `DMAGO` and `SDION` moved there. (Since the subsystems step, OODOS 0.19,
   `DMAGO` has two copies from one source, `dmago.inc`: block 61's and the media block's `MDMAGO`; the engine in
   block 62 merges them.) It is the one block mapped with both block 60
   (the file side) and whichever driver block is in W2.
8. **Does `DM_INFO` report the framework?** Decided: **no.** OOLIB's interface version reports it; before 1.0
   versions are reported, never checked.
9. **A file to video memory: straight into a borrowed aperture slot, or through the buffer and the port?**
   Decided: **straight**, on channel 0 into a borrowed aperture slot: one cycle a byte, no buffer, and the same slot
   borrowing `DM_VCOPY` already does. If the borrowing meets trouble with the frame handler, M7 falls back to the
   buffer and says so.
10. **The piece rule: 4,096 cycles of CPU held at most, whatever the width?** Decided: **yes, for unmasked pieces;
    masked pieces stay at 2,048 cycles** (review r1, F8), so the vertical blank's worst-case delay doesn't grow.
    WIDE carries twice the bytes a piece.

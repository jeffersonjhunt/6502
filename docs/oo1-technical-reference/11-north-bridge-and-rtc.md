# 11 The north bridge and the clock

The north bridge's registers (module D, `$C680`, revision 4): the windows, VEC, MODE, STATUS, the interrupt
summary, the wait states, the windows' high bits and MAP, the timebase, the window shadow, the random number chip
and the common hole; and the DS3231 real-time clock behind it.

The design record, for the reasons: [hw/design.md, "North bridge
registers"](../../hw/design.md#north-bridge-registers), ["Real-time clock"](../../hw/design.md#real-time-clock).

## The window registers

Status: **emulated**

The north bridge sits on the CPU card. It turns each CPU address into a 24-bit physical one, and each physical
address into a module ID. The bridge isn't a card, so it takes the spare ID `$D` for its own registers,
`$C680–$C6FF`. While the CPU is in that block the bridge puts `$D` on PS0–PS3, so no card answers.

WIN0–WIN3 ([`$C680`–`$C683`](#reg-c680)) map the CPU's four 16 KB windows. VEC ([`$C684`](#reg-c684)) maps
`$C000–$FFFF` while the CPU reads a vector. All five have the same layout: bit 7 ROM, bit 6 RO, bits 5–0 the
block. [Chapter 2](02-memory-and-banking.md#the-four-windows) says how they make the memory map, and
[chapter 4](04-interrupts.md#vec-and-the-vectors) how VEC is used.

A window register takes effect on the next bus cycle. The BIOS relies on that. It copies itself into RAM block 63
and points W3 at the copy, and the next fetch comes from the copy, at the same address
([chapter 3](03-boot.md#reset-and-the-flash)).

## The high window registers and MAP

Status: **proposed**

Emulated as step B7. Six registers widen the windows to the 24-bit bus and choose what bank 8 is.

- **WIN0H–WIN3H** ([`$C6A0`–`$C6A3`](#reg-c6a0)) give A20–A23 for their window's block while its ROM bit is clear,
  so the block is ten bits, WIN*n*H:BLOCK, any 16 KB of the 16 MB. **VECH** ([`$C6A4`](#reg-c6a4)) does the same
  for VEC on a vector pull. With the ROM bit set the flash is chosen and the high register is ignored. All five
  reset to 0, which is the 1 MB the windows had before.
- **MAP** ([`$C6A5`](#reg-c6a5)) holds AP8 in bit 0. While AP8 is set, as it is from every reset, the CPU card sends
  every memory cycle for bank 8 (`$80000–$8FFFF`: a window with ROM clear, WIN*n*H 0 and BLOCK 32–35, and the DMA
  controller's memory side) to the video card's aperture at `$E00000–$E0FFFF`, so software that knows the aperture
  only in bank 8 still finds it there. With AP8 clear, bank 8 is the RAM card's
  ([chapter 2](02-memory-and-banking.md#revision-2-bank-8-the-aperture)). The bridge reads AP8 on every cycle.
- **Who writes them.** The BIOS's boot and Break set WIN0H–WIN3H and VECH to
  0 and write MAP whole: 1 when a revision 2 video card is fitted (`VIDEO_ID` `$92`), else 0, so a machine with no
  such card has bank 8 as RAM ([chapter 3](03-boot.md)). OODOS does the same at its warm boot, keeps AP8 set, and
  clears it only for a program that asks (function 83's `DM_BANK8`). Under OODOS, among programs only OOLIB gives
  a window a high register other than 0: WIN1H `$0E`, for slot 1 at `$E04000`. OODOS itself reaches the aperture
  at `$E00000` inside the BDOS: its console maps W1 with WIN1H `$0E` for each character and puts WIN1H back to 0
  before it returns, and `DM_VCOPY`'s DMA borrows slots 2 and 3 at `$E08000` and `$E0C000`.
- **The Console card and the bus spy** see the true map: driving the bus themselves, they find bank 8 the RAM
  card's whatever AP8 holds ([chapter 12](12-front-panel.md)).

## MODE, STATUS and ID

Status: **emulated**

- **MODE** ([`$C685`](#reg-c685)) has one working bit, APPLE. Writing 1 to it enters Apple II mode: the bridge
  switches to the IIe's memory map and clock and pulses /RESET. A /RESET pulse leaves APPLE set; only a hard reset
  clears it. While it is set, the bridge's registers are hidden behind the IIe's I/O
  ([chapter 13](13-apple-ii-mode.md)).
- **STATUS** ([`$C686`](#reg-c686)) says how the machine started: from RAM (/BOOTSEL) or not, and whether the last
  hard reset was the power-on one. Its top four bits are the bridge's revision.
- **WAIT0–WAIT3** ([`$C68A`–`$C68D`](#reg-c68a)) are read/write storage, reserved for a turbo mode: since B2
  (*proposed*) they slow nothing. A slow card asks for wait states by /WAIT, which the bridge turns into RDY for the
  CPU ([chapter 5](05-dma.md#the-controller)). The ROM's diagnostics keep their options in WAIT3.
- **ID** ([`$C6FF`](#reg-c6ff)) reads `$D4`: module D, revision 4, the bridge with
  [the high window registers and MAP](#the-high-window-registers-and-map), [the timebase](#the-timebase) and its
  millisecond mirror and tick hook divider, [the random number chip](#the-random-number-chip) and
  [the common hole](#the-common-hole) and [the window shadow](#the-window-shadow) (*proposed*, emulated). Revision
  4 replaced revision 3 (`$D3`), which no build supports any more. Every block with registers has its ID byte at `+$7F` ([chapter 1](01-overview.md#slots-and-module-ids)).

### Turbo

Status: **proposed**

MODE's bit 1, TURBO, is reserved for running the CPU at ÷1, 14.32 MHz, which the design keeps only as a possible
later mode ([hw/design.md, "CPU and clocks"](../../hw/design.md#cpu-and-clocks)). The emulator keeps the bit as
written and does nothing with it.

## The interrupt summary

Status: **emulated**

IRQL ([`$C688`](#reg-c688)) and IRQH ([`$C689`](#reg-c689)) give one bit to each module ID: IRQL to IDs 0–7, IRQH
to IDs 8–F. A bit reads 0 while the card with that ID is pulling /IRQ. Reading either byte is the /IACK poll: the
bridge drives nothing, and each card that is interrupting pulls its own data line low, line ID mod 8 of D0–D7.
[Chapter 4](04-interrupts.md) says which card has which bit, and how a handler uses them.

## The real-time clock

Status: **emulated**

A DS3231 on the CPU card keeps the time, with a CR2032 cell to keep it running with the power off. The bridge owns
it and talks I²C to it, so software never does. Software sees the time in seven registers, a control register, and
a window onto the chip's other registers.

### What the bridge does by itself

Status: **emulated**

- **At power-on**, while /RESET is still held, it sets the DS3231's square wave to 1 Hz and reads the time. The
  first instruction finds SEC–YEAR valid and BUSY clear.
- **Once a second**, on each falling edge of the square wave, it reads the seven time registers and the chip's
  status into SEC–YEAR, LOST and ALARM, and sets TICK. TICK is a flag to poll: it never interrupts, and IRQH's
  bit 5 is [the tick](#the-timebase)'s.
- **One transaction at a time.** BUSY is set from the request until the transaction ends, and its effect lands at
  the end. A transaction takes its bits' time at 400 kHz: 9 bits a byte, and one for each START, repeated START and
  STOP.

  | Transaction | Bits | At 8.18 MHz |
  |---|---|---|
  | the second's read: the time, then the status | 132 | 330 µs, 2,700 cycles |
  | SET: the time, then the status, written | 112 | 280 µs |
  | an RTCDATA read | 39 | 98 µs |
  | an RTCDATA write and its read-back | 68 | 170 µs |

  A square-wave edge that comes while the last second's read is still waiting is missed.

### Reading the time

Status: **emulated**

Read SEC ([`$C690`](#reg-c690)) first, then MIN to YEAR. Reading SEC copies all seven into a latch, and MIN to YEAR
read the latch, so the seven always belong to the same second. The values are the DS3231's own:

- BCD;
- the hour in 24-hour form, unless software has set the chip to 12-hour;
- the day of the week 1–7, with 1 for Sunday;
- the century in bit 7 of MONTH: set means 21xx.

The bridge holds 2000–2199.

### Setting the time

Status: **emulated**

Write SEC to YEAR, then write RTCCTL with SET (bit 1) set. Writes to SEC–YEAR go to a
holding copy, which SET sends; until then the registers still read the running time. BUSY is set from the SET write
until the send is done, and then SEC–YEAR read what was sent. The send restarts the chip's second and clears its
oscillator-stopped flag, so LOST goes off. A second's read, with TICK, follows soon after.

Don't read-modify-write RTCCTL. A TICK that reads 1 and is written back clears TICK. SET reads 0, so writing back
what was read can't send again.

### The chip's other registers

Status: **emulated**

RTCREG ([`$C697`](#reg-c697)) and RTCDATA ([`$C698`](#reg-c698)) reach the DS3231's registers `$00–$12` one at a
time: the alarms, the control and status registers, the aging offset and the temperature. Writing RTCREG reads that
register into RTCDATA. Writing RTCDATA writes the register and reads it back. Either way, wait for BUSY to clear
before reading RTCDATA. There is no auto-increment.

- **The control register** (`$0E`) is written with INTCN and both RS bits cleared, because the square wave belongs
  to the bridge.
- **Alarms** can't use the chip's interrupt pin, because that pin is the square wave's. The bridge reads the status
  register each second, and ALARM in RTCCTL shows its A1F or A2F. Software clears the flag through RTCDATA, and
  ALARM follows when that write ends, as BUSY clears.

### The emulated chip

Status: **emulated**

The emulator counts the DS3231's time in emulated cycles. The chip takes the host's local time once, when the
emulator starts, and keeps it from then on:

- The chip is on its battery through a power cycle: the WebUI's session keeps the same chip when the machine is
  switched off and on, and its time runs on. The battery never runs flat.
- The oscillator-stopped flag starts clear. With the control register's EOSC set, a power-off stops the oscillator
  and sets the flag, so LOST is on at the next power-on, as on the real chip.
- The leap-year rule is the chip's, every fourth year, so 2100 has a 29 February.
- The temperature is always 25.00 °C. The aging register is kept but changes nothing.
- The chip starts in 24-hour form.
- The chip's 250 ms start-up after power-on isn't modelled: it answers at once.
- In Apple II mode the transactions are timed at the Apple clock.
- The WebUI steps the count back into line with the host's clock, by whole seconds, once it is 2 s out.

## The timebase

Status: **proposed** (north bridge revision 4, `$D4`: the tick and counter since revision 3, the mirror and divider new in 4; emulated)

The bridge gives the machine its 1 kHz tick and a millisecond counter of its own, from OSC, the 14.31818 MHz
oscillator ([chapter 1](01-overview.md#clocks)), so the time base needs no card and no software counting. Revision 4 adds a divider, so the tick
interrupts only when software has work for it, and a mirror, which writes the counter into memory each tick by DMA.

- **The tick.** The k-th tick comes at 157,500 k / 11 oscillator clocks (rounded down) after the counter starts: a
  millisecond exactly over every 11, 8,181 native cycles or 8,182 (90,000 in 11 ms).
- **The divider** ([TBDIVL and TBDIVH](#reg-c6b0), revision 4). A down-counter on the tick: every n-th tick sets
  [TBCTL](#reg-c6a8)'s MSF, and with n = 0 none does. With MSIE set, MSF interrupts on [IRQH](#reg-c689) bit 5 (ID
  D). An MSF that comes while MSF is still set sets OVR too, so one interrupt can stand for several. Writing 1 to
  MSF or OVR clears it. A TBDIVL write is held until the TBDIVH write, which loads n and starts the count afresh;
  any reset puts n to 1, an MSF at every tick.
- **The mirror** ([MIRCTL](#reg-c6af), revision 4). With MIRE set each tick raises a request to DMA channel 7 on a
  line of its own inside the CPU card (no /DREQ, no poll): with channel 7 programmed to memory, block mode, COUNT 4
  and CARD `$0D`, the controller takes it below channels 0–6 and the bridge gives MS0–MS3 fly-by, from a latch of
  its own taken at the first byte (never MS0's), four bytes in five cycles. A request still waiting when the next
  tick comes sets MLATE, and the one write then has the latest count. The channel is the DMA controller's: with its
  master enable off (the Disk II driver's writes) the request waits.
- **The counter.** [MS0–MS3](#reg-c6a9) count the ticks, 32 bits, from 0 at a hard reset (a /RESET pulse leaves
  them running). Reading MS0 latches MS1–MS3 and [TBSUB](#reg-c6ad), the native cycles into the millisecond, so
  MS0 first and the rest after give one moment. A handler's read of MS0 takes a new latch: outside a handler, read
  all four with interrupts off.
- **The time to the millisecond.** [MSSL and MSSH](#reg-c69c) count 0–999 from each of the DS3231's seconds, and
  reading SEC latches them with MIN–YEAR, so SEC–YEAR and MSS are one moment's time. TBCTL's SYNC says MSS is in
  step with the chip: it is set by a second's read and clears when no edge has come for 1.1 s.
- **Reads with side effects:** MS0 and SEC latch. Read each with a load (`LDA`, `LDX`, `LDY`), never a
  read-modify-write or a 16-bit read, which can read twice.
- **Resets:** any reset clears MSF, OVR and MSIE, so no tick interrupts until software turns MSIE on, puts TBDIV
  to 1 and MIRCTL to 0. In Apple II mode the registers are hidden, the counter runs on and there is no mirror
  request. The BIOS's Break writes `$C0` to TBCTL (both flags cleared, MSIE off), MIRCTL `$40` (the mirror off,
  MLATE cleared) and TBDIV 1, since BIOS 0.23.
- **Under OODOS** the timebase is OODOS's (AGENTS.md): its millisecond counter is the bridge's, and so is an open
  event area's copy of it, which the mirror writes (OODOS programs channel 7 at each `FT_OPEN`). The divider is the
  tick hook's period, so MSF is the hook due; with a layout-2 area open it is 1, OODOS's 1 kHz software tick for
  the joysticks; with neither, 0, and the bridge doesn't interrupt at all. Its acknowledge is `$A0` (MSF, MSIE
  kept). A program reads the clocks through function 80
  ([the Programmer's Guide, chapter 8](../oodos-programmers-guide/08-game-services.md#the-clocks)).

## The window shadow

Status: **proposed** (north bridge revision 4, `$D4`; emulated)

An interrupt handler that keeps its state in one RAM block has to put that block in W0 first, and put the
interrupted code's W0 (and WIN1H) back at the end. Revision 4 does that switch in hardware.

- **The entry.** With [SHCTL](#reg-c6b2)'s SHE set, the CPU's fetch of `$FFFE` while VPB is low, the vector of an
  IRQ or a BRK, saves W0 in [SHW0](#reg-c6b4) and WIN1H in [SHW1H](#reg-c6b5), and puts [SHBLK](#reg-c6b3) in W0
  and 0 in WIN1H. The vector bytes come through VEC as always. SHCTL's BRK bit catches B from the P the entry
  pushed (the CPU's last write before the fetch; a bus master's cycles never count), so a handler tells a BRK from
  an IRQ without reading the interrupted stack.
- **The exit.** A write to [SHEXIT](#reg-c6b6) puts W0 and WIN1H back from SHW0 and SHW1H. A handler writes it just
  before its `RTI`, which then pops the interrupted code's stack page.
- **One level.** The fetches of `$FFFA` (NMI), `$FFFC` and `$FFFF` never act, so an NMI inside a handler leaves the
  saved values alone; but a second IRQ or BRK entry overwrites them. A handler that runs with interrupts on keeps
  SHW0 and SHW1H itself and writes them back before its exit.
- **Resets:** every reset, the /RESET pulse included, puts SHCTL, SHBLK, SHW0 and SHW1H to 0. In Apple II mode a
  fetch does nothing. The BIOS's Break writes SHCTL 0 (since BIOS 0.23).
- **Under OODOS** the shadow is OODOS's (AGENTS.md): SHBLK is its system block (31) and SHE is set at cold boot
  and by every warm boot, so its dispatcher starts on its own block and ends with one SHEXIT write
  ([chapter 4](04-interrupts.md#under-oodos)).

## The random number chip

Status: **proposed** (north bridge revision 4, `$D4`, as since revision 3; emulated)

An ATECC608B on the bridge's I²C bus gives random bytes. The bridge drives it: at power-on, while /RESET is held, it
checks that the chip answers and that its configuration is locked, and fills a pool of 32 bytes; whenever the pool
is emptied it draws the next 32 (about 26 ms), trying three times before it reports a fault.

- [RNGST](#reg-c699): READY (the pool holds a byte), CHIP (a chip answered at power-on), LOCKED (its configuration
  is locked: an unlocked part gives a fixed pattern, so it is no source), FAULT (a draw failed three times), BUSY
  (a draw under way). Writing DRAW clears FAULT and starts a fresh draw.
- [RNGCNT](#reg-c69a) is the bytes left; a read of [RNGDATA](#reg-c69b) takes the next, `$00` when the pool is
  empty. Read RNGDATA with a load only.
- **Under OODOS** the registers are OODOS's: a program asks
  [function 78](../oodos-programmers-guide/07-function-reference.md#bdos-78).
- **The emulated chip** gives a fixed stream by default, the same bytes every run, for tests; the apps take the
  host's random device. The machine file's `rng_chip=locked|unlocked|none` sets what the bridge finds
  ([chapter 14](14-emulator-notes.md)).

## The common hole

Status: **proposed** (north bridge revision 4, `$D4`, as since revision 3; emulated)

[HOLE](#reg-c6a6) maps CPU `$F800–$FFFF` to one RAM block's top 2 KB whatever W3 holds, so common memory has one
copy that every block W3 maps shows.

- With EN set, every native CPU cycle to `$F800–$FFFF` goes to RAM at BLOCK × `$4000` + `$3800` + (the address AND
  `$07FF`), ahead of VEC and W3: W3's ROM bit, RO bit and WIN3H don't reach it, and a vector pull reads the hole
  whatever VEC holds. HOLE's RO drops writes. `$C800–$F7FF` is still W3's; the I/O hole is decoded first.
- HOLE is `$00` at every reset, so the ROM and its vectors are never behind it. DMA and the Console card use
  physical addresses and reach the same RAM at the block's `$3800–$3FFF`. Apple II mode's map ignores it.
- **The ROM never runs with the hole on:** an ordinary `JMP ($FFFA)` would read the hole's bytes, not the ROM's.
  OODOS writes `$BE` (EN, block 62, where its common memory is) at its cold boot and 0 on every way it hands
  the machine to the ROM (Break, Apple II mode, the diagnostics).
- The ROM's diagnostics test it as NB12 ([chapter 15](15-diagnostics.md)).

## Registers

Status: **emulated**

<a id="reg-c680"></a>
### $C680 NB_WIN0: window 0, CPU $0000–$3FFF

#### Equates

`NB`, `NB_WIN0`

#### Module

D, the north bridge

#### Access

R/W. The new mapping applies from the next bus cycle.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | ROM | 1: the flash. Blocks 0–31 are ROM A, 32–63 ROM B, the game cartridge, each reached by its address, with no module ID ([chapter 2](02-memory-and-banking.md#the-24-bit-bus)). 0: RAM |
| 6 | RO | 1: writes through this window are ignored |
| 5–0 | BLOCK | the 16 KB block: physical A14–A19 for RAM, or the 16 KB offset into the flash. With ROM clear, A20–A23 come from [WIN0H](#reg-c6a0) (*proposed*, B7) |

The CPU's A0–A13 pass through, so CPU `$0000–$3FFF` is physical `WIN0H × $100000 + BLOCK × $4000` on.

#### Reset

`$00`: RAM block 0.

#### Status

**emulated**

#### Notes

`NB_ROM` (`$80`) and `NB_RO` (`$40`) are the two flag bits. See
[chapter 2](02-memory-and-banking.md#the-four-windows).

<a id="reg-c681"></a>
### $C681 NB_WIN1: window 1, CPU $4000–$7FFF

#### Equates

`NB_WIN1`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0](#reg-c680).

#### Bits

As [WIN0](#reg-c680): bit 7 ROM, bit 6 RO, bits 5–0 the block, for CPU `$4000–$7FFF`.

#### Reset

`$01`: RAM block 1.

#### Status

**emulated**

<a id="reg-c682"></a>
### $C682 NB_WIN2: window 2, CPU $8000–$BFFF

#### Equates

`NB_WIN2`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0](#reg-c680).

#### Bits

As [WIN0](#reg-c680): bit 7 ROM, bit 6 RO, bits 5–0 the block, for CPU `$8000–$BFFF`.

#### Reset

`$02`: RAM block 2.

#### Status

**emulated**

#### Notes

The BIOS borrows W2 to copy itself into RAM block 63 at boot, then sets it to block 2. VINIT, setting up the text
screen, borrows W1 for the font (ROM A block 30), which it writes to the video card's port. VPUTC borrows W2 for each
character that ECHO puts on the screen, on the card's aperture slot 0 (*proposed*:
[chapter 6](06-video.md#the-bioss-text-screen)), with WIN2H `$0E` and block 0, `$E00000`. Both put back whatever
the windows held before, WIN2H included.

<a id="reg-c683"></a>
### $C683 NB_WIN3: window 3, CPU $C000–$FFFF

#### Equates

`NB_WIN3`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0](#reg-c680).

#### Bits

As [WIN0](#reg-c680): bit 7 ROM, bit 6 RO, bits 5–0 the block. The I/O hole covers `$C000–$C7FF`, so the CPU
reaches the block through W3 at `$C800–$FFFF` only.

#### Reset

`$DF`: ROM A block 31, read-only, the top 16 KB of the flash. With /BOOTSEL held at reset, `$3F`: RAM block 63.

#### Status

**emulated**

#### Notes

The BIOS leaves W3 at `$7F`, RAM block 63, read-only, which holds its own copy. While the CPU reads a vector, VEC
([`$C684`](#reg-c684)) is used instead of W3.

<a id="reg-c684"></a>
### $C684 NB_VEC: the vectors' window

#### Equates

`NB_VEC`

#### Module

D, the north bridge

#### Access

R/W.

#### Bits

As [WIN0](#reg-c680): bit 7 ROM, bit 6 RO, bits 5–0 the block. It maps CPU `$C000–$FFFF` in place of W3 while
the CPU's VPB is low, that is, while it reads the NMI, reset or IRQ vector.

#### Reset

The same as WIN3's: `$DF`, or `$3F` with /BOOTSEL.

#### Status

**emulated**

#### Notes

Only the vector's two bytes come through VEC. The handler is fetched through W3. The BIOS sets VEC to `$7F`, the
same as W3. Ignored in Apple II mode. See [chapter 4](04-interrupts.md#vec-and-the-vectors). A20–A23 of a vector pull come from [VECH](#reg-c6a4), not WIN3H, while VEC's ROM bit is
clear; the BIOS and OODOS keep it 0.

<a id="reg-c685"></a>
### $C685 NB_MODE: the machine's mode

#### Equates

`NB_MODE`

#### Module

D, the north bridge

#### Access

R/W. Writing APPLE as 1 pulses /RESET into Apple II mode.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–2 | | 0 |
| 1 | TURBO | kept as written; does nothing (proposed: ÷1) |
| 0 | APPLE | write 1: enter Apple II mode. Writing 0 doesn't clear it |

#### Reset

`$00` at a hard reset. A /RESET pulse keeps APPLE.

#### Status

**emulated**

#### Notes

`NB_MODE_APPLE` (`$01`) is the bit. hw/design.md has MODE write-only; the emulator reads it back, though in Apple
II mode the register is hidden. The BIOS's `$C806` sets up the IIe's memory first
([chapter 13](13-apple-ii-mode.md#entering-apple-ii-mode)). Without that set-up, the CPU starts from whatever bank E
holds as the IIe's ROM.

<a id="reg-c686"></a>
### $C686 NB_STATUS: how the machine started

#### Equates

`NB_STATUS`

#### Module

D, the north bridge

#### Access

R. Writes are ignored.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–4 | REV | the bridge's revision: 4 (*proposed*), as NB_ID's low digit |
| 3–2 | | 0 |
| 1 | POWER_ON | 1: the last hard reset was the power-on one |
| 0 | BOOTSEL | 1: /BOOTSEL was held, so the machine booted from RAM |

#### Reset

`$42` after power-on, `$40` after a later hard reset. Bit 0 is also set
with /BOOTSEL.

#### Status

**emulated**

#### Notes

`NB_STATUS_BOOTSEL` (`$01`) is bit 0. The BIOS's `$C800` reads it: with /BOOTSEL there is no flash image to go back
to, so it starts the RAM copy afresh instead.

<a id="reg-c687"></a>
### $C687 NB_RTCCTL: the real-time clock's control

#### Equates

`NB_RTCCTL`

#### Module

D, the north bridge

#### Access

R/W. Writing TICK as 1 clears it, and writing SET as 1 sends SEC–YEAR to the chip.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | TICK | 1: a second's read has happened. Write 1 to clear |
| 6 | | 0 |
| 5 | ALARM | 1: the chip's status had A1F or A2F set when the bridge last read it (read-only) |
| 4–3 | | 0 |
| 2 | LOST | 1: the chip's oscillator stopped (OSF), so the time is invalid until set (read-only) |
| 1 | SET | write 1: send the holding copy of SEC–YEAR. A strobe: reads 0 |
| 0 | BUSY | 1: the bridge is talking to the chip (read-only) |

#### Reset

Any reset clears TICK. ALARM and LOST follow the chip's status. After power-on BUSY is 0.

#### Status

**emulated**

#### Notes

backplane.inc has the bits: `NB_RTC_TICK`, `NB_RTC_ALARM`, `NB_RTC_LOST`, `NB_RTC_SET` and
`NB_RTC_BUSY`. Write the bits you mean, not what you read ([above](#setting-the-time)). TICK comes every second,
alarm or not; an alarm shows only as ALARM. The BIOS's Break writes `$80`, which clears TICK.

<a id="reg-c688"></a>
### $C688 NB_IRQL: the interrupt poll, IDs 0–7

#### Equates

`NB_IRQL`

#### Module

D, the north bridge

#### Access

R. Reading brings every card up to date first, so the poll is as of this cycle.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | ID 7 | 0: the mass storage card (the SD card) is interrupting |
| 6 | ID 6 | 0: the serial card (a UART, the LPT or the VIA: its INTSTAT says) is interrupting |
| 5–0 | IDs 5–0 | free (no card: memory answers by its address, [chapter 2](02-memory-and-banking.md#the-24-bit-bus)); read 1 |

#### Reset

`$FF` while nothing interrupts.

#### Status

**emulated**

#### Notes

0 means interrupting: the data lines' pull-ups leave every other bit 1. See
[chapter 4](04-interrupts.md#finding-the-source-irql-and-irqh).

<a id="reg-c689"></a>
### $C689 NB_IRQH: the interrupt poll, IDs 8–F

#### Equates

`NB_IRQH`

#### Module

D, the north bridge

#### Access

R, as [IRQL](#reg-c688).

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | ID F | no module: reads 1 |
| 6 | ID E | 0: the console card |
| 5 | ID D | 0: the bridge's own: the tick (TBCTL's MSF, with MSIE) |
| 4 | ID C | the Disk II has no interrupt: reads 1 |
| 3 | ID B | 0: the USB card |
| 2 | ID A | 0: the sound card |
| 1 | ID 9 | 0: the video card |
| 0 | ID 8 | 0: the DMA controller: a channel's terminal count, with its MODE's IRQ |

#### Reset

`$FF` while nothing interrupts.

#### Status

**emulated**

<a id="reg-c68a"></a>
### $C68A NB_WAIT0: reserved for a turbo, IDs 0–3

#### Equates

`NB_WAIT0`

#### Module

D, the north bridge

#### Access

R/W.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–6 | ID 3 | reserved |
| 5–4 | ID 2 | reserved |
| 3–2 | ID 1 | reserved |
| 1–0 | ID 0 | reserved |

Each pair is 0–3, kept for a turbo mode's wait states for that module ID. Since B2 (*proposed*) they are storage
only: a write is kept and read back, and slows nothing. Until B1 IDs 0–3 were RAM A–D; on the new bus memory answers
by address and has no ID ([chapter 2](02-memory-and-banking.md#the-24-bit-bus)), so these four IDs have no card.

#### Reset

`$00`.

#### Status

**emulated**

#### Notes

Before B2 the emulator applied these wait states to the CPU's accesses and the DMA controller's alike, whatever the
clock. Since B2 every wait state comes from a card's /WAIT (in the emulator, a mapping's `wait=`:
[chapter 14](14-emulator-notes.md#backplanemachine)), seen by the CPU and stretching a DMA grant, and WAIT0–3 slow
nothing; hw/design.md keeps them for a turbo mode. Neither the BIOS nor OODOS sets them for wait states. The ROM's
diagnostics keep their options and a stage 1 failure in [WAIT3](#reg-c68d), and stage 7's NB7 writes all four and
reads them back ([chapter 15](15-diagnostics.md)); every /RESET clears them.

<a id="reg-c68b"></a>
### $C68B NB_WAIT1: reserved for a turbo, IDs 4–7

#### Equates

`NB_WAIT1`

#### Module

D, the north bridge

#### Access

R/W, as [WAIT0](#reg-c68a).

#### Bits

Bits 1–0 ID 4, 3–2 ID 5 (both without a card since B1), 5–4 ID 6 (serial), 7–6 ID 7 (storage). Storage only since
B2, as [WAIT0](#reg-c68a).

#### Reset

`$00`.

#### Status

**emulated**

<a id="reg-c68c"></a>
### $C68C NB_WAIT2: reserved for a turbo, IDs 8–B

#### Equates

`NB_WAIT2`

#### Module

D, the north bridge

#### Access

R/W, as [WAIT0](#reg-c68a).

#### Bits

Bits 1–0 ID 8 (DMA), 3–2 ID 9 (video), 5–4 ID A (sound), 7–6 ID B (USB). Storage only since B2, as
[WAIT0](#reg-c68a).

#### Reset

`$00`.

#### Status

**emulated**

<a id="reg-c68d"></a>
### $C68D NB_WAIT3: reserved for a turbo, IDs C–F

#### Equates

`NB_WAIT3`

#### Module

D, the north bridge

#### Access

R/W, as [WAIT0](#reg-c68a).

#### Bits

Bits 1–0 ID C (Disk II), 3–2 ID D (the bridge's own registers), 5–4 ID E (console), 7–6 ID F (no module). Storage
only since B2, as [WAIT0](#reg-c68a): the ROM's diagnostics keep their options here
([chapter 15](15-diagnostics.md)).

#### Reset

`$00`.

#### Status

**emulated**

<a id="reg-c690"></a>
### $C690 NB_SEC: the seconds

#### Equates

`NB_SEC`

#### Module

D, the north bridge

#### Access

R/W. Reading it latches MIN to YEAR. A write goes to the holding copy that SET sends; reads still give the time.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | | 0 |
| 6–4 | TENS | 0–5 |
| 3–0 | UNITS | 0–9 |

#### Reset

The time, as the bridge read it at power-on or at the last second.

#### Status

**emulated**

#### Notes

SEC itself reads the time as the bridge last read it from the chip; only MIN to YEAR read the latch. See
[Reading the time](#reading-the-time).

<a id="reg-c691"></a>
### $C691 NB_MIN: the minutes

#### Equates

`NB_MIN`

#### Module

D, the north bridge

#### Access

R/W. Reads give the latch that SEC's read made; a write goes to the holding copy.

#### Bits

As [SEC](#reg-c690): bits 6–4 the tens (0–5), bits 3–0 the units, BCD.

#### Reset

The time.

#### Status

**emulated**

<a id="reg-c692"></a>
### $C692 NB_HOUR: the hour

#### Equates

`NB_HOUR`

#### Module

D, the north bridge

#### Access

R/W, as [MIN](#reg-c691).

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | | 0 |
| 6 | 12H | 0: 24-hour; 1: 12-hour |
| 5 | PM / 20 | 12-hour: 1 for PM. 24-hour: the hour's tens are 2 |
| 4 | 10 | the hour's tens are 1 |
| 3–0 | UNITS | 0–9, BCD |

#### Reset

The time.

#### Status

**emulated**

<a id="reg-c693"></a>
### $C693 NB_DAY: the day of the week

#### Equates

`NB_DAY`

#### Module

D, the north bridge

#### Access

R/W, as [MIN](#reg-c691).

#### Bits

All: 1–7, with 1 for Sunday.

#### Reset

The time.

#### Status

**emulated**

#### Notes

The chip counts the day on with the date and doesn't check it against the date. OODOS works the day out from the
date when it sets the time, so the two agree.

<a id="reg-c694"></a>
### $C694 NB_DATE: the day of the month

#### Equates

`NB_DATE`

#### Module

D, the north bridge

#### Access

R/W, as [MIN](#reg-c691).

#### Bits

Bits 5–4 the tens (0–3), bits 3–0 the units, BCD: 1–31.

#### Reset

The time.

#### Status

**emulated**

<a id="reg-c695"></a>
### $C695 NB_MONTH: the month and the century

#### Equates

`NB_MONTH`

#### Module

D, the north bridge

#### Access

R/W, as [MIN](#reg-c691).

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | CENTURY | 0: 20xx; 1: 21xx |
| 6–5 | | 0 |
| 4 | 10 | the month's tens: 1 |
| 3–0 | UNITS | 0–9, BCD: months 1–12 |

#### Reset

The time.

#### Status

**emulated**

<a id="reg-c696"></a>
### $C696 NB_YEAR: the year in the century

#### Equates

`NB_YEAR`

#### Module

D, the north bridge

#### Access

R/W, as [MIN](#reg-c691).

#### Bits

Bits 7–4 the tens, bits 3–0 the units, BCD: 00–99. With MONTH's CENTURY, 2000–2199.

#### Reset

The time.

#### Status

**emulated**

<a id="reg-c697"></a>
### $C697 NB_RTCREG: a DS3231 register's number

#### Equates

`NB_RTCREG`

#### Module

D, the north bridge

#### Access

R/W. Writing it starts a read of that register into RTCDATA, with BUSY set until it is done. Reads give the number
written.

#### Bits

All: the DS3231 register, `$00–$12`. A register past `$12` reads `$FF`.

#### Reset

`$00`.

#### Status

**emulated**

<a id="reg-c698"></a>
### $C698 NB_RTCDATA: a DS3231 register's value

#### Equates

`NB_RTCDATA`

#### Module

D, the north bridge

#### Access

R/W. Reading gives the value the last transaction read. Writing writes RTCREG's register and reads it back, with
BUSY set until it is done.

#### Bits

All: the register's value, as the DS3231 has it. A write to the control register (`$0E`) has INTCN, RS2 and RS1
cleared on the way.

#### Reset

`$00` at power-on. A later reset leaves it as the last read gave it.

#### Status

**emulated**

#### Notes

Wait for BUSY ([RTCCTL](#reg-c687) bit 0) to clear before reading. A write to the status register (`$0F`) updates
LOST and ALARM when it ends.

<a id="reg-c699"></a>
### $C699 NB_RNGST: the random source's state

#### Equates

`NB_RNGST`

#### Module

D, the north bridge

#### Access

R/W. Only bit 0 can be written, so a read-modify-write is harmless.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | READY | read: the pool holds at least one byte |
| 6 | CHIP | read: an ATECC608B answered at power-on |
| 5 | LOCKED | read: the chip's configuration zone is locked, so the bridge draws from it |
| 4 | FAULT | read: the last draw failed all three tries |
| 3–1 | | 0 |
| 0 | BUSY / DRAW | read: a draw is under way. Write 1 (DRAW): clear FAULT and, unless a draw is under way, empty the pool and draw 32 fresh bytes. Writing 0 does nothing |

#### Reset

READY, CHIP and LOCKED as the power-on set-up found them; FAULT and BUSY 0. A reset that isn't the power-on one
keeps the pool.

#### Status

**proposed**

#### Notes

The bridge fills a pool of 32 bytes from the chip by itself and refills it when the last byte is taken. It never
interrupts; software polls READY. After a FAULT it doesn't draw again until DRAW is written. Under OODOS the
registers are OODOS's: a program asks function 78. The bits' equates are `NB_RNG_READY`, `NB_RNG_CHIP`,
`NB_RNG_LOCKED`, `NB_RNG_FAULT`, `NB_RNG_BUSY` and `NB_RNG_DRAW`.

<a id="reg-c69a"></a>
### $C69A NB_RNGCNT: the bytes in the pool

#### Equates

`NB_RNGCNT`

#### Module

D, the north bridge

#### Access

R.

#### Bits

All: how many bytes the pool holds, 0–32.

#### Reset

32 on a board with a locked chip, after the power-on draw; else 0.

#### Status

**proposed**

<a id="reg-c69b"></a>
### $C69B NB_RNGDATA: the pool's next byte

#### Equates

`NB_RNGDATA`

#### Module

D, the north bridge

#### Access

R. **A read takes the byte from the pool.**

#### Bits

All: the next random byte. With the pool empty it reads `$00` and takes nothing, so test READY in
[RNGST](#reg-c699) first.

#### Reset

The pool's first byte.

#### Status

**proposed**

#### Notes

Read it with a load (LDA, LDX or LDY), never a read-modify-write instruction or a 16-bit read, either of which can
read it twice. Taking the last byte starts a refill. A debugger's look doesn't take a byte.

<a id="reg-c69c"></a>
### $C69C NB_MSSL: milliseconds into the second, low byte

#### Equates

`NB_MSSL`

#### Module

D, the north bridge

#### Access

R, from the latch that reading [SEC](#reg-c690) takes.

#### Bits

All: bits 7–0 of MSS, the milliseconds into the DS3231's current second, 0–999, binary.

#### Reset

Counting from the power-on read of the time until the first square-wave edge, then from each edge.

#### Status

**proposed**

#### Notes

Read SEC first, then MIN to YEAR, then MSSL and MSSH: all from one moment. MSS holds at 999 if a second runs long,
and starts again at each of the chip's seconds, so software never corrects it. SYNC in [TBCTL](#reg-c6a8) says
whether it is in step with the chip.

<a id="reg-c69d"></a>
### $C69D NB_MSSH: milliseconds into the second, high byte

#### Equates

`NB_MSSH`

#### Module

D, the north bridge

#### Access

R, from SEC's latch, as [MSSL](#reg-c69c).

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–2 | | 0 |
| 1–0 | | bits 9–8 of MSS |

#### Reset

As [MSSL](#reg-c69c).

#### Status

**proposed**

<a id="reg-c6a0"></a>
### $C6A0 NB_WIN0H: window 0's A20–A23

#### Equates

`NB_WIN0H`

#### Module

D, the north bridge

#### Access

R/W. The new mapping applies from the next bus cycle.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–4 | | 0 |
| 3–0 | HIGH | physical A20–A23 for [WIN0](#reg-c680)'s block, while WIN0's ROM bit is clear |

With ROM clear, CPU `$0000–$3FFF` is physical `HIGH × $100000 + BLOCK × $4000` on, so the window reaches any 16 KB
of the 16 MB. With ROM set the flash is chosen and HIGH is ignored.

#### Reset

`$00` at every reset, hard or a /RESET pulse: the first 1 MB of RAM.

#### Status

**proposed**

Emulated as step B7.

#### Notes

`$0E` with BLOCK 0–3 reaches the video card's aperture slots at `$E00000–$E0FFFF` (`VIDEO_APER_H`, with
`VIDEO_APERTURE2`, in [`backplane.inc`](../../backplane/bios/backplane.inc)). `$01–$0D` would be RAM past 1 MB: the
machine has none, so reads give `$FF` and writes are lost. A bank 8 address reached with HIGH 0 is sent to the
aperture while [MAP](#reg-c6a5)'s AP8 is set. The BIOS sets WIN0H–WIN3H to 0 at boot and at Break, and APPLE clears
WIN0H–WIN2H before it enters Apple II mode; Apple II mode's map never reads them.

<a id="reg-c6a1"></a>
### $C6A1 NB_WIN1H: window 1's A20–A23

#### Equates

`NB_WIN1H`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0H](#reg-c6a0).

#### Bits

As [WIN0H](#reg-c6a0): bits 3–0 A20–A23 for [WIN1](#reg-c681)'s block, CPU `$4000–$7FFF`, while its ROM bit is clear; bits 7–4 read 0.

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B7.

#### Notes

OOLIB's window (since OODOS 0.11, interface 12). After a program's `GX_BANK8`, OOLIB maps the aperture's slot 1 with
WIN1H `$0E` and WIN1 1 (`$E04000`), and puts WIN1H back to 0 with block 1. OODOS saves, clears and restores WIN1H
on the way into the BDOS, the interrupt dispatcher and the hooks, so its own code finds it 0
([the Programmer's Guide, chapter 5](../oodos-programmers-guide/05-memory-and-banking.md#the-w1-contract)).
OODOS's console maps W1 with WIN1H `$0E`, block 0, for each character.

<a id="reg-c6a2"></a>
### $C6A2 NB_WIN2H: window 2's A20–A23

#### Equates

`NB_WIN2H`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0H](#reg-c6a0).

#### Bits

As [WIN0H](#reg-c6a0): bits 3–0 A20–A23 for [WIN2](#reg-c682)'s block, CPU `$8000–$BFFF`, while its ROM bit is clear; bits 7–4 read 0.

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B7.

#### Notes

The BIOS's VPUTC writes WIN2H `$0E` with W2 0 (slot 0) for each character, and puts both back
([chapter 6](06-video.md#the-bioss-text-screen)).

<a id="reg-c6a3"></a>
### $C6A3 NB_WIN3H: window 3's A20–A23

#### Equates

`NB_WIN3H`

#### Module

D, the north bridge

#### Access

R/W, as [WIN0H](#reg-c6a0).

#### Bits

As [WIN0H](#reg-c6a0): bits 3–0 A20–A23 for [WIN3](#reg-c683)'s block, CPU `$C000–$FFFF`, while its ROM bit is clear; bits 7–4 read 0.

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B7.

#### Notes

The BIOS and OODOS keep it 0: FARCALL and the loader move W3 only.

<a id="reg-c6a4"></a>
### $C6A4 NB_VECH: the vectors' A20–A23

#### Equates

`NB_VECH`

#### Module

D, the north bridge

#### Access

R/W.

#### Bits

As [WIN0H](#reg-c6a0): bits 3–0 A20–A23 for [VEC](#reg-c684)'s block while the CPU reads a vector and VEC's ROM
bit is clear; bits 7–4 read 0. WIN3H is not used for a vector pull.

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B7.

#### Notes

The BIOS and OODOS set it to 0 with WIN0H–WIN3H, and nothing else writes it.

<a id="reg-c6a5"></a>
### $C6A5 NB_MAP: where bank 8 goes

#### Equates

`NB_MAP`

#### Module

D, the north bridge

#### Access

R/W. A change applies from the next bus cycle.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–1 | | 0 |
| 0 | AP8 | 1: every memory cycle the CPU card makes for bank 8, `$80000–$8FFFF` (a window with ROM clear, WIN*n*H 0 and BLOCK 32–35, and the DMA controller's memory side), goes to the video card's aperture at `$E00000–$E0FFFF` instead. 0: bank 8 is the RAM card's |

#### Reset

`$01` at every reset, hard or a /RESET pulse, whatever cards are fitted.

#### Status

**proposed**

Emulated as step B7.

#### Notes

`NB_MAP_AP8` (`$01`) is the bit. With AP8 set and no video card, bank 8 reads `$FF`: the BIOS writes
MAP whole at boot and at Break, 1 with `VIDEO_ID` `$92`, else 0, and the diagnostics write 0 for their run, so they
test all 64 RAM blocks ([chapter 15](15-diagnostics.md)). OODOS writes MAP the same way at its warm boot and clears
AP8 only for a program that asks, by function 83's `DM_BANK8`
([the Programmer's Guide, chapter 7](../oodos-programmers-guide/07-function-reference.md#bdos-83)). The Console card
and the bus spy, driving the bus themselves, see bank 8 as the RAM card's whatever AP8 holds. Apple II mode's map
ignores it.

<a id="reg-c6a6"></a>
### $C6A6 NB_HOLE: the common hole

#### Equates

`NB_HOLE`

#### Module

D, the north bridge

#### Access

R/W, read back as written; a read has no side effect. A change applies from the next bus cycle.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | EN | 1: every native CPU cycle to `$F800–$FFFF` goes to RAM at BLOCK × `$4000` + `$3800` + (the address AND `$07FF`), the block's top 2 KB, ahead of VEC and W3 |
| 6 | RO | 1: CPU writes into the hole are lost |
| 5–0 | BLOCK | the RAM block, in the first megabyte |

#### Reset

`$00` at every reset, hard or a /RESET pulse, with /BOOTSEL or without.

#### Status

**proposed**

Emulated as unit N15 of north bridge revision 3.

#### Notes

With EN set, W3's ROM bit, its RO bit and WIN3H don't reach `$F800–$FFFF`, and a vector pull reads the hole whatever
VEC holds; `$C800–$F7FF` is still W3's. The I/O hole is decoded first, and Apple II mode's map ignores it. DMA and
the Console card use physical addresses, so they reach the same RAM at the block's `$3800–$3FFF`. OODOS writes
`$BE` (EN, block 62, where common memory is) at its cold boot and writes 0 on every way it hands the machine to the
ROM, since an ordinary `JMP ($FFFA)` would read OODOS's bytes through the hole: the ROM never runs with it on. The
bits' equates are `NB_HOLE_EN` and `NB_HOLE_RO`. The design is in hw/design.md, "The common hole".

<a id="reg-c6a8"></a>
### $C6A8 NB_TBCTL: the timebase's control

#### Equates

`NB_TBCTL`

#### Module

D, the north bridge

#### Access

R/W. A read clears nothing. Writing 1 to MSF or OVR clears it and 0 leaves it; MSIE takes the value written. So
writing back what was read clears exactly the flags that were set and keeps MSIE.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | MSF | the divider's n-th tick has come since the last acknowledge (every tick at n = 1, reset's) |
| 6 | OVR | an MSF came while MSF was still set: one interrupt stands for two or more |
| 5 | MSIE | MSF interrupts, on IRQH bit 5 (ID D) |
| 4 | SYNC | read-only: [MSS](#reg-c69c) is in step with the DS3231's second |
| 3–0 | | 0 |

#### Reset

MSF, OVR and MSIE 0 at every reset. SYNC 0 after power-on until the first second's read lands; a later reset keeps
it.

#### Status

**proposed**

#### Notes

The tick is 1 kHz from OSC, the 14.31818 MHz oscillator: the k-th comes 157,500 k / 11 oscillator clocks (rounded down) after
the counter starts, so a period is 8,181 native cycles or 8,182, 90,000 in every 11 ms. SYNC clears when no edge
has come from the chip for 1.1 s. Under OODOS the timebase is OODOS's: its handler acknowledges with `$A0` (MSF,
MSIE kept). The bits' equates are `NB_TB_MSF`,
`NB_TB_OVR`, `NB_TB_MSIE` and `NB_TB_SYNC`.

<a id="reg-c6a9"></a>
### $C6A9 NB_MS0: the millisecond counter, low byte

#### Equates

`NB_MS0`

#### Module

D, the north bridge

#### Access

R. **A read latches MS1–MS3 and TBSUB.**

#### Bits

All: bits 7–0 of the 32-bit count of ticks, live.

#### Reset

0 while /RESET is held at a hard reset, counting from its release. A /RESET pulse (Apple II mode, Ctrl-Reset
there) leaves it running.

#### Status

**proposed**

#### Notes

Read MS0 first, then [MS1–MS3](#reg-c6aa): the four bytes are one moment. A later read of MS0 takes a new latch,
so a read of all four must not be interrupted by another reader: OODOS reads them with interrupts off outside its
handlers. Read it with a load, never a read-modify-write or a 16-bit read. The count goes round after 2³² ms,
about 49.7 days.

<a id="reg-c6aa"></a>
### $C6AA NB_MS1: the millisecond counter, bits 15–8

#### Equates

`NB_MS1`

#### Module

D, the north bridge

#### Access

R, from MS0's latch.

#### Bits

All: bits 15–8 of the count, as it was when [MS0](#reg-c6a9) was last read.

#### Reset

0.

#### Status

**proposed**

<a id="reg-c6ab"></a>
### $C6AB NB_MS2: the millisecond counter, bits 23–16

#### Equates

`NB_MS2`

#### Module

D, the north bridge

#### Access

R, from MS0's latch.

#### Bits

All: bits 23–16 of the count, as [MS1](#reg-c6aa).

#### Reset

0.

#### Status

**proposed**

<a id="reg-c6ac"></a>
### $C6AC NB_MS3: the millisecond counter, bits 31–24

#### Equates

`NB_MS3`

#### Module

D, the north bridge

#### Access

R, from MS0's latch.

#### Bits

All: bits 31–24 of the count, as [MS1](#reg-c6aa).

#### Reset

0.

#### Status

**proposed**

<a id="reg-c6ad"></a>
### $C6AD NB_TBSUBL: cycles into the millisecond, low byte

#### Equates

`NB_TBSUBL`

#### Module

D, the north bridge

#### Access

R, from MS0's latch.

#### Bits

All: bits 7–0 of how far into the current millisecond the latch was taken, in native cycles since the tick,
0–8,182 in the emulator: the oscillator clocks since the tick × 4 ÷ 7. The hardware's
revision 4 counts native cycles from the master, 0–8,181 ([hw/clock-8mhz.md](../../hw/clock-8mhz.md#open-questions), question 6).

#### Reset

Counting from /RESET's release.

#### Status

**proposed**

#### Notes

For timing short stretches of code to the cycle: OODOS's debug build times its hooks by it.

<a id="reg-c6ae"></a>
### $C6AE NB_TBSUBH: cycles into the millisecond, high byte

#### Equates

`NB_TBSUBH`

#### Module

D, the north bridge

#### Access

R, from MS0's latch.

#### Bits

All: bits 15–8 of [TBSUB](#reg-c6ad) (0–`$1B`).

#### Reset

As [TBSUBL](#reg-c6ad).

#### Status

**proposed**

<a id="reg-c6af"></a>
### $C6AF NB_MIRCTL: the millisecond mirror

#### Equates

`NB_MIRCTL`

#### Module

D, the north bridge (revision 4)

#### Access

R/W. MIRE takes the value written; writing 1 to MLATE clears it. Writing MIRE 0 drops a request still waiting.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | MIRE | each tick asks DMA channel 7 to write MS0–MS3 to memory ([the mirror](#the-timebase)) |
| 6 | MLATE | a tick came while the last request was still waiting |
| 5–0 | | 0 |

#### Reset

`$00` at every reset, the /RESET pulse included.

#### Status

**proposed**

#### Notes

Channel 7 is programmed as any channel is, in its own block, `$C470` on ([chapter 5](05-dma.md#the-controller)):
ADDR the destination, COUNT 4, MODE `$42` (to memory, block, AUTO), CARD `$0D`, CTRL's ENABLE. The four bytes come from the
mirror's own latch, taken at the first, so they are one moment's count and MS0's latch, the CPU's, is untouched;
the byte with TC takes the request. Its IEN bit stays clear, so its terminal count each millisecond interrupts
nothing. Under OODOS the mirror is OODOS's: it writes an open event area's `EV_MS`.
The bits' equates are `NB_MIR_MIRE` and `NB_MIR_MLATE`.

<a id="reg-c6b0"></a>
### $C6B0 NB_TBDIVL: the tick hook's divider, low byte

#### Equates

`NB_TBDIVL`

#### Module

D, the north bridge (revision 4)

#### Access

R/W. A write is held; it takes effect with the next [TBDIVH](#reg-c6b1) write. A read gives the period's low byte.

#### Bits

All: bits 7–0 of n, the ticks from one MSF to the next (0: no MSF).

#### Reset

1 (n = `$0001`: an MSF at every tick) at every reset.

#### Status

**proposed**

<a id="reg-c6b1"></a>
### $C6B1 NB_TBDIVH: the tick hook's divider, high byte

#### Equates

`NB_TBDIVH`

#### Module

D, the north bridge (revision 4)

#### Access

R/W. A write loads n from it and the held TBDIVL, and starts the count afresh: the next MSF is n ticks on.

#### Bits

All: bits 15–8 of n.

#### Reset

0 at every reset.

#### Status

**proposed**

#### Notes

Under OODOS the divider is OODOS's: the tick hook's period, 1 while a layout-2 event area is open, else 0.

<a id="reg-c6b2"></a>
### $C6B2 NB_SHCTL: the window shadow's control

#### Equates

`NB_SHCTL`

#### Module

D, the north bridge (revision 4)

#### Access

R/W. SHE takes the value written; BRK is read-only.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | SHE | an IRQ's or BRK's vector fetch saves W0 and WIN1H and switches W0 to SHBLK ([the window shadow](#the-window-shadow)) |
| 6–5 | | 0 |
| 4 | BRK | read-only: B in the P the last such entry pushed (1: a BRK) |
| 3–0 | | 0 |

#### Reset

`$00` at every reset, the /RESET pulse included.

#### Status

**proposed**

#### Notes

The bits' equates are `NB_SH_SHE` and `NB_SH_BRK`. Under OODOS SHE is OODOS's, set at its cold boot and by every
warm boot.

<a id="reg-c6b3"></a>
### $C6B3 NB_SHBLK: the block an interrupt's entry puts in W0

#### Equates

`NB_SHBLK`

#### Module

D, the north bridge (revision 4)

#### Access

R/W.

#### Bits

All: the W0 value (a window register's ROM, RO and block bits) the entry puts in place.

#### Reset

`$00` at every reset.

#### Status

**proposed**

#### Notes

OODOS's is `$1F`, its system block.

<a id="reg-c6b4"></a>
### $C6B4 NB_SHW0: W0 as the entry found it

#### Equates

`NB_SHW0`

#### Module

D, the north bridge (revision 4)

#### Access

R/W. The entry writes it; software may too (a handler that nests keeps and restores it).

#### Bits

All: W0 as it was at the entry's vector fetch.

#### Reset

`$00` at every reset.

#### Status

**proposed**

<a id="reg-c6b5"></a>
### $C6B5 NB_SHW1H: WIN1H as the entry found it

#### Equates

`NB_SHW1H`

#### Module

D, the north bridge (revision 4)

#### Access

R/W, bits 3–0; bits 7–4 read 0.

#### Bits

3–0: WIN1H as it was at the entry's vector fetch.

#### Reset

`$00` at every reset.

#### Status

**proposed**

<a id="reg-c6b6"></a>
### $C6B6 NB_SHEXIT: the window shadow's exit

#### Equates

`NB_SHEXIT`

#### Module

D, the north bridge (revision 4)

#### Access

W. Any value written puts W0 back from SHW0 and WIN1H from SHW1H. Reads `$FF`.

#### Bits

None: the write is a strobe.

#### Reset

None.

#### Status

**proposed**

#### Notes

A handler writes it (`STZ NB_SHEXIT`) just before its `RTI`.

<a id="reg-c6ff"></a>
### $C6FF NB_ID: the north bridge's ID

#### Equates

`NB_ID`

#### Module

D, the north bridge

#### Access

R.

#### Bits

All: the type, module D, in bits 7–4, and the revision in bits 3–0: 4 (*proposed*), the bridge with
[WIN0H–WIN3H, VECH and MAP](#the-high-window-registers-and-map), [the timebase](#the-timebase) with its mirror and
divider, [the random number chip](#the-random-number-chip), [the common hole](#the-common-hole) and
[the window shadow](#the-window-shadow).

#### Reset

`$D4`.

#### Status

**emulated**

#### Notes

`NB_ID_V4` (`$D4`) is the value. NB_ID is read as an ID byte, so a program reads it under SYSINFO's exception only (AGENTS.md).

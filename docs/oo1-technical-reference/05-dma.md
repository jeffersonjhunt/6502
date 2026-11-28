# 5 DMA

The DMA controller, revision 3 (module 8, `$C400`, ID `$83`): eight channels, each with a block of registers of its
own, memory to memory copies and fills, and transfers for the cards, which ask by module ID.

The design record, for the reasons: [hw/design.md, "The DMA controller, revision 3"](../../hw/design.md#the-dma-controller-revision-3)
(revision 2's SELECT window retired by the DMA campaign, [hw/oodos.md, "OODOS
0.21"](../../hw/oodos.md#oodos-021-dma-revision-3-and-wide)) and [the B2
migration](../../hw/design.md#the-b2-migration-revision-1-dropped).

## The controller

Status: **proposed**

Emulated as steps B2 and B3 (all eight channels since B3), B4 (16-bit transfers) and revision 3's map (OODOS 0.21,
BIOS 0.24) ([hw/design.md](../../hw/design.md#the-dma-controller-revision-3)).

The controller is on the CPU card, module 8, in the style of the PC's 8237. It has eight channels, each with a
24-bit address, a 16-bit count, a mode, a control byte, a 24-bit destination and a CARD byte naming the module it
serves. Each channel n has its own block of them at `$C400 + $10 × n` ([Registers](#registers)); STATUS, ABORT and
REQ at `$C40D–$C40F`, IEN and ACTIVE at `$C41D–$C41E`, CONTROL at `$C47E` and the ID at `$C47F` are shared, in the
blocks' spare bytes. All eight are live (channels 4–7 since B3, *proposed*), each with its bit in STATUS, ABORT,
REQ, IEN and ACTIVE.

- **No shared window.** Revision 2 showed one channel at a time, the one CONTROL's SELECT named, so every user
  saved CONTROL, set SELECT and put CONTROL back, interrupt code included (the SELECT rule). Revision 3 has no
  SELECT: writing one channel's registers can't disturb another's, so an interrupt that programs a channel between
  two of the code it interrupted's register writes changes nothing that code set, and nothing is saved.
- **Physical addresses.** The controller drives A0–A23 itself, so it sees physical memory, never the CPU's
  windows. A DMA cycle is a memory cycle, so it never reaches the I/O hole. It reaches the RAM card at
  `$000000–$0FFFFF` (while the north bridge's AP8 is set, bank 8 there is the aperture, as for the CPU:
  [chapter 2](02-memory-and-banking.md#revision-2-bank-8-the-aperture)), the aperture's own place at `$E00000`, and
  the flash from `$F00000`. Nothing answers `$100000–$DFFFFF`: a read gives `$FF`. Don't write the flash by DMA:
  a write there could be one step of a flash command.
- **Wait states** come by /WAIT, which a slow card pulls. The north bridge turns it into RDY for the CPU, and the
  controller stretches its grant by the same cycles
  ([hw/design.md](../../hw/design.md#wait-states-and-the-read-budget)). The north bridge's
  [WAIT0–3](11-north-bridge-and-rtc.md#reg-c68a) slow nothing since B2.
- **Taking the bus.** Before each CPU cycle the controller looks at its channels and takes the bus when one has
  work. Taking it costs one cycle: RDY holds the CPU, on a write cycle too, and BE floats it off the bus. A card's
  transfer starts with a poll of the cards ([below](#transfers-for-a-card)). The controller then moves bytes (or
  words, with CARD's WIDE: [below](#16-bit-transfers)) and hands the bus back. Priority is fixed: channel 0 first,
  then 1–7.
- **How long it keeps the bus.** CONTROL's BURST sets that: 2^BURST transfers (a byte, or a word with WIDE), after
  which the CPU gets one cycle back, or no limit at 7. CONTROL resets to `$70`: no limit, and DMA off until software
  sets the master enable (bit 0). With a video card the BIOS writes `DMA_ON` (`$71`: on, no limit) when it sets up
  the text screen at boot, and the SD boot's read writes it again and leaves it, so under the monitor CONTROL reads
  `$71`.
- **Terminal count.** When a channel's count runs out, its STATUS bit is set and its REQ clears. ENABLE clears too
  (and its ACTIVE bit), unless the mode's AUTO reloads the address, count and destination and keeps the channel
  armed. With its bit in IEN set, the controller interrupts on IRQH bit 0 until the STATUS bit (or the IEN bit) is
  cleared; STATUS records the count either way.
- **Programming.** Write the channel's registers in its block with it disabled, a byte at a time, then set ENABLE:
  a half-written address never matters. Writing ADDR, COUNT or DEST sets both the start value (for AUTO) and the
  current one; reading gives the current one. COUNT 0 means 65,536.
- **Break.** The BIOS's QUIET aborts all eight channels, clears their STATUS bits and IEN, and puts each channel's
  CARD back to the reset value (its block, 7 down to 0); CONTROL is left as it was.

### Under OODOS

Status: **proposed**.

OODOS owns all eight channels; a program reaches them only through its functions. Since OODOS 0.21 each routine
programs its channel's own block, and nothing saves CONTROL: OODOS's BIOS sets the master enable at its cold boot
and leaves it on (only the Disk II's write loop turns it off, and puts it back). **Channel 0** is the
SD card's: the BIOS's SDIO, a sector a READ or WRITE, and function 83's `DM_LOAD`, up to 8 sectors (4 KB) a READ,
the CPU held a cycle a byte. **Channel 1** is the video card's data port (revision 2, *proposed*;
[below](#channel-1-the-video-cards-data-port)): the vertical-blank copies (OOLIB L4), function 83's `DM_VBSET`
slots and the pointer sprite's four bytes, from the frame handler, each waited for; and function 83's `DM_VWRITE`,
`DM_VREAD` and `DM_VFILL`, in pieces with interrupts masked for each, so the frame handler never meets the port or
the channel half set. Nothing else uses it. **Channel 2** is the sound card's, through function 82's loads and
stream (L3); the stream's next piece is programmed in the interrupt, with its IEN bit, the only one OODOS sets.
**Channel 3** is the BIOS's DMAGO, 4 KB a block (2 KB when the two addresses' parities differ) with a pending
interrupt taken between blocks: MOVE, the console's scroll and erase, and function 83's `DM_COPY` and `DM_FILL`, and
`DM_VCOPY`'s pieces, card to card through aperture slots 2 and 3, which it borrows for each piece. **Channels 4–6**
are free for later drivers (4 is reserved for the OO-AP); none uses them yet. **Channel 7** is the north bridge's
millisecond mirror ([chapter 11](11-north-bridge-and-rtc.md#reg-c6af)), programmed at each `FT_OPEN`. Since B5
(*proposed*), the warm boot first stops channels 4–6 (ABORT) and sets their counts to 0, so a program's own channel
never outlives it, and puts channels 0–6's CARDs back to OODOS's own (DMAWARM: `$07`, `$19`, `$1A`, `$18`, then
`$08`: WIDE where the card takes words, [16-bit transfers](#16-bit-transfers)), leaving channel 7 armed; then its
DEAFEN turns every IEN bit off but the stream's, clearing the STATUS bits it turns off. The Programmer's Guide's
[function 83](../oodos-programmers-guide/07-function-reference.md#bdos-83) has the calls.

### Apple II mode

Status: **proposed**

Emulated as step B2.

The controller is idle in Apple II mode, as hw/design.md wants, since stolen cycles would break code that counts
them. Entering the mode pulses /RESET, which resets the controller: every channel is cleared and its CARD put back
to its reset value, IEN and REQ cleared and any hold-off ended, and CONTROL goes back to `$70`, with the master
enable off. With the master enable off the controller neither polls nor takes the bus, so a card's standing
request (the sound card's) costs no cycle. The IIe's software can't reach the controller's registers, so nothing
starts it again. Ctrl-Reset in the mode pulses /RESET too, with the same effect.

## Memory to memory

Status: **proposed**

Emulated as step B2.

Any channel can copy memory to memory (MODE's DIR = `%10`), with DEST as the destination. A copy runs as a block,
whatever XFER says (software writes `%10`, block): REQ in CTRL starts it, and the CPU is held until the count runs
out, or gets a cycle back every 2^BURST transfers. Each byte takes two cycles, a read into the controller's latch
and then the write, so 64 KB takes about 18 ms at 7.16 MHz; or, with WIDE and the two addresses of one parity, two
cycles a word, so 64 KB takes about 9 ms ([below](#16-bit-transfers)). A copy needs no poll of the cards, so it
costs 1 + 2n cycles for n bytes a take; a take polls only when a card's channel is armed too
([below](#transfers-for-a-card)).

- **A fill:** HOLD keeps the source address still, so one byte fills the destination. The BIOS clears memory that
  way, and the text screen by an overlapping copy of its first cell.
- **Down:** DEC steps both addresses down.
- **Waiting for it:** a program that needs the copy done before it goes on waits for ENABLE to clear.
- **The master enable** is the whole controller's. Turning it on for a copy runs any other channel a program has
  left armed. To keep a channel from running, abort it.

The BIOS's copies and fills (Apple II mode's clear, and the diagnostics' stage 8) and OODOS's DMAGO run on channel 3.
Each, with the master enable on, aborts it, writes ADDR, DEST and COUNT in its block (`DMA_ADDR + DMA_B3` on),
writes MODE as `DMA_M2M` (`$0A`: block, memory to memory) and CTRL as `DMA_GO`, and waits for ENABLE to clear. DMA3RUN, BIOS
0.12's routine for that, went in BIOS 0.15: nothing called it after BIOS 0.13 moved the screen's scroll to revision
2's port on channel 1 ([chapter 6](06-video.md#the-bioss-text-screen)).

## Transfers for a card

Status: **proposed**

Emulated as step B2 ([hw/design.md](../../hw/design.md#the-dma-controller-revision-2)).

A card wanting a transfer pulls /DREQ, one open-drain line that every card shares. The controller finds out who
asks by a poll, and grants a channel whose CARD names that card's module. The transfer is fly-by, one cycle a
transfer: the card puts its byte (or, with WIDE, its word) on the bus, or takes the one memory puts there, and needs
no address of its own. On the last transfer the card also sees terminal count.

| Channel | CARD at reset | Module | In the emulator |
|---|---|---|---|
| 0 | `$07` | 7, mass storage | the SD card, while its CTRL has DMA set and STATUS's DATA is set |
| 1 | `$09` | 9, video | revision 2's data port, while PCTL's DRQ bit is set ([below](#channel-1-the-video-cards-data-port)) |
| 2 | `$0A` | A, sound | the sound card, while its CTRL has DRQ set and a transfer into DATA is open with room ([`$C507`](07-sound.md#reg-c507)) |
| 3 | `$08` | none | memory to memory |
| 4–7 | `$08` | none | free for later drivers |

A channel serves a card only by its CARD: software writes a channel's CARD to serve another module. In the emulator
a card's request reaches /DREQ when its machine-file line has `drq` (the SD, video and sound cards on
`backplane.machine`; the USB card is left off), and its module is its I/O block's. The serial card asks by module 6,
through DMASTREAM (*proposed*, [hw/design.md](../../hw/design.md#the-serial-cards-stream-select)), which isn't
modelled.

**The poll.** The controller polls when /DREQ is low, the master enable is on, a channel serving a card is armed
(its MODULE isn't none, and its DIR is card to memory or memory to card), and no hold-off is running. After the
takeover it runs one cycle with /DMA and /IACK low; each card with a request pulls its own data line, D(ID), and REQ
records the result by channel. In the emulator the poll cycle, like the takeover, isn't reported to the bus trace
or to a breakpoint.

**The grant.** It then grants the highest-priority channel among those whose module asked at the poll and those
started by software (REQ, or a block under way). Each grant cycle puts the memory address on A0–A23 and the channel's
MODULE on PS0–PS3, and the card named answers with its data register. A grant is stretched while /WAIT is low: in
the emulator, by the longer of the memory's and the card's `wait`.

**When the card lets go.** In a grant only the card named may pull /DREQ, and it does if it wants another transfer
after this one. A demand transfer goes on while it does, with no new poll, and ends when it lets go, whatever
other cards ask.

**The hold-off.** A poll after which there is nothing to grant (a card asks, but no channel is armed for it, and no
channel started by software waits) gives the bus back after its two cycles, and the controller doesn't poll again
for 64 cycles, counted from that take's first, unless /DREQ goes high and low again or software writes a channel's
CTRL. So a stray request costs at most 2 cycles in 64. A channel started by software meanwhile runs with no poll. A
reset ends the hold-off.

| Transfer | Cycles |
|---|---|
| single (a byte a request) | 3 a byte: the takeover, the poll, the byte |
| demand, block | demand: 2 + n for n bytes, every take polls (only a card's request starts one). Block: 2 + n for the take a card's request starts; 1 + n for a block REQ starts or one under way, which skips the poll unless another armed card channel waits with /DREQ low and no hold-off running |
| memory to memory | 1 + 2n a take |

With WIDE, n counts transfers, a byte or a word, at the same cost each: single is 3 cycles a word, and a card's
demand transfer of b bytes from an even address is 2 + b/2 ([16-bit transfers](#16-bit-transfers)).

**Another card's request.** A card's transfer pays the poll at each take, a card that becomes ready can wait up to
64 cycles for its grant, behind the hold-off, and while a card's channel is armed the stray polls cost 2 cycles in 64.
Memory-to-memory copies cost what they did. The sound card asks only while a transfer into its DATA is open and has
room ([chapter 7](07-sound.md#reg-c507)).

MODE's DIR says which way: `%00` card to memory, `%01` memory to card. XFER says how:

- **single** (`%00`): one transfer for each request, then the CPU gets a cycle;
- **demand** (`%01`): transfers while the card asks, up to the BURST limit;
- **block** (`%10`): the whole count once a request or REQ starts it, a BURST at a time.

A reserved XFER or DIR (`%11`) never runs. A block channel with no card behind it (MODULE none, or no card on its
module) still runs when REQ starts it: card to memory writes `$FF`, the floating bus.

OODOS's BIOS reads the SD card on channel 0 and copies M:, the RAM disk, on channel 3
([hw/oodos.md, "BIOS"](../../hw/oodos.md#bios)). Since OODOS 0.22 every transfer a program asks for goes through one
engine, the transfer framework (function 83's `DM_MOVE` and its shorthands, function 82's loads; [the Programmer's
Guide](../oodos-programmers-guide/07-function-reference.md#bdos-83)), which chooses the channels by the two ends:
channel 0 for a file's sectors, 1 for the video port, 2 for the sound card's DATA, 3 for memory to memory (and
OODOS's one DMAGO, in its resident code), and reads ACTIVE first for the channels it needs. Its pieces are sized by cycles, not bytes (the piece rule, OODOS
0.21): a piece with interrupts on holds the CPU 4,096 cycles at most, one with them masked 2,048 (one more cycle
for a piece that starts at an odd address). Its copies on
channel 3 (CARD `$18`, WIDE) go 4 KB at a time in words, or 2 KB in bytes when the two addresses' parities differ,
4,096 cycles each with the CPU held, under the north bridge's tick (7,159 cycles), so a tick due is taken between the
blocks, on time, and the millisecond mirror is never a tick late.
The bridge's counter loses nothing however long the CPU is held, but the tick's hooks and the sticks keep their
timing that way. (Before OODOS 0.16 the tick was the VIA's timer 1, with one flag, and a copy held across two of
its periods lost a tick.)

Since OOLIB's L3, channel 2 is OODOS's too: its function 82 sends the sound card its loads (tunes, samples, effects,
note blocks, a firmware image) into the card's DATA on it, and feeds the card's stream from two buffers of a
program's when the card asks, 8 KB a piece in words (CARD `$1A`, WIDE: 4,096 cycles at most with the CPU held, for
the same reason), the stream's with its IEN bit set so that the next piece starts at each terminal count
([chapter 7](07-sound.md#under-oodos)). Since OODOS 0.22 a load's data may come from a file, through a buffer the
program lends: channel 0 fills it, then channel 2 empties it into DATA, a buffer's worth at a time. The warm boot
aborts the channel.

## Channel 1: the video card's data port

Status: **proposed**

Revision 2 of the video card ([chapter 6](06-video.md#revision-2-card-memory)) has a data port, PDATA
(`$C4BB`), whose request channel 1 serves, by its reset CARD `$09`, as channel 2 serves the sound card's DATA. It
is a card transfer like any other ([above](#transfers-for-a-card)), fly-by, with the card's own PADDR as the
card-memory side and the channel's ADDR as the system-RAM side:

| To | Channel 1's MODE DIR | The card's PCTL |
|---|---|---|
| card memory, from RAM | `%01`, memory to card | bit 1 clear; bit 0 set |
| RAM, from card memory | `%00`, card to memory | bit 1 set; bit 0 set |

- **The two sides step on their own.** The channel's address steps by one, or by two on a word (or down, with DEC,
  by one); PADDR by the card's PSTEP, up or down, once for each byte. So a 16-byte run of RAM can become a column
  of a text screen, PSTEP 160.
- **What it costs.** [hw/video-rev2.md](../../hw/video-rev2.md#data-port-and-dma) reckons two cycles a byte, a 4 KB
  font in about 8,200 cycles and a 300 KB bitmap in about 0.09 s. The emulator moves a port byte as any fly-by card
  transfer, in one cycle, and the card asks for every byte at once, so a 4 KB font takes about 4,100 cycles and
  OODOS's 1,024 bytes of vertical-blank copies about 1,024, the CPU held, without WIDE. With WIDE (*proposed*, B4)
  the port takes a word a grant, as two port accesses, the even byte first, each stepping PADDR by PSTEP: a 4 KB
  load from RAM in demand mode takes 2,050 cycles (0.286 ms), against 4,098 (0.572 ms) without, the takeover and the
  poll then a cycle a word ([16-bit transfers](#16-bit-transfers)). OODOS sets it (CARD `$19`) since 0.21: the
  vertical-blank copies take about 512 cycles, and function 83's port pieces are 4 KB in words, 2,048 cycles masked
  (a fill's, whose HOLD moves bytes, 2 KB). The BIOS's own port jobs move bytes.
- **Copies within card memory** have no port path of their own: the card has no copy engine yet. Out to RAM and
  back in is two port transfers; OODOS's `DM_VCOPY` instead maps the two places through aperture slots and copies
  memory to memory on channel 3.
- **The serial card** asks by its own module, 6, so it needs a channel whose CARD names it, not channel 1
  ([hw/design.md](../../hw/design.md#the-serial-cards-stream-select)).
- **In Apple II mode** the controller is idle, as [above](#apple-ii-mode), so the port is never used there.

Under OODOS the port and channel 1 are OODOS's ([above](#under-oodos)); a program reaches card memory in bulk
through function 83's card operations
([function 83](../oodos-programmers-guide/07-function-reference.md#bdos-83)), which need the DMA controller.

## 16-bit transfers

Status: **proposed**

Emulated as step B4 ([hw/design.md](../../hw/design.md#16-bit-transfers), [as built](../../hw/design.md#b4-as-built)).

CARD's WIDE (bit 4, [`$C40C`](#reg-c40c)), 0 at reset, lets a channel move a word, D0–D15, in one bus cycle where a
byte took one. A byte cycle carries its byte on D0–D7 whatever A0 is: memory steers an odd address's byte onto it.
A word cycle is at an even address, the even byte on D0–D7 and the odd on D8–D15.

- **When a transfer is a word.** With WIDE set, a transfer at an even ADDR with two bytes or more left is a word;
  an odd first byte and an odd last byte go as bytes, so any address and count work. COUNT stays in bytes and goes
  down by 2 a word, ADDR (and DEST, memory to memory) step up by 2, wrapping within 24 bits.
- **When it isn't.** With MODE's DEC or HOLD set, the channel moves bytes, WIDE or not. Memory to memory moves words
  only when ADDR and DEST have the same parity, since the controller's 16-bit latch keeps each byte on its lane;
  otherwise bytes. The controller decides at each take of the bus, so software may rewrite ADDR or DEST between
  takes.
- **Terminal count** comes with the transfer that empties COUNT, a byte or a word.
- **BURST** counts transfers, a byte or a word ([`$C47E`](#reg-c47e)). A word costs what a byte does, so the CPU's
  longest wait is the same number of cycles either way.
- **/WAIT** stretches a word once, by the longer of the memory's and the card's.
- **Unmapped**, a word reads `$FFFF`, and a write is lost. A block channel with no card behind it, card to memory,
  writes `$FFFF` a word.

| Transfer, with WIDE | Cycles |
|---|---|
| single | 3 a word: the takeover, the poll, the word |
| demand, block | as without WIDE, n being transfers: b bytes from an even address are b/2 |
| memory to memory, 16 bytes | even to even 1 + 16; odd to odd 1 + 18 (a byte, 7 words, a byte); even to odd and odd to even 1 + 32 (bytes) |
| memory to memory, 2 KB even to even | 1 + 2,048 |
| memory to memory, 64 KB | 1 + 2 × 32,768 = 65,537 (9.15 ms at 7.16 MHz), against 131,073 (18.3 ms) without |

**Which registers take words.** Memory, the video card's port and aperture, and the sound card's DATA do. WIDE must
stay 0 on a channel that serves any other card:

| Card, register | Width |
|---|---|
| Memory: the RAM card, ROM A and ROM B | words |
| The video card's aperture ([chapter 6](06-video.md#the-aperture)), `$E00000`, and bank 8 while AP8 is set | words, both bytes of each |
| The video card's port, PDATA ([chapter 6](06-video.md#the-data-port)) | words: two port accesses, the even byte at PADDR, a PSTEP step, then the odd byte, another step |
| The SD card's DATA ([chapter 10](10-storage.md#reading-and-writing-by-dma)) | bytes |
| The sound card's DATA ([chapter 7](07-sound.md#reg-c507)), revision 3 | words: two bytes of the open transfer, the even first |
| The USB card's event FIFO ([chapter 8](08-usb.md#proposed)) | bytes |
| The serial card's stream registers ([chapter 9](09-serial-and-via.md#com1-com2-and-lpt)) | bytes |

**A byte card given WIDE** gets what the bus would give it: its data register moves once a grant, on D0–D7; D8–D15
float, so memory gets `$FF` in each odd byte, and each odd byte from memory is lost. A WIDE left on channel 0 under
the monitor (`C40C: 17`) so breaks the SD card's reads and writes; Break puts every CARD back, WIDE 0, and since
OODOS 0.11 (B5) OODOS's warm boot puts back its own (DMAWARM, [above](#under-oodos)), so a WIDE a program left on
channel 0 is gone by the next `A>`.

**The front panel** sees a word cycle once, at its even address: its lamps and LDATA show D0–D7, the even byte, and
its breakpoint matches only the even address ([chapter 12](12-front-panel.md#the-breakpoint)).

**Where OODOS sets it** (0.21): channel 1, the video port, `$19`; channel 2, the sound card's DATA, `$1A`; channel
3, memory to memory, `$18`. Channel 0 stays `$07` until the SD card has a word port. A transfer from an odd address
or of an odd length reaches a word card as a byte, words, a byte; each word card takes both. The BIOS sets WIDE
nowhere: its copies, the SD boot's load and the screen's port jobs move bytes. In Apple II mode the controller is
idle, so WIDE has no effect there.

## Registers

Status: **proposed**

Emulated as step B2; revision 3's map (a block per channel, IEN and ACTIVE) since OODOS 0.21 and BIOS 0.24. Each
channel n has its own block of registers at `$C400 + $10 × n` (backplane.inc's `DMA_B0`–`DMA_B7`, `$00`–`$70`): the
entries below give channel 0's addresses, and channel n's register is its name plus `DMA_Bn` (`STA DMA_ADDR +
DMA_B3`, or `STA DMA_ADDR,X` with X = `DMA_B3`). There is no SELECT: writing one channel's registers can't disturb
another's, so nothing is saved around a channel's set-up, in main code or in an interrupt. The shared registers sit
in the blocks' spare bytes: STATUS, ABORT and REQ at `$C40D–$C40F`, IEN and ACTIVE at `$C41D–$C41E`, CONTROL at
`$C47E` and the ID at `$C47F`. In each block `$n3` and `$nB` are reserved, and so are the other `$nD–$nF`: they
read `$FF`, and writes are ignored.

<a id="reg-c400"></a>
### $C400 DMA_ADDR: a channel's address

#### Equates

`DMA`, `DMA_ADDR`

#### Module

8, the DMA controller

#### Access

R/W, 3 bytes, low byte first, at `$C400 + $10 × n` for channel n. A write sets the start address and the current
one; a read gives the current one.

#### Bits

All: a 24-bit physical address, A0–A23. For a memory-to-memory copy, the source.

#### Reset

`$00 $00 $00`, on every channel.

#### Status

**proposed**

Emulated as step B2; the block per channel since OODOS 0.21.

#### Notes

The address steps up after each byte, or by 2 after a word ([16-bit transfers](#16-bit-transfers)), down with
MODE's DEC, or not at all with HOLD, and wraps within 24 bits. AUTO
puts the start address back at terminal count. The third byte is the whole of A16–A23, so a bank byte of `$10` or
more reaches nothing, the aperture (`$E0`) or the flash (`$F0` on).

<a id="reg-c404"></a>
### $C404 DMA_COUNT: a channel's count

#### Equates

`DMA_COUNT`

#### Module

8, the DMA controller

#### Access

R/W, 2 bytes, low byte first, at `$C404 + $10 × n` for channel n. A write sets the start count and the current
one; a read gives the bytes left.

#### Bits

All: the bytes to move, 1–65,535, or 0 for 65,536. In bytes with WIDE too: a word takes 2.

#### Reset

`$00 $00`: 65,536 if the channel runs.

#### Status

**proposed**

Emulated as step B2.

#### Notes

A channel that has run out reads 0, and runs 65,536 bytes if it is started again unwritten.

<a id="reg-c406"></a>
### $C406 DMA_MODE: a channel's mode

#### Equates

`DMA_MODE`

#### Module

8, the DMA controller

#### Access

R/W, at `$C406 + $10 × n` for channel n.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | | 0: writes ignored. Revision 2's IRQ bit; the interrupt is [IEN](#reg-c41d)'s |
| 6 | AUTO | 1: at terminal count, reload ADDR, COUNT and DEST and stay armed |
| 5 | HOLD | 1: the address stays still. For memory to memory, the source only: a fill. Transfers bytes, with or without WIDE |
| 4 | DEC | 1: the address steps down. For memory to memory, both. Transfers bytes, with or without WIDE |
| 3–2 | DIR | `%00` card to memory, `%01` memory to card, `%10` memory to memory, `%11` reserved |
| 1–0 | XFER | `%00` single, `%01` demand, `%10` block, `%11` reserved |

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B2; bit 7 reads 0 since OODOS 0.21.

#### Notes

backplane.inc names `DMA_M2M` (`$0A`: block, memory to memory), `DMA_HOLD` (`$20`), `DMA_DEC` (`$10`),
`DMA_MIRROR` (`$42`: block, card to memory, AUTO: channel 7's millisecond mirror) and `DMA_DEMAND_IN` (`$01`:
demand, card to memory, as the SD card is read).

<a id="reg-c407"></a>
### $C407 DMA_CTRL: a channel's control

#### Equates

`DMA_CTRL`

#### Module

8, the DMA controller

#### Access

R/W, at `$C407 + $10 × n` for channel n. The controller clears REQ at terminal count, and ENABLE too unless AUTO
is set. Any write ends a hold-off ([Transfers for a card](#transfers-for-a-card)).

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–2 | | 0 |
| 1 | REQ | write 1: a software request. It starts a memory-to-memory copy, or a block transfer with no card's request |
| 0 | ENABLE | 1: the channel is armed. Writing 0 stops a transfer under way |

#### Reset

`$00`.

#### Status

**proposed**

Emulated as step B2.

#### Notes

`DMA_ENABLE` (`$01`) and `DMA_GO` (`$03`, ENABLE and REQ) are in backplane.inc. A program waits for a copy by
polling its channel's ENABLE until it is 0, here or in [ACTIVE](#reg-c41e), which shows all eight at once.

<a id="reg-c408"></a>
### $C408 DMA_DEST: a channel's destination

#### Equates

`DMA_DEST`

#### Module

8, the DMA controller

#### Access

R/W, 3 bytes, low byte first, as [ADDR](#reg-c400), at `$C408 + $10 × n` for channel n.

#### Bits

All: a 24-bit physical address, the destination of a memory-to-memory copy. A card transfer doesn't use it.

#### Reset

`$00 $00 $00`.

#### Status

**proposed**

Emulated as step B2.

<a id="reg-c40c"></a>
### $C40C DMA_CARD: the module a channel serves

#### Equates

`DMA_CARD`

#### Module

8, the DMA controller

#### Access

R/W, at `$C40C + $10 × n` for channel n.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–5 | | 0 |
| 4 | WIDE | 1: 16-bit transfers, where the card takes words ([below](#16-bit-transfers)) |
| 3–0 | MODULE | the module ID whose requests the channel serves, and that a grant puts on PS0–PS3. `$8`, the controller's own, which never asks, is none |

#### Reset

Channel 0 `$07` (mass storage), 1 `$09` (video), 2 `$0A` (sound), 3–7 `$08` (none).

#### Status

**proposed**

Emulated as step B2; WIDE since B4.

#### Notes

backplane.inc names `DMA_NONE` (`$08`), `DMA_WIDE` (`$10`) and the reset modules `DMA_MOD_SD`, `DMA_MOD_VIDEO`,
`DMA_MOD_SOUND` and `DMA_MOD_NB` (`$0D`, the north bridge's internal line, channel 7's). A channel with MODULE none
serves no card: it runs memory to memory, or a block REQ starts. Two channels may name one module; both then show in
REQ, and the one of higher priority is granted first. The BIOS's Break, and the diagnostics' way out, put every
channel's CARD back to its reset value, so a CARD changed under the monitor can't keep the SD boot from its grant.
OODOS's warm boot puts back its own ([16-bit transfers](#16-bit-transfers)).

<a id="reg-c40d"></a>
### $C40D DMA_STATUS: terminal counts

#### Equates

`DMA_STATUS`

#### Module

8, the DMA controller

#### Access

R. Writing 1s clears those bits.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–0 | TC7–TC0 | 1: that channel has reached terminal count. Write 1 to clear |

#### Reset

`$00`.

#### Status

**proposed**

Emulated as steps B2 and B3; at `$C40D` since OODOS 0.21 (revision 2's was `$C410`).

#### Notes

A TC bit records every terminal count, its interrupt enabled or not; it interrupts only while its bit in
[IEN](#reg-c41d) is set. `DMA_CH0`–`DMA_CH7` and `DMA_ALL` (`$FF`) name the bits. Each channel's request is in
[REQ](#reg-c40f).

<a id="reg-c40e"></a>
### $C40E DMA_ABORT: stop channels

#### Equates

`DMA_ABORT`

#### Module

8, the DMA controller

#### Access

W. Reads `$FF`.

#### Bits

Bit n: a 1 stops channel n at once, clearing its ENABLE and REQ.

#### Reset

Not a register to read.

#### Status

**proposed**

Emulated as steps B2 and B3; at `$C40E` since OODOS 0.21 (revision 2's was `$C411`).

#### Notes

ADDR and COUNT keep the values they stopped at. The BIOS's Break aborts all eight (`DMA_ALL`) and clears their TC
bits and IEN.

<a id="reg-c40f"></a>
### $C40F DMA_REQ: the requests at the last poll

#### Equates

`DMA_REQ`

#### Module

8, the DMA controller

#### Access

R. Writes are ignored.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–0 | REQ7–REQ0 | 1: that channel's MODULE was asking at the last poll |

#### Reset

`$00`.

#### Status

**proposed**

Emulated as steps B2 and B3; at `$C40F` since OODOS 0.21 (revision 2's was `$C412`).

#### Notes

The controller sets it at each poll ([Transfers for a card](#transfers-for-a-card)) and keeps it until the next, so
it shows what the last poll found, not the line as it is now. A channel with MODULE none reads 0. With a sound card fitted, its standing request shows in bit 2 after any poll.

<a id="reg-c41d"></a>
### $C41D DMA_IEN: terminal count interrupts

#### Equates

`DMA_IEN`

#### Module

8, the DMA controller

#### Access

R/W.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–0 | IE7–IE0 | 1: that channel's terminal count interrupts (IRQH bit 0) |

#### Reset

`$00`: /RESET clears it.

#### Status

**proposed**

Emulated since OODOS 0.21 (revision 3).

#### Notes

The controller pulls its interrupt while STATUS AND IEN isn't 0, so clearing the STATUS bit, or the IEN bit, ends
it. `DMA_CH0`–`DMA_CH7` name the bits. Under OODOS only channel 2's bit is ever set, and only while a stream's buffer
moves on it; the warm boot and the dispatcher's DEAFEN turn every other bit off and clear its STATUS bit. Channel
7's stays clear: the millisecond mirror's terminal count each millisecond interrupts nothing. Break clears IEN.

<a id="reg-c41e"></a>
### $C41E DMA_ACTIVE: the channels armed

#### Equates

`DMA_ACTIVE`

#### Module

8, the DMA controller

#### Access

R. Writes are ignored.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–0 | ACT7–ACT0 | that channel's CTRL ENABLE ([`$C407`](#reg-c407)) |

#### Reset

`$00`.

#### Status

**proposed**

Emulated since OODOS 0.21 (revision 3).

#### Notes

One read answers "is the channel busy" for all eight. A bit clears with its ENABLE: at terminal count without AUTO,
by ABORT, or by a CTRL write of 0.

<a id="reg-c47e"></a>
### $C47E DMA_CONTROL: the whole controller's control

#### Equates

`DMA_CONTROL`

#### Module

8, the DMA controller

#### Access

R/W.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | | 0: writes ignored |
| 6–4 | BURST | the CPU gets a cycle back every 2^BURST transfers (a byte, or a word with WIDE); 7: no limit |
| 3–1 | | 0: writes ignored (revision 2's SELECT) |
| 0 | ENABLE | 1: the master enable. 0: no channel runs, and no poll |

#### Reset

`$70`: no limit, and off.

#### Status

**proposed**

Emulated as step B2; no SELECT since OODOS 0.21.

#### Notes

backplane.inc names `DMA_ON` (`$71`: on, no limit) and `DMA_MASTER` (`$01`). The BIOS writes `DMA_ON` in VINIT at
boot, with the video card, and the SD boot's read writes it again and leaves it, so under the monitor CONTROL reads
`$71`; Break leaves it as it was. OODOS's BIOS sets the master enable at its cold boot and leaves it on; only the
Disk II's write loop turns it off, and puts CONTROL back after. Apple II mode's fills write `DMA_ON`, and the /RESET
that enters the mode puts back `$70`. BURST limits demand and block transfers and memory-to-memory copies; a single
transfer gives a cycle back after every transfer whatever it says.

<a id="reg-c47f"></a>
### $C47F DMA_ID: the controller's ID

#### Equates

`DMA_ID`

#### Module

8, the DMA controller

#### Access

R.

#### Bits

All: the type, module 8, in bits 7–4, and the revision, 3, in bits 3–0. `DMA_ID_V3`.

#### Reset

`$83`.

#### Status

**proposed**

Emulated as step B2; revision 3 since OODOS 0.21.

#### Notes

The BIOS, OODOS and SYSINFO take `$83` exactly: any other ID reads as no controller.

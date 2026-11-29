# 9 Serial and the VIA

The serial card (module 6, `$C300`, ID `$61`): COM1, COM2 and LPT on a TL16C552A, the card's own registers, and the
W65C22S VIA at `$C340` with the two joystick ports.

The design record, for the reasons: [hw/design.md, "The VIA and the joystick
ports"](../../hw/design.md#the-via-and-the-joystick-ports).

## COM1, COM2 and LPT

Status: **emulated**

The serial card has a TI TL16C552A: two 16550-style UARTs with 16-byte FIFOs, and a bidirectional parallel port.
They are COM1, COM2 and LPT, as on a PC. A 1.8432 MHz crystal gives the PC's divisors, so 1 is 115,200 baud, 6 is
19,200 and 12 is 9,600. A CPLD turns the 65C02's bus into the chip's /IOR and /IOW, and adds the card's own
registers ([hw/design.md, "Input and Ports"](../../hw/design.md#input-and-ports)). COM1 is the console's serial
line: the terminal app's terminal, or the WebUI's Terminal. COM2 has no host connection in the emulator yet.

The block:

| Range | What |
|---|---|
| `$C300–$C307` | COM1's eight registers, in the PC's order ([COM1](#reg-c300)) |
| `$C308–$C30F` | COM2's, the same ([COM2](#reg-c308)) |
| `$C310–$C312` | LPT: data, status and control, as at a PC's LPT base ([LPT](#reg-c310)) |
| `$C320–$C324` | the card's registers: DMASEL1, DMASEL3, INTSTAT, LPTCTL, DMASTREAM |
| `$C340–$C34F` | the VIA ([below](#the-via-and-the-joystick-ports)) |
| `$C37F` | the card's ID, `$61` ([SER_ID](#reg-c37f)) |

Every other address in the block reads `$FF`, and a write there does nothing. The chip's registers keep the PC's
layout, so a 16550 or LPT driver needs only its base address changed; `backplane.inc` names the bases (`COM1`,
`COM2`, `LPT`) and the registers' offsets (`UART_LSR`, `LPT_STATUS` and so on), so COM1's line status is
`COM1 + UART_LSR`.

**A UART.** Each of COM1 and COM2 is a 16550: RBR and THR at offset 0 (DLL while LCR's DLAB, bit 7, is set), IER at
1 (DLM with DLAB), IIR (read) and FCR (write) at 2, then LCR, MCR, LSR, MSR and SCR. With FCR's bit 0 set the FIFOs
are 16 bytes each way, the receive interrupt coming at the trigger FCR's bits 7–6 choose, 1, 4, 8 or 14 bytes, or
after 4 character times with fewer waiting and none read (IIR `$0C`, the timeout). A byte's parity, framing and break
flags travel with it and show in LSR when it reaches the FIFO's top; a byte that arrives with the receive FIFO full
is lost, setting LSR's OE, and the FIFO keeps what it has. IIR gives the most important source: line status, then
data or the timeout, then the transmit FIFO empty, then the modem lines. MCR's OUT2 (bit 3) lets a UART's interrupt
out to IRQL; its bit 4 turns the line back on itself (loopback: what is sent comes back, nothing reaches the far
end). The chip has no automatic flow control: RTS and CTS are software's.

The card's own registers:

- **DMASEL1** (`$C320`) chooses what drives the card's first DMA stream, stream 0: 0 nothing, 1 COM1 receiving,
  2 COM1 sending, 3 COM2 receiving, 4 COM2 sending, 5 LPT sending. **DMASEL3** (`$C321`) does the same for a second
  stream, stream 1. On the first design these were the requests of DMA channels 1 and 3; on the new bus the card
  has one request, by its module 6, and the names stay.
- **DMASTREAM** (`$C324`, B2's design): bit 0 says which stream the card's DMA request and its fly-by data register
  follow, 0 DMASEL1's, 1 DMASEL3's. Bits 7–1 read 0; it resets to 0. One stream runs at a time
  ([hw/design.md](../../hw/design.md#the-serial-cards-stream-select)). The stream registers take bytes, as the
  TL16C552A's registers are 8 bits.
- **INTSTAT** (`$C322`) says which part is interrupting: bit 0 COM1, bit 1 COM2, bit 2 LPT, bit 3 the VIA. Any of
  them pulls IRQL bit 6. The enables stay in the chip's own registers and the VIA's
  ([chapter 4](04-interrupts.md#the-serial-cards-intstat)).
- **LPTCTL** (`$C323`) bit 0, AUTOSTROBE: with DMA, the card strobes the printer for each byte itself, since the
  chip's parallel port has no DMA request of its own.
- **ID** (`$C37F`) is the card's type and revision, `$61` ([chapter 1](01-overview.md#slots-and-module-ids)).

**Serial DMA.** The UARTs' ready outputs drive the card's request for the stream DMASTREAM names, as its DMASEL
picks: the card pulls /DREQ and answers the controller's poll on D6, its module's line. With FCR's bit 3 set (DMA
mode 1) a receive stream asks at the trigger or the timeout and until the FIFO is empty, and a transmit stream while
the FIFO has room; with it clear, a receive stream asks while a byte waits and a transmit stream while the FIFO is
empty. In a grant cycle naming module 6 the card's CPLD selects that stream's data register, so the transfer is
fly-by ([chapter 5](05-dma.md#transfers-for-a-card)). The channel that serves it is the one whose CARD names
module 6; none does from reset (channel 1's is the video card's, channel 3's none), so the driver writes CARD on the
channel it uses, with WIDE 0: the card's registers take bytes ([16-bit transfers](05-dma.md#16-bit-transfers)). A
receive ring buffer is that channel in AUTO mode, with the program reading the channel's current address to see
how far it has got. Nothing in OODOS uses the card's DMA yet.

**Timing.** The chip needs its strobes longer than PHI2's high time, so every access to the card takes one wait
state, by /WAIT, which the north bridge turns into RDY for the CPU and the DMA controller obeys in its grants
([chapter 5](05-dma.md#the-controller)). The design adds a second when accesses come back to back; the emulator
doesn't model that one, and gives the CPLD's own registers the chip's wait too. The VIA takes none. In Apple II mode
the whole block is hidden. The backplane's /RESET reaches the chip: IER, LCR, MCR and FCR go to 0, both FIFOs are
emptied, LSR reads `$60`; the divisor latches and SCR keep their values.

**The BIOS** sets COM1 up at boot and each time the monitor starts, after BRK and Break too (backplane.inc's
`SERSET`): 19,200 baud (the divisor 6), 8 data bits, no parity, 1 stop bit, the FIFOs on and emptied, DTR, RTS and
OUT2 on, and its interrupts off. It polls LSR's DR (bit 0) for keys and reads RBR, and before each byte it sends it
waits for LSR's THRE (bit 5), the transmit FIFO empty. ECHO sends a byte so:

<!-- listing: ../../backplane/bios/wozmon.s:183-194 -->
```
; COM1's transmit FIFO: wait for it to be empty (THRE), then the character
; into it, so ECHO costs a few cycles while the line keeps up and a character
; time when it doesn't. A, X and Y are kept for the callers.
ECHO:
                JSR     VPUTC          ; The VGA screen (keeps A, X and Y).
                PHA                    ; Save A.
TXWAIT:         LDA     COM1 + UART_LSR
                AND     #UART_LSR_THRE ; Transmit FIFO empty?
                BEQ     TXWAIT         ; No: wait.
                PLA                    ; Restore A.
                STA     COM1 + UART_THR ; Output character.
ECHOED:         RTS                    ; Return.
```

OODOS's BIOS does the same for its TTY device, and takes the line's bytes by COM1's data interrupt into a ring of
255 ([chapter 4](04-interrupts.md#under-oodos)) ([hw/oodos.md, "BIOS"](../../hw/oodos.md#bios)).

## The VIA and the joystick ports

Status: **emulated**

A WDC W65C22S VIA sits on the serial card at `$C340–$C34F`: two 8-bit ports, two 16-bit timers, a shift register
and four control lines. On the OO-1 its ports are the two joystick ports, and its timers are the machine's only
timers that interrupt at any rate. It runs at the CPU's clock with no wait states. Its interrupt pulls IRQL bit 6,
which it shares with the card's UARTs and LPT; INTSTAT's bit 3 says it is the VIA
([chapter 4](04-interrupts.md#the-serial-cards-intstat)).

The registers are in WDC's order: the ports and their directions at `$0–$3`, timer 1 at `$4–$7`, timer 2 at
`$8–$9`, then SR, ACR, PCR, IFR and IER, and port A again at `$F` ([Registers](#registers)).

**Under OODOS,** the VIA's IER and IFR are OODOS's, and its ACR but for timer 1's mode bits
([AGENTS.md](../../AGENTS.md)). **Since OODOS 0.16 timer 1 is the program's, polled:** its counter, its latches,
ACR's bits 7–6 (the rest of ACR kept as read) and its IFR flag, never its IER bit; OODOS's tick is the north
bridge's ([chapter 11](11-north-bridge-and-rtc.md#the-timebase)), and its cold boot and warm boot turn every VIA
interrupt off and put ACR to 0 ([the Programmer's Guide, chapter 8](../oodos-programmers-guide/08-game-services.md#the-clocks)). Timer 2, the ports and the shift register are to be the program's,
through OODOS: [hw/oolib.md, "The VIA is shared"](../../hw/oolib.md#the-via-is-shared). Since L2, while a program
has an event area of layout 2 open, OODOS reads the joysticks at every tick: port A by its no-handshake register
(`$C34F`), port B by IORB, which clears CB1's and CB2's flags as any read of it does.

### The joysticks

Status: **emulated**

Joystick 1 is port A's bits 0–4, joystick 2 port B's: up, down, left, right and fire, from bit 0. Each switch
closes to ground, so **a bit reads 0 while it is pressed**. The other lines, bits 5–7 of both ports, read 1. With
nothing pressed, or no stick plugged in, a port reads `$FF`.

A game reads a stick with one load: ORA (`$C341`) for joystick 1 or ORB (`$C340`) for joystick 2, then `AND #$1F`,
which gives `$1F` with nothing pressed. Leave both DDRs at `$00`, every line an input, as reset leaves them. A
joystick line set as an output fights the switch: port A then reads 0 while it is pressed, whatever ORA holds, and
port B reads what ORB holds.

In the WebUI, gamepads drive the sticks, and the keyboard can too once Settings turns it on. The terminal app has no
joystick; its debugger's `joy 1 uf` holds joystick 1 up with fire pressed, `joy 1 -` lets go, and `joy` shows both.

### The timers

Status: **emulated**

Both timers count down once a cycle of the CPU's clock: 8.18 MHz in native mode, a count every 122.2 ns. They count
cycles, so at the emulator's slower clocks a count takes longer in time and the same in cycles.

**Timer 1** has a 16-bit counter and a 16-bit latch.

- Write the latch's low byte to T1L-L (`$C346`) or T1C-L (`$C344`), which are the same on a write. Writing T1C-H
  (`$C345`) puts the high byte in the latch, copies the latch into the counter, clears the timer's flag and starts
  it. Writing T1L-H (`$C347`) sets the latch's high byte and clears the flag, and starts nothing.
- With N in the counter, the flag (IFR bit 6) is set N + 1.5 cycles after the write to T1C-H: a read N + 2 cycles
  after it is the first to see it.
- **One-shot** (ACR bit 6 clear) sets the flag once. The counter rolls over to `$FFFF` and counts on, and sets the
  flag again only after the next write to T1C-H.
- **Free-running** (ACR bit 6 set) reloads the counter from the latch at each time-out and sets the flag each time:
  a period of N + 2 cycles. It needs no write to T1C-H to start: setting the bit is enough, and the flag comes at
  the counter's next roll-over. A new latch takes effect at the next reload. A 1 kHz tick is a latch of 8,179, 8,181
  cycles (HZ / 1000 less 2; `FT_INFO` gives HZ).
- **PB7** (ACR bit 7): port B's bit 7 reads timer 1's output instead of ORB, whatever DDRB says. In one-shot mode it
  is low from the write to T1C-H until the time-out; in free-running mode it changes at each time-out, a square wave.
  On this card PB7 goes nowhere, so a program sees it only in ORB.
- Reading T1C-L clears the flag. Reading T1C-H, T1L-L or T1L-H clears nothing.

**Timer 2** is one-shot only, with an 8-bit latch for its low byte.

- Write T2C-L (`$C348`) with the low byte, then T2C-H (`$C349`) with the high: that loads the counter, clears the
  flag (IFR bit 5) and starts it. The flag comes once, with timer 1's one-shot timing.
- Reading T2C-L clears the flag; reading T2C-H doesn't.
- **Counting pulses** (ACR bit 5): the counter stops counting cycles and counts falling edges on PB6 instead, and
  sets the flag after N of them. On this card PB6 is held high and nothing pulses it, so in this mode timer 2
  stands still.

The longest one-shot is 65,535 + 2 cycles, about 9.2 ms.

### The shift register and the control lines

Status: **emulated**

**The shift register isn't modelled.** SR is a byte that reads back what was written, and its flag (IFR bit 2) is
never set. ACR's bits 2–4, its mode, are stored and do nothing.

**CA1, CA2, CB1 and CB2 aren't connected.** PCR is stored, and its edge and input settings are modelled, but
nothing on the card drives the lines, so their flags (IFR bits 0, 1, 3 and 4) are never set. Reading or writing ORA
or ORB clears the CA or CB flags, as on the chip, and `$C34F` reads and writes port A without clearing them.

ACR's bits 0–1, latching the ports' inputs, are stored and do nothing: a port read always reads the lines as they
are.

So on this card only the two timers ever set a flag.

### The VIA's interrupts

Status: **emulated**

The VIA pulls IRQL bit 6 while a flag in IFR is set and its bit in IER is set too. IFR's bit 7 reads 1 then, so a
handler that finds IRQL bit 6 low reads SER_INTSTAT: its bit 3 says the VIA, whose IFR then says which flag. It
clears a flag by the access that clears it, or by writing a 1 to its IFR bit.

IER is written with bit 7 saying what to do: 1 sets the IER bits that are 1 in the byte, 0 clears them. `$7F` turns
every VIA interrupt off; `$C0` turns on timer 1's.

**The BIOS touches only IER.** Since BIOS 0.11 Break writes `$7F` to VIA_IER, so an interrupt a program left on
can't follow it into the monitor or the next program ([chapter 4](04-interrupts.md#irq-and-nmi)). The rest it
leaves: the timers run on and IFR keeps its flags.

### Reset

Status: **emulated**

/RESET clears ORA, ORB, both DDRs, ACR, PCR, IFR and IER: every line an input, timer 1 one-shot with PB7 a port
line, no flags and no enables. The timers' counters and latches, and SR, keep their values, and the counters run on.
Neither timer sets its flag again until a program loads it, except timer 1 in free-running mode: a program that
writes `$40` to ACR and loads nothing gets timer 1's flag at the counter's next roll-over, and then every latch + 2
cycles. The reset button, START, Ctrl-Reset and entering Apple II mode all pulse /RESET. At power-on the counters
and latches are `$FFFF` and SR is `$00`.

The BIOS writes the VIA only at Break, so that is how it is under the monitor after a reset; Break then turns IER
off and changes nothing else.

In Apple II mode the VIA is out of reach, with the rest of the I/O hole
([chapter 2](02-memory-and-banking.md#the-io-hole)). Entering the mode cleared its IER, so it can't interrupt there.

### The user port

Status: **proposed**

The design brings the VIA's spare lines out to a 2×10 header: PA5–PA7 and PB5–PB7, with PB6 as timer 2's pulse
input and PB7 as timer 1's output, and CA1, CA2, CB1 and CB2 for handshakes and the shift register. It is for
hobby hardware: an LCD, a sensor, a second keyboard. hw/oolib.md has a call to claim it, so that only one program
drives it at a time ([hw/oolib.md, "The user port"](../../hw/oolib.md#the-user-port)).

In the emulator the joysticks take both ports, and nothing else can be put on the VIA. The user port's lines read
1 and go nowhere.

## Registers

Status: **emulated**

<a id="reg-c300"></a>
### $C300 COM1: the first UART, the console's serial line

#### Equates

`COM1`

#### Module

6, the serial card

#### Access

R/W, by offset: `COM1 + UART_LSR` is its line status. The eight registers below.

#### Bits

| Offset | Name | Access | What |
|---|---|---|---|
| 0 | RBR / THR (`UART_RBR`, `UART_THR`) | R / W | the receive FIFO's next byte; a write goes into the transmit FIFO. With LCR's DLAB, DLL (`UART_DLL`), the divisor's low byte |
| 1 | IER (`UART_IER`) | R/W | bits 0–3: data and the timeout (`UART_IER_DATA`), the transmit FIFO empty (`UART_IER_THRE`), line status, modem status. With DLAB, DLM (`UART_DLM`) |
| 2 | IIR / FCR (`UART_IIR`, `UART_FCR`) | R / W | IIR: bit 0 clear while a source is pending, bits 3–1 which ($06 line status, $04 data, $0C timeout, $02 THR empty, $00 modem), bits 7–6 11 with the FIFOs on. FCR, write only: bit 0 the FIFOs on (`UART_FCR_ON`), 1 the receive FIFO emptied (`UART_FCR_RXRST`), 2 the transmit FIFO (`UART_FCR_TXRST`), 3 DMA mode 1, 7–6 the trigger, 1, 4, 8 or 14 bytes |
| 3 | LCR (`UART_LCR`) | R/W | bits 1–0 the data bits less 5, 2 two stop bits (1.5 with 5 data bits), 3 parity on, 4 even, 5 stick, 6 break, 7 DLAB (`UART_LCR_DLAB`). `UART_LCR_8N1` is `$03` |
| 4 | MCR (`UART_MCR`) | R/W | bit 0 DTR, 1 RTS, 2 OUT1, 3 OUT2 (lets the interrupt out), 4 loopback; bits 7–5 read 0 (no automatic flow control) |
| 5 | LSR (`UART_LSR`) | R | bit 0 DR (a byte waiting), 1 OE, 2 PE, 3 FE, 4 BI (the byte at the FIFO's top), 5 THRE (the transmit FIFO empty), 6 TEMT (and the shift register), 7 an error somewhere in the FIFO. Reading it clears bits 1–4 |
| 6 | MSR (`UART_MSR`) | R | bits 3–0 the changes since the last read (CTS, DSR, RI's trailing edge, DCD), bits 7–4 CTS, DSR, RI, DCD now. Reading it clears bits 3–0 |
| 7 | SCR (`UART_SCR`) | R/W | scratch |

#### Reset

IER, LCR, MCR and FCR `$00`, IIR `$01`, LSR `$60`, both FIFOs empty; DLL, DLM and SCR keep their values. Under the monitor: 19,200 baud 8-N-1 (DLL 6), FCR `$01` (the FIFOs on, not emptied: a key typed ahead is kept), MCR `$0B` (DTR, RTS, OUT2), IER 0.

#### Status

**emulated**

#### Notes

The console. The BIOS's key routine polls LSR's DR and reads RBR:

<!-- listing: ../../backplane/bios/input.s:27-33 -->
```
KEYHIT:
                LDA     COM1 + UART_LSR
                AND     #UART_LSR_DR   ; a serial key?
                BEQ     @usb
                LDA     COM1 + UART_RBR
                SEC
                RTS
```

The chip needs 425 ns between reading RBR and reading LSR or IIR with the FIFOs on; a load and its wait state take longer. Under OODOS its data interrupt fills the receive ring ([hw/oodos.md, "The serial receive buffer"](../../hw/oodos.md#the-serial-receive-buffer)).

<a id="reg-c308"></a>
### $C308 COM2: the second UART

#### Equates

`COM2`

#### Module

6, the serial card

#### Access

R/W, by offset, as [COM1](#reg-c300).

#### Bits

As COM1's.

#### Reset

As COM1's. The monitor leaves it as /RESET does.

#### Status

**emulated**

#### Notes

No host connection in the emulator yet: a program reaches it in loopback (MCR bit 4), as the diagnostics' SR4 does.

<a id="reg-c310"></a>
### $C310 LPT: the parallel port

#### Equates

`LPT`

#### Module

6, the serial card

#### Access

R/W, by offset: `LPT + LPT_DATA` (0), `LPT + LPT_STATUS` (1, read only), `LPT + LPT_CTRL` (2).

#### Bits

| Offset | Name | What |
|---|---|---|
| 0 | data | the byte to the printer; with control bit 5 set, a read gives the port's input |
| 1 | status | bit 7 not BUSY, 6 ACK high, 5 PE, 4 SLCT, 3 not ERROR, 2 the ACK interrupt (0 while it is latched; a status read clears it) |
| 2 | control | bit 0 STROBE, 1 AUTOFD, 2 INIT high (0 resets the printer), 3 SLIN, 4 the ACK interrupt on, 5 the direction (1: input) |

#### Reset

Data and control `$00`.

#### Status

**emulated**

#### Notes

With no printer SLCT and not-ERROR read 0. The emulator's printer latches the byte on STROBE, holds BUSY a while, then pulses ACK. The emulator's machine file can put a cable with nothing at its end on the port (`lpt=nocable`: the status inputs pulled up, BUSY, PE, SLCT and not-ERROR high) or a printer out of paper (`lpt=paperout`: BUSY, PE and SLCT high, ERROR asserted); OODOS drops LST:'s bytes for either, and gives a printer that stays BUSY about a second a byte. OODOS writes control `$0C` (INIT high, SELECT IN asserted: the printer selected, as a PC's driver does) and strobes with `$0D`.

<a id="reg-c320"></a>
### $C320 SER_DMASEL1: stream 0's source

#### Equates

`SER_DMASEL1`

#### Module

6, the serial card

#### Access

R/W

#### Bits

| Bits | Meaning |
|---|---|
| 2–0 | 0 none, 1 COM1 receive, 2 COM1 transmit, 3 COM2 receive, 4 COM2 transmit, 5 LPT; 6 and 7 none |
| 7–3 | read 0 |

#### Reset

`$00`

#### Status

**emulated**

#### Notes

Stream 0 is the one DMASTREAM 0 picks ([above](#com1-com2-and-lpt)).

<a id="reg-c321"></a>
### $C321 SER_DMASEL3: stream 1's source

#### Equates

`SER_DMASEL3`

#### Module

6, the serial card

#### Access

R/W

#### Bits

As DMASEL1's.

#### Reset

`$00`

#### Status

**emulated**

#### Notes

Stream 1, DMASTREAM 1's.

<a id="reg-c322"></a>
### $C322 SER_INTSTAT: which part is interrupting

#### Equates

`SER_INTSTAT`

#### Module

6, the serial card

#### Access

R

#### Bits

| Bit | Meaning |
|---|---|
| 0 | COM1 (`SER_INT_COM1`) |
| 1 | COM2 (`SER_INT_COM2`) |
| 2 | LPT (`SER_INT_LPT`) |
| 3 | the VIA (`SER_INT_VIA`) |
| 7–4 | 0 |

#### Reset

`$00`

#### Status

**emulated**

#### Notes

Any of them pulls IRQL bit 6. A UART shows here only with its OUT2 on.

<a id="reg-c323"></a>
### $C323 SER_LPTCTL: the LPT's DMA

#### Equates

`SER_LPTCTL`

#### Module

6, the serial card

#### Access

R/W

#### Bits

| Bit | Meaning |
|---|---|
| 0 | AUTOSTROBE: a DMA grant to the LPT latches the byte and strobes it; the card asks while a printer is on line and not BUSY |
| 7–1 | 0 |

#### Reset

`$00`

#### Status

**emulated**

#### Notes

The chip's port has no DMA request of its own.

<a id="reg-c324"></a>
### $C324 SER_DMASTREAM: the stream the card's DMA follows

#### Equates

`SER_DMASTREAM`

#### Module

6, the serial card

#### Access

R/W

#### Bits

| Bit | Meaning |
|---|---|
| 0 | 0 DMASEL1's, 1 DMASEL3's |
| 7–1 | 0 |

#### Reset

`$00`

#### Status

**emulated**

#### Notes

One stream at a time.

<a id="reg-c37f"></a>
### $C37F SER_ID: the card's ID

#### Equates

`SER_ID`

#### Module

6, the serial card

#### Access

R

#### Bits

`$61` (`SER_ID_V1`): module 6, revision 1.

#### Reset

`$61`

#### Status

**emulated**

#### Notes

HW_PROBE and the diagnostics' SR1 read it.

<a id="reg-c340"></a>
### $C340 VIA_ORB: port B, joystick 2

#### Equates

`VIA`, `VIA_ORB`

#### Module

6, the serial card

#### Access

R/W. A read gives ORB's bits where DDRB has outputs and the lines where it has inputs; with ACR bit 7 set, bit 7 is
timer 1's output. A write sets ORB. Either clears IFR's CB1 flag, and its CB2 flag unless PCR has CB2 as an
independent input.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–5 | PB7–PB5 | 1: the user port's lines, not connected. PB7 is timer 1's output with ACR bit 7 |
| 4 | FIRE | joystick 2's fire: 0 pressed |
| 3 | RIGHT | 0: pressed |
| 2 | LEFT | 0: pressed |
| 1 | DOWN | 0: pressed |
| 0 | UP | 0: pressed |

#### Reset

ORB `$00`. With DDRB `$00` a read gives the lines: `$FF` with nothing pressed.

#### Status

**emulated**

#### Notes

`AND #$1F` leaves the stick ([above](#the-joysticks)).

<a id="reg-c341"></a>
### $C341 VIA_ORA: port A, joystick 1

#### Equates

`VIA_ORA`

#### Module

6, the serial card

#### Access

R/W. A read gives the lines, outputs included: an output bit reads what ORA drives, or 0 while its switch is
pressed. A write sets ORA. Either clears IFR's CA1 flag, and its CA2 flag unless PCR has CA2 as an independent
input.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–5 | PA7–PA5 | 1: the user port's lines, not connected |
| 4 | FIRE | joystick 1's fire: 0 pressed |
| 3 | RIGHT | 0: pressed |
| 2 | LEFT | 0: pressed |
| 1 | DOWN | 0: pressed |
| 0 | UP | 0: pressed |

#### Reset

ORA `$00`. With DDRA `$00` a read gives the lines: `$FF` with nothing pressed.

#### Status

**emulated**

#### Notes

`LDA VIA_ORA`, `AND #$1F` reads joystick 1. VIA_ORA_NH (`$C34F`) reads the same without touching the flags.

<a id="reg-c342"></a>
### $C342 VIA_DDRB: port B's directions

#### Equates

`VIA_DDRB`

#### Module

6, the serial card

#### Access

R/W.

#### Bits

All: one bit for each of port B's lines. 1: an output, 0: an input.

#### Reset

`$00`: every line an input.

#### Status

**emulated**

#### Notes

Leave bits 0–4 at 0: they are joystick 2's switches ([above](#the-joysticks)). With ACR bit 7 set, PB7 is timer 1's
whatever bit 7 says.

<a id="reg-c343"></a>
### $C343 VIA_DDRA: port A's directions

#### Equates

`VIA_DDRA`

#### Module

6, the serial card

#### Access

R/W.

#### Bits

All: one bit for each of port A's lines. 1: an output, 0: an input.

#### Reset

`$00`: every line an input.

#### Status

**emulated**

#### Notes

Leave bits 0–4 at 0: they are joystick 1's switches.

<a id="reg-c344"></a>
### $C344 VIA_T1CL: timer 1's counter, low byte

#### Equates

`VIA_T1CL`

#### Module

6, the serial card

#### Access

R/W. A read gives the counter's low byte and clears timer 1's flag (IFR bit 6). A write sets the latch's low byte,
as T1L-L does, and starts nothing.

#### Bits

All: the low byte.

#### Reset

Kept through /RESET: the counter runs on. At power-on it is `$FFFF`, counting down.

#### Status

**emulated**

#### Notes

See [the timers](#the-timers).

<a id="reg-c345"></a>
### $C345 VIA_T1CH: timer 1's counter, high byte

#### Equates

`VIA_T1CH`

#### Module

6, the serial card

#### Access

R/W. A read gives the counter's high byte, and clears nothing. A write sets the latch's high byte, copies the latch
into the counter, clears timer 1's flag and starts the timer; with ACR bit 7, PB7 goes low.

#### Bits

All: the high byte.

#### Reset

Kept through /RESET: the counter runs on.

#### Status

**emulated**

#### Notes

Write the low byte first, then this one. The flag comes N + 1.5 cycles after this write, N being the 16-bit value
loaded.

<a id="reg-c346"></a>
### $C346 VIA_T1LL: timer 1's latch, low byte

#### Equates

`VIA_T1LL`

#### Module

6, the serial card

#### Access

R/W. A read gives the latch's low byte; a write sets it. Neither touches the flag or the counter.

#### Bits

All: the low byte of the value the counter is loaded with.

#### Reset

Kept through /RESET. `$FF` at power-on.

#### Status

**emulated**

<a id="reg-c347"></a>
### $C347 VIA_T1LH: timer 1's latch, high byte

#### Equates

`VIA_T1LH`

#### Module

6, the serial card

#### Access

R/W. A read gives the latch's high byte. A write sets it and clears timer 1's flag, and doesn't load the counter.

#### Bits

All: the high byte of the value the counter is loaded with.

#### Reset

Kept through /RESET. `$FF` at power-on.

#### Status

**emulated**

#### Notes

In free-running mode, a latch written here and at T1L-L takes effect at the next time-out, so a running tick changes
its rate without a gap.

<a id="reg-c348"></a>
### $C348 VIA_T2CL: timer 2's counter, low byte

#### Equates

`VIA_T2CL`

#### Module

6, the serial card

#### Access

R/W. A read gives the counter's low byte and clears timer 2's flag (IFR bit 5). A write sets the low-byte latch,
which the next write to T2C-H loads.

#### Bits

All: the low byte.

#### Reset

Kept through /RESET: the counter runs on. At power-on the counter is `$FFFF` and the latch `$FF`.

#### Status

**emulated**

<a id="reg-c349"></a>
### $C349 VIA_T2CH: timer 2's counter, high byte

#### Equates

`VIA_T2CH`

#### Module

6, the serial card

#### Access

R/W. A read gives the counter's high byte, and clears nothing. A write loads the counter with this byte and the
low-byte latch, clears timer 2's flag and starts the timer.

#### Bits

All: the high byte.

#### Reset

Kept through /RESET: the counter runs on.

#### Status

**emulated**

#### Notes

One-shot: the flag comes once, with timer 1's timing. With ACR bit 5 the counter counts PB6's falling edges instead,
and on this card none come ([above](#the-timers)).

<a id="reg-c34a"></a>
### $C34A VIA_SR: the shift register

#### Equates

`VIA_SR`

#### Module

6, the serial card

#### Access

R/W. A read or a write clears IFR's SR flag (bit 2). Nothing is shifted.

#### Bits

All: the byte last written.

#### Reset

Kept through /RESET. `$00` at power-on.

#### Status

**emulated**

#### Notes

The shift register isn't modelled: SR is a plain byte, and its flag is never set
([above](#the-shift-register-and-the-control-lines)). hw/design.md has it shift on CB1 and CB2, which the design's
card brings out to the user port.

<a id="reg-c34b"></a>
### $C34B VIA_ACR: the auxiliary control register

#### Equates

`VIA_ACR`

#### Module

6, the serial card

#### Access

R/W.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | T1PB7 | 1: PB7 is timer 1's output |
| 6 | T1FREE | 1: timer 1 free-running, reloading from its latch; 0: one-shot |
| 5 | T2PULSE | 1: timer 2 counts PB6's falling edges; 0: it counts cycles |
| 4–2 | SRMODE | the shift register's mode. Stored, not modelled |
| 1 | PBLATCH | latch port B's inputs. Stored, not modelled |
| 0 | PALATCH | latch port A's inputs. Stored, not modelled |

#### Reset

`$00`: timer 1 one-shot with PB7 a port line, timer 2 counting cycles.

#### Status

**emulated**

#### Notes

Under OODOS, ACR is OODOS's ([AGENTS.md](../../AGENTS.md)): it holds both timers' modes, so a program writing it
could stop the system tick that OODOS is to run on timer 1.

<a id="reg-c34c"></a>
### $C34C VIA_PCR: the peripheral control register

#### Equates

`VIA_PCR`

#### Module

6, the serial card

#### Access

R/W.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7–5 | CB2 | CB2's mode. Bit 7 clear, an input: bit 6 1 for a rising edge, 0 a falling one; bit 5 1 for an independent input, whose flag port B's accesses leave alone. `%110` held low, `%111` held high. `%100` and `%101`, the handshake and the pulse, aren't modelled |
| 4 | CB1 | 1: CB1's flag on a rising edge; 0: on a falling one |
| 3–1 | CA2 | CA2's mode, as CB2's, for port A |
| 0 | CA1 | 1: CA1's flag on a rising edge; 0: on a falling one |

#### Reset

`$00`.

#### Status

**emulated**

#### Notes

CA1, CA2, CB1 and CB2 aren't connected on this card, so no edge ever comes and the outputs go nowhere. What PCR
still changes is which flags a port access clears.

<a id="reg-c34d"></a>
### $C34D VIA_IFR: the interrupt flags

#### Equates

`VIA_IFR`

#### Module

6, the serial card

#### Access

R/W. A write clears each flag whose bit is 1; bit 7 is ignored.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | IRQ | 1: a flag that IER enables is set, and the VIA is pulling IRQL bit 6 |
| 6 | T1 | timer 1 timed out |
| 5 | T2 | timer 2 timed out |
| 4 | CB1 | an edge on CB1: never, on this card |
| 3 | CB2 | an edge on CB2: never |
| 2 | SR | the shift register: never |
| 1 | CA1 | an edge on CA1: never |
| 0 | CA2 | an edge on CA2: never |

#### Reset

`$00`.

#### Status

**emulated**

#### Notes

A flag is set whether or not IER enables it, so a program can poll a timer here with its interrupt off. Each flag
also clears by the access that serves it: T1 by reading T1C-L or writing T1C-H or T1L-H, T2 by reading T2C-L or
writing T2C-H. Under OODOS, IFR is OODOS's.

<a id="reg-c34e"></a>
### $C34E VIA_IER: the interrupt enables

#### Equates

`VIA_IER`

#### Module

6, the serial card

#### Access

R/W. A write with bit 7 set sets the enables whose bits are 1; with bit 7 clear, it clears them. The other enables
are left alone. A read gives the enables, with bit 7 as 1.

#### Bits

| Bit | Name | Meaning |
|---|---|---|
| 7 | SET | write: 1 set, 0 clear. Reads 1 |
| 6 | T1 | timer 1 |
| 5 | T2 | timer 2 |
| 4 | CB1 | CB1 |
| 3 | CB2 | CB2 |
| 2 | SR | the shift register |
| 1 | CA1 | CA1 |
| 0 | CA2 | CA2 |

#### Reset

Reads `$80`: every interrupt off.

#### Status

**emulated**

#### Notes

The BIOS's Break writes `$7F` here, since BIOS 0.11 ([chapter 4](04-interrupts.md#irq-and-nmi)). Under OODOS, IER
is OODOS's.

<a id="reg-c34f"></a>
### $C34F VIA_ORA_NH: port A, without handshake

#### Equates

`VIA_ORA_NH`

#### Module

6, the serial card

#### Access

R/W. The same as VIA_ORA (`$C341`), except that neither a read nor a write touches the CA1 and CA2 flags.

#### Bits

The same as [VIA_ORA](#reg-c341)'s: joystick 1 on bits 0–4, 0 pressed.

#### Reset

ORA `$00`; a read gives `$FF` with nothing pressed.

#### Status

**emulated**

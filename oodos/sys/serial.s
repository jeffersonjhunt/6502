; The serial line's receive buffer (hw/oodos.md, "OODOS: a receive buffer
; for the serial line"): a ring a port, filled by the dispatcher, emptied
; by the BIOS (TTYIST, TTYIN), and function 85, O_SERIAL, OOLIB's sixth
; area. COM1 alone for now, on the serial card's TL16C552A (OODOS 0.23),
; driven as a 16450 would be: the FIFOs on, the trigger 1 byte, the data
; interrupt alone, no flow control. Only RXPUT, SRPULL, RXFLUSH, RXDEAF and
; SERID6 (below) touch the chip.
;
; The ring: RXBUF's 256 bytes in the system block (sys.inc), 255 usable,
; head = tail empty. The producer (the interrupt, or SRPULL with interrupts
; off) writes only RXHEAD, the consumer (TTYIN) only RXTAIL, so neither
; turns interrupts off to move its own. Nothing is discarded: with the ring
; full the bytes stay in the chip's FIFO and its data interrupt goes off
; (RXFLG's RX_STOPPED); TTYIN, taking a byte, finds the interrupt off and
; pulls the chip's bytes in (SRPULL), the interrupt back on. Only the chip's
; overrun loses bytes, counted in RXLOST where its LSR's OE says so (at
; least one each). The warm boot and DEVINI empty the ring (RXFLUSH).
;
; Each arrival also counts in the event area's EV_RXCNT, if one is open.

.setcpu "65C02"
.include "sys.inc"
.include "oodos.inc"
.import DEAFEN, EVON, EVBLK, RETFF, PGET, PPUT
.importzp EVP, PX, T0, T1, T2, T3      ; the BDOS's (bdos.inc), for 85
.importzp VIAL                         ; irq.s's: the serial card is fitted (its ID, at CLKINIT)
.export SERID6, RXDEAF, SRPULL, RXFLUSH, F_SERIO
.export RXHEAD, RXTAIL, RXLOST, RXFLG

.segment "SYSBSS"
RXHEAD:         .res    1              ; the next slot the interrupt writes
RXTAIL:         .res    1              ; the next slot TTYIN reads
RXLOST:         .res    2              ; overruns the chip flagged (OE seen), since the last flush
RXFLG:          .res    1              ; RX_STOPPED: the ring full, COM1's data interrupt off

.segment "RES2"

; ID 6, not the tick alone (irq.s's DEAF62, R62_ID6): COM1's byte into the
; ring, if COM1 has one (its data interrupt, at the trigger of 1 byte, is
; then what is pending: another waiting interrupts again after the RTI); else
; DEAFEN, as before, which also puts back an IER a program changed. With the
; receiver stopped COM1 isn't interrupting (its data interrupt is off) and its
; bytes stay in its FIFO. With no serial card there is nothing to read:
; DEAFEN. Interrupts off.
SERID6:         BIT     VIAL
                BPL     @deaf          ; no serial card
                LDA     RXFLG
                BNE     @deaf
                LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BNE     RXPUT
@deaf:          JMP     DEAFEN

; COM1's byte into the ring, A its LSR as read with DR set; or, the ring
; full, the byte left in the FIFO, the data interrupt off, RX_STOPPED. The
; event area's EV_RXCNT counts it (W1 on the area's block and back, as TICK
; writes EV_MS). Interrupts off; W0 the system block. Uses A, X and Y.
RXPUT:          LDY     RXHEAD
                INY
                CPY     RXTAIL
                BEQ     @full
                AND     #UART_LSR_OE   ; the chip lost one before this (LSR's read cleared it)
                BEQ     @take
                INC     RXLOST
                BNE     @take
                INC     RXLOST + 1
@take:          LDX     RXHEAD
                LDA     COM1 + UART_RBR
                STA     RXBUF,X
                STY     RXHEAD
                LDA     EVON
                BEQ     @done
                LDX     NB_WIN1
                LDA     EVBLK
                STA     NB_WIN1
                LDY     #EV_RXCNT
                LDA     (EVP),Y
                INC     A
                STA     (EVP),Y
                STX     NB_WIN1
@done:          RTS
@full:          STZ     COM1 + UART_IER ; the data interrupt off (the only one OODOS enables)
                LDA     #RX_STOPPED
                STA     RXFLG
                RTS

; The receiver started again: not stopped, its interrupt on, then the bytes
; the FIFO holds taken while the ring has room (they raise nothing that
; isn't served here). From TTYIST and TTYIN (bios.s), with room in the
; ring; interrupts off.
SRPULL:         STZ     RXFLG
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
@more:          LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @done
                JSR     RXPUT
                LDA     RXFLG
                BEQ     @more
@done:          RTS

; The ring emptied, RXLOST 0, the receiver on, and what the chip held
; dropped: the warm boot's (WBDMA, after DEAFEN), DEVINI's and SR_FLUSH's.
; The FIFO's receive reset empties it whole, so a byte that comes during the
; flush is either dropped with it or arrives after, to be taken as new: no
; read leaves an interrupt behind (the 16550's sources are states, not a
; flag set apart from the data). LSR read last: an OE from before cleared.
RXFLUSH:        PHP
                SEI
                STZ     RXHEAD
                STZ     RXTAIL
                STZ     RXLOST
                STZ     RXLOST + 1
                STZ     RXFLG
                LDA     #UART_FCR_ON | UART_FCR_RXRST
                STA     COM1 + UART_FCR ; the receive FIFO emptied (the trigger 1 byte)
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
                LDA     COM1 + UART_LSR
                PLP
                RTS

; DEAFEN's part (irq.s): COM1 as OODOS has it, a program's changes undone:
; IER the data interrupt alone (none while RX_STOPPED), MCR DTR, RTS and
; OUT2 (no loopback), FCR the FIFOs on at the trigger 1 byte (a write that
; keeps them: only a change of bit 0 empties them); and bytes it holds
; taken, since nothing might raise them again. With no serial card,
; nothing.
RXDEAF:         BIT     VIAL
                BPL     @done
                LDA     #UART_FCR_ON
                STA     COM1 + UART_FCR
                LDA     #UART_MCR_DTR | UART_MCR_RTS | UART_MCR_OUT2
                STA     COM1 + UART_MCR
                LDA     RXFLG
                BNE     @off
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
@more:          LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @done
                JSR     RXPUT
                LDA     RXFLG
                BEQ     @more
@done:          RTS
@off:           STZ     COM1 + UART_IER
                RTS

; ---------------------------------------------------------------------------
; Function 85, the serial line: X = 0, A the operation; else A/X a block, +0
; the operation, its parameters after (oodos.inc's SR_*). With no block,
; SR_STATUS and SR_FLUSH are COM1's. A = X = $FF for an operation that
; isn't one or a port that isn't there.

.segment "BDOS"

F_SERIO:        LDX     PX
                BEQ     @op            ; X = 0: A is the operation
                JSR     PGET           ; the block's +0; PP then at +1
@op:            CMP     #SR_OPS
                BCS     @ff
                TAY
                BEQ     SRINFO
                LDX     PX
                BEQ     @port0
                PHY
                JSR     PGET           ; +1, the port
                PLY
                CMP     #SR_PORTS
                BCS     @ff
@port0:         CPY     #SR_FLUSH
                BEQ     SRFLUSH
                BRA     SRSTAT
@ff:            JMP     RETFF

; SR_INFO: A = the ports (bit 0 COM1), X = the ring's size less 1; a block
; gets them at +1 and +2.
SRINFO:         LDX     PX
                BEQ     @ret
                LDA     #SR_COM1
                JSR     PPUT
                LDA     #RXSIZE - 1
                JSR     PPUT
@ret:           LDA     #SR_COM1
                LDX     #RXSIZE - 1
                RTS

; SR_STATUS: A = the bytes waiting, X = the flags (SF_*); a block gets +2
; those waiting, +3 the room, +4-5 RXLOST, +6 the flags. One moment's.
SRSTAT:         PHP
                SEI
                LDA     RXHEAD
                SEC
                SBC     RXTAIL
                STA     T0
                LDA     RXLOST
                STA     T1
                LDA     RXLOST + 1
                STA     T2
                LDA     RXFLG
                BEQ     @flags
                LDA     #SF_STOPPED
@flags:         STA     T3
                PLP
                LDX     PX
                BEQ     @ret
                LDA     T0
                JSR     PPUT
                LDA     #RXSIZE - 1
                SEC
                SBC     T0
                JSR     PPUT
                LDA     T1
                JSR     PPUT
                LDA     T2
                JSR     PPUT
                LDA     T3
                JSR     PPUT
@ret:           LDA     T0
                LDX     T3
                RTS

; SR_FLUSH: RXFLUSH, in block 62 (W3 on it for the call). A = X = 0.
SRFLUSH:        CALLRES RXFLUSH
                LDA     #0
                TAX
                RTS

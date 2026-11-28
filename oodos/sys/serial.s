; The serial line's receive buffer (hw/oodos.md, "OODOS: a receive buffer
; for the serial line"): a ring a port, filled by the dispatcher, emptied
; by the BIOS (TTYIST, TTYIN), and function 85, O_SERIAL, OOLIB's sixth
; area. COM1 and COM2 (below, the same service), on the serial card's
; TL16C552A (OODOS 0.23); COM1 here:
; its FIFOs on at the trigger of 8 bytes, so one interrupt takes 8 (or
; what a timeout finds, 4 character times after the last), its data
; interrupt alone enabled. Only RXPUT, SRPULL, RXFLUSH, RXDEAF and SERID6
; (below), and the BIOS's TTYPUT, TTYPULL and the Disk II's field mask,
; touch the chip.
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
; Flow control (SERFLOW bit 0, on by default: the owner's answer 2): the chip
; has no automatic RTS/CTS, so RXPUT drops RTS when the ring's room falls to
; RX_LOW (the sender's 16 and the FIFO's 16 still to come, and a margin) and
; the BIOS's TTYPULL raises it again at RX_HIGH; the Disk II drops it for
; each field it reads or writes with interrupts off (12-16 ms, more than a
; FIFO holds at 19,200); and TTYPUT sends only while CTS is asserted.
; SERMCR is COM1's MCR as OODOS means it now (RTS by RX_RTSHELD).
;
; Each arrival also counts in the event area's EV_RXCNT, if one is open.

.setcpu "65C02"
.include "sys.inc"
.include "oodos.inc"
.import DEAFEN, EVON, EVBLK, RETFF, PGET, PPUT
.importzp EVP, PX, T0, T1, T2, T3      ; the BDOS's (bdos.inc), for 85
.importzp VIAL                         ; irq.s's: the serial card is fitted (its ID, at CLKINIT)
.export SERID6, RXDEAF, SRPULL, RXFLUSH, F_SERIO
.export RXHEAD, RXTAIL, RXLOST, RXFLG, SERMCR, SERFLOW, SERFCR, TXFREE, SERBAUD, SERLINE
.export RXHEAD2, RXTAIL2, RXLOST2, RXFLG2, SERMCR2, SERFLOW2, SERFCR2, TXFREE2, SERBAUD2
.export SERLINE2, SRPULL2, RXFLUSH2, RXDEAF2

.segment "SYSBSS"
RXHEAD:         .res    1              ; the next slot the interrupt writes
RXTAIL:         .res    1              ; the next slot TTYIN reads
RXLOST:         .res    2              ; overruns the chip flagged (OE seen), since the last flush
RXFLG:          .res    1              ; RX_STOPPED: the ring full, COM1's data interrupt off; RX_RTSHELD
SERMCR:         .res    1              ; COM1's MCR as OODOS has it (SER_MCR, RTS off while held)
SERFLOW:        .res    1              ; bit 0: COM1's RTS/CTS flow control on (DEVINI sets it)
SERFCR:         .res    1              ; COM1's FCR as OODOS wrote it (FCR can't be read)
TXFREE:         .res    1              ; COM1's transmit FIFO's free slots as TTYPUT counts them
SERBAUD:        .res    1              ; COM1's baud rate code (CP/M 3's 1-15, CHRTBL's), for SERLINE
RXHEAD2:        .res    1              ; COM2's, as COM1's above
RXTAIL2:        .res    1
RXLOST2:        .res    2
RXFLG2:         .res    1
SERMCR2:        .res    1
SERFLOW2:       .res    1
SERFCR2:        .res    1
TXFREE2:        .res    1
SERBAUD2:       .res    1

.segment "RES2"

; ID 6, not the tick alone (irq.s's DEAF62, R62_ID6, for INTSTAT's UART and
; LPT bits): COM1's bytes into the ring while its LSR says DR (the trigger's
; 8, or what the timeout found), then RTS dropped if the ring's room is down
; to RX_LOW (RXHOLD). No byte waiting, or the receiver stopped (its data
; interrupt is off, so this isn't it), is another source: DEAFEN, which also
; puts back an IER a program changed. Only with the serial card (the
; dispatcher sends ID 6 to DEAFEN without one). Interrupts off.
SERID6:         BIT     RXFLG
                BMI     @com2          ; RX_STOPPED: COM1 isn't interrupting
                LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @com2
@more:          JSR     RXPUT          ; carry set: the ring full, the rest left in the FIFO
                BCS     @done
                LDA     RXTAIL         ; the room: tail - head - 1, looked at each byte (a sender
                CLC                    ;   faster than the line, as the emulator's waiting one is,
                SBC     RXHEAD         ;   could keep this loop going past it)
                CMP     #RX_LOW + 1
                BCC     @hold
@next:          LDA     COM1 + UART_LSR ; (425 ns after RBR's read: a load and its wait take longer)
                BIT     #UART_LSR_DR
                BNE     @more
@done:          RTS
@hold:          JSR     RXHOLD
                BRA     @next
@com2:          JMP     SERID62        ; COM2's, or DEAFEN

; The ring's room at RX_LOW or less: RTS dropped (RX_RTSHELD), if flow
; control is on and it isn't held already. Interrupts off.
RXHOLD:         LDA     #RX_RTSHELD
                BIT     RXFLG
                BNE     @done          ; held already
                LDA     SERFLOW
                LSR     A
                BCC     @done          ; no flow control
                LDA     #RX_RTSHELD
                TSB     RXFLG
                LDA     SERMCR
                AND     #<~UART_MCR_RTS
                STA     SERMCR
                STA     COM1 + UART_MCR
@done:          RTS

; COM1's byte into the ring, A its LSR as read with DR set, carry clear; or,
; the ring full, the byte left in the FIFO, the data interrupt off,
; RX_STOPPED, carry set. The event area's EV_RXCNT counts it (W1 on the
; area's block and back, as TICK writes EV_MS). Interrupts off; W0 the
; system block. Uses A, X and Y.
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
@done:          CLC
                RTS
@full:          STZ     COM1 + UART_IER ; the data interrupt off (the only one OODOS enables)
                LDA     #RX_STOPPED
                TSB     RXFLG
                SEC
                RTS

; The receiver started again: not stopped, its interrupt on, then the bytes
; the FIFO holds taken while the ring has room, at most 16 (they raise nothing
; that isn't served here). An OE seen with no byte is counted too. From
; TTYIST and TTYIN (bios.s's TTYPULL), and function 85; interrupts off.
SRPULL:         LDA     #RX_STOPPED
                TRB     RXFLG
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
@more:          LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @none
                JSR     RXPUT
                BCC     @more          ; until empty, or the ring full again
                BRA     @room
@none:          AND     #UART_LSR_OE
                BEQ     @room
                INC     RXLOST
                BNE     @room
                INC     RXLOST + 1
@room:          LDA     RXTAIL
                CLC
                SBC     RXHEAD
                CMP     #RX_LOW + 1
                BCS     @done
                JMP     RXHOLD
@done:          RTS

; COM1's line as CHRTBL has TTY: the divisor for SERBAUD's code (CP/M 3's,
; 1-15: 50 to 19,200 baud; anything else 19,200), 8 data bits, no parity,
; 1 stop bit. DEVINI's (CALLRES, SERBAUD set first) and the warm boot's
; (WBDMA), which puts back a line a program or function 85 changed. Uses A
; and X.
SERLINE:        LDA     SERBAUD
                DEC     A              ; codes 1-15: 0-14
                CMP     #15
                BCC     @code
                LDA     #14            ; 19,200
@code:          ASL     A
                TAX
                LDA     #UART_LCR_DLAB
                STA     COM1 + UART_LCR
                LDA     BAUDDIV,X
                STA     COM1 + UART_DLL
                LDA     BAUDDIV + 1,X
                STA     COM1 + UART_DLM
                LDA     #UART_LCR_8N1
                STA     COM1 + UART_LCR
                RTS

; The divisors of 115,200 (the 1.8432 MHz crystal over 16) for CP/M 3's
; baud rate codes 1-15: 50, 75, 110, 134.5, 150, 300, 600, 1,200, 1,800,
; 2,400, 3,600, 4,800, 7,200, 9,600 and 19,200.
BAUDDIV:        .word   2304, 1536, 1047, 857, 768, 384, 192, 96, 64, 48, 32, 24, 16, 12, 6

; The ring emptied, RXLOST 0, the receiver on, RTS raised, and what the chip
; held dropped: the warm boot's (WBDMA, after DEAFEN), DEVINI's and
; SR_FLUSH's. The FIFO's receive reset empties it whole, so a byte that
; comes during the flush is either dropped with it or arrives after, to be
; taken as new: no read leaves an interrupt behind (the 16550's sources are
; states, not a flag set apart from the data). LSR read last: an OE from
; before cleared.
RXFLUSH:        PHP
                SEI
                STZ     RXHEAD
                STZ     RXTAIL
                STZ     RXLOST
                STZ     RXLOST + 1
                STZ     RXFLG
                LDA     #SER_FCR
                STA     SERFCR
                ORA     #UART_FCR_RXRST
                STA     COM1 + UART_FCR ; the receive FIFO emptied
                LDA     #SER_MCR
                STA     SERMCR
                STA     COM1 + UART_MCR
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
                LDA     COM1 + UART_LSR
                PLP
                RTS

; DEAFEN's part (irq.s): COM1 as OODOS has it, a program's changes undone:
; IER the data interrupt alone (none while RX_STOPPED), MCR SERMCR (DTR,
; OUT2, RTS unless held; no loopback), FCR SERFCR (a write that keeps the
; FIFOs: only a change of bit 0 empties them); and bytes it holds taken,
; since nothing might raise them again. With no serial card, nothing.
RXDEAF:         BIT     VIAL
                BPL     @done
                LDA     SERFCR
                STA     COM1 + UART_FCR
                LDA     SERMCR
                STA     COM1 + UART_MCR
                BIT     RXFLG
                BMI     @off           ; RX_STOPPED
                LDA     #UART_IER_DATA
                STA     COM1 + UART_IER
@more:          LDA     COM1 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @done
                JSR     RXPUT
                BCC     @more
@done:          RTS
@off:           STZ     COM1 + UART_IER
                RTS

;-----------------------------------------------------------------------------
; COM2 (OODOS 0.23, OOLIB interface 22): the same service on the card's second
; UART, its ring at RXBUF2 ($0E00) and its own state, counted in the event
; area's EV_RXCNT2. CHRTBL's TTY2 (DEVICE AUX:=TTY2), and function 85's port
; 1. Its flow control is off unless function 85 turns it on (COM2 has no
; terminal of its own; a cable may have no RTS or CTS). SERID6 comes here
; when COM1 has no byte for it.

SERID62:        BIT     RXFLG2
                BMI     @deaf          ; RX_STOPPED
                LDA     COM2 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @deaf
@more:          JSR     RXPUT2         ; carry set: the ring full, the rest left in the FIFO
                BCS     @done
                LDA     RXTAIL2        ; the room: tail - head - 1, looked at each byte (a sender
                CLC                    ;   faster than the line, as the emulator's waiting one is,
                SBC     RXHEAD2        ;   could keep this loop going past it)
                CMP     #RX_LOW + 1
                BCC     @hold
@next:          LDA     COM2 + UART_LSR ; (425 ns after RBR's read: a load and its wait take longer)
                BIT     #UART_LSR_DR
                BNE     @more
@done:          RTS
@hold:          JSR     RXHOLD2
                BRA     @next
@deaf:          JMP     DEAFEN

RXHOLD2:        LDA     #RX_RTSHELD
                BIT     RXFLG2
                BNE     @done          ; held already
                LDA     SERFLOW2
                LSR     A
                BCC     @done          ; no flow control
                LDA     #RX_RTSHELD
                TSB     RXFLG2
                LDA     SERMCR2
                AND     #<~UART_MCR_RTS
                STA     SERMCR2
                STA     COM2 + UART_MCR
@done:          RTS

RXPUT2:         LDY     RXHEAD2
                INY
                CPY     RXTAIL2
                BEQ     @full
                AND     #UART_LSR_OE   ; the chip lost one before this (LSR's read cleared it)
                BEQ     @take
                INC     RXLOST2
                BNE     @take
                INC     RXLOST2 + 1
@take:          LDX     RXHEAD2
                LDA     COM2 + UART_RBR
                STA     RXBUF2,X
                STY     RXHEAD2
                LDA     EVON
                BEQ     @done
                LDX     NB_WIN1
                LDA     EVBLK
                STA     NB_WIN1
                LDY     #EV_RXCNT2
                LDA     (EVP),Y
                INC     A
                STA     (EVP),Y
                STX     NB_WIN1
@done:          CLC
                RTS
@full:          STZ     COM2 + UART_IER ; the data interrupt off (the only one OODOS enables)
                LDA     #RX_STOPPED
                TSB     RXFLG2
                SEC
                RTS

SRPULL2:        LDA     #RX_STOPPED
                TRB     RXFLG2
                LDA     #UART_IER_DATA
                STA     COM2 + UART_IER
@more:          LDA     COM2 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @none
                JSR     RXPUT2
                BCC     @more          ; until empty, or the ring full again
                BRA     @room
@none:          AND     #UART_LSR_OE
                BEQ     @room
                INC     RXLOST2
                BNE     @room
                INC     RXLOST2 + 1
@room:          LDA     RXTAIL2
                CLC
                SBC     RXHEAD2
                CMP     #RX_LOW + 1
                BCS     @done
                JMP     RXHOLD2
@done:          RTS

SERLINE2:       LDA     SERBAUD2
                DEC     A              ; codes 1-15: 0-14
                CMP     #15
                BCC     @code
                LDA     #14            ; 19,200
@code:          ASL     A
                TAX
                LDA     #UART_LCR_DLAB
                STA     COM2 + UART_LCR
                LDA     BAUDDIV,X
                STA     COM2 + UART_DLL
                LDA     BAUDDIV + 1,X
                STA     COM2 + UART_DLM
                LDA     #UART_LCR_8N1
                STA     COM2 + UART_LCR
                RTS

RXFLUSH2:       PHP
                SEI
                STZ     RXHEAD2
                STZ     RXTAIL2
                STZ     RXLOST2
                STZ     RXLOST2 + 1
                STZ     RXFLG2
                LDA     #SER_FCR
                STA     SERFCR2
                ORA     #UART_FCR_RXRST
                STA     COM2 + UART_FCR ; the receive FIFO emptied
                LDA     #SER_MCR
                STA     SERMCR2
                STA     COM2 + UART_MCR
                LDA     #UART_IER_DATA
                STA     COM2 + UART_IER
                LDA     COM2 + UART_LSR
                PLP
                RTS

RXDEAF2:        BIT     VIAL
                BPL     @done
                LDA     SERFCR2
                STA     COM2 + UART_FCR
                LDA     SERMCR2
                STA     COM2 + UART_MCR
                BIT     RXFLG2
                BMI     @off           ; RX_STOPPED
                LDA     #UART_IER_DATA
                STA     COM2 + UART_IER
@more:          LDA     COM2 + UART_LSR
                BIT     #UART_LSR_DR
                BEQ     @done
                JSR     RXPUT2
                BCC     @more
@done:          RTS
@off:           STZ     COM2 + UART_IER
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
                AND     #RX_STOPPED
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

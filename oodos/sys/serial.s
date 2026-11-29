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
.export SERLINE2, SRPULL2, RXFLUSH2, RXDEAF2, RXERR, RXERR2

.segment "SYSBSS"
; Each COM1's, then COM2's (function 85 indexes them by the port): the "2"
; names are COM2's.
RXHEAD:         .res    2              ; the next slot the interrupt writes
RXTAIL:         .res    2              ; the next slot TTYIN reads
RXFLG:          .res    2              ; RX_STOPPED: the ring full, the data interrupt off; RX_RTSHELD
SERMCR:         .res    2              ; MCR as OODOS has it (SER_MCR, RTS off while held)
SERFLOW:        .res    2              ; bit 0: RTS/CTS flow control on (SERLINE sets it, 85 changes it)
SERFCR:         .res    2              ; FCR as OODOS wrote it (FCR can't be read)
TXFREE:         .res    2              ; the transmit FIFO's free slots as TTYPUT counts them
SERBAUD:        .res    2              ; the baud rate code (CP/M 3's 1-15, CHRTBL's), for SERLINE
RXERR:          .res    2              ; LSR's OE, PE, FE and BI seen since 85 last told (SF_OVERRUN...)
RXLOST:         .res    4              ; overruns the chip flagged (OE seen), since the last flush: 2 a port
RXHEAD2         = RXHEAD + 1
RXTAIL2         = RXTAIL + 1
RXFLG2          = RXFLG + 1
SERMCR2         = SERMCR + 1
SERFLOW2        = SERFLOW + 1
SERFCR2         = SERFCR + 1
TXFREE2         = TXFREE + 1
SERBAUD2        = SERBAUD + 1
RXERR2          = RXERR + 1
RXLOST2         = RXLOST + 2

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
                AND     #UART_LSR_ERR  ; an error seen: kept for function 85; an OE counted (the chip
                BEQ     @take          ;   lost one before this; LSR's read cleared it)
                TSB     RXERR
                AND     #UART_LSR_OE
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
@none:          AND     #UART_LSR_ERR
                BEQ     @room
                TSB     RXERR
                AND     #UART_LSR_OE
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
; (WBDMA), which puts back a line a program or function 85 changed. DLAB
; is held with interrupts off, as SR_SETLINE does. Uses A and X.
SERLINE:        LDA     SERBAUD
                DEC     A              ; codes 1-15: 0-14
                CMP     #15
                BCC     @code
                LDA     #14            ; 19,200
@code:          ASL     A
                TAX
                PHP                    ; DLAB with interrupts off: an ID-6 pass
                SEI                    ;   would read DLL for RBR
                LDA     #UART_LCR_DLAB
                STA     COM1 + UART_LCR
                LDA     BAUDDIV,X
                STA     COM1 + UART_DLL
                LDA     BAUDDIV + 1,X
                STA     COM1 + UART_DLM
                LDA     #UART_LCR_8N1
                STA     COM1 + UART_LCR
                PLP
                LDA     #1             ; RTS/CTS on (the owner's answer 2)
                STA     SERFLOW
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
                STZ     RXERR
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
                AND     #UART_LSR_ERR  ; as RXPUT's
                BEQ     @take
                TSB     RXERR2
                AND     #UART_LSR_OE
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
@none:          AND     #UART_LSR_ERR
                BEQ     @room
                TSB     RXERR2
                AND     #UART_LSR_OE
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
                PHP                    ; DLAB with interrupts off: an ID-6 pass
                SEI                    ;   would read DLL for RBR
                LDA     #UART_LCR_DLAB
                STA     COM2 + UART_LCR
                LDA     BAUDDIV,X
                STA     COM2 + UART_DLL
                LDA     BAUDDIV + 1,X
                STA     COM2 + UART_DLM
                LDA     #UART_LCR_8N1
                STA     COM2 + UART_LCR
                PLP
                STZ     SERFLOW2       ; no flow control (85 turns it on)
                RTS

RXFLUSH2:       PHP
                SEI
                STZ     RXHEAD2
                STZ     RXTAIL2
                STZ     RXLOST2
                STZ     RXLOST2 + 1
                STZ     RXFLG2
                STZ     RXERR2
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
; Function 85, the serial line (OODOS 0.23, OOLIB interface 22, laid out
; afresh for the TL16C552A: oodos.inc's SR_*): X = 0, A the operation, COM1's
; (SR_INFO, SR_STATUS, SR_FLUSH); else A/X a block, +0 the operation, +1 the
; port, its parameters after. A = X = $FF for an operation that isn't one, a
; port that isn't there (no card, or 2 on), or a value refused. In BDOS2,
; block 62's code window, which is W3 in every BDOS call: the ports' own
; routines are called directly. The state each port has (RXHEAD ... RXLOST)
; is indexed by the port (X), COM2's after COM1's; the UART's registers by
; the port times 8 (Y).

.segment "SYSBSS"
SRP:            .res    1              ; the port, 0 or 1
SRB:            .res    8              ; SR_STATUS's snapshot, taken with interrupts off

.segment "BDOS2"

F_SERIO:        STZ     SRP
                LDX     PX
                BEQ     @op            ; X = 0: A is the operation, COM1's
                JSR     PGET           ; +0; PP then at +1
@op:            CMP     #SR_OPS
                BCS     @ff
                TAY
                BEQ     SRINFO         ; no port
                LDX     PX
                BNE     @port
                CPY     #SR_FLUSH + 1  ; X = 0: SR_STATUS and SR_FLUSH only
                BCS     @ff
                BRA     @go
@port:          PHY
                JSR     PGET           ; +1, the port; PP then at +2
                PLY
                CMP     #SR_PORTS
                BCS     @ff
                STA     SRP
@go:            BIT     VIAL
                BPL     @ff            ; no card, no port
                TYA
                ASL     A
                TAX
                JMP     (SROPS - 2,X)
@ff:            JMP     RETFF
SROPS:          .word   SRSTAT, SRFLUSH, SRSET, SRGET, SRMODEM, SRREAD, SRWRITE

; X the port, Y its registers' offset (the port times 8). Keeps A.
SRXY:           PHA
                LDA     SRP
                TAX
                ASL     A
                ASL     A
                ASL     A
                TAY
                PLA
                RTS

; The port's own SRPULL or RXFLUSH. Interrupts off for SRPULL.
SRPULLP:        LDA     SRP
                BNE     @two
                JMP     SRPULL
@two:           JMP     SRPULL2
SRFLUP:         LDA     SRP
                BNE     @two
                JMP     RXFLUSH
@two:           JMP     RXFLUSH2

; SR_INFO: A = the ports, X = the ring's size less 1; a block gets them at
; +1 and +2, and a FIFO's bytes at +3. No card: no ports.
SRINFO:         LDA     #0
                BIT     VIAL
                BPL     @none
                LDA     #SR_COM1 | SR_COM2
@none:          STA     SRB
                LDX     PX
                BEQ     @ret
                JSR     PPUT
                LDA     #RXSIZE - 1
                JSR     PPUT
                LDA     #UART_FIFO
                JSR     PPUT
@ret:           LDA     SRB
                LDX     #RXSIZE - 1
                RTS

; SR_STATUS: the FIFO's bytes into the ring first (so the count is all that
; waits), then one moment's: A = the bytes waiting, X = the flags (SF_*); a
; block gets +2 those waiting, +3 the room, +4-5 RXLOST, +6 the flags, +7 the
; errors seen since the last block form (cleared only when a block is told
; them: the register form leaves them), +8 the transmit FIFO's room.
SRSTAT:         PHP
                SEI
                JSR     SRPULLP
                JSR     SRXY
                LDA     RXHEAD,X
                SEC
                SBC     RXTAIL,X
                STA     SRB            ; waiting
                EOR     #$FF           ; the room: 255 - waiting
                STA     SRB + 1
                TXA
                ASL     A
                PHX
                TAX
                LDA     RXLOST,X
                STA     SRB + 2
                LDA     RXLOST + 1,X
                STA     SRB + 3
                PLX
                LDA     COM1 + UART_MSR,Y ; the lines, MSR's bits 4-7
                AND     #SF_CTS | SF_DSR | SF_RI | SF_DCD
                STA     SRB + 4
                LDA     RXFLG,X
                BPL     @run           ; RX_STOPPED is bit 7
                LDA     #SF_STOPPED
                TSB     SRB + 4
                LDA     RXFLG,X
@run:           AND     #RX_RTSHELD    ; SF_RTSHELD's place
                ORA     SRB + 4
                STA     SRB + 4
                LDA     RXERR,X        ; the errors: cleared only when a block is told
                STA     SRB + 5
                LDA     PX
                BEQ     @kept
                STZ     RXERR,X
@kept:
                LDA     COM1 + UART_LSR,Y
                JSR     SRSEEN
                AND     #UART_LSR_THRE
                BEQ     @tx
                LDA     #UART_FIFO     ; empty: the whole FIFO
                BRA     @txr
@tx:            LDA     TXFREE,X
@txr:           STA     SRB + 6
                PLP
                LDX     PX
                BEQ     @ret
                LDY     #0
@put:           LDA     SRB,Y
                JSR     PPUT
                INY
                CPY     #7
                BNE     @put
@ret:           LDA     SRB
                LDX     SRB + 4
                RTS
.assert SF_RTSHELD = RX_RTSHELD, error, "SR_STATUS ORs RXFLG's RX_RTSHELD in as SF_RTSHELD"

; An LSR read outside the receive paths: its errors kept (RXERR), an OE
; counted in RXLOST. A the LSR, X the port; keeps A and Y. Interrupts off.
SRSEEN:         PHA
                AND     #UART_LSR_ERR
                BEQ     @done
                ORA     RXERR,X
                STA     RXERR,X
                AND     #UART_LSR_OE
                BEQ     @done
                PHX
                TXA
                ASL     A
                TAX
                INC     RXLOST,X
                BNE     @lo
                INC     RXLOST + 1,X
@lo:            PLX
@done:          PLA
                RTS

; SR_FLUSH: the port's RXFLUSH. A = X = 0.
SRFLUSH:        JSR     SRFLUP
                LDA     #0
                TAX
                RTS

; SR_SETLINE: +2-3 the divisor (0 refused), +4 the format (LCR's bits 0-5;
; bits 6-7 refused), +5 the flow control (SL_NONE, SL_RTSCTS; else refused). Flow off lets a
; held RTS up. A = X = 0. (The warm boot puts the line back: SERLINE.)
SRSET:          JSR     PGET
                STA     SRB
                JSR     PGET
                STA     SRB + 1
                ORA     SRB
                BEQ     @ff            ; divisor 0
                JSR     PGET
                BIT     #<~UART_LCR_FMT
                BNE     @ff            ; break and DLAB: not the format's (kept for later)
                STA     SRB + 2
                JSR     PGET
                CMP     #SL_RTSCTS + 1
                BCS     @ff
                STA     SRB + 3
                PHP
                SEI
                JSR     SRXY
                LDA     #UART_LCR_DLAB
                STA     COM1 + UART_LCR,Y
                LDA     SRB
                STA     COM1 + UART_DLL,Y
                LDA     SRB + 1
                STA     COM1 + UART_DLM,Y
                LDA     SRB + 2
                STA     COM1 + UART_LCR,Y
                LDA     SRB + 3
                STA     SERFLOW,X
                BNE     @done
                JSR     SRRTSUP        ; no flow control: RTS not held for the ring
@done:          PLP
                LDA     #0
                TAX
                RTS
@ff:            JMP     RETFF

; RTS up and not held (RX_RTSHELD clear, SERMCR's RTS set, MCR written). X
; the port, Y its offset; interrupts off.
SRRTSUP:        LDA     RXFLG,X
                AND     #<~RX_RTSHELD
                STA     RXFLG,X
                LDA     SERMCR,X
                ORA     #UART_MCR_RTS
                STA     SERMCR,X
                STA     COM1 + UART_MCR,Y
                RTS

; SR_GETLINE: the divisor at +2-3, the format at +4, the flow control at +5,
; as the chip and OODOS have them now. A = X = 0.
SRGET:          PHP
                SEI
                JSR     SRXY
                LDA     COM1 + UART_LCR,Y
                STA     SRB + 2
                ORA     #UART_LCR_DLAB
                STA     COM1 + UART_LCR,Y
                LDA     COM1 + UART_DLL,Y
                STA     SRB
                LDA     COM1 + UART_DLM,Y
                STA     SRB + 1
                LDA     SRB + 2
                STA     COM1 + UART_LCR,Y
                LDA     SERFLOW,X
                AND     #1
                STA     SRB + 3
                PLP
                LDA     SRB
                JSR     PPUT
                LDA     SRB + 1
                JSR     PPUT
                LDA     SRB + 2
                AND     #UART_LCR_FMT
                JSR     PPUT
                LDA     SRB + 3
                JSR     PPUT
                LDA     #0
                TAX
                RTS

; SR_MODEM: +2's SM_DTR to DTR; its SM_RTS to RTS while flow control is off
; (with it on, RTS is the ring's); any other bit refused, nothing changed.
; A = the lines now (SF_CTS ... SF_DCD), X = 0.
SRMODEM:        JSR     PGET
                BIT     #<~(SM_DTR | SM_RTS)
                BNE     @ff
                STA     SRB
                PHP
                SEI
                JSR     SRXY
                LDA     #UART_MCR_DTR | UART_MCR_RTS
                LDY     SERFLOW,X
                BEQ     @mask
                LDA     #UART_MCR_DTR  ; flow on: RTS left as the ring has it
@mask:          STA     SRB + 1        ; the bits this sets
                EOR     #$FF
                AND     SERMCR,X
                STA     SRB + 2
                LDA     SRB
                AND     SRB + 1
                ORA     SRB + 2
                STA     SERMCR,X
                JSR     SRXY           ; Y again (LDY above)
                STA     COM1 + UART_MCR,Y
                LDA     COM1 + UART_MSR,Y
                PLP
                AND     #SF_CTS | SF_DSR | SF_RI | SF_DCD
                LDX     #0
                RTS
@ff:            JMP     RETFF
.assert SM_DTR = UART_MCR_DTR && SM_RTS = UART_MCR_RTS, error, "SR_MODEM's bits are MCR's"

; SR_READ: a byte from the port's ring, no wait (the FIFO's pulled in first
; when it is empty): A = it, X = 0; or X = $FF with none. Taking it lets a
; held RTS up at RX_HIGH, and a stopped receiver go again, as TTYIN does.
SRREAD:         PHP
                SEI
                JSR     SRXY
                LDA     RXHEAD,X
                CMP     RXTAIL,X
                BNE     @take
                JSR     SRPULLP
                JSR     SRXY
                LDA     RXHEAD,X
                CMP     RXTAIL,X
                BNE     @take
                PLP
                LDA     #0
                LDX     #$FF
                RTS
@take:          STZ     T0             ; the ring: RXBUF, COM2's a page on
                TXA
                CLC
                ADC     #>RXBUF
                STA     T1
                LDA     RXTAIL,X
                PHY
                TAY
                LDA     (T0),Y
                PLY
                STA     SRB
                INC     RXTAIL,X       ; the consumer's index
                LDA     #RX_RTSHELD
                AND     RXFLG,X
                BEQ     @pull
                LDA     RXTAIL,X       ; the room: tail - head - 1
                CLC
                SBC     RXHEAD,X
                CMP     #RX_HIGH
                BCC     @pull
                JSR     SRRTSUP
@pull:          LDA     RXFLG,X
                BPL     @done          ; RX_STOPPED
                JSR     SRPULLP
@done:          PLP
                LDA     SRB
                LDX     #0
                RTS
.assert RXBUF2 = RXBUF + $100, error, "COM2's ring a page on from COM1's"

; SR_WRITE: +2 the byte into the port's transmit FIFO, no wait: A = 0 sent;
; 1 not, with no room (TXFREE 0 and THRE clear) or, flow control on, CTS low
; while DSR is asserted (a far end there; with DSR low, CTS isn't looked at,
; as TTYPUT).
; X = 0.
SRWRITE:        JSR     PGET
                STA     SRB
                PHP
                SEI
                JSR     SRXY
                LDA     SERFLOW,X
                BEQ     @free
                LDA     COM1 + UART_MSR,Y
                AND     #UART_MSR_CTS | UART_MSR_DSR
                CMP     #UART_MSR_DSR
                BEQ     @no            ; a far end there, not ready
@free:          LDA     TXFREE,X
                BNE     @room
                LDA     COM1 + UART_LSR,Y
                JSR     SRSEEN
                AND     #UART_LSR_THRE
                BEQ     @no
                LDA     #UART_FIFO
                STA     TXFREE,X
@room:          DEC     TXFREE,X
                LDA     SRB
                STA     COM1 + UART_THR,Y
                PLP
                LDA     #0
                TAX
                RTS
@no:            PLP
                LDA     #1
                LDX     #0
                RTS

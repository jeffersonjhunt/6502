; The OEM layer's COM routines, the project's own (GIOCOM.ASM's EXTRNs
; INICOM, SNDCOM, RECCOM, STACOM, TRMCOM: the 1983 source has none), in
; block P7 (7g's plan, M7: moved whole from P4, whose room couldn't hold
; G1's). The translated device stays in P4 (p4/giocom.s), beside the file
; layer whose RAM its OPEN parses, and far calls these (FJSR). P7 can't
; read P4's RAM, so what a routine needs of the DCB comes in the zero page:
;
;   X               the unit (CMDEV: 0 COM1)
;   RDL-RDI+1       ($00-$0B) for INICOM: the DCB's CMBAUD to CMFLG, in its
;                   order (p4/giocom.s copies them): +0-1 the speed, +2 the
;                   data bits, +3 the parity, +4 the stop bits, +5-6 CD's
;                   ms, +7-8 CS's, +9-10 DS's, +11 the flags
;   A               SNDCOM's byte
;
; Each returns as the routines it replaces did (below), by RTS (the far call
; rule).
;
; COM1 is AUX:, polled (hw/oodos.md, decision 12): the BDOS's functions 3,
; 4 and 7. Each returns A its error, 0, as the BDOS's AUX: functions have
; none (CKCMER, p4/giocom.s).
;
;   INICOM  the DCB's options checked: the speed one of the PC's (75 to
;           9,600) or the OO-1 line's own, 19,200; else A $FF, Bad file
;           name. OO-1 (the owner, 2026-11-14): nothing is set, so the
;           line stays as DEVICE has TTY (19,200, 8-N-1 at the start),
;           whatever was asked: the speed, parity, data and stop bits are
;           kept in the DCB only (function 85's SR_SETLINE, OODOS 0.23,
;           is G1's)
;   SNDCOM  A out, by function 4 (which waits for the line)
;   RECCOM  C set and A the byte if one waits (function 7, then 3); else
;           C clear
;   STACOM  DX the bytes waiting, 0 or 1 (function 7: as built it looks
;           at one; the ring's count is function 85's, G1's), CX the room
;           left in that one place
;   TRMCOM  the channel's end: nothing to do

.include "gwbasic.inc"

.export INICOM, SNDCOM, RECCOM, STACOM, TRMCOM

NSPEED          = 11

.code

INICOM:         LDX     #0
@l:             LDA     SPEEDS,X
                CMP     RDL            ; the DCB's CMBAUD
                BNE     @n
                LDA     SPEEDS+1,X
                CMP     RDH
                BEQ     @ok
@n:             INX
                INX
                CPX     #2 * NSPEED
                BNE     @l
                LDA     #$FF           ; Bad file name
                RTS
@ok:            LDA     #0
                RTS

SNDCOM:         LDY     #A_WRITE
                JSR     BDOS
                LDA     #0
                RTS

RECCOM:         LDY     #A_STATIN
                JSR     BDOS
                CMP     #0
                CLC
                BEQ     @x             ; none waits
                LDY     #A_READ
                JSR     BDOS
                SEC
@x:             RTS

STACOM:         LDY     #A_STATIN
                JSR     BDOS
                STZ     RDH            ; DX: waiting
                STZ     RCH
                LDX     #0
                CMP     #0
                BEQ     :+
                INX
:               STX     RDL
                TXA                    ; CX: 1 - DX
                EOR     #1
                STA     RCL
TRMCOM:         LDA     #0
                RTS

.rodata
SPEEDS:         .word   75, 110, 150, 300, 600, 1200, 1800, 2400, 4800, 9600, 19200

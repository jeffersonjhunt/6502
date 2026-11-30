; The OEM layer's COM routines, the project's own (GIOCOM.ASM's EXTRNs
; INICOM, SNDCOM, RECCOM, STACOM, TRMCOM: the 1983 source has none), in
; block P7 (7g's plan, M7: moved whole from P4, whose room couldn't hold
; G1's). The translated device stays in P4 (p4/giocom.s), beside the file
; layer whose RAM its OPEN parses, and far calls these (FJSR). P7 can't
; read P4's RAM, so what a routine needs of the DCB comes in the zero page:
;
;   X               the unit (CMDEV: 0 COM1)
;   RDL-RDI+1       ($00-$0B) for INICOM: the DCB's CMBAUD to CMFLG, in its
;                   order (p4/giocom.s copies them; DCB, below)
;   A               SNDCOM's byte
;
; Each returns as the routines it replaces did (below), by RTS (the far call
; rule), or ends in an error.
;
; 7g's G1b: the line is the program's while the file is open (the manual's
; pp. 226-231; 7g's plan, question 3, the owner's "as recommended"), on
; function 85 (OODOS 0.23's TL16C552A). The data still go by AUX:, polled
; (hw/oodos.md, decision 12): the BDOS's functions 3, 4 and 7.
;
;   INICOM  the DCB's options to the port's line. The speed one of the
;           PC's (75 to 9,600) or the OO-1 line's own, 19,200, as its
;           divisor of 115,200 (DIVS); else A $FF, Bad file name. Data
;           bits 5-8 (4, which the parse takes, Illegal function call),
;           stop bits 1 or 2 (1.5 with 5 data bits only, the chip's; with
;           6-8 Illegal function call: 7g's review r1, R10), the parity
;           N, O, E, and M and S as stick parity (PARTAB). RS: flow
;           control off and RTS held low; else flow RTS/CTS while CS's
;           time isn't 0, off with CS0, RTS up. A port not fitted
;           (SR_INFO) is Device unavailable; so is COM1 when TTY is all
;           CON:'s input or output has (the console would be left with no
;           device). Before anything is set, the port's line as it is
;           (SR_GETLINE) and, for COM1, CON:'s input and output vectors
;           (SCB $22, $24) are kept (SAVED) until TRMCOM puts them back:
;           kept once only, so an OPEN tried again never keeps what an
;           earlier one set (7g's review r1, R3). Then the line
;           (SR_SETLINE), the ring emptied (SR_FLUSH: what came before
;           the OPEN dropped, the lost count 0, RTS up: R12), DTR and RTS
;           (SR_MODEM), and COM1's TTY out of CON:'s input and output while
;           the file is open (the console's reads and the keys' drain
;           would take the line's bytes). A 0
;   SNDCOM  A out, by function 4 (which waits for the line)
;   RECCOM  C set and A the byte if one waits (function 7, then 3); else
;           C clear
;   STACOM  DX the bytes waiting, 0 or 1 (function 7: as built it looks
;           at one; the ring's count is function 85's, G1c's), CX the room
;           left in that one place
;   TRMCOM  the channel's end (CLOSE, and CLSALL's): the line and CON:'s
;           vectors put back as INICOM kept them (DTR and RTS up, as the
;           warm boot leaves them). A 0

.include "gwbasic.inc"

.export INICOM, SNDCOM, RECCOM, STACOM, TRMCOM
.import FCERR, ERROR

NSPEED          = 11
ERRDNA          = 68                   ; Device unavailable
TTYHI           = $40                  ; TTY's bit in a vector's high byte (bit 14)
CMRTS           = $02                  ; the DCB's _CMFLG: RS (p4/giocom.s)

; The DCB as INICOM takes it, in the zero page (p4/giocom.s's CMBAUD on).
DCB             = RDL
D_BAUD          = DCB + 0              ; the speed, 2 bytes
D_BYTSZ         = DCB + 2              ; the data bits, 4-8
D_PARIT         = DCB + 3              ; 0-4: none, odd, even, mark, space
D_STOPB         = DCB + 4              ; 0-2: 1, 1.5, 2 stop bits
D_CD            = DCB + 5              ; CD's ms, 2 bytes
D_CS            = DCB + 7              ; CS's
D_DS            = DCB + 9              ; DS's
D_FLG           = DCB + 11             ; the flags
.assert D_FLG = RDI + 1, error, "the DCB isn't RDL-RDI+1"

.code

INICOM:         STX     SRPORT
                LDY     #0             ; the speed: its divisor
@l:             LDA     SPEEDS,Y
                CMP     D_BAUD
                BNE     @n
                LDA     SPEEDS+1,Y
                CMP     D_BAUD+1
                BEQ     @ok
@n:             INY
                INY
                CPY     #2 * NSPEED
                BNE     @l
                LDA     #$FF           ; Bad file name
                RTS
@dna:           LDA     #ERRDNA
                JMP     ERROR
@fc:            JMP     FCERR
@ok:            LDA     DIVS,Y
                STA     NLINE
                LDA     DIVS+1,Y
                STA     NLINE+1
                LDA     D_BYTSZ        ; the data bits: 5-8 as SL_5BITS-SL_8BITS
                SEC
                SBC     #5
                BCC     @fc           ; 4
                LDX     D_STOPB
                BEQ     @p             ; 1 stop bit
                DEX
                BNE     @two           ; 2
                CMP     #SL_5BITS      ; 1.5: with 5 data bits only (R10)
                BNE     @fc
@two:           ORA     #SL_2STOP
@p:             LDX     D_PARIT
                ORA     PARTAB,X
                STA     NLINE+2
                LDX     #SL_NONE       ; flow control: off with RS or CS0
                LDY     #SM_DTR        ; RTS held low by RS
                LDA     D_FLG
                AND     #CMRTS
                BNE     @f
                LDY     #SM_DTR | SM_RTS
                LDA     D_CS
                ORA     D_CS+1
                BEQ     @f
                LDX     #SL_RTSCTS
@f:             STX     NLINE+3
                STY     NMODEM
                LDA     #SR_INFO       ; the port fitted?
                LDX     #0
                LDY     #O_SERIAL
                JSR     BDOS
                LDX     SRPORT
                AND     PBIT,X
                BEQ     @dna
                LDA     SAVED,X        ; the line and CON: kept, once
                BNE     @kept
                LDA     #SR_GETLINE
                JSR     SERIAL
                LDA     SRPORT
                ASL     A
                ASL     A
                TAX
                LDY     #0
:               LDA     SRB+2,Y
                STA     SVLINE,X
                INX
                INY
                CPY     #4
                BNE     :-
                LDA     SRPORT
                BNE     @kept
                LDY     #$22           ; COM1: CON:'s vectors
                JSR     GETSCB
                STA     SVCIN
                STX     SVCIN+1
                LDY     #$24
                JSR     GETSCB
                STA     SVCOUT
                STX     SVCOUT+1
@kept:          LDX     SRPORT
                BNE     @set
                LDA     SVCIN+1        ; COM1: CON: with TTY out of it, or
                AND     #$FF - TTYHI   ; with no device: Device unavailable,
                STA     NCIN           ; nothing set
                ORA     SVCIN
                BEQ     @dn2
                LDA     SVCOUT+1
                AND     #$FF - TTYHI
                STA     NCOUT
                ORA     SVCOUT
                BNE     @set
@dn2:           JMP     @dna
@set:           LDA     #1
                STA     SAVED,X
                LDY     #3             ; the line
:               LDA     NLINE,Y
                STA     SRB+2,Y
                DEY
                BPL     :-
                LDA     #SR_SETLINE
                JSR     SERIAL
                LDA     #SR_FLUSH      ; the ring emptied (R12)
                JSR     SERIAL
                LDA     NMODEM         ; DTR, and RTS but with RS
                STA     SRB+2
                LDA     #SR_MODEM
                JSR     SERIAL
                LDA     SRPORT
                BNE     @x
                LDA     SVCIN          ; COM1: TTY out of CON:
                LDX     NCIN
                LDY     #$22
                JSR     SETSCB
                LDA     SVCOUT
                LDX     NCOUT
                LDY     #$24
                JSR     SETSCB
@x:             LDA     #0
                RTS

; TRMCOM: port X's line, and COM1's CON: vectors, put back as INICOM kept
; them, if it did (SAVED); DTR and RTS up. A 0.
TRMCOM:         STX     SRPORT
                LDA     SAVED,X
                BEQ     TRMX
                STZ     SAVED,X
                LDA     #SM_DTR | SM_RTS ; DTR and RTS up, first, while the
                STA     SRB+2          ; program's flow control may be off
                LDA     #SR_MODEM      ; (OODOS drives RTS once the line's
                JSR     SERIAL         ; flow control is on again)
                LDA     SRPORT
                ASL     A
                ASL     A
                TAX
                LDY     #0
:               LDA     SVLINE,X
                STA     SRB+2,Y
                INX
                INY
                CPY     #4
                BNE     :-
                LDA     #SR_SETLINE
                JSR     SERIAL
                LDA     SRPORT
                BNE     TRMX
                LDA     SVCIN
                LDX     SVCIN+1
                LDY     #$22
                JSR     SETSCB
                LDA     SVCOUT
                LDX     SVCOUT+1
                LDY     #$24
                JSR     SETSCB
TRMX:           LDA     #0
                RTS

; SERIAL: function 85's operation A on port SRPORT, by the block SRB (its
; +2 on as the caller left them). A and X its answer.
SERIAL:         STA     SRB
                LDA     SRPORT
                STA     SRB+1
                LDA     #<SRB
                LDX     #>SRB
                LDY     #O_SERIAL
                JMP     BDOS

; GETSCB: the SCB's word at Y in A (low) and X; SETSCB: A (low) and X put
; there. Function 49.
GETSCB:         STY     SCBB
                STZ     SCBB+1         ; get
                BRA     SCB49
SETSCB:         STY     SCBB
                STA     SCBB+2
                STX     SCBB+3
                LDA     #$FE           ; set a word
                STA     SCBB+1
SCB49:          LDA     #<SCBB
                LDX     #>SCBB
                LDY     #S_SCB
                JMP     BDOS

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
                LDA     #0
                RTS

.rodata
SPEEDS:         .word   75, 110, 150, 300, 600, 1200, 1800, 2400, 4800, 9600, 19200
; DIVS: each speed's divisor of 115,200 (1.8432 MHz over 16), the PC's own:
; its 8250 runs from the same crystal.
DIVS:           .word   1536, 1047, 768, 384, 192, 96, 64, 48, 24, 12, 6
; PARTAB: the parity, the DCB's 0-4 (N, O, E, M, S), as LCR's bits: mark is
; odd parity stuck, space even stuck.
PARTAB:         .byte   0, SL_PARITY, SL_PARITY | SL_EVEN, SL_PARITY | SL_STICK
                .byte   SL_PARITY | SL_EVEN | SL_STICK
PBIT:           .byte   SR_COM1, SR_COM2 ; SR_INFO's bit for each port

.segment "BRAM"
SRPORT:         .res    1              ; the port the routine works on
SRB:            .res    9              ; function 85's block: +0 the operation, +1 the port, +2 on
SCBB:           .res    4              ; function 49's: the offset, the operation, the word
NLINE:          .res    4              ; INICOM's line: the divisor, LCR's bits, the flow control
NMODEM:         .res    1              ;   SR_MODEM's lines
NCIN:           .res    1              ;   CON:'s vectors' high bytes, TTY out
NCOUT:          .res    1
SAVED:          .res    2              ; each port: nonzero while SVLINE (and COM1's SVCIN, SVCOUT) hold
SVLINE:         .res    8              ;   its line as INICOM found it, 4 bytes a port (SR_GETLINE's +2-5)
SVCIN:          .res    2              ;   COM1's: CON:'s input vector, SCB $22
SVCOUT:         .res    2              ;   and output, $24

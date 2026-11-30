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
; 7g's G1b and G1c: the port is the program's while the file is open (the
; manual's pp. 226-231 and Appendix C; 7g's plan, question 3, the owner's
; "as recommended"), on function 85 (OODOS 0.23's TL16C552A): its line, and
; its data through its ring (255 bytes, filled by OODOS's interrupt), no
; longer AUX:'s functions 3, 4 and 7.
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
;           (SR_INFO) is Device unavailable; so is a port whose device
;           (COM1's TTY, COM2's TTY2: review A3) is all CON:'s input or
;           output has (the console would be left with no device). Before
;           anything is set, the port's line as it is (SR_GETLINE) and
;           whether its device is in CON:'s input and output vectors (SCB
;           $22, $24) are kept (SAVED) until TRMCOM puts them back:
;           kept once only, so an OPEN tried again never keeps what an
;           earlier one set (7g's review r1, R3). Then the line
;           (SR_SETLINE), the ring emptied (SR_FLUSH: what came before
;           the OPEN dropped, the lost count 0, RTS up: R12), DTR and RTS
;           (SR_MODEM), and the port's device out of CON:'s input and output while
;           the file is open (the console's reads and the keys' drain
;           would take the line's bytes). Then the watched lines waited
;           for (WAITLN: CTS by CS, DSR by DS, DCD by CD, each its ms): one
;           still down, the line and CON: put back (TRMCOM: R3) and Device
;           timeout (the manual's C-9, item 1). A 0
;   SNDCOM  A out (below): A 0, or 3 (Device timeout, CKCMER's)
;   RECCOM  C set and A the byte if one waits; else C clear; or an error
;   STACOM  DX the bytes waiting, CX the room left (the manual's LOC, LOF)
;   TRMCOM  the channel's end (CLOSE, and CLSALL's): the line and CON:'s
;           vectors put back as INICOM kept them (DTR and RTS up, as the
;           warm boot leaves them). A 0

.include "gwbasic.inc"

.export INICOM, SNDCOM, RECCOM, STACOM, TRMCOM, COMRST
.import FCERR, ERROR, POLKEY, MSNOW, MSN, COMARM

NSPEED          = 11
ERRDNA          = 68                   ; Device unavailable
ERRDTO          = 24                   ; Device timeout
P_CBO           = $01                  ; PEND's errors kept: Communication buffer overflow,
P_DIO           = $02                  ;   Device I/O error,
P_DFL           = $04                  ;   Device fault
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
                LDX     SRPORT         ; the watched lines (PMASK) and each
                STZ     PMASK,X        ; one's ms (MSL, MSH: line x 2 + port)
                LDY     #2
@m:             LDX     DOFF,Y         ; CS's, DS's, CD's ms in the DCB
                LDA     DCB+1,X
                PHA
                LDA     DCB,X
                PHA
                TYA
                ASL     A
                ORA     SRPORT
                TAX
                PLA
                STA     MSL,X
                PLA
                STA     MSH,X
                ORA     MSL,X
                BEQ     @mn            ; 0: not looked at
                LDX     SRPORT
                LDA     LBIT,Y
                ORA     PMASK,X
                STA     PMASK,X
@mn:            DEY
                BPL     @m
                LDA     #SR_INFO       ; the port fitted?
                LDX     #0
                LDY     #O_SERIAL
                JSR     BDOS
                LDX     SRPORT
                AND     PBIT,X
                BNE     :+
                JMP     @dna
:               LDA     SAVED,X        ; the line and CON: kept, once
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
                LDY     #1             ; whether the port's device (TTY, TTY2)
:               JSR     CONGET         ; is in CON:'s input and output, kept
                AND     PTTY,X         ; (SVCON: port x 2 + 0 input, + 1
                PHA                    ; output)
                TYA
                ORA     SVPORT2
                TAX
                PLA
                STA     SVCON,X
                DEY
                BPL     :-
@kept:          LDY     #1             ; CON: with the port's device out of it,
:               JSR     CONGET         ; or with no device: Device unavailable,
                AND     PNOT,X         ; nothing set (review A3: COM2's TTY2 as
                STA     NCON,Y         ; COM1's TTY)
                ORA     VECLO,Y
                BNE     @ok2
                JMP     @dna
@ok2:           DEY
                BPL     :-
                LDX     SRPORT
                LDA     #1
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
                LDY     #1             ; the port's device out of CON:
:               PHY
                LDA     CONOFS,Y
                PHA
                LDA     VECLO,Y
                LDX     NCON,Y
                PLY
                JSR     SETSCB
                PLY
                DEY
                BPL     :-
@x:             LDX     SRPORT         ; the flush's: nothing lost, no error
                STZ     LOSTL,X
                STZ     LOSTH,X
                STZ     PEND,X
                LDA     #16
                STA     RCNT,X
                JSR     WAITLN         ; CS, DS, CD
                BCS     @to
                LDA     #0
                RTS
@to:            LDX     SRPORT         ; one missing: everything put back
                JSR     TRMCOM
                LDA     #ERRDTO
                JMP     ERROR

; TRMCOM: port X's line, and its device in CON:'s vectors where it was, put
; back as INICOM kept them, if it did (SAVED); DTR and RTS up. A 0.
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
                LDY     #1             ; the port's device back in CON:'s
:               JSR     CONGET         ; input and output if it was there
                LDX     SVPORT2        ; (SVCON: port x 2 + Y)
                ORA     SVCON,X
                TAX                    ; X: the high byte
                PHY
                LDA     VECLO,Y        ; A: the low byte
                PHA
                LDA     CONOFS,Y
                TAY
                PLA
                JSR     SETSCB
                PLY
                DEY
                BPL     :-
TRMX:           LDA     #0
                RTS

; COMRST (7g's review r1, R3): SNDINI's (SYSTEM's, and CLEARC's once sound
; was used): a port whose line INICOM kept (SAVED) with no file open on it
; (COMARM's CA_OPEN bits), its OPEN broken off by ^C in the wait for its
; lines, put back by TRMCOM. A port still open (CHAIN keeps the files) is
; left alone.
COMRST:         LDX     #1
@p:             LDA     SAVED,X
                BEQ     @n
                LDA     HOPENB,X
                AND     COMARM
                BNE     @n
                PHX
                JSR     TRMCOM
                PLX
@n:             DEX
                BPL     @p
                RTS

; CONGET: CON:'s vector Y (0 input, SCB $22; 1 output, $24): VECLO,Y its
; low byte, A and X its high byte, after X is SRPORT for the caller's PTTY,X
; (A the high byte); SVPORT2 SRPORT x 2 + Y (the input's or output's SVCON).
CONGET:         PHY
                LDA     CONOFS,Y
                TAY
                JSR     GETSCB
                PLY
                STA     VECLO,Y
                LDA     SRPORT
                ASL     A
                STA     SVPORT2
                TYA
                ORA     SVPORT2
                STA     SVPORT2
                TXA
                LDX     SRPORT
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


; SNDCOM: A to port X. Its watched lines first (WAITLN: each up, or waited
; for its time; one still down, A 3, CMERRT's Device timeout, nothing sent:
; the manual's C-10, item 3b); then SR_WRITE, tried again while the FIFO
; has no room (or flow control holds it), the lines looked at again each
; time. A 0 sent.
SNDCOM:         STX     SRPORT
                STA     WBYTE
@w:             JSR     WAITLN
                BCS     @to
                LDA     WBYTE
                STA     SRB+2
                LDA     #SR_WRITE
                JSR     SERIAL         ; A 0 sent, 1 not
                CMP     #0
                BEQ     @x
                JSR     POLKEY
                BRA     @w
@to:            LDA     #3             ; Device timeout (CKCMER's 3)
@x:             RTS

; RECCOM: C set and A the next byte of port X's ring, if one waits; else C
; clear. The port's status (STATUS, then LINES) taken when none waits and
; every 16th byte, its errors kept (PEND) and raised at the next RECCOM
; (RAISE), before its byte: so an error surfaces within 16 bytes.
RECCOM:         STX     SRPORT
                DEC     RCNT,X
                BNE     @r
                LDA     #16
                STA     RCNT,X
                JSR     LINES
@r:             JSR     RAISE
                LDA     #SR_READ
                JSR     SERIAL
                CPX     #0
                BNE     @none
                SEC
                RTS
@none:          JSR     LINES
                CLC
                RTS

; STACOM: port X's status (STATUS: its errors kept for the next read): DX
; the bytes waiting in its ring (the FIFO's taken in first), CX the room
; left (255 less them: the manual's LOF, its size the ring's). A 0.
STACOM:         STX     SRPORT
                JSR     STATUS
                LDA     SRB+2
                STA     RDL
                LDA     SRB+3
                STA     RCL
                STZ     RDH
                STZ     RCH
                LDA     #0
                RTS

; STATUS: SR_STATUS's block for port SRPORT (+2 waiting, +3 room, +4-5 the
; lost count, +6 the lines, +7 the errors since the last block, which it
; clears): a lost count risen (bytes lost while the ring was full) or the
; chip's overrun, Communication buffer overflow; framing or a break, Device
; I/O error; parity ignored (no PE: the plan's question 3). Kept in PEND.
STATUS:         LDA     #SR_STATUS
                JSR     SERIAL
                LDX     SRPORT
                LDY     #0
                LDA     SRB+4
                CMP     LOSTL,X
                BEQ     :+
                INY
:               STA     LOSTL,X
                LDA     SRB+5
                CMP     LOSTH,X
                BEQ     :+
                INY
:               STA     LOSTH,X
                LDA     SRB+7
                AND     #SF_OVERRUN
                BEQ     :+
                INY
:               TYA
                BEQ     :+
                LDA     #P_CBO
                JSR     PSET
:               LDA     SRB+7
                AND     #SF_FRAMING | SF_BREAK
                BEQ     :+
                LDA     #P_DIO
                JSR     PSET
:               RTS
PSET:           ORA     PEND,X
                STA     PEND,X
                RTS

; LINES: STATUS, and a read's lines: DSR with DS's time not 0, DCD with
; CD's, lost: Device fault (the manual's C-9, item 2c), kept in PEND.
LINES:          JSR     STATUS
                LDA     SRB+6
                EOR     #$FF
                AND     PMASK,X
                AND     #SF_DSR | SF_DCD
                BEQ     :+
                LDA     #P_DFL
                JSR     PSET
:               RTS

; RAISE: port SRPORT's first error kept (PEND), in the manual's order (C-9:
; the overflow, the device's I/O error, a fault), taken out and raised;
; none, back.
RAISE:          LDX     SRPORT
                LDA     PEND,X
                BEQ     @x
                LDY     #0
:               LSR     A
                BCS     @e
                INY
                BRA     :-
@e:             LDA     PBITS,Y
                EOR     #$FF
                AND     PEND,X
                STA     PEND,X
                LDA     PERRS,Y
                JMP     ERROR
@x:             RTS


; WAITLN: port SRPORT's watched lines (CS's CTS, DS's DSR, CD's DCD, each
; whose time isn't 0: PMASK) up, each waited for its time from now (MSNOW's
; ms), the keys looked at between (POLKEY: ^C breaks); C clear. One still
; down past its time: C set. Nothing watched: no call made.
WAITLN:         LDX     SRPORT
                LDA     PMASK,X
                BEQ     @ok
                JSR     DOWN
                BEQ     @ok
                JSR     MSNOW
                LDX     #2
:               LDA     MSN,X
                STA     WT0,X
                DEX
                BPL     :-
@l:             JSR     POLKEY
                JSR     DOWN
                BEQ     @ok
                STA     WDOWN
                JSR     MSNOW          ; WT1: the ms since, 24 bits
                SEC
                LDA     MSN
                SBC     WT0
                STA     WT1
                LDA     MSN+1
                SBC     WT0+1
                STA     WT1+1
                LDA     MSN+2
                SBC     WT0+2
                BNE     @to            ; 65,536 ms or more: past any time
                LDY     #2             ; each line down: its time past?
@t:             LDA     WDOWN
                AND     LBIT,Y
                BEQ     @nx
                TYA
                ASL     A
                ORA     SRPORT
                TAX                    ; X: the line's and the port's time
                LDA     WT1
                CMP     MSL,X
                LDA     WT1+1
                SBC     MSH,X
                BCS     @to
@nx:            DEY
                BPL     @t
                BRA     @l
@to:            SEC
                RTS
@ok:            CLC
                RTS

; DOWN: SR_STATUS (STATUS), then A the watched lines that are down, Z if none.
DOWN:           JSR     STATUS
                LDX     SRPORT
                LDA     SRB+6
                EOR     #$FF
                AND     PMASK,X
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
PTTY:           .byte   $40, $10       ; each port's device in a vector's high byte: TTY (bit 14), TTY2 (12)
PNOT:           .byte   $FF - $40, $FF - $10
CONOFS:         .byte   $22, $24       ; CON:'s input and output vectors in the SCB
HOPENB:         .byte   CA_OPEN, CA_OPEN * 2 ; COMARM's open bit for each port
; The watched lines, 0-2: CS's CTS, DS's DSR, CD's DCD (their bits in
; SR_STATUS's +6, their ms in the DCB as INICOM takes it).
LBIT:           .byte   SF_CTS, SF_DSR, SF_DCD
DOFF:           .byte   D_CS - DCB, D_DS - DCB, D_CD - DCB
; PEND's errors in the manual's order (C-9), and BASIC's numbers for them.
PBITS:          .byte   P_CBO, P_DIO, P_DFL
PERRS:          .byte   69, 57, 25

.segment "BRAM"
SRPORT:         .res    1              ; the port the routine works on
SRB:            .res    9              ; function 85's block: +0 the operation, +1 the port, +2 on
SCBB:           .res    4              ; function 49's: the offset, the operation, the word
NLINE:          .res    4              ; INICOM's line: the divisor, LCR's bits, the flow control
NMODEM:         .res    1              ;   SR_MODEM's lines
NCON:           .res    2              ;   CON:'s vectors' high bytes, the port's device out (input, output)
VECLO:          .res    2              ; CONGET's: the vectors' low bytes
SVPORT2:        .res    1              ;   and the port x 2 + Y
SAVED:          .res    2              ; each port: nonzero while SVLINE and SVCON hold
SVLINE:         .res    8              ;   its line as INICOM found it, 4 bytes a port (SR_GETLINE's +2-5)
SVCON:          .res    4              ;   its device's bit if it was in CON:'s input (port x 2) and output (+ 1)
PMASK:          .res    2              ; each port: its watched lines (LBIT's)
MSL:            .res    6              ;   each line's ms, line x 2 + port
MSH:            .res    6
LOSTL:          .res    2              ;   the lost count as last seen (SR_STATUS's +4-5)
LOSTH:          .res    2
PEND:           .res    2              ;   the errors kept for the next read (P_*)
RCNT:           .res    2              ;   the bytes to read before the next status
WBYTE:          .res    1              ; SNDCOM's byte
WT0:            .res    3              ; WAITLN's start (MSNOW's ms, low 24 bits)
WT1:            .res    2              ;   and the ms since
WDOWN:          .res    1              ;   the lines down

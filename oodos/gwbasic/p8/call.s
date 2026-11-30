; Derived from Microsoft GW-BASIC (1983).
; Copyright (c) Microsoft Corporation. MIT licence, see LICENSE.
;
; CALL86.ASM, translated, in the home block (hw/oodos.md, "The plan, phase
; 7": 7g's G3, question 5, the owner's "as recommended"):
;
;   CALLS     CALL name[(var[, var] ...)] (the source's CALLS, its carry set)
;   CALLSL    CALLS name[(var[, var] ...)] (its CALLSL, the carry clear)
;
; The routine's address is the 20-bit one PEEK takes: DEF SEG's segment x 16
; + the name's value (an integer, FRQINT's), wrapping at 1 MB. It runs only
; where that is the CPU's own, below $0C000 (blocks 0-2: the TPA and
; GW-BASIC's workspace), by a JSR there; anything else ($0C000 on: GW-BASIC's
; blocks, common memory, the program's other banks, bank 8, card memory) is
; Illegal function call, and nothing runs (the OEM table: code in a block is
; GW-BASIC's own, and a program allocates none). The 8086 far calls SAVSEG:
; the offset and checks nothing.
;
; The convention (the 8086's in the 6502's terms, as USR's: p3/gweval.s):
;
;   A         the number of parameters
;   X, Y      the list's address, low and high: on GW-BASIC's BASIC stack
;             (segment 0), an entry a parameter in CALL's order, the first at
;             +0 (the 8086's last is nearest its SP: the OO-1's order, the
;             6502's natural table). Each entry the variable's address, a
;             number's first byte or a string's descriptor (its length, then
;             the data's address, low first), as VARPTR gives; 2 bytes for
;             CALL, 4 for CALLS (the offset, then the segment, always 0 here:
;             every variable is in segment 0)
;
; The routine may change A, X, Y and the flags, the pseudo-registers ($00-
; $0F) and the FAC ($28-$30); it keeps the rest of $00-$EF, never touches
; $F0-$FF (the RSXs'), the windows or the vectors, and returns by RTS with D
; clear and I as it found it. It may call the BDOS, which keeps W3. Its
; stack is the 6502's: GETSTK, run once before the list as the source's is
; (and again for each entry), leaves S at $40 or more, at least 64 bytes; at
; the statement level S is about $F4 (the routine sees $F2, 7g's record).
; The text pointer is kept on the 6502's stack meanwhile (CALLRT's TEMP),
; and the list taken off the BASIC stack after.

.include "gwbasic.inc"

.export CALLS, CALLSL
.import PTRGET, SUBFLG, VMOVFM, GETSTK, SPUSHA, SYNCHR, CHRGTR, FCERR, SAVSEG

.code

; CALLSL: CALLS, 4-byte entries; CALLS: CALL, 2-byte ones. The source's
; carry, pushed and popped round each PTRGET, is CLFLG's bit 7 here, set for
; CALLS (where the 8086's carry is clear).
CALLSL:         SEC
                BRA     CALLS1
CALLS:          CLC
CALLS1:         ROR     CLFLG          ; bit 7: CALLS (4-byte entries)
                LDA     CURLIN         ; PRODIR (inline): not direct, if protected
                AND     CURLIN+1
                INC     A
                BNE     :+
                LDA     PROFLG
                BNE     CLFC
:               LDA     #$80           ; the name a simple variable alone
                STA     SUBFLG
                JSR     PTRGET
                JSR     VMOVFM         ; its value to the FAC
                FJSR    FRQINT         ; BX: the offset
; The address: SAVSEG x 16 + BX, 20 bits; below $0C000, the CPU's own, else
; Illegal function call.
                LDA     SAVSEG         ; RCL, A, RCH: SAVSEG x 16, 24 bits
                STA     RCL
                STZ     RCH
                LDA     SAVSEG+1
                LDX     #4
@s:             ASL     RCL
                ROL     A
                ROL     RCH
                DEX
                BNE     @s
                TAX                    ; (C clear: RCH's bit 7 was 0)
                LDA     RCL
                ADC     RBL
                STA     CLADR
                TXA
                ADC     RBH
                STA     CLADR+1
                LDA     RCH
                ADC     #0
                AND     #$0F           ; wrapping at 1 MB
                BNE     CLFC
                LDA     CLADR+1
                CMP     #$C0
                BCC     CALLS2         ; $0C000 on: not the CPU's own
CLFC:           JMP     FCERR
CALLS2:         LDA     #0             ; the stacks' room, a list or none (the source's
                JSR     GETSTK         ; GETSTK; review B4)
                LDA     #2             ; an entry's bytes
                BIT     CLFLG
                BPL     :+
                LDA     #4
:               STA     CLE
                LDA     SSP            ; the list's top: the BASIC stack's now
                STA     CLSSP
                LDA     SSP+1
                STA     CLSSP+1
                STZ     CLN
                STZ     CLARY
                DECW    TXTPTR         ; the character after the name (CHRGT2)
                JSR     CHRGTR
                BEQ     CLGO           ; no list
                JSR     SYNCHR
                .byte   '('
; GETPAR: each parameter, PTRGET's address pushed (the BASIC stack grows
; down: the first pushed is the list's last, until CLGO turns it round).
; The source's rule: a simple variable PTRGET makes moves the arrays up
; (ARYTAB with them), so once an array element has been taken (SARYFL: here
; CLARY, an address at or past ARYTAB, so the resident PTRGET is the
; source's without it) a new simple variable is Illegal function call.
@par:           LDA     #2             ; room for an entry (two words)
                JSR     GETSTK
                LDA     ARYTAB+1       ; ARYTAB before it
                PHA
                LDA     ARYTAB
                PHA
                JSR     PTRGET         ; PTR: its value
                LDA     PTR            ; an array element (SARYFL)?
                CMP     ARYTAB
                LDA     PTR+1
                SBC     ARYTAB+1
                BCC     :+
                INC     CLARY
:               PLX                    ; ARYTAB moved: a new simple variable
                PLA
                CPX     ARYTAB
                BNE     :+
                CMP     ARYTAB+1
                BEQ     @push          ; NONEWS
:               LDA     CLARY
                BNE     CLFC           ; after an array element: refused
@push:          BIT     CLFLG          ; SHTPRM: CALLS, the segment, 0
                BPL     :+
                LDA     #0
                JSR     SPUSHA
                JSR     SPUSHA
:               LDA     PTR+1          ; the offset
                JSR     SPUSHA
                LDA     PTR
                JSR     SPUSHA
                INC     CLN
                LDA     (TXTPTR)       ; the terminator: "," the next
                CMP     #','
                BNE     @end
                JSR     CHRGTR
                BRA     @par
@end:           JSR     SYNCHR         ; ENDPAR
                .byte   ')'
; CLGO (CALLST): the list put in CALL's order (R15 of the plan's review):
; pushed first to last down the BASIC stack, so the last is at SSP; the
; entries swapped end for end, from the outside in, the first then at +0.
CLGO:           LDA     SSP            ; RCL: the lowest entry
                STA     RCL
                LDA     SSP+1
                STA     RCH
                SEC                    ; RDL: the highest, an entry under the top
                LDA     CLSSP
                SBC     CLE
                STA     RDL
                LDA     CLSSP+1
                SBC     #0
                STA     RDH
@sw:            LDA     RCL            ; until they meet
                CMP     RDL
                LDA     RCH
                SBC     RDH
                BCS     @call
                LDY     CLE
                DEY
@b:             LDA     (RCL),Y        ; an entry's bytes swapped
                TAX
                LDA     (RDL),Y
                STA     (RCL),Y
                TXA
                STA     (RDL),Y
                DEY
                BPL     @b
                CLC
                LDA     RCL
                ADC     CLE
                STA     RCL
                BCC     :+
                INC     RCH
:               SEC
                LDA     RDL
                SBC     CLE
                STA     RDL
                BCS     @sw
                DEC     RDH
                BRA     @sw
@call:          LDA     TXTPTR+1       ; the text pointer kept (CALLRT's TEMP)
                PHA
                LDA     TXTPTR
                PHA
                LDA     CLN            ; A the count, X/Y the list
                LDX     SSP
                LDY     SSP+1
                JSR     CLJMP          ; the routine
; CALLRT: the text pointer back, the list off the BASIC stack, and back to
; NEWSTT.
                PLA
                STA     TXTPTR
                PLA
                STA     TXTPTR+1
                LDA     CLSSP
                STA     SSP
                LDA     CLSSP+1
                STA     SSP+1
                RTS
CLJMP:          JMP     (CLADR)

.segment "BRAM"
CLFLG:          .res    1              ; bit 7: CALLS
CLE:            .res    1              ;   an entry's bytes, 2 or 4
CLADR:          .res    2              ; the routine's address
CLSSP:          .res    2              ; SSP before the list
CLN:            .res    1              ; the parameters
CLARY:          .res    1              ; nonzero: an array element taken (SARYFL)

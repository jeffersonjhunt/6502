; OODOS's common memory, $F800-$FFFF (hw/oodos.md, "The system, phase 2"):
; the same 2 KB whatever block W3 maps, by the north bridge's common
; hole (HOLE $BE, HOLEON: block 62's top 2 KB at $F800-$FFFF whatever W3
; holds), so code here can switch W3 under itself and the next
; instruction comes from the same bytes. No block needs a copy.
;
;   $F800   the BIOS's jump table: CP/M 3's 30 entries in CP/M 3's order
;           (system.inc's BIOS; BOOT is COLD0, below), for the BDOS: they jump into block 61, so
;           they work only with the system's windows. Programs use function 50.
;           Each but BOOT and WBOOT goes through its own entry below, which
;           puts W2 on the BIOS for the call and back as it was, so the BDOS
;           may keep a hash or buffer block in W2 (hw/oodos.md, "The BDOS,
;           phase 3"); CALLW2 says which, for bank 0's $8000-$BFFF
;   STUB    the BDOS's entry ($BFFD jumps here, $0203 jumps there); 59 goes
;           to the loader instead, by LDOOR
;   WARM    the warm boot: the program's windows, a fresh stack, the CCP
;   FARCALL a call into another block through W3 (from oodos/spike/gwbasic/farcall.s)
;   NMI and the vectors; IRQ, the interrupt dispatcher, is irq.s's (L1)
;
; Common memory keeps no state but FARCALL's operand, one slot for every
; block now (hooks may not far call, so no far call nests across an
; interrupt): the hole's RO stays clear for it. W3's own RO and ROM bits
; don't reach the hole, so a program may have a block in W3 read-only. The
; stub keeps what it must on the program's own stack (three bytes under its P
; on the way in, A and X on the way out), with interrupts off.
;
; Interrupts (hw/oolib.md, question 14): the BDOS runs with them on, and
; programs and the CCP do. They are off only while the stub moves the
; windows and S, in and out (the dispatcher takes W0 to say whose stack
; it is on: the system block's only once S is the system's), in the warm
; boot, and in the Disk II driver's fields (disk2.s).

.setcpu "65C02"
.include "sys.inc"
.include "disk2.inc"
.import COLD, CCP, BDOSENT, LOADER, HOLEON
.export TPAGO, COLD0
.import D2WRIT, D2DMAS                 ; disk2.s's, for NMI
.import CONST, CONIN, CONOUT, LIST, AUXOUT, AUXIN, HOME, SELDSK, SETTRK, SETSEC
.import SETDMA, READ, WRITE, LISTST, SECTRN, CONOST, AUXIST, AUXOST, DEVTBL, DEVINI
.import DRVTBL, MULTIO, FLUSH, MOVE, TIME, SELMEM, SETBNK, XMOVE
.importzp DMABANK, CURBANK, XPEND, CESC
.import TESC
.import RAWF                           ; bios.s's, function 76's
.import RSEEN                          ; bdosmem.s's, function 76's
.import DMASEG, AMAP
.import BANK8                          ; video.s's: DM_BANK8's, which the warm boot ends (B7)
.import IRQ, CLKOFF, EVON, FHON, THON, FHBUSY, FHSKIP ; irq.s's
.import WBQUIET                         ; input.s's
.export STUB, STUBRET, WARM, FARCALL, FCRET, NMI, ROMAPPLE, ROMENTRY

.segment "JUMPS"
JUMPS:          JMP     COLD0          ; BOOT
                JMP     WARM           ; WBOOT
                JMP     W_CONST
                JMP     W_CONIN
                JMP     W_CONOUT
                JMP     W_LIST
                JMP     W_AUXOUT
                JMP     W_AUXIN
                JMP     W_HOME
                JMP     W_SELDSK
                JMP     W_SETTRK
                JMP     W_SETSEC
                JMP     W_SETDMA
                JMP     W_READ
                JMP     W_WRITE
                JMP     W_LISTST
                JMP     W_SECTRN
                JMP     W_CONOST
                JMP     W_AUXIST
                JMP     W_AUXOST
                JMP     W_DEVTBL
                JMP     W_DEVINI
                JMP     W_DRVTBL
                JMP     W_MULTIO
                JMP     W_FLUSH
                JMP     W_MOVE
                JMP     W_TIME
                JMP     W_SELMEM
                JMP     W_SETBNK
                JMP     W_XMOVE
.assert * = BIOS_ENTRY(BIOS::COUNT), error, "the jump table is CP/M 3's 30 entries"

.segment "COMMON"

; The jump table's entries: each calls its BIOS entry with W2 on the BIOS
; (block 61), CALLW2 the block its caller had there, and puts that block
; back in W2 after, keeping A, X, Y and the carry the entry returns (N and Z
; then follow A). The BIOS calls none of them itself, so CALLW2 is its
; caller's. A goes through JTA, as the stack holds the old W2.
.macro BIOSW target
                STA     JTA
                LDA     NB_WIN2
                STA     CALLW2
                PHA
                LDA     #BIOS_BLOCK
                STA     NB_WIN2
                LDA     JTA
                JSR     target
                JMP     W2BACK
.endmacro
W_CONST:        BIOSW   CONST
W_CONIN:        BIOSW   CONIN
W_CONOUT:       BIOSW   CONOUT
W_LIST:         BIOSW   LIST
W_AUXOUT:       BIOSW   AUXOUT
W_AUXIN:        BIOSW   AUXIN
W_HOME:         BIOSW   HOME
W_SELDSK:       BIOSW   SELDSK
W_SETTRK:       BIOSW   SETTRK
W_SETSEC:       BIOSW   SETSEC
W_SETDMA:       BIOSW   SETDMA
W_READ:         BIOSW   READ
W_WRITE:        BIOSW   WRITE
W_LISTST:       BIOSW   LISTST
W_SECTRN:       BIOSW   SECTRN
W_CONOST:       BIOSW   CONOST
W_AUXIST:       BIOSW   AUXIST
W_AUXOST:       BIOSW   AUXOST
W_DEVTBL:       BIOSW   DEVTBL
W_DEVINI:       BIOSW   DEVINI
W_DRVTBL:       BIOSW   DRVTBL
W_MULTIO:       BIOSW   MULTIO
W_FLUSH:        BIOSW   FLUSH
W_MOVE:         BIOSW   MOVE
W_TIME:         BIOSW   TIME
W_SELMEM:       BIOSW   SELMEM
W_SETBNK:       BIOSW   SETBNK
W_XMOVE:        BIOSW   XMOVE
W2BACK:         STA     JTA            ; the caller's W2 back
                PLA
                STA     NB_WIN2
                LDA     JTA
                RTS

; Function 59's door (hw/oodos.md, "The RSXs, phase 5"): the loader, in
; the CCP's block (59), in the caller's context, W3 on that block for it and
; the caller's block back after. Its BDOS calls come back in at STUB.
LDOOR:          CLD                    ; the loader's arithmetic is binary
                LDY     NB_WIN3
                PHY
                LDY     #CCP_BLOCK
                STY     NB_WIN3        ; the hole: this goes on, from the next instruction
                JSR     LOADER
                PLY
                STY     NB_WIN3
                CLD
                RTS

; The BDOS's entry: the program's JSR $0203 lands here through $BFFD, the
; function in Y, the parameter in A and X. The program's P, A, X and Y go on
; its own stack, and WIN0 into A and its S into X before W0 changes; then its
; S and WIN0-WIN3 into the system's zero page (ST_*), and WIN1H (ST_W1H, then
; cleared: B7), A and X read back off its stack through W1, W0-W3 become 31,
; 60, 61 and 62 and S a fresh $FF. The BDOS returns A and X; the program gets
; them back with its windows (WIN1H too), S and P, D clear, Y not kept.
STUB:           CPY     #59            ; P_LOAD: the loader, not the BDOS
                BEQ     LDOOR
                PHP
                SEI
                PHA
                PHX
                PHY
                TSX                    ; $0101,X Y, X, A, then P
                LDA     NB_WIN0
                LDY     #SYS_BLOCK
                STY     NB_WIN0        ; the system's zero page and stack from here
                STA     ST_W0
                LDA     NB_WIN1
                STA     ST_W1
                LDY     NB_WIN1H       ; its WIN1H (B7) into ST_W1H, and 0 for the BDOS: written
                BEQ     @w1h           ; only when it isn't 0 already
                STZ     NB_WIN1H
@w1h:           STY     ST_W1H
                LDA     ST_W0
                STA     NB_WIN1        ; the program's stack page at $4100 (WIN1H 0)
                LDY     $4101,X
                LDA     $4102,X
                STA     ST_X
                LDA     $4103,X
                STA     ST_A
                INX                    ; its S after the PHP
                INX
                INX
                STX     ST_S
                LDA     NB_WIN2
                STA     ST_W2
                LDA     NB_WIN3
                STA     ST_W3
                LDA     #BDOS_BLOCK
                STA     NB_WIN1
                LDA     #BIOS_BLOCK
                STA     NB_WIN2
                LDA     #RES_BLOCK
                STA     NB_WIN3        ; the hole: this goes on, from the next instruction
                LDX     #$FF
                TXS
                CLD
                CLI                    ; the BDOS runs with interrupts on (question 14)
                LDA     ST_A
                LDX     ST_X
                JSR     BDOSENT
STUBRET:        SEI                    ; off again till the program's P is back
                STA     ST_A           ; the results go on the program's stack,
                STX     ST_X           ; under its P
                LDA     ST_W0
                STA     NB_WIN1        ; its stack page at $4100, the BDOS done with W1
                LDY     ST_S
                LDA     ST_X
                STA     $4100,Y        ; X at $0100 + S, A under it, for PLA and PLX
                DEY
                LDA     ST_A
                STA     $4100,Y
                DEY
                LDA     ST_W1
                STA     NB_WIN1
                LDA     ST_W1H         ; and its WIN1H, if it had one
                BEQ     @w1h
                STA     NB_WIN1H
@w1h:           LDA     ST_W2
                STA     NB_WIN2
                TYA
                TAX
                LDY     ST_W3
                LDA     ST_W0
                STA     NB_WIN0        ; the program's zero page and stack
                TXS
                STY     NB_WIN3        ; the program's block: this goes on, in the hole
                PLA
                PLX
                PLP
                CLD
                RTS

; The warm boot: from $0200, function 0 and the BIOS's WBOOT, in any window
; state. The BIOS's banks back to 0 and no XMOVE pending, the BDOS's DMA
; segment none and its memory blocks free (phase 3c), the hooks and the
; event area gone and every interrupt but OODOS's own off (L1), the USB
; card's mouse, LEDs, repeat and the controller map as cold boot set them
; (L2), so nothing a program set reaches the next; then the program's windows (blocks 0-2, 62),
; VEC on 62, a fresh stack, D clear, and the CCP, with interrupts on (timer
; 1 and vertical blank ran on throughout: the clocks lose nothing).
WARM:           SEI
                CLD
                LDA     #RES_BLOCK
                STA     NB_WIN3        ; this code goes on, in the hole
                STA     NB_VEC
                STZ     NB_WIN0H       ; (B7) WIN0H 0 before W0 moves, inline: no stack yet
                LDA     #SYS_BLOCK
                STA     NB_WIN0
                JSR     WINH0          ; on the system's stack: WIN1H-WIN3H and VECH 0, MAP as the card says
                STZ     DMABANK        ; BANK_SYS: .assert below
                STZ     CURBANK
                STZ     XPEND
                STZ     RAWF           ; function 76's, never left set (6d's review)
                STZ     BANK8          ; DM_BANK8's: WINH0 set AP8 again (B7)
                STZ     RSEEN          ; and its drives: the next program's first call reads the units
                STZ     CESC           ; the screen's and the serial line's escape
                STZ     TESC           ; sequences: one a program left unended ends here
                LDA     #$FF           ; no DMA segment (51), and every block freed (58):
                STA     DMASEG         ; what a program set or took ends with it
                STA     DMASEG + 1
                LDX     #AMAP_LEN - 1
@free:          STZ     AMAP,X
                DEX
                BPL     @free
                STZ     FHON           ; no hook called from here on, no event area written
                STZ     THON
                STZ     EVON
                STZ     FHBUSY         ; a frame hook left by a warm boot inside it
                STZ     FHSKIP
                STZ     FHSKIP + 1
                JSR     WBQUIET        ; what the program turned on, off (DEAFEN), and the USB
                                       ; card's mouse, LEDs and repeat as cold boot had them
                STZ     NB_WIN0
                LDA     #1
                STA     NB_WIN1
                LDA     #2
                STA     NB_WIN2
                LDX     #$FF
                TXS
                CLI
                JMP     CCPGO          ; (COMMON2): W3 on the CCP's block, then the CCP

.assert BANK_SYS = 0, error, "WARM's STZs set bank 0"

; FARCALL, the spike's (oodos/spike/gwbasic/farcall.s), unchanged but for
; where it lives. Found through function 72.
;
;   JSR FARCALL / .byte block / .word target
;
; maps the block into W3, calls the target, and maps the caller's block
; back. A, X, Y and the flags reach the target as the caller left them, and
; come back as the target left them. The old block goes on the 6502's stack,
; so far calls nest. The block needs no common memory of its own: the hole
; shows OODOS's at $F800-$FFFF whatever W3 maps (OODOS 0.16, interface 17).
; This is OODOS's code, not a program's: it reads its frame in page 1 by
; address, and modifies its own operand, in the hole.
FARCALL:        PHP
                CLD                    ; binary adds below; PLP gives the caller's D back
                PHA
                PHX
                PHY
                TSX                    ; $0101,X Y, X, A, P, then the return address
                LDA     $0105,X        ; the inline bytes follow it
                STA     FCRD+1
                LDA     $0106,X
                STA     FCRD+2
                CLC                    ; return past them
                LDA     $0105,X
                ADC     #3
                STA     $0105,X
                BCC     :+
                INC     $0106,X
:               TXA                    ; 5 bytes more, under the registers
                SEC
                SBC     #5
                TAX
                TXS
                LDA     $0106,X        ; the registers down to the top
                STA     $0101,X
                LDA     $0107,X
                STA     $0102,X
                LDA     $0108,X
                STA     $0103,X
                LDA     $0109,X
                STA     $0104,X
                LDA     NB_WIN3        ; the caller's block, for FCRET
                STA     $0109,X
                LDA     #<(FCRET-1)
                STA     $0107,X
                LDA     #>(FCRET-1)
                STA     $0108,X
                LDY     #2             ; the target, less one, for RTS
                JSR     FCRD
                SEC
                SBC     #1
                STA     $0105,X
                INY
                JSR     FCRD
                SBC     #0
                STA     $0106,X
                LDY     #1             ; the block
                JSR     FCRD
                STA     NB_WIN3
                PLY
                PLX
                PLA
                PLP
                RTS                    ; to the target
FCRD:           LDA     $FFFF,Y        ; the operand is the call's return address
                RTS
FCRET:          PHP                    ; the target's return: the old block back
                PHA
                PHX                    ; TSX needs X
                TSX                    ; $0101,X X, A, P, the block, the return
                LDA     $0104,X
                STA     NB_WIN3
                LDA     $0103,X        ; drop the block from under X, A and P
                STA     $0104,X
                LDA     $0102,X
                STA     $0103,X
                LDA     $0101,X
                STA     $0102,X
                PLA                    ; the stale copy of X
                PLX
                PLA
                PLP
                RTS

; Break (NMI) and BRK: into the ROM's monitor, as BIOS 0.9's Break does it,
; with W3 and VEC back on block 63 (read-only), where the ROM's copy is. This
; code is in W3, so it can't switch W3 and go on: W0 goes to the system block
; (the monitor starts afresh, so the program's zero page and stack don't
; matter), TRAMP is written there anew, and TRAMP switches W3 and VEC and
; jumps through block 63's NMI vector to BREAK, which puts W0-W2 back on
; blocks 0-2. The Disk II first (6c's review): its write mode off and its
; motor (both harmless when it isn't writing), and the DMA controller's
; master enable put back if the driver had it off for a write; the sector
; being written is lost, the rest of its track kept.
NMI:            SEI
                LDA     DISK2_Q7OFF
                LDA     DISK2_MOTOROFF
                STZ     NB_WIN0H       ; (B7) WIN0H 0 before W0 moves, inline: the program's stack may be nowhere
                LDA     #SYS_BLOCK
                STA     NB_WIN0
                LDA     D2WRIT
                BEQ     @copy0
                STZ     D2WRIT
                LDA     D2DMAS
                STA     DMA_CONTROL
@copy0:
                LDX     #TRAMPEND - TRAMPSRC - 1
@copy:          LDA     TRAMPSRC,X
                STA     TRAMP,X
                DEX
                BPL     @copy
                JMP     TRAMP
TRAMPSRC:       STZ     NB_HOLE        ; position-independent: it runs at TRAMP. The common hole off:
                LDA     #NB_RO | ROM_BLOCK ; the ROM never runs with it on, and JMP ($FFFA) is a read
                STA     NB_WIN3
                STA     NB_VEC
                JMP     ($FFFA)        ; block 63's: the ROM's BREAK
TRAMPEND:
.assert TRAMPEND - TRAMPSRC <= 16, error, "the tramp is TRAMP's 16 bytes at most (sys.inc)"

; Apple II mode for function 75: as NMI leaves for the ROM, but to its $C806
; (APPLE: it checks the IIe ROM again, copies it to bank E, clears banks 0-3
; and switches the machine over; it never comes back), with interrupts off
; and windows 0-2 on RAM blocks 0-2, as the monitor's C806R runs it.
; (NMI needs no CLKOFF: the ROM's BREAK turns the VIA's and the video card's
; interrupts off itself, QUIET.)
ROMAPPLE:       SEI
                JSR     WINH0          ; (B7) no WINnH left for the copy into RAM
                JSR     CLKOFF         ; OODOS's interrupts off: Apple II mode has none of its own
                STZ     NB_WIN0
                LDA     #1
                STA     NB_WIN1
                LDA     #2
                STA     NB_WIN2
                LDX     #$FF
                TXS
                LDX     #APPLEEND - APPLESRC - 1
@copy:          LDA     APPLESRC,X
                STA     TRAMP,X
                DEX
                BPL     @copy
                JMP     TRAMP
APPLESRC:       STZ     NB_HOLE        ; position-independent: it runs at TRAMP. The hole off (the
                LDA     #NB_RO | ROM_BLOCK ; /RESET pulse would clear it too: the ROM never runs with it on)
                STA     NB_WIN3
                STA     NB_VEC
                JMP     $C806          ; the ROM's APPLE
APPLEEND:
.assert APPLEEND - APPLESRC <= 16, error, "the tramp is TRAMP's 16 bytes at most (sys.inc)"

; WIN0H-WIN3H and VECH to 0, and MAP written whole: AP8 set (bank 8 the
; video card's aperture, as old programs know it) with a revision 2 video
; card, clear (bank 8 RAM) without one (B7; hw/design.md, "The video aperture
; moved out of RAM"). For ROMAPPLE, and for
; WARM once W0 is on the system block (it clears WIN0H inline first, since a
; JSR through a WIN0H left set, or a read-only W0, would lose its return
; address: diag.inc's NBSET is inline for the same reason). NMI clears only
; WIN0H: the ROM's BREAK does the rest (its NBSET).
; Uses A and X. After ROMAPPLE, so that
; FARCALL keeps its cycles (no branch of its across a page).
WINH0:          STZ     NB_WIN0H
                STZ     NB_WIN1H
                STZ     NB_WIN2H
                STZ     NB_WIN3H
                STZ     NB_VECH
                LDX     #0
                LDA     VIDEO_ID
                CMP     #VIDEO_ID_V2
                BNE     @map
                INX                    ; NB_MAP_AP8
@map:           STX     NB_MAP
                RTS
.assert NB_MAP_AP8 = 1, error, "WINH0's INX sets AP8"

; The ROM's entries that take a two-byte token, for function 75: A = 2 the
; diagnostics (interface 10; hw/diag.md's plan 2) at its $C815, with A = $A5
; and Y = $5A, X the options (bit 0 full, bit 1 interactive); A = 3 Apple II
; mode with image n (interface 11; B5) at its dispatching entry $C818, with
; Y = $5A and X = $A1 (the function), A = n. Called with A and X as the
; entry takes them and Y the entry's low byte ($C8yy); as ROMAPPLE leaves for
; the ROM, and it never comes back: should the entry refuse after all (a
; diagnostics build whose own version, DG_VERSION, OODOS can't know), its RTS
; is a restart at $C800, as a reset, not a return into whatever is at $0100.
; The Disk II is stopped first, as NMI stops it; the diagnostics' stage 0
; quiets the other cards (DMA and the sound card's 6510 included) whichever
; way they are entered, and Apple II mode stops them itself. In block 62
; above the common memory, in W3 like the rest of OODOS's resident code: it
; moves W0-W2, not W3. In segment RES2, after the rest of RES, so that
; nothing before it moves. (ROMDIAG's until B5, which made it take Apple II
; mode by image too.)
.segment "RES2"
ROMENTRY:       SEI
                STZ     NB_HOLE        ; the common hole off (ENTSRC has no room): W3 is block 62 here, so
                                       ; the same bytes stay; an NMI now takes VEC 62's, the same $FFFA
                PHA                    ; A for the entry, on the BDOS's stack (W0 the system's)
                LDA     DISK2_Q7OFF    ; as NMI: the Disk II's write mode and motor off
                LDA     DISK2_MOTOROFF
                LDA     #SYS_BLOCK
                STA     NB_WIN0
                LDA     D2WRIT
                BEQ     @off
                STZ     D2WRIT
                LDA     D2DMAS
                STA     DMA_CONTROL
@off:           JSR     CLKOFF         ; OODOS's interrupts off (X and Y kept)
                PLA
                STZ     NB_WIN0
                PHA                    ; A, X and the entry, on block 0's stack page now
                PHX
                PHY
                LDA     #1
                STA     NB_WIN1
                LDA     #2
                STA     NB_WIN2
                LDX     #ENTEND - ENTSRC - 1
@copy:          LDA     ENTSRC,X
                STA     TRAMP,X
                DEX
                BPL     @copy
                PLA
                STA     TRAMP + ENTAT - ENTSRC
                PLA
                STA     TRAMP + ENTX - ENTSRC
                PLA
                STA     TRAMP + ENTA - ENTSRC
                LDX     #$FF
                TXS
                LDA     #>($C800 - 1)  ; a refusal's RTS: a restart at $C800
                PHA
                LDA     #<($C800 - 1)
                PHA
                LDY     #$5A           ; the token's second byte
                JMP     TRAMP
ENTSRC:         LDA     #NB_RO | ROM_BLOCK ; position-independent: it runs at TRAMP
                STA     NB_WIN3
                STA     NB_VEC
ENTA            = * + 1
                LDA     #0             ; written in: $A5 (the token's first byte), or the image
ENTX            = * + 1
                LDX     #0             ; the options, or $A1 (the token's function)
ENTAT           = * + 1
                JMP     $C800          ; the entry, its low byte written in
ENTEND:
.assert ENTEND - ENTSRC <= 16, error, "the tramp is TRAMP's 16 bytes at most (sys.inc)"

; The CCP's block (59) in W3 and back (the subsystems step, S4). After
; COMMON's last, so nothing there moves. Each changes W3 from the hole.
.segment "COMMON2"
; WARM's end: the CCP, W3 on its block (after WBQUIET, which needs 62).
CCPGO:          LDA     #CCP_BLOCK
                STA     NB_WIN3
                JMP     CCP
; The CCP's GO: W3 back on block 62, as a program starts (the Programmer's
; Guide, chapter 5), then the program at $0300, A, X and Y 0 (Z set).
TPAGO:          LDA     #RES_BLOCK
                STA     NB_WIN3
                TYA
                JMP     $0300          ; BP_TPA (oodos.inc): the program
; OODOS.SYS's entry (mksys.py's --entry), and the BIOS's BOOT: the common hole
; on first (HOLEON, block 61's: W2 has it from OOLDR and in a BIOS call), so
; that this goes on once W3 is the CCP's block, then cold boot there (S5).
COLD0:          JSR     HOLEON
                LDA     #CCP_BLOCK
                STA     NB_WIN3
                JMP     COLD

.segment "VECTORS"
                .word   NMI
                .word   WARM           ; RESET: VEC is 62 only while OODOS runs, so never taken
                .word   IRQ

; OODOS's transfers (the DMA campaign's transfer framework, hw/oodos.md, "OODOS 0.22"), in block 62's resident code
; (RES2, after the rest of block 62's code, so that nothing before it moves): W3 is block 62 in every BDOS and
; BIOS call, so the BDOS's file side (block 60, W1), the BIOS (block 61, W2) and the media block's drivers (58, W2)
; all reach it.
;
; DMAGO and DMA3W, memory to memory on channel 3: the one copy since OODOS 0.22 (before it, dmago.inc made two,
; block 61's and the media block's). Its callers: the BIOS (COPY's chunks, RDRUN for M:, crt.s's scroll and
; erase) and the media block's function 83.
;
; Cold boot runs in the CCP's block, 59, with W3 on it, so it reaches DMAGO's callers only through COLD62, its door
; (irq.s's CALL62 with X = R62_COLD, input.s's R62TAB): BINIT (its CRTINIT clears the screen), MFORMAT (M:'s
; directory, by COPY) and its own PUT (the console). After the boot W3 is 62 wherever the BIOS runs.

.setcpu "65C02"
.include "sys.inc"
.importzp SRCP, DSTP, DCOUNT           ; bios.s's
.import BINIT, MFORMAT, CLKINIT
.export DMAGO, COLD62, COLDCH

.segment "SYSBSS"
COLDCH:         .res    1              ; cold boot's PUT: its character, through the door (CALL62 uses A)

.segment "RESBSS"
DLEFT:          .res    2              ; DMAGO's bytes still to copy, less 1
DSAVE:          .res    4              ; and SRCP's and DSTP's +1-2 as it was given them
DPIECE:         .res    1              ; DMAGO's block's high byte: >DMA_CHUNK_W or >DMA_CHUNK_B

.segment "RES2"

; DCOUNT bytes (0: 65,536) from SRCP to DSTP, physical, by DMA channel 3, in block transfers of DMA_CHUNK_W bytes
; at most (words: SRCP and DSTP of one parity) or DMA_CHUNK_B (bytes), 4,096 cycles either way (the piece rule,
; sys.inc), each waited for: programmed stopped in channel 3's own block (revision 3: no SELECT, so nothing is
; saved, and an interrupt between blocks can't move what is set here; the master enable stays on); each given up
; after about 0.1 s. The CPU waits through a block transfer and can take no interrupt in it: blocks under a tick
; (7,159 cycles) let the tick due be taken between them, on time. Between blocks a pending interrupt is taken, if
; the caller has them on. A copy up over itself (crt.s's erase, a word at a time; DM_FILL's, a byte at a time) comes
; out as one transfer's would: each block starts where the last ended. DCOUNT, SRCP and DSTP are kept, as they were
; before the blocks: the addresses are stepped for each block and put back after (DSAVE). Uses A, X, Y.
DMAGO:          LDA     SRCP           ; the block: 4 KB with the two of one parity (words), 2 KB if not
                EOR     DSTP
                LSR     A
                LDA     #>DMA_CHUNK_W
                BCC     @piece
                LDA     #>DMA_CHUNK_B
@piece:         STA     DPIECE
                LDX     #1             ; the addresses' high two bytes kept: a block
@save:          LDA     SRCP + 1,X     ; steps only them
                STA     DSAVE,X
                LDA     DSTP + 1,X
                STA     DSAVE + 2,X
                DEX
                BPL     @save
                SEC
                LDA     DCOUNT
                SBC     #1
                STA     DLEFT
                LDA     DCOUNT + 1
                SBC     #0
                STA     DLEFT + 1      ; $FFFF: 65,536
@block:         LDA     #DMA_CH3       ; channel 3's own block: no SELECT to save
                STA     DMA_ABORT
                LDX     #2
@regs:          LDA     SRCP,X
                STA     DMA_ADDR + DMA_B3,X
                LDA     DSTP,X
                STA     DMA_DEST + DMA_B3,X
                DEX
                BPL     @regs
                LDA     DLEFT + 1
                CMP     DPIECE
                BCC     @last          ; a block's bytes or fewer left
                STZ     DMA_COUNT + DMA_B3
                LDA     DPIECE
                STA     DMA_COUNT + DMA_B3 + 1
                JSR     DMA3W
                SEC
                LDA     DLEFT + 1
                SBC     DPIECE
                STA     DLEFT + 1
                CLC
                LDA     SRCP + 1
                ADC     DPIECE
                STA     SRCP + 1
                BCC     @src
                INC     SRCP + 2
@src:           CLC
                LDA     DSTP + 1
                ADC     DPIECE
                STA     DSTP + 1
                BCC     @block
                INC     DSTP + 2
                BRA     @block
@last:          CLC
                LDA     DLEFT
                ADC     #1
                STA     DMA_COUNT + DMA_B3
                LDA     DLEFT + 1
                ADC     #0
                STA     DMA_COUNT + DMA_B3 + 1
                JSR     DMA3W
                LDX     #1
@back:          LDA     DSAVE,X
                STA     SRCP + 1,X
                LDA     DSAVE + 2,X
                STA     DSTP + 1,X
                DEX
                BPL     @back
                RTS
.assert <DMA_CHUNK_W = 0 && <DMA_CHUNK_B = 0, error, "DMAGO steps the addresses' middle bytes alone"

; Channel 3 started as programmed, memory to memory, and waited for: given up (stopped) after 65,536 polls. Only
; inside DMAGO's stretch.
DMA3W:          LDA     #DMA_M2M
                STA     DMA_MODE + DMA_B3
                LDA     #DMA_GO
                STA     DMA_CTRL + DMA_B3
                LDX     #0
                LDY     #0
@wait:          LDA     DMA_CTRL + DMA_B3
                LSR     A
                BCC     @done
                DEX
                BNE     @wait
                DEY
                BNE     @wait
                LDA     #DMA_CH3
                STA     DMA_ABORT
@done:          RTS

; Cold boot's door (irq.s's CALL62, X = R62_COLD; cold.s, in the CCP's block, with W3 on it): Y one of the C62_*
; (sys.inc), the routine run with W3 on block 62, so that what it calls reaches DMAGO. W2 is block 61 then (OOLDR's).
COLD62:         TYA
                TAX
                JMP     (C62TAB,X)
C62TAB:         .word   CLKINIT, BINIT, MFORMAT, COLDPUT
.assert C62_CLK = 0 && C62_BINIT = 2 && C62_MFMT = 4 && C62_PUT = 6, error, "C62TAB is in sys.inc's C62_* order"

; Cold boot's PUT: COLDCH to the console, by the jump table's CONOUT.
COLDPUT:        LDA     COLDCH
                JMP     JT(BIOS::CONOUT)


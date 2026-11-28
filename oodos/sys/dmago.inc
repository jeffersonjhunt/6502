; DMAGO and DMA3W (bios.s's header to DMAGO has what they do), one source for
; two copies: bios.s's, in block 61 (DMAGO, DMA3W), and video.s's, in the
; media block (MDMAGO, MDMA3W), so that each block's code calls its own
; without leaving the block (the subsystems step, S3). They share their
; variables: SRCP, DSTP and DCOUNT (zero page), DSAVE, DLEFT and DPIECE
; (SYSBSS, bios.s's). The DMA campaign merges the two in block 62.

.ifndef DMAGO_INC
DMAGO_INC = 1

; A block's size by the piece rule (sys.inc): unmasked, 4,096 cycles at most, 2 a transfer. Channel 3's CARD is $18
; (WIDE, DMAWARM's table), so with the source and destination of one parity it moves words: 4 KB. Of different
; parities the controller moves bytes: 2 KB.
DMA_CHUNK_W     = 4096
DMA_CHUNK_B     = 2048
.assert DMA_CHUNK_W / 2 * 2 <= PIECE_UNMASKED, error, "DMAGO's block in words: 2 cycles a word"
.assert DMA_CHUNK_B * 2 <= PIECE_UNMASKED, error, "DMAGO's block in bytes: 2 cycles a byte"

.macro DMAGO_CODE go, w3w
go:             LDA     SRCP           ; the block: 4 KB with the two of one parity (words), 2 KB if not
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
                JSR     w3w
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
                JSR     w3w
                LDX     #1
@back:          LDA     DSAVE,X
                STA     SRCP + 1,X
                LDA     DSAVE + 2,X
                STA     DSTP + 1,X
                DEX
                BPL     @back
                RTS
.assert <DMA_CHUNK_W = 0 && <DMA_CHUNK_B = 0, error, "DMAGO steps the addresses' middle bytes alone"

; Channel 3 started as programmed, memory to memory, and waited for: given
; up (stopped) after 65,536 polls. Only inside DMAGO's stretch.
w3w:            LDA     #DMA_M2M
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
.endmacro

.endif

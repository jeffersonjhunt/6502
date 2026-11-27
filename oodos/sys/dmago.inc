; DMAGO and DMA3W (bios.s's header to DMAGO has what they do), one source for
; two copies: bios.s's, in block 61 (DMAGO, DMA3W), and video.s's, in the
; media block (MDMAGO, MDMA3W), so that each block's code calls its own
; without leaving the block (the subsystems step, S3). They share their
; variables: SRCP, DSTP and DCOUNT (zero page), DSAVE and DLEFT (SYSBSS,
; bios.s's). The DMA campaign merges the two in block 62.

.ifndef DMAGO_INC
DMAGO_INC = 1

DMA_CHUNK       = 2048
.assert DMA_CHUNK * 2 + 400 < TICK_CYCLES, error, "a DMAGO block and its setting up within a tick"

.macro DMAGO_CODE go, w3w
go:             LDX     #1             ; the addresses' high two bytes kept: a block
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
                LDA     DMA_CONTROL
                PHA
                AND     #<~DMA_SEL
                ORA     #DMA_MASTER | DMA_SEL3 ; the window on channel 3
                STA     DMA_CONTROL
@block:         LDA     #DMA_CH3
                STA     DMA_ABORT
                LDX     #2
@regs:          LDA     SRCP,X
                STA     DMA_ADDR,X
                LDA     DSTP,X
                STA     DMA_DEST,X
                DEX
                BPL     @regs
                LDA     DLEFT + 1
                CMP     #>DMA_CHUNK
                BCC     @last          ; DMA_CHUNK bytes or fewer left
                STZ     DMA_COUNT
                LDA     #>DMA_CHUNK
                STA     DMA_COUNT + 1
                JSR     w3w
                SEC
                LDA     DLEFT + 1
                SBC     #>DMA_CHUNK
                STA     DLEFT + 1
                CLC
                LDA     SRCP + 1
                ADC     #>DMA_CHUNK
                STA     SRCP + 1
                BCC     @src
                INC     SRCP + 2
@src:           CLC
                LDA     DSTP + 1
                ADC     #>DMA_CHUNK
                STA     DSTP + 1
                BCC     @block
                INC     DSTP + 2
                BRA     @block
@last:          CLC
                LDA     DLEFT
                ADC     #1
                STA     DMA_COUNT
                LDA     DLEFT + 1
                ADC     #0
                STA     DMA_COUNT + 1
                JSR     w3w
                LDX     #1
@back:          LDA     DSAVE,X
                STA     SRCP + 1,X
                LDA     DSAVE + 2,X
                STA     DSTP + 1,X
                DEX
                BPL     @back
                PLA                    ; CONTROL as DMAGO found it, SELECT with it
                STA     DMA_CONTROL
                RTS
.assert <DMA_CHUNK = 0, error, "DMAGO steps the addresses' middle bytes alone"

; Channel 3 started as programmed, memory to memory, and waited for: given
; up (stopped) after 65,536 polls. Only inside DMAGO's stretch, with the
; window on channel 3.
w3w:            LDA     #DMA_M2M
                STA     DMA_MODE
                LDA     #DMA_GO
                STA     DMA_CTRL
                LDX     #0
                LDY     #0
@wait:          LDA     DMA_CTRL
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

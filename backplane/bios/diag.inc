; The ROM's diagnostics (hw/diag.md, plan 2): what blocks 21, 22 and 23 share.
;
; Each block is seen at $8000-$BFFF through W2, one at a time, and starts with
; the same header (DG_HEADER below):
;
;   $8000  "OOHWDIAG", the signature the BIOS and the hand-offs check
;   $8008  the block's place: 0 block 23, 1 block 22, 2 block 21
;   $8009  the build's version (DG_VERSION), the same in all three
;   $800A  the gate: STA NB_WIN2, then JMP ($8010,X). Its bytes are the same
;          in every block, so the fetch after the STA comes from the block
;          just mapped and takes that block's entry X: a hand-off needs no RAM
;   $8010  the block's entries, three words (X = 0, 2, 4)
;   $801C  the BIOS version this build was linked with: major, minor (bios.s's
;          BIOS_VMAJ, BIOS_VMIN, below). The BIOS checks the signature, DG_VERSION
;          and this before it enters block 23 (RESET, CHKSIG)
;   $8020  the Break stub: LDA #DG_B23, STA NB_WIN2; block 23 goes on at
;          $8025 to its handler. VEC is on block 23 while the core runs, and
;          its NMI and IRQ vectors are $8020, whichever block W2 holds
;
; What the run keeps across the hand-offs is here, at fixed addresses in the
; core's zero page: the first 512 bytes of the RAM block stage 2 chose for
; W0, tested before anything is kept there. $00-$07 are left alone; the
; library's own zero page and variables are block 23's at $40-$4F and
; $0100-$0147 (DZP, DBSS in bios.cfg), blocks 22's and 21's at $60-$FF and
; $0148-$01D7 (one block runs at a time); the stack starts at $01FF, with 40
; bytes ($01D8-$01FF) in blocks 22 and 21.

.ifndef DIAG_INC
DIAG_INC = 1

DG_VERSION      = 1                    ; ROM DIAGNOSTICS 0.1

; Timer 2's waits (TZERO, TTICK: T_ACC counts PHI2 cycles), in the clock's cycles (HZ, backplane.inc), to the
; nearest unit: a second of 65,536-cycle units (T_ACC + 2), 9 and 30 s of 2^24 (T_ACC + 3).
DG_1S           = (HZ + 32768) / 65536             ; 109 at 7.16 MHz
DG_9S           = (9 * HZ + $800000) / $1000000     ; 4
DG_30S          = (30 * HZ + $800000) / $1000000    ; 13

; The BIOS's version, the one place it is set (review NN4): bios.s's greeting,
; the diagnostics' header line and the BIOS block 23 records (DG_LINKED) are all
; made from these
BIOS_VMAJ       = 0
BIOS_VMIN       = 26
.define BIOS_VERSION .sprintf("%d.%d", BIOS_VMAJ, BIOS_VMIN)
DG_B21          = NB_ROM | NB_RO | 21  ; the three blocks as W2 maps them
DG_B22          = NB_ROM | NB_RO | 22
DG_B23          = NB_ROM | NB_RO | 23
DG_FLASH31      = NB_ROM | NB_RO | 31  ; the BIOS, W3's and VEC's at reset
DG_GATE         = $800A
DG_ENTRIES      = $8010
DG_BREAK        = $8020
DG_LINKED       = $801C                ; the BIOS version it was linked with: major, minor

; The core's ways back into the BIOS: fixed trampolines at the top of block 31,
; just under the vectors, outside the jump table (bios.s asserts them), so the
; core never jumps to an address a later BIOS could move
DG_TBOOT        = $FFF4                ; JMP BOOT: the boot, as after a reset (past the switch check)
DG_TMON         = $FFF7                ; JMP MONBOOT: the BIOS copied, the greeting, the monitor

; Block 23's entries (X)
DE_PROMPT       = 0                    ; the reset's prompt (switch 19 up), no RAM: CONT or Y within 5 s
DE_GO           = 2                    ; stage 0 on, the caller has asked already ($C812, $C815)
DE_LOOP         = 4                    ; the loop's next pass: stage 3 on
; Block 22's and 21's
DE_START        = 0                    ; their first stage

; P3's breakpoint address (hw/diag.md, plan 2, LL1): the BIOS's RESET turns the
; breakpoint off when BPADDR holds it, and only then
DG_P3ADDR       = $BD1A5               ; RAM block 47, +$11A5

; WAIT3, the options' way through stages 0-2 (which keep no RAM): bit 0 set
; by $C815 (a program's entry: the switches don't count), bit 1 set by stage
; 1 when a flash block's sum is wrong, bits 6 and 7 a program's full and
; interactive. Wait states are reserved for turbo and do nothing at /2
; (hw/design.md); every /RESET clears WAIT3. Bits 0-1 are module C's (the
; Disk II, which the core never touches but for its ID), 6-7 module F's.
DW_PROGRAM      = $01
DW_FLASHBAD     = $02
DW_FULL         = $40
DW_ASK          = $80

; The run's state, in the core's zero page
DG_OPT          = $10                  ; DO_* below
DG_W0           = $11                  ; the block W0 holds
DG_PASS         = $12                  ; 2 bytes: the pass, from 1
DG_NFAIL        = $14                  ; stages failed this pass
DG_FSTAGE       = $15                  ; the first failure's stage (0: none yet)
DG_FBLK         = $16                  ; its block
DG_FOFS         = $17                  ; 2 bytes: its offset in the block
DG_FGOT         = $19                  ; what was read
DG_FWANT        = $1A                  ; what was written
DG_MODS         = $1B                  ; bit n: RAM module n answered (stage 3)
DG_STAGE        = $1C                  ; the stage running
DG_NDET         = $1D                  ; detail lines written this stage
DG_ROW          = $1E                  ; the screen's cursor
DG_COL          = $1F
DG_SCR          = $20                  ; bit 7: the video card, so a screen; bit 6: write to it now
DG_APER         = $21                  ; 1: bank 8 is the video card's aperture, so not RAM: MAP's AP8,
                                       ;   which GO clears (0)
DG_KEY          = $22                  ; the key that ended the run
DG_PTR          = $24                  ; 2 bytes: a string
DG_BLK          = $26                  ; the block a loop is on
DG_T0           = $27                  ; scratch, 4 bytes
DG_SPARE        = $2B                  ; the block W0 moves to for its own test
DG_MGOT         = $2C                  ; a memory fault's byte read (MEMFAULT)
DG_MWANT        = $2D                  ; and written
DG_SHOWN        = $23                  ; the run's first detail is on the screen
DG_N16          = $2E                  ; 2 bytes: PUTDEC16's number
DG_RES          = $30                  ; 16 bytes: stage n's result, DR_*
DG_BAD          = $08                  ; 8 bytes: bit b%8 of byte b/8, RAM block b failed this pass
DG_TALLY        = $50                  ; 4 bytes: the card tests passed, failed, skipped and measured
                                       ;   (INFO) this pass (blocks 22 and 21; block 23 zeroes them)

DO_FULL         = $01
DO_LOOP         = $02
DO_ASK          = $04
DO_PROGRAM      = $80                  ; entered by $C815: the options are the program's

DR_NONE         = 0                    ; not run (yet)
DR_PASS         = 1
DR_FAIL         = 2
DR_SKIP         = 3
DR_INFO         = 4                    ; a card test's measurement, with no limit (DG_TALLY's fourth)

DG_MUTE         = $20                  ; DG_SCR bit 5: PUTC leaves the serial line out (the screen only)

; The screen's form: stage n's line on row n + 2, the first failure on row
; 18, the result on row 20, the keys on row 21
DG_ROWDET       = 18
DG_ROWRES       = 20
DG_ROWKEYS      = 21

DG_TEXT         = $002000              ; the text layer's cells in card memory (video.s's TEXT_CARD)
DG_FONT         = $000400
DG_ATTR         = $07
DG_COLS         = 80
DG_ROWS         = 30
DG_RESCOL       = 60                   ; a stage line's result

; The header every block starts with: its signature, place and version, the
; gate, its entries (up to eight), and the Break stub.
.macro DG_HEADER place, e0, e1, e2
        .byte   "OOHWDIAG"
        .byte   place, DG_VERSION
        sta     NB_WIN2                ; $800A: the gate
        jmp     (DG_ENTRIES,x)
        .word   e0
.ifblank e1
        .word   0
.else
        .word   e1
.endif
.ifblank e2
        .word   0
.else
        .word   e2
.endif
        .res    6, $FF
        .byte   BIOS_VMAJ, BIOS_VMIN   ; $801C: the BIOS this was linked with
        .res    2, $FF
        lda     #DG_B23                ; $8020: the Break stub
        sta     NB_WIN2
.endmacro


; The card stages' text (blocks 22 and 21, diagtest.inc's routines): a macro
; puts its string after a JMP, so each line's words are where they are said.
; Its labels are unnamed, so a routine's cheap local labels (@x) reach past it.
; A test's line begun with a name and text: TB "NB1  ID $".
.macro TB text
                lda     #<:+
                ldx     #>:+
                jsr     TBEG
                jmp     :++
:               .byte   text, 0
:
.endmacro

; Text on the line at the cursor: SAY "TEXT".
.macro SAY text
                lda     #<:+
                ldx     #>:+
                jsr     PUTS
                jmp     :++
:               .byte   text, 0
:
.endmacro

; The test failed, with a detail line: TD "WHAT WAS SEEN"; the code after it
; runs on.
.macro TD text
                lda     #<:+
                ldx     #>:+
                jsr     TDETS
                jmp     :++
:               .byte   text, 0
:
.endmacro

; The test skipped, and why: TS "NO DMA CONTROLLER".
.macro TS text
                lda     #<:+
                ldx     #>:+
                jsr     TSKIPR
                jmp     :++
:               .byte   text, 0
:
.endmacro

; diagtest.inc's variables, in the zero page of the block that includes it
; (declared before the code, so the assembler gives them zero page modes).
.macro DTVARS
T_OPEN:         .res    1              ; a test's line is open
C_FAIL:         .res    1              ; one of the stage's tests failed
C_NAME:         .res    2              ; the stage's name
T_ACC:          .res    4              ; timer 2's cycles since TZERO
T_PREV:         .res    2
T_D:            .res    4              ; scratch
T_N:            .res    4              ; a number (CLOSE, DEC32, TCARDF)
T_PA:           .res    3              ; a physical address (PHYSB)
T_GOOD:         .res    1
.endmacro

; diagsnd.inc's variables, as DTVARS's.
.macro DSVARS
SN_MASK:        .res    1              ; SNDWT's STATUS bits; SNDEVT's kind read
SN_WANT:        .res    1              ; SNDEVT's kind wanted
SN_PTR:         .res    2              ; SNDCMD's record; SNDDATA's bytes
.endmacro

; Every card quiet, as the BIOS's QUIET (bios.s) does it, with no JSR: DMA
; stopped (all eight channels, each one's CARD back to its reset module; X and Y
; not kept), the SD card's command abandoned, every card's interrupt off, the
; sound card's every sound stopped (CTRL's RESET), the clock's TICK
; cleared, the timebase's MSIE off (the mirror off, TBDIV 1, the shadow off), the VIA's and both UARTs'
; interrupts off. The breakpoint is left alone.
.macro QUIETM
        .local sd, idle, chans, chan, card, usb, video, sound, panel, via
                lda     #NB_RTC_TICK
                sta     NB_RTCCTL
                lda     #NB_TB_MSF | NB_TB_OVR
                sta     NB_TBCTL
                lda     #NB_MIR_MLATE
                sta     NB_MIRCTL
                lda     #1
                sta     NB_TBDIVL
                stz     NB_TBDIVH
                stz     NB_SHCTL
                lda     DMA_ID
                cmp     #DMA_ID_V3
                bne     sd
                lda     #DMA_ALL
                sta     DMA_ABORT
                sta     DMA_STATUS
                stz     DMA_IEN
sd:             lda     SD_ID
                cmp     #SD_ID_V1
                bne     chans
                stz     SD_IEN
                lda     SD_STATUS
                bpl     idle
                lda     #SD_CTRL_RESET
                sta     SD_CTRL
                bra     chans
idle:           stz     SD_CTRL
chans:          lda     DMA_ID         ; each channel's block, 7-0 (X = DMA_Bn): CARD its
                cmp     #DMA_ID_V3     ;   reset module (7, 9, A, then none), computed, not a
                bne     usb            ;   table (no copy of one to reach in each block)
                ldx     #DMA_B7
chan:           lda     #DMA_NONE
                cpx     #DMA_B3
                bcs     card
                txa                    ; 0, 1, 2 (X $00, $10, $20): 7, 9, A
                lsr     a
                lsr     a
                lsr     a
                lsr     a
                cmp     #1             ; carry set from 1 on (D is clear)
                adc     #DMA_MOD_SD
card:           sta     DMA_CARD,x
                txa
                sec
                sbc     #DMA_BLOCK
                tax
                bcs     chan

usb:            lda     USB_ID
                cmp     #USB_ID_V1
                bne     video
                stz     USB_IEN
video:          lda     VIDEO_ID
                cmp     #VIDEO_ID_V2
                bne     sound
                stz     VIDEO_IEN
                stz     VIDEO_SPLASH
                stz     VIDEO_PCTL
sound:          lda     SOUND_ID       ; revision 3: CTRL's RESET strobe stops every sound
                cmp     #SOUND_ID_V3   ;   (the transfer, both FIFOs and IEN with them)
                bne     panel
                lda     #SOUND_CTRL_RESET
                sta     SOUND_CTRL
panel:          lda     CONSOLE_ID
                cmp     #CONSOLE_ID_V1
                bne     via
                stz     CONSOLE_IEN
                lda     #1
                sta     CONSOLE_ISR
via:            lda     #$7F
                sta     VIA_IER
                stz     COM1 + UART_IER
                stz     COM2 + UART_IER
.endmacro

; The north bridge's window and vector registers set as the BIOS leaves them (step B7): WIN0H-WIN3H and
; VECH 0 (every window and the vectors below 1 MB), then MAP written whole: AP8 set (bank 8 the aperture)
; with the video card ($92), clear (bank 8 RAM) with none. With `clear`, MAP is 0 whatever the
; card: the diagnostics' GO, which tests bank 8 as RAM and reaches the aperture at $E00000. Inline, with
; no stack: a subroutine that moved WIN0H would lose its own return address. A is kept; X and Y aren't.
.macro NBSET clear
        .local map
                stz     NB_WIN0H
                stz     NB_WIN1H
                stz     NB_WIN2H
                stz     NB_WIN3H
                stz     NB_VECH
                ldx     #0
.ifblank clear
                ldy     VIDEO_ID
                cpy     #VIDEO_ID_V2
                bne     map
                inx                    ; AP8
.endif
map:            stx     NB_MAP
.endmacro

; What a run changed, back as /RESET leaves it, with no stack (so Break's too,
; and the end's: diagcon.inc's PUTBACK is this and an RTS): every card quiet
; as stage 0 makes them (QUIETM: whatever a test had running, a tone, the
; stream, a DMA transfer or an SD command, stops before the boot), the
; aperture's slots, the port, the DMA controller's CONTROL ($70, SELECT 0) and every channel's CARD
; (QUIETM), the VIA (ACR 0, timer 1 a one-shot left to run out, its flags
; cleared and its interrupts off), WAIT0-3 (the diagnostics own WAIT3, and
; zero every wait state on the way out), P3's breakpoint (BPCTRL 0 when
; BPADDR holds P3's address, so a user's own is kept), the lights, VEC on the flash's top
; block and W1 on block 1. W0 and W2 are the BIOS's to put back: its BOOT
; and MONBOOT (DG_TBOOT, DG_TMON) start with W0.
.macro PUTBACKM
        .local slot, via, bp
                ldx     #6
slot:           txa
                lsr     a
                sta     VIDEO_SLOT0,x
                stz     VIDEO_SLOT0 + 1,x
                dex
                dex
                bpl     slot
                lda     #1
                sta     VIDEO_PSTEP
                stz     VIDEO_PSTEP + 1
                stz     VIDEO_PCTL
                lda     #$70
                sta     DMA_CONTROL
                QUIETM                 ; every card quiet first (review P1): DMA aborted, the SD card's
                                       ;   command abandoned, the SIDs, the stream and the ES5503 stopped
via:            stz     VIA_ACR        ; timer 1 one-shot; then started on a count it ends at once
                lda     #2
                sta     VIA_T1CL
                stz     VIA_T1CH
                nop
                nop
                nop
                nop
                lda     #$7F
                sta     VIA_IER
                sta     VIA_IFR
                stz     NB_WAIT0
                stz     NB_WAIT1
                stz     NB_WAIT2
                stz     NB_WAIT3
                lda     CONSOLE_ID     ; P3's breakpoint off, and only P3's (BPADDR its address, as the
                cmp     #CONSOLE_ID_V1 ;   BIOS's RESET checks it, LL1): Break during P3 leaves it off
                bne     bp
                lda     CONSOLE_BPADDR
                cmp     #<DG_P3ADDR
                bne     bp
                lda     CONSOLE_BPADDR + 1
                cmp     #>DG_P3ADDR
                bne     bp
                lda     CONSOLE_BPADDR + 2
                cmp     #^DG_P3ADDR
                bne     bp
                stz     CONSOLE_BPCTRL
                lda     #$02           ; STATUS's HIT cleared
                sta     CONSOLE_STATUS
bp:             stz     CONSOLE_DISPLAY
                stz     CONSOLE_CTRL
                lda     #DG_FLASH31
                sta     NB_VEC
                lda     #1
                sta     NB_WIN1
.endmacro

.endif

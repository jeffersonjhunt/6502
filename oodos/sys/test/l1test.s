; L1TEST: OOLIB's L1 (hw/oolib.md, "The plan"): the clocks, the event area,
; the hooks and function 80, for test_oodos_clock*.cpp, a case by the command
; tail's first letter (the second for H), a line a result. "aa xx" is A and
; X as the BDOS returned them.
;
;   I   INFO aa xx (80's FT_INFO, no block: OOLIB 02, areas 03); INFOB and its
;       block's 4 bytes (02 03, the clocks 03, layout 02); VER and 12 bytes of
;       a buffer of $EE that 72 fills (its 10, then EE EE)
;   A   the event area's refusals, each R? aa: R1 15 bytes, R2 across $4000,
;       R3 in the I/O hole, R4 in W3, R5 no block, R6 W1 on the system block;
;       then OPEN aa xx (AREA, 32 bytes, filled with $5A first), DELAY aa xx
;       (500 ms), AREA and its 32 bytes, COUNT and FT_COUNT's 8, CLOSE aa
;       xx; then 300 ms more (DELAY2) with it closed, and AFTER and its 16
;   W   FT_COUNT's 8 (W0), FT_WAIT for 30 frames: WAIT aa xx; FT_COUNT's 8
;       (W1); FT_WAIT with no block: NEXT aa xx
;   D   D0 and the ms counter's low word, FT_DELAY of 1000: DELAY aa xx; D1
;   H?  the hooks: set with W1 on block 5 (HOOKBLK), W1 back on 1 after. The
;       frame hook counts at $4000 (W1's view, block 5's $14000), keeps the
;       windows it ran with at $4004 and its P at $4008, counts in zero page
;       (FZ); the tick hook (every 10 ms) the same at $4010, $4014, $4018 (TZ).
;       Each pushes 16 bytes and pops them, and puts A, X and Y to $A5, $5A,
;       $C3. FHOOK aa xx, THOOK aa xx, then:
;       B  waits 1000 ms in the BDOS (FT_DELAY), 100 bytes pushed first and
;          checked after: its S at the call is under the BDOS's (fresh at
;          each call) by more than a hook takes, so a hook stacking under
;          the BDOS's S, not under the program's at its call, overwrites them
;       P  runs 1000 ms outside it (by the event area's ms counter), checking
;          its registers, windows and a value on its stack all the while
;       C  waits in function 10 (a ^C ends it)
;       N  loops for ever, no BDOS call (Break ends it)
;       W  nothing: the warm boot at once
;       then (B, P) FZ ff TZ tt BAD bb (registers, windows or stack found
;       changed) and JMP WBOOT
;   B   the budgets: a frame hook of about 8,000 cycles and a tick hook of
;       about 300 every millisecond, 2,000 ms in the BDOS (FT_DELAY); then
;       COSTS aa xx and FT_COSTS's 6 bytes
;   E   interrupts OODOS doesn't answer: the video card's line interrupt and
;       the VIA's timer 2 turned on (against the rules); 200 ms later ALIVE,
;       and the enables as they are (VIEN vv, VIER ii); then timer 2's enable
;       on again, and the warm boot
;   S   SCROLLS lines, each scrolling the screen (a DMA copy of 4,640 bytes)
;   R   the 6551's receive interrupt on (against the rules); a key by
;       function 1: KEY kk; CMD and the 6551's command register; the warm boot
;   K   a full-budget frame hook (B's), then KPASSES times: a delay of
;       1,100 + 1 ms a pass (the drive stops, and the frame hook's phase
;       against the disk moves), O:K.BIN deleted, made, KRECS records
;       written, closed; K pp and each step's A (delete, make, the writes'
;       ORed, close); KERR and the steps that failed (the first delete must
;       find no file, $FF, each later one the last pass's, 0-3); then the
;       last pass's file read back: KREAD, the open's A and the records that
;       didn't read or weren't as written. KA: the event area open (layout 1)
;       first, so the bridge's mirror (DMA channel 7) runs through the reads
;   F   the event area open (layout 1, 32 bytes; F2: layout 2, 256 bytes,
;       so the tick's handler runs each ms), then FT_COUNT (with its block)
;       FCALLS times in a loop, nothing printed (test_oodos_clock's O2
;       watches SNAP); CLOSE; the warm boot
;   G   the event area open (GH: and a tick hook every ms, a bare RTS), then
;       8 passes: interrupts off for about 20 ms (SEI at GSEI, a spin, CLI at
;       GCLI; GS: about 3 ms), then 20 ms with them on; CLOSE;
;       the warm boot (ticks run together, OVR, a frame and a tick at once:
;       test_oodos_clock's O3 and the_tick_and_another_card_together)
;   C   FT_CLOCK (interface 17): with no block CNB aa xx (refused); then
;       CLOCK aa xx and its block's 8 bytes (CLK1), FT_DELAY of 250, the same
;       (CLOCK2, CLK2); the warm boot
;   Z   the event area open (layout 1), left open: ZW the warm boot at once,
;       ZC waits in function 10 (a ^C ends it), ZN loops (Break ends it)
;   Y   a tick hook every 5 ms counting calls (Y2: with a layout-2 area
;       open too), FT_DELAY of 1000, then YN nn nn (the calls, low byte
;       first) and the warm boot
;   U   a layout-2 area open, a tick hook every 1000 ms counting calls, 20 ms,
;       then a layout-1 area of 143 bytes opened in its place, 500 ms more:
;       UN nn nn (the calls: 0, none due yet) and the warm boot
;   V   a tick hook every 20 ms counting calls (V2: with a layout-2 area),
;       then 30 times: a frame hook set, FT_WAIT, the frame hook cleared,
;       FT_WAIT; VMS mm mm (the ms that took) and VN nn nn (the calls)

        .setcpu "65C02"
        .include "oodos.inc"
        .include "backplane.inc"
        .include "system.inc"

        OODOS_HEADER
        .include "printzp.inc"

HOOKBLK = 5
SENTS   = 100                           ; H B's sentinels
SCROLLS = 120
KPASSES = 16
KRECS   = 8                             ; 1 KB: four sectors
FCALLS  = 40000                         ; F's FT_COUNTs
HW1     = $4000                         ; the hooks' records, in W1 as they see it

        .zeropage
fz:     .res    1                       ; the frame hook's count
tz:     .res    1                       ; the tick hook's
bad:    .res    1
t0:     .res    2
spin:   .res    2
sayx:   .res    1
kx:     .res    1                       ; K's step, printing
yn:     .res    2                       ; Y's hook calls

        .code
start:  lda     BP_DMA + 1              ; the tail's first letter, after its space
        cmp     #' '
        bne     @l
        lda     BP_DMA + 2
        ldx     BP_DMA + 3
        bra     @go
@l:     ldx     BP_DMA + 2
@go:    stx     mode2
        cmp     #'I'
        bne     :+
        jmp     case_i
:       cmp     #'A'
        bne     :+
        jmp     case_a
:       cmp     #'W'
        bne     :+
        jmp     case_w
:       cmp     #'D'
        bne     :+
        jmp     case_d
:       cmp     #'H'
        bne     :+
        jmp     case_h
:       cmp     #'B'
        bne     :+
        jmp     case_b
:       cmp     #'E'
        bne     :+
        jmp     case_e
:       cmp     #'S'
        bne     :+
        jmp     case_s
:       cmp     #'R'
        bne     :+
        jmp     case_r
:       cmp     #'K'
        bne     :+
        jmp     case_k
:       cmp     #'F'
        bne     :+
        jmp     case_f
:       cmp     #'G'
        bne     :+
        jmp     case_g
:       cmp     #'C'
        bne     :+
        jmp     case_c
:       cmp     #'Z'
        bne     :+
        jmp     case_z
:       cmp     #'Y'
        bne     :+
        jmp     case_y
:       cmp     #'V'
        bne     :+
        jmp     case_v
:       cmp     #'U'
        bne     :+
        jmp     case_u
:       jmp     WBOOT

; ---- small helpers ---------------------------------------------------------

; Function 80 with the block at A/X; prints "name aa xx" if A/X (name) given in t0.
f80:    ldy     #O_FRAME
        jmp     BDOS
; Print the label at t0, then A and X.
say:    pha
        stx     sayx                    ; the BDOS keeps no X
        lda     t0
        ldx     t0 + 1
        jsr     PUTS
        pla
        jsr     HEX2
        jsr     SPACE
        lda     sayx
        jsr     HEX2
        jmp     CRLF
.macro SAY label
        .local  s
        pha
        lda     #<s
        sta     t0
        lda     #>s
        sta     t0 + 1
        pla
        jsr     say
        .pushseg
        .rodata
s:      .byte   label, " $"
        .popseg
.endmacro
; Print the label, then X bytes at A/Y (low/high).
.macro DUMP label, addr, n
        .local  s
        lda     #<s
        ldx     #>s
        jsr     PUTS
        lda     #<(addr)
        sta     PTR
        lda     #>(addr)
        sta     PTR + 1
        ldx     #n
        jsr     HEXN
        jsr     CRLF
        .pushseg
        .rodata
s:      .byte   label, " $"
        .popseg
.endmacro
.macro CALL80 blk
        lda     #<(blk)
        ldx     #>(blk)
        jsr     f80
.endmacro
delay:  sta     dblk + 1                ; A/X ms
        stx     dblk + 2
        CALL80  dblk
        rts

; ---- I ---------------------------------------------------------------------

case_i: lda     #FT_INFO
        ldx     #0
        jsr     f80
        SAY     "INFO"
        CALL80  iblk
        DUMP    "INFOB", iblk + 1, 4
        ldx     #11
        lda     #$EE
@fill:  sta     vbuf,x
        dex
        bpl     @fill
        lda     #<vbuf
        ldx     #>vbuf
        ldy     #O_VERSION
        jsr     BDOS
        DUMP    "VER", vbuf, 12
        jmp     WBOOT

; ---- C ---------------------------------------------------------------------

case_c: lda     #FT_CLOCK
        ldx     #0
        jsr     f80
        SAY     "CNB"
        CALL80  kblk
        SAY     "CLOCK"
        DUMP    "CLK1", kblk + 1, 8
        lda     #<250
        ldx     #>250
        jsr     delay
        CALL80  kblk
        SAY     "CLOCK2"
        DUMP    "CLK2", kblk + 1, 8
        jmp     WBOOT

; ---- A ---------------------------------------------------------------------

case_a: CALL80  r1
        SAY     "R1"
        CALL80  r2
        SAY     "R2"
        CALL80  r3
        SAY     "R3"
        CALL80  r4
        SAY     "R4"
        lda     #FT_OPEN
        ldx     #0
        jsr     f80
        SAY     "R5"
        lda     #SYS_BLOCK              ; W1 on the system block: an area there refused
        sta     NB_WIN1
        CALL80  r6
        ldy     #1
        sty     NB_WIN1
        SAY     "R6"
        ldx     #31
        lda     #$5A
@fill:  sta     area,x
        dex
        bpl     @fill
        CALL80  oblk
        SAY     "OPEN"
        lda     #<500
        ldx     #>500
        jsr     delay
        SAY     "DELAY"
        DUMP    "AREA", area, 32
        CALL80  cblk
        DUMP    "COUNT", cblk + 1, 8
        lda     #FT_CLOSE
        ldx     #0
        jsr     f80
        SAY     "CLOSE"
        lda     #<300
        ldx     #>300
        jsr     delay
        SAY     "DELAY2"
        DUMP    "AFTER", area, 16
        jmp     WBOOT

; ---- W, D ------------------------------------------------------------------

case_w: CALL80  cblk
        DUMP    "W0", cblk + 1, 8
        CALL80  wblk
        SAY     "WAIT"
        CALL80  cblk
        DUMP    "W1", cblk + 1, 8
        lda     #FT_WAIT
        ldx     #0
        jsr     f80
        SAY     "NEXT"
        jmp     WBOOT

case_d: lda     #FT_COUNT
        ldx     #0
        jsr     f80
        SAY     "D0"
        lda     #<1000
        ldx     #>1000
        jsr     delay
        SAY     "DELAY"
        lda     #FT_COUNT
        ldx     #0
        jsr     f80
        SAY     "D1"
        jmp     WBOOT

; ---- H ---------------------------------------------------------------------

case_h: stz     fz
        stz     tz
        stz     bad
        lda     #HOOKBLK
        sta     NB_WIN1
        ldx     #$1F
@clr:   stz     HW1,x
        dex
        bpl     @clr
        CALL80  fhblk
        pha                             ; W1 back before anything is said
        lda     #1
        sta     NB_WIN1
        pla
        SAY     "FHOOK"
        lda     #HOOKBLK
        sta     NB_WIN1
        CALL80  thblk
        pha
        lda     #1
        sta     NB_WIN1
        pla
        SAY     "THOOK"
        lda     mode2
        cmp     #'B'
        beq     @b
        cmp     #'P'
        beq     @p
        cmp     #'C'
        beq     @c
        cmp     #'N'
        beq     @n
        jmp     WBOOT                   ; W
@b:     ldx     #SENTS              ; sentinels under the program's S
@sent:  phx
        dex
        bne     @sent
        lda     #<1000
        ldx     #>1000
        jsr     delay
        ldx     #1
@check: pla
        stx     t0
        cmp     t0
        beq     :+
        inc     bad
:       inx
        cpx     #SENTS + 1
        bne     @check
        bra     @end
@c:     lda     #<lbuf
        ldx     #>lbuf
        ldy     #C_READSTR
        jsr     BDOS
        bra     @end
@n:     bra     @n
@p:     CALL80  oblk                    ; the event area, for the time
        lda     area + EV_MS
        sta     t0
        lda     area + EV_MS + 1
        sta     t0 + 1
        lda     #$77                    ; a value on the stack, watched
        pha
@round: lda     #$11
        ldx     #$22
        ldy     #$33
        stz     spin
@spin:  cmp     #$11
        bne     @bad
        cpx     #$22
        bne     @bad
        cpy     #$33
        bne     @bad
        dec     spin
        bne     @spin
        lda     NB_WIN1
        cmp     #1
        bne     @bad
        pla
        pha
        cmp     #$77
        bne     @bad
        sec                             ; 1000 ms by the area's counter? (the low byte
        lda     area + EV_MS            ; first: a carry between the two reads at worst
        sbc     t0                      ; makes it a round late)
        tax
        lda     area + EV_MS + 1
        sbc     t0 + 1
        cmp     #>1000
        bcc     @round
        bne     @done
        cpx     #<1000
        bcc     @round
        bra     @done
@bad:   inc     bad
        bra     @round
@done:  pla
@end:   lda     fz
        ldx     tz
        SAY     "FZ TZ"
        lda     bad
        ldx     #0
        SAY     "BAD"
        jmp     WBOOT

; 16 bytes pushed and popped: the hook's stack in use, as a hook's is.
push16: ldx     #16
@push:  phx
        dex
        bne     @push
        ldx     #16
@pop:   pla
        dex
        bne     @pop
        rts

; The hooks, in W0 (this program's block, as when they were set).
fhook:  jsr     push16
        inc     fz
        inc     HW1
        bne     :+
        inc     HW1 + 1
:       lda     NB_WIN0
        sta     HW1 + 4
        lda     NB_WIN1
        sta     HW1 + 5
        lda     NB_WIN2
        sta     HW1 + 6
        lda     NB_WIN3
        sta     HW1 + 7
        php
        pla
        sta     HW1 + 8
        lda     #$A5
        ldx     #$5A
        ldy     #$C3
        rts
thook:  jsr     push16
        inc     tz
        inc     HW1 + $10
        bne     :+
        inc     HW1 + $11
:       lda     NB_WIN0
        sta     HW1 + $14
        lda     NB_WIN1
        sta     HW1 + $15
        lda     NB_WIN2
        sta     HW1 + $16
        lda     NB_WIN3
        sta     HW1 + $17
        php
        pla
        sta     HW1 + $18
        lda     #$A5
        ldx     #$5A
        ldy     #$C3
        rts

; ---- B ---------------------------------------------------------------------

case_b: CALL80  bfblk
        SAY     "FHOOK"
        CALL80  btblk
        SAY     "THOOK"
        lda     #<2000
        ldx     #>2000
        jsr     delay
        SAY     "DELAY"
        CALL80  costs
        SAY     "COSTS"
        DUMP    "COST", costs + 1, 6
        jmp     WBOOT

; About 8,000 cycles: 1,600 rounds of 5.
bfhook: ldx     #<1600
        ldy     #>1600 + 1
@l:     dex
        bne     @l
        dey
        bne     @l
        rts
; About 300: 55 rounds of 5, and the call.
bthook: ldx     #55
@l:     dex
        bne     @l
        rts

; ---- Z and Y ---------------------------------------------------------------

case_z: CALL80  oblk
        lda     mode2
        cmp     #'C'
        beq     @c
        cmp     #'N'
        beq     @n
        jmp     WBOOT                   ; ZW
@c:     lda     #<lbuf
        ldx     #>lbuf
        ldy     #C_READSTR
        jsr     BDOS
        jmp     WBOOT
@n:     bra     @n

case_y: stz     yn
        stz     yn + 1
        lda     mode2
        cmp     #'2'
        bne     :+
        CALL80  o2blk
:       CALL80  yhblk
        lda     #<1000
        ldx     #>1000
        jsr     delay
        lda     #FT_TICKHOOK            ; the hook off before the count is read
        ldx     #0
        jsr     f80
        lda     yn
        ldx     yn + 1
        SAY     "YN"
        jmp     WBOOT
case_u: stz     yn
        stz     yn + 1
        CALL80  o2blk
        CALL80  uhblk
        lda     #<20
        ldx     #>20
        jsr     delay
        CALL80  u1blk                   ; layout 1 in layout 2's place
        lda     #<500
        ldx     #>500
        jsr     delay
        lda     #FT_TICKHOOK
        ldx     #0
        jsr     f80
        lda     yn
        ldx     yn + 1
        SAY     "UN"
        jmp     WBOOT

case_v: stz     yn
        stz     yn + 1
        lda     mode2
        cmp     #'2'
        bne     :+
        CALL80  o2blk
:       CALL80  vhblk
        lda     #FT_COUNT
        ldx     #0
        jsr     f80
        sta     kres
        stx     kres + 1
        lda     #30
        sta     kx
@l:     CALL80  vfblk                   ; the frame hook set
        lda     #FT_WAIT
        ldx     #0
        jsr     f80
        lda     #FT_FRAMEHOOK           ; and cleared
        ldx     #0
        jsr     f80
        lda     #FT_WAIT
        ldx     #0
        jsr     f80
        dec     kx
        bne     @l
        lda     #FT_COUNT
        ldx     #0
        jsr     f80
        sec
        sbc     kres
        sta     kres + 2
        txa
        sbc     kres + 1
        tax
        lda     kres + 2
        SAY     "VMS"
        lda     #FT_TICKHOOK
        ldx     #0
        jsr     f80
        lda     yn
        ldx     yn + 1
        SAY     "VN"
        jmp     WBOOT

yhook:  inc     yn
        bne     :+
        inc     yn + 1
:       rts
ghook:  rts

; ---- E ---------------------------------------------------------------------

case_e: lda     #200                    ; the video card's line interrupt at line 200
        sta     VIDEO_LINE
        stz     VIDEO_LINE + 1
        lda     VIDEO_IEN
        ora     #VIDEO_IRQ_LINE
        sta     VIDEO_IEN
        lda     #VIA_IER_SET | $20      ; the VIA's timer 2: enabled and started
        sta     VIA_IER
        lda     #$FF
        sta     VIA_T2CL
        sta     VIA_T2CH
        lda     #<200
        ldx     #>200
        jsr     delay
        lda     #FT_INFO
        ldx     #0
        jsr     f80
        SAY     "ALIVE"
        lda     VIDEO_IEN
        ldx     VIA_IER
        SAY     "VIEN VIER"
        lda     #VIA_IER_SET | $20
        sta     VIA_IER
        jmp     WBOOT

; ---- S, T, R, K -------------------------------------------------------------

case_s: lda     #SCROLLS
        sta     spin
@line:  lda     #<sline
        ldx     #>sline
        jsr     PUTS
        jsr     CRLF
        dec     spin
        bne     @line
        jmp     WBOOT

case_r: lda     ACIA_CMD
        and     #<~ACIA_CMD_RXOFF
        sta     ACIA_CMD
        ldy     #C_READ
        jsr     BDOS
        pha
        jsr     CRLF
        pla
        ldx     #0
        SAY     "KEY"
        lda     ACIA_CMD
        ldx     #0
        SAY     "CMD"
        jmp     WBOOT

case_k: lda     mode2
        cmp     #'A'
        bne     :+
        CALL80  oblk
:       lda     #$FF                    ; errors come back, not said
        ldy     #F_ERRMODE
        jsr     BDOS
        lda     #<kbuf
        ldx     #>kbuf
        ldy     #F_DMAOFF
        jsr     BDOS
        CALL80  bfblk
        SAY     "FHOOK"
        stz     bad
        stz     spin + 1                ; the pass
@pass:  lda     spin + 1                ; 1,100 + pass ms
        clc
        adc     #<1100
        pha
        lda     #>1100
        adc     #0
        tax
        pla
        jsr     delay
        jsr     kfcb
        lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_DELETE
        jsr     BDOS
        sta     kres
        jsr     kfcb
        lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_MAKE
        jsr     BDOS
        sta     kres + 1
        stz     kres + 2
        lda     #KRECS
        sta     spin
@rec:   ldx     #127                    ; the record: the pass and its number
@fill:  txa
        eor     spin
        eor     spin + 1
        sta     kbuf,x
        dex
        bpl     @fill
        lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_WRITE
        jsr     BDOS
        ora     kres + 2
        sta     kres + 2
        dec     spin
        bne     @rec
        lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_CLOSE
        jsr     BDOS
        sta     kres + 3
        lda     #<kname
        ldx     #>kname
        jsr     PUTS
        lda     spin + 1
        jsr     HEX2
        stz     kx
@say:   jsr     SPACE
        ldx     kx
        lda     kres,x
        jsr     HEX2
        ldx     kx
        lda     kres,x
        cpx     #0
        bne     @nodel
        ldy     spin + 1                ; delete: the first finds none, the
        bne     @dir                    ; others the last pass's file
        cmp     #$FF
        beq     @ok
        bra     @err
@nodel: cpx     #3                      ; make, close: 0-3
        beq     @dir
        cpx     #1
        beq     @dir
        cmp     #0                      ; the writes: 0
        beq     @ok
        bra     @err
@dir:   cmp     #4
        bcc     @ok
@err:   inc     bad
@ok:    inc     kx
        lda     kx
        cmp     #4
        bne     @say
        jsr     CRLF
        inc     spin + 1
        lda     spin + 1
        cmp     #KPASSES
        beq     :+
        jmp     @pass
:       lda     bad
        ldx     #0
        SAY     "KERR"
        stz     bad                     ; the last pass's file read back
        jsr     kfcb
        lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_OPEN
        jsr     BDOS
        sta     kres
        lda     #KRECS
        sta     spin
@back:  lda     #<kfcbb
        ldx     #>kfcbb
        ldy     #F_READ
        jsr     BDOS
        cmp     #0
        bne     @bad
        ldx     #127
@cmp:   txa
        eor     spin
        eor     #KPASSES - 1
        cmp     kbuf,x
        bne     @bad
        dex
        bpl     @cmp
        bra     @next
@bad:   inc     bad
@next:  dec     spin
        bne     @back
        lda     kres
        ldx     bad
        SAY     "KREAD"
        jmp     WBOOT

case_f: lda     mode2
        cmp     #'2'
        beq     @two
        CALL80  oblk
        bra     @go
@two:   CALL80  o2blk
@go:    lda     #<FCALLS
        sta     spin
        lda     #>FCALLS
        sta     spin + 1
@c:     CALL80  cblk                    ; FT_COUNT, its 8 bytes into cblk + 1
        lda     spin
        bne     @d
        dec     spin + 1
@d:     dec     spin
        lda     spin
        ora     spin + 1
        bne     @c
        lda     #FT_CLOSE
        ldx     #0
        jsr     f80
        jmp     WBOOT

case_g: CALL80  oblk
        lda     mode2
        cmp     #'H'
        bne     :+
        CALL80  ghblk
:       lda     #8
        sta     kx
        lda     #112                    ; the hold: 20 ms, or GS's 3
        ldx     mode2
        cpx     #'S'
        bne     :+
        lda     #17
:       sta     bad
gpass:  sei
GSEI:   ldy     bad
        jsr     spinY
        cli
GCLI:   jsr     spin20
        dec     kx
        bne     gpass
        lda     #FT_CLOSE
        ldx     #0
        jsr     f80
        jmp     WBOOT
; About 20 ms of spinning: 112 x 256 passes of 5 cycles (spinY: Y x 256).
spin20: ldy     #112
spinY:
@o:     ldx     #0
@i:     dex
        bne     @i
        dey
        bne     @o
        rts

; kfcbb: O:K.BIN, the rest 0.
kfcb:   ldx     #35
@z:     stz     kfcbb,x
        dex
        bpl     @z
        ldx     #11
@n:     lda     kfn - 1,x
        sta     kfcbb,x
        dex
        bne     @n
        lda     #15                     ; O:
        sta     kfcbb
        rts

        .rodata
sline:  .byte   "SCROLL$"
kname:  .byte   "K $"
kfn:    .byte   "K       BIN"
r1:     .byte   FT_OPEN
        .word   area
        .byte   15
r2:     .byte   FT_OPEN
        .word   $3FF8
        .byte   16
r3:     .byte   FT_OPEN
        .word   $C010
        .byte   16
r4:     .byte   FT_OPEN
        .word   $D000
        .byte   16
r6:     .byte   FT_OPEN
        .word   $4100
        .byte   16
oblk:   .byte   FT_OPEN
        .word   area
        .byte   32
o2blk:  .byte   FT_OPEN
        .word   area2
        .byte   0                       ; 256: layout 2
yhblk:  .byte   FT_TICKHOOK
        .word   yhook
        .word   5
ghblk:  .byte   FT_TICKHOOK
        .word   ghook
        .word   1
uhblk:  .byte   FT_TICKHOOK
        .word   yhook
        .word   1000
u1blk:  .byte   FT_OPEN
        .word   area2
        .byte   143                     ; layout 1 (under EV_LEN2), a long fill
vhblk:  .byte   FT_TICKHOOK
        .word   yhook
        .word   20
vfblk:  .byte   FT_FRAMEHOOK
        .word   ghook
wblk:   .byte   FT_WAIT, 30
fhblk:  .byte   FT_FRAMEHOOK
        .word   fhook
thblk:  .byte   FT_TICKHOOK
        .word   thook
        .word   10
bfblk:  .byte   FT_FRAMEHOOK
        .word   bfhook
btblk:  .byte   FT_TICKHOOK
        .word   bthook
        .word   1

        .data
iblk:   .byte   FT_INFO, 0, 0, 0, 0
kblk:   .byte   FT_CLOCK
        .res    8
dblk:   .byte   FT_DELAY, 0, 0
cblk:   .byte   FT_COUNT
        .res    8
costs:  .byte   FT_COSTS
        .res    6
lbuf:   .byte   20, 0
        .res    20

        .bss
mode2:  .res    1
kres:   .res    4
kfcbb:  .res    36
kbuf:   .res    128
vbuf:   .res    12
area:   .res    32
area2:  .res    256

        .include "print.inc"

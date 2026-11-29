; SERTEST: the serial line's receive buffer (hw/oodos.md, "OODOS: a receive
; buffer for the serial line"), for test_oodos_serial. The command tail is a
; case letter and two hex digits, n: busy for n units of about 46 ms
; (329,728 cycles, interrupts on, no BDOS call), so that what comes on the
; line meanwhile has only the ring to keep it. CONIN: is CRT alone while it
; runs (function 49 on SCB $22, put back before it ends), so the BDOS's
; look at the console before each character it prints takes nothing of
; AUX:'s.
;
;   R   busy, then AUX:'s bytes read by function 7 and 3 until 7 has said 0
;       for about 0.3 s: N nnnn, the count, and A aaaa B bbbb, their
;       Fletcher sums (A the bytes' sum, B the sum of A after each, both
;       modulo 65,536); S7 xx, function 7 after
;   P   R's, then busy and read again: N2 nnnn A2 aaaa B2 bbbb
;   S   busy, then function 85 (O_SERIAL, OODOS 0.23's layout): INFO aa xx,
;       INFOB pp ss ff (SR_INFO, with no block and with one); ST aa xx and
;       STB, SR_STATUS's +2-+8 (waiting, room, lost low and high, flags,
;       errors, the transmit room) on COM1; one byte by function 3, GOT cc;
;       ST2 and STB2 after it; BAD2 aa xx (port 2), BAD8 aa xx (operation
;       8); FL aa xx (SR_FLUSH), ST3 and STB3; then R's reading
;   L   busy, then COM2's line (port 1): SL aa xx (SR_SETLINE: divisor 12,
;       format $1A, flow 1), GL dddd ff ll (SR_GETLINE's +2-5), SL0 aa xx (the
;       divisor 0), SLF aa xx (flow 2), SLB aa xx (format $5A: LCR's bit
;       6, break); then R's reading
;   E   busy, then SR_STATUS on COM2 twice: E1 ee and E2 ee, +7 each time
;       (the errors, cleared as told), and EW nn, +2 (waiting); then R's
;   W   busy, then SR_WRITE on COM2, the bytes $41 on until one isn't taken
;       or 40 are: WN nn (taken) WR aa xx (the last call); then SR_READ on
;       COM2 until X = $FF: RN nn (read), RS ssss (their sum); MO aa xx
;       (SR_MODEM: DTR alone), MOX aa xx (SR_MODEM's bit 2); then R's
;   I   busy, then SR_INFO with no block: INFO aa xx; then R's
;   O   busy, then SR_STATUS on COM1 with no block (X = 0), then with one:
;       O1 ee, its +7 (the errors the register form left); then R's
;   Z   busy, then the warm boot with nothing read
;   Q   S7 xx: function 7 at once, then the warm boot
;
; A fourth character, for R, P and Z, opens an event area at AREA ($2000,
; W0's block 0) first: 1 one of layout 1 (16 bytes), 2 one of layout 2 (256),
; kept open to the end (FT_CLOSE then); X one opened and closed at once, its
; 256 bytes then filled with $5A, so the test sees that nothing writes there.

        .setcpu "65C02"
        .include "oodos.inc"
        .include "backplane.inc"

        OODOS_HEADER
        .include "printzp.inc"

        .zeropage
units:  .res    1                      ; the tail's n
toff:   .res    1                      ; the letter's offset in the tail: 1, or 2 after a blank
cnt:    .res    2
suma:   .res    2
sumb:   .res    2
idle:   .res    2

AREA    = $2000

        .code
start:  ldx     #1
        lda     BP_DMA + 1
        cmp     #' '
        bne     :+
        inx
:       stx     toff
        lda     BP_DMA + 1,x           ; n, two hex digits after the letter
        jsr     hexdig
        asl     a
        asl     a
        asl     a
        asl     a
        sta     units
        ldx     toff
        lda     BP_DMA + 2,x
        jsr     hexdig
        ora     units
        sta     units
        ldx     toff
        lda     BP_DMA,x
        cmp     #'Q'
        bne     :+
        jsr     s7
        jmp     WBOOT
:       pha
        jsr     evopen
        jsr     crtonly
        jsr     busy
        pla
        cmp     #'Z'
        beq     done
        pha
        cmp     #'S'
        bne     :+
        jsr     case_s
:       cmp     #'L'
        bne     :+
        jsr     case_l
:       cmp     #'E'
        bne     :+
        jsr     case_e
:       cmp     #'W'
        bne     :+
        jsr     case_w
:       cmp     #'I'
        bne     :+
        jsr     info
:       cmp     #'O'
        bne     :+
        jsr     case_o
:       jsr     readall
        lda     #<sn
        ldx     #>sn
        jsr     report
        pla
        cmp     #'P'
        bne     last
        jsr     busy
        jsr     readall
        lda     #<sn2
        ldx     #>sn2
        jsr     report
last:   jsr     s7
done:   jsr     conback
        ldx     toff
        lda     BP_DMA + 3,x
        cmp     #'1'
        beq     :+
        cmp     #'2'
        bne     :++
:       lda     #FT_CLOSE
        ldx     #0
        ldy     #O_FRAME
        jsr     BDOS
:       jmp     WBOOT

; The event area the fourth character asks for.
evopen: ldx     toff
        lda     BP_DMA + 3,x
        ldx     #16
        cmp     #'1'
        beq     @open
        ldx     #0
        cmp     #'2'
        beq     @open
        cmp     #'X'
        bne     @none
        jsr     @open
        lda     #FT_CLOSE
        ldx     #0
        ldy     #O_FRAME
        jsr     BDOS
        ldx     #0
        lda     #$5A
:       sta     AREA,x
        inx
        bne     :-
@none:  rts
@open:  stx     evblk + 3
        lda     #<evblk
        ldx     #>evblk
        ldy     #O_FRAME
        jmp     BDOS

; S: function 85 after busy (n units): INFO aa xx and INFOB pp ss ff (SR_INFO
; with no block and with one); ST aa xx and STB, SR_STATUS's +2-+8; one byte
; read by 3, GOT cc, and ST2 aa xx STB2 the same after it; BAD2 aa xx (port
; 2), BAD8 aa xx (operation 8); FL aa xx (SR_FLUSH), ST3 aa xx STB3.
case_s: jsr     info
        lda     #SR_INFO
        sta     srblk
        lda     #<srblk
        ldx     #>srblk
        ldy     #O_SERIAL
        jsr     BDOS
        lda     #<sinfob
        ldx     #>sinfob
        jsr     PUTS
        ldx     #3
        lda     #<(srblk + 1)
        sta     PTR
        lda     #>(srblk + 1)
        sta     PTR + 1
        jsr     HEXN
        jsr     CRLF
        lda     #<sst
        ldx     #>sst
        jsr     status
        ldy     #A_READ
        jsr     BDOS
        pha
        lda     #<sgot
        ldx     #>sgot
        jsr     PUTS
        pla
        jsr     HEX2
        jsr     CRLF
        lda     #<sst2
        ldx     #>sst2
        jsr     status
        lda     #SR_STATUS              ; port 2: none
        ldx     #2
        jsr     op85
        phx
        pha
        lda     #<sbad2
        ldx     #>sbad2
        jsr     PUTS
        pla
        plx
        jsr     pair
        lda     #SR_OPS                 ; an operation past the last
        ldx     #0
        ldy     #O_SERIAL
        jsr     BDOS
        phx
        pha
        lda     #<sbad8
        ldx     #>sbad8
        jsr     PUTS
        pla
        plx
        jsr     pair
        lda     #SR_FLUSH
        ldx     #0
        jsr     op85
        phx
        pha
        lda     #<sfl
        ldx     #>sfl
        jsr     PUTS
        pla
        plx
        jsr     pair
        lda     #<sst3
        ldx     #>sst3
        jsr     status
        rts

; INFO aa xx: SR_INFO with no block.
info:   lda     #SR_INFO
        ldx     #0
        ldy     #O_SERIAL
        jsr     BDOS
        phx
        pha
        lda     #<sinfo
        ldx     #>sinfo
        jsr     PUTS
        pla
        plx
        jmp     pair

; Function 85 by srblk: A the operation, X the port, srblk + 2 on already
; set. @return A/X as 85 gives them.
op85:   sta     srblk
        stx     srblk + 1
        lda     #<srblk
        ldx     #>srblk
        ldy     #O_SERIAL
        jmp     BDOS

; "label aa xx" for 85 at A (its label's address in PTR first).
say85:  phx
        pha
        lda     PTR
        ldx     PTR + 1
        jsr     PUTS
        pla
        plx
        jmp     pair

; L: COM2's line set, read back, and two refusals.
case_l: lda     #12                     ; 9,600
        sta     srblk + 2
        stz     srblk + 3
        lda     #$1A                    ; 7 bits, even parity, 1 stop
        sta     srblk + 4
        lda     #SL_RTSCTS
        sta     srblk + 5
        lda     #SR_SETLINE
        ldx     #1
        jsr     op85
        ldy     #<ssl
        sty     PTR
        ldy     #>ssl
        sty     PTR + 1
        jsr     say85
        lda     #SR_GETLINE
        ldx     #1
        jsr     op85
        lda     #<sgl
        ldx     #>sgl
        jsr     PUTS
        ldx     #4
        jsr     srhex
        stz     srblk + 2               ; the divisor 0
        lda     #SR_SETLINE
        ldx     #1
        jsr     op85
        ldy     #<ssl0
        sty     PTR
        ldy     #>ssl0
        sty     PTR + 1
        jsr     say85
        lda     #12
        sta     srblk + 2
        lda     #2                      ; a flow that isn't one
        sta     srblk + 5
        lda     #SR_SETLINE
        ldx     #1
        jsr     op85
        ldy     #<sslf
        sty     PTR
        ldy     #>sslf
        sty     PTR + 1
        jsr     say85
        lda     #SL_RTSCTS
        sta     srblk + 5
        lda     #$5A                    ; the format with LCR's bit 6 (break)
        sta     srblk + 4
        lda     #SR_SETLINE
        ldx     #1
        jsr     op85
        ldy     #<sslb
        sty     PTR
        ldy     #>sslb
        sty     PTR + 1
        jmp     say85

; E: COM2's status twice: the errors at +7, then none.
case_e: lda     #SR_STATUS
        ldx     #1
        jsr     op85
        lda     srblk + 7
        pha
        lda     srblk + 2
        sta     cnt
        lda     #SR_STATUS
        ldx     #1
        jsr     op85
        lda     #<se1
        ldx     #>se1
        jsr     PUTS
        pla
        jsr     HEX2
        jsr     CRLF
        lda     #<se2
        ldx     #>se2
        jsr     PUTS
        lda     srblk + 7
        jsr     HEX2
        jsr     CRLF
        lda     #<sew
        ldx     #>sew
        jsr     PUTS
        lda     cnt
        jsr     HEX2
        jmp     CRLF

; O: COM1's status by the register form, then by a block: +7 still has the
; errors the register form saw.
case_o: lda     #SR_STATUS
        ldx     #0
        ldy     #O_SERIAL
        jsr     BDOS
        lda     #SR_STATUS
        ldx     #0                      ; port 0, COM1, by a block
        jsr     op85
        lda     #<so1
        ldx     #>so1
        jsr     PUTS
        lda     srblk + 7
        jsr     HEX2
        jmp     CRLF

; W: COM2's writes until one isn't taken (or 40), then its reads until none.
case_w: stz     cnt
@w:     lda     cnt
        clc
        adc     #$41
        sta     srblk + 2
        lda     #SR_WRITE
        ldx     #1
        jsr     op85
        sta     suma                    ; the last call's
        stx     suma + 1
        cmp     #0
        bne     @wend
        inc     cnt
        lda     cnt
        cmp     #40
        bne     @w
@wend:  lda     #<swn
        ldx     #>swn
        jsr     PUTS
        lda     cnt
        jsr     HEX2
        jsr     CRLF
        ldy     #<swr
        sty     PTR
        ldy     #>swr
        sty     PTR + 1
        lda     suma
        ldx     suma + 1
        jsr     say85
        stz     cnt
        stz     sumb
        stz     sumb + 1
@r:     lda     #SR_READ
        ldx     #1
        jsr     op85
        cpx     #$FF
        beq     @rend
        clc
        adc     sumb
        sta     sumb
        bcc     :+
        inc     sumb + 1
:       inc     cnt
        bne     @r
@rend:  lda     #<srn
        ldx     #>srn
        jsr     PUTS
        lda     cnt
        jsr     HEX2
        jsr     CRLF
        lda     #<srs
        ldx     #>srs
        jsr     PUTS
        lda     sumb
        ldx     sumb + 1
        jsr     HEX4
        jsr     CRLF
        lda     #SM_DTR
        sta     srblk + 2
        lda     #SR_MODEM
        ldx     #1
        jsr     op85
        ldy     #<smo
        sty     PTR
        ldy     #>smo
        sty     PTR + 1
        jsr     say85
        lda     #SM_DTR | $04           ; a bit SR_MODEM hasn't
        sta     srblk + 2
        lda     #SR_MODEM
        ldx     #1
        jsr     op85
        ldy     #<smox
        sty     PTR
        ldy     #>smox
        sty     PTR + 1
        jmp     say85

; "label aa xx" for SR_STATUS on port 0 by a block, then "labelB" and its +2-+6.
status: sta     PTR
        stx     PTR + 1
        lda     #SR_STATUS
        sta     srblk
        stz     srblk + 1
        lda     #<srblk
        ldx     #>srblk
        ldy     #O_SERIAL
        jsr     BDOS
        phx
        pha
        lda     PTR
        ldx     PTR + 1
        jsr     PUTS
        pla
        plx
        jsr     pair
        jsr     nextl                  ; its second label
        ldx     #7
        ; fall through
; X bytes of srblk from +2 as hex, CR LF.
srhex:  lda     #<(srblk + 2)
        sta     PTR
        lda     #>(srblk + 2)
        sta     PTR + 1
        jsr     HEXN
        jmp     CRLF

; A and X as "aa xx", CR LF.
pair:   phx
        jsr     HEX2
        jsr     SPACE
        pla
        jsr     HEX2
        jmp     CRLF

; '0'-'9', 'A'-'F' to 0-15.
hexdig: sec
        sbc     #'0'
        cmp     #10
        bcc     :+
        sbc     #'A' - '0' - 10
:       and     #$0F
        rts

; CONIN: (SCB $22) saved and set to CRT alone; and put back.
crtonly:
        lda     #0                     ; get
        sta     scbblk + 1
        lda     #<scbblk
        ldx     #>scbblk
        ldy     #S_SCB
        jsr     BDOS
        sta     civec
        stx     civec + 1
        lda     #$FE                   ; set the word
        sta     scbblk + 1
        stz     scbblk + 2
        lda     #$80                   ; device 0, CRT
        sta     scbblk + 3
        bra     scbset
conback:
        lda     #$FE
        sta     scbblk + 1
        lda     civec
        sta     scbblk + 2
        lda     civec + 1
        sta     scbblk + 3
scbset: lda     #<scbblk
        ldx     #>scbblk
        ldy     #S_SCB
        jmp     BDOS

; n units busy: 256 x 256 x 5 cycles and a little each.
busy:   ldx     units
        beq     @done
@unit:  lda     #0
@mid:   ldy     #0
@in:    dey
        bne     @in
        dec     a
        bne     @mid
        dex
        bne     @unit
@done:  rts

; AUX:'s bytes until function 7 has said 0 4,096 times running (each call a
; few hundred cycles: about 0.3 s), counted and summed.
readall:
        stz     cnt
        stz     cnt + 1
        stz     suma
        stz     suma + 1
        stz     sumb
        stz     sumb + 1
@reset: stz     idle
        lda     #$10
        sta     idle + 1
@poll:  ldy     #A_STATIN
        jsr     BDOS
        cmp     #0
        bne     @byte
        lda     idle
        bne     @dec
        dec     idle + 1
        beq     @end
@dec:   dec     idle
        bra     @poll
@byte:  ldy     #A_READ
        jsr     BDOS
        clc
        adc     suma
        sta     suma
        bcc     :+
        inc     suma + 1
:       clc
        lda     sumb
        adc     suma
        sta     sumb
        lda     sumb + 1
        adc     suma + 1
        sta     sumb + 1
        inc     cnt
        bne     @reset
        inc     cnt + 1
        bra     @reset
@end:   rts

; "N nnnn A aaaa B bbbb" with the label at A/X (its three '$'-ended parts).
report: sta     PTR
        stx     PTR + 1
        jsr     PUTS
        lda     cnt
        ldx     cnt + 1
        jsr     HEX4
        jsr     nextl
        lda     suma
        ldx     suma + 1
        jsr     HEX4
        jsr     nextl
        lda     sumb
        ldx     sumb + 1
        jsr     HEX4
        jmp     CRLF
nextl:  ldy     #0                     ; PTR past its '$', and that string printed
:       lda     (PTR),y
        iny
        cmp     #'$'
        bne     :-
        tya
        clc
        adc     PTR
        sta     PTR
        bcc     :+
        inc     PTR + 1
:       lda     PTR
        ldx     PTR + 1
        jmp     PUTS

; S7 xx: function 7.
s7:     lda     #<ss7
        ldx     #>ss7
        jsr     PUTS
        ldy     #A_STATIN
        jsr     BDOS
        jsr     HEX2
        jmp     CRLF

        .rodata
sn:     .byte   "N $", " A $", " B $"
sn2:    .byte   "N2 $", " A2 $", " B2 $"
ss7:    .byte   "S7 $"
sinfo:  .byte   "INFO $"
sinfob: .byte   "INFOB $"
sst:    .byte   "ST $", "STB $"
sst2:   .byte   "ST2 $", "STB2 $"
sst3:   .byte   "ST3 $", "STB3 $"
sgot:   .byte   "GOT $"
sbad2:  .byte   "BAD2 $"
sbad8:  .byte   "BAD8 $"
ssl:    .byte   "SL $"
sgl:    .byte   "GL $"
ssl0:   .byte   "SL0 $"
sslf:   .byte   "SLF $"
sslb:   .byte   "SLB $"
se1:    .byte   "E1 $"
so1:    .byte   "O1 $"
se2:    .byte   "E2 $"
sew:    .byte   "EW $"
swn:    .byte   "WN $"
swr:    .byte   "WR $"
srn:    .byte   "RN $"
srs:    .byte   "RS $"
smo:    .byte   "MO $"
smox:   .byte   "MOX $"
sfl:    .byte   "FL $"

        .data
scbblk: .byte   $22, 0, 0, 0           ; function 49: CONIN:'s vector
srblk:  .res    9                      ; function 85's block
evblk:  .byte   FT_OPEN
        .word   AREA
        .byte   16                     ; the size: 16, or 0 (256)

        .bss
civec:  .res    2

        .include "print.inc"

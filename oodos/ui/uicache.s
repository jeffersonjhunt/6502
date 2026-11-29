; OOUI's position cache and its walkers (hw/ooui.md, "U3b: speed step S2";
; proposed): block C's own memory holds, for each record (the table's and
; the dialogs', 254 at most), where it shows: its cells inside its parents'
; client areas (c0, r0, c1, r1, as RECT and rclip give them: empty when c0
; >= c1 or r0 >= r1), and whether it is hidden (or no record PASS or FRONT
; looks at: an unused one, a menu's), on the overlay, and casts a shadow.
; The walks that looked at every record by RECT read it instead: PASS's (a
; record placed only when it is dirty or meets the box), FRONT's (HIT's),
; MARGIN's own and SHOWS's (a sprite thumb's cells). A, the core, crosses
; here for each (XC_PASS, XC_HIT, XC_MARGIN; B's thumbs XC_SHOWS), and PASS
; crosses back to A's ONE for each record it draws (XA_ONE).
;
; The cache is stale (uany's UQ_CSTALE) after every geometry event but a
; menu's (BOXFULL, ui_open, DLGREC, STALE; ui_show, ui_hide and ui_flags
; through CSET), and found again whole by the next walk: CFILL, or PASS as
; it places every record and writes every unused record's and menu's entry
; hidden. ui_open makes every entry hidden first (CCLR).
; A dirty record is placed at each paint anyway: PASS compares it with its
; entry, and a difference (a record the program moved by its fields and
; only dirtied) makes the cache stale and is a geometry event (UQ_GEOM),
; the rest of that walk placing every record as before.

        .setcpu "65C02"
        .include "oodos.inc"
        .include "oolib.inc"
        .include "ooui.inc"
        .include "ui.inc"

        .export PASS, HIT, MARGIN, SHOWS, CSET, CCLR, CFILL, FRONT, TRIM, SHJOIN, cx0, cy0, cx1, cy1, cfl
        .import tc, tr                  ; uislider.s's: the thumb's first cell (SHOWS's)

CMAX    = UI_MAXREC + DLG_RECS          ; the records: the table's and the dialogs'
UI_WINS = 16                            ; (the covered repaint, U3) the windows the list holds
CF_HID  = $01                           ; an entry's flags: hidden, or not looked at
CF_OVER = $02                           ;   on the overlay (RECT's rover, x 2)
CF_SHAD = $04                           ;   casts a shadow (EXTRECT's)

        .segment "CBSS"                 ; block C's own (hw/ooui.md, S2): not UISTATE
cx0:    .res    CMAX                   ; the entries, an array a field
cy0:    .res    CMAX
cx1:    .res    CMAX
cy1:    .res    CMAX
cfl:    .res    CMAX
ce:     .res    5                      ; one entry made (CMAKE): c0, r0, c1, r1, its flags
cex:    .res    1                      ;   its ends with its shadow (CMEETS's)
cey:    .res    1
cbnd:   .res    1                      ;   and its layer's boxes' end
ch:     .res    1                      ; CFILL's record
cmode:  .res    1                      ; PASS's: 0 the cache read, 1 filled, 2 neither (stale)
dmark:  .res    CMAX                   ; (S3) PASS's fast walk: not 0, the record is on the dirty list
cu0:    .res    4                      ; (S3, O6) FUNION's: the union of the layer's boxes, c0, r0 (widened
cu1     = cu0 + 1                      ;   by the shadow), c1, r1
cu2     = cu0 + 2
cu3     = cu0 + 3
hh:     .res    1                      ; FRONT's record and pass
hp:     .res    1
mb:     .res    1                      ; MARGIN's: what HIT found, and its record
mh:     .res    1
wl:     .res    UI_WINS                ; (the covered repaint, U3) the windows' records, the table's order
wn:     .res    1                      ;   (WLIST's), wn of them: $FF more than UI_WINS, none a cover
cr:     .res    4                      ; CUT's: the rectangle (c0, r0, c1, r1), its record, its layer (0 or CF_OVER)
cth:    .res    1
ctl:    .res    1
cpc:    .res    4 * 4                  ;   what is left of it, cpn pieces
cpn:    .res    1
cpo:    .res    4 * 4                  ;   SUB's pieces, cpm of them (5: more than 4)
cpm:    .res    1
cq:     .res    4                      ;   SUB's piece, the middle rows, PUT's piece
cm0:    .res    1
cm1:    .res    1
cn:     .res    4
cwi:    .res    1                      ;   the next window in wl, and how many met it
cmet:   .res    1
cpi:    .res    1                      ; COVER's piece drawn
tbx:    .res    1                      ; (U5) TRIM's box
stc1:   .res    1                      ; SHOWS's: the thumb's last cell, its record
str1:   .res    1
sidx:   .res    1
wk:     .res    1                      ;   the first cell's answer

        .segment "CCODE"

; ce = the entry of the record RECT just placed (UI_RECT, rclip, rover,
; rtype; UIR on it), carry RECT's (set: hidden). Keeps nothing.
CMAKE:  bcs     CHID
        ldx     #1                      ; the columns (0) and the rows (1)
@ax:    lda     UI_RECT,x               ; the start: the greater of its own and the clip's
        cmp     rclip,x
        bcs     @s0
        lda     rclip,x
@s0:    sta     ce,x
        lda     UI_RECT,x               ; the end: the lesser (its own held at $FF)
        clc
        adc     UI_RECT + 2,x
        bcc     @e
        lda     #$FF
@e:     cmp     rclip + 2,x
        bcc     @s1
        lda     rclip + 2,x
@s1:    sta     ce + 2,x
        dex
        bpl     @ax
        lda     rover                   ; (0 or 1)
        asl     a
        sta     ce + 4
        lda     rtype                   ; a shadow: a framed window's, if the theme has them
        cmp     #UT_WINDOW              ;   (CASTS; the menus aren't in the cache)
        bne     @r
        ldy     #UW_FLAGS
        lda     (UIR),y
        and     #UF_NOFRAME
        bne     @r
        ldy     #TH_FLAGS
        lda     (UIT),y
        and     #TF_SHADOW
        beq     @r
        lda     #CF_SHAD
        tsb     ce + 4
@r:     rts
; ce hidden.
CHID:   lda     #CF_HID
        sta     ce + 4
        stz     ce
        stz     ce + 1
        stz     ce + 2
        stz     ce + 3
        rts

; Entry X = ce (CSTORE); Z set if entry X is ce
; (CSAME).
CSTORE: lda     ce
        sta     cx0,x
        lda     ce + 1
        sta     cy0,x
        lda     ce + 2
        sta     cx1,x
        lda     ce + 3
        sta     cy1,x
        lda     ce + 4
        sta     cfl,x
        rts
CSAME:  lda     ce
        cmp     cx0,x
        bne     @r
        lda     ce + 1
        cmp     cy0,x
        bne     @r
        lda     ce + 2
        cmp     cx1,x
        bne     @r
        lda     ce + 3
        cmp     cy1,x
        bne     @r
        lda     ce + 4
        cmp     cfl,x
@r:     rts

; Carry clear if entry Y can meet one of layer pl's boxes (pbx the first; B5):
; shown, on it, and its cells (clipped to its parents' client areas), with its
; shadow, overlap the box. Narrower than ONE's OVERLAP (EXTRECT's er, its whole
; place unclipped): what it passes over meets the box only where its parents
; clip it, where ONE would draw nothing. Only the boxes up to udend's are
; looked at (those a paint has used): the end of pbx's layer's boxes, which
; on one layer are the base's for the overlay's pass too. Keeps Y.
CMEETS: lda     cfl,y
        lsr     a                       ; CF_HID: carry set
        bcc     @sh
        rts
@sh:    lsr     a                       ; CF_OVER: the layer
        lda     #0
        rol     a
        cmp     pl
        bne     @no
        lda     pbx                     ; the boxes' end: pbx's layer's, not pl's (on one layer the
        lsr     a                       ;   overlay's pass walks the base's boxes: the repaint's U1)
        lsr     a
        tax
        lda     udend,x
        sta     cbnd
        lda     cx1,y                   ; the ends, with the shadow
        sta     cex
        lda     cy1,y
        sta     cey
        lda     #CF_SHAD
        and     cfl,y
        beq     @go
        phy
        ldy     #TM_SHADOWX
        lda     (UIT),y
        clc
        adc     cex
        bcc     @sx
        lda     #$FF
@sx:    sta     cex
        iny
        lda     (UIT),y
        clc
        adc     cey
        bcc     @sy
        lda     #$FF
@sy:    sta     cey
        ply
@go:    ldx     pbx
@b:     lda     udmg,x                  ; the box empty
        cmp     udmg + 2,x
        bcs     @n
        lda     cx0,y
        cmp     udmg + 2,x
        bcs     @n
        lda     cy0,y
        cmp     udmg + 3,x
        bcs     @n
        lda     cex                     ; box c0 < c1 and box r0 < r1
        cmp     udmg,x
        beq     @n
        bcc     @n
        lda     cey
        cmp     udmg + 1,x
        beq     @n
        bcc     @n
        clc
        rts
@n:     txa
        clc
        adc     #8
        tax
        cpx     cbnd
        bcc     @b
@no:    sec
@r:     rts

; The cache found again, if it is stale: every record placed (RECT's
; sibling cache on, as the walks' are), its entry made. Keeps nothing.
CFILL:  lda     #UQ_CSTALE
        bit     uany
        beq     @r
        trb     uany
        lda     #1
        sta     rcv
        lda     #$FE
        sta     rcp
        stz     ch
@l:     lda     ch
        cmp     utot
        bcs     @e
        jsr     CPUT
        ldx     ch
        jsr     CSTORE
        inc     ch
        bra     @l
@e:     stz     rcv
        jmp     WLIST                   ; (the covered repaint, U3) the windows found again with it
@r:     rts

; Carry clear if entry X shows on layer hp (FRONT's and SHOWS's): not
; hidden, and on it.
CON:    lda     cfl,x
        lsr     a                       ; CF_HID
        bcs     @r
        lsr     a                       ; CF_OVER: the layer
        lda     #0
        rol     a
        eor     hp
        cmp     #1                      ; (0, the same: carry clear)
@r:     rts

; Every entry hidden (XC_CCLR: ui_open's, so no entry is the last table's
; or the bank's memory as ui_load left it; the review's round 8, P1), and
; (S3) none marked for PASS's fast walk; and
; udend set (as A's UDEND does: ui_open's own before).
CCLR:   jsr     CHID
        ldx     #0
@l:     jsr     CSTORE
        stz     dmark,x                 ; (S3) and not marked
        inx
        cpx     #CMAX
        bne     @l
        lda     #$FF                    ; (the covered repaint, U3) no window list till a fill
        sta     wn
        lda     #8                      ; (B5) and each layer's boxes' end its first's (UDEND's,
        sta     udend                   ;   block A's)
        lda     #4 + 8
        sta     udend + 1
        rts

; Record A's entry found again (XC_CSET: ui_show, ui_hide and ui_flags, the
; dialogs' too, after they changed its flags): only its own can change if
; no record is its child, so it alone is placed; else the cache is stale.
CSET:   sta     ch
        lda     #UQ_CSTALE
        bit     uany
        bne     @r                      ; stale already
        ldx     #0
        txa
        jsr     REC
@l:     cpx     utot
        bcs     @one
        ldy     #UW_PARENT
        lda     (UIR),y
        cmp     ch
        beq     @all
        inx
        txa
        jsr     RNEXT
        bra     @l
@one:   lda     ch
        jsr     CPUT
        ldx     ch
        jmp     CSTORE
@all:   lda     #UQ_CSTALE
        tsb     uany
@r:     rts

; ce = record A's entry, placed (RECT), A kept in ch: UIR on it. An unused
; record or a menu's: hidden, not placed.
CPUT:   sta     ch
        jsr     REC
        ldy     #UW_TYPE
        lda     (UIR),y
        beq     @none
        cmp     #UT_MENU
        bcc     @p
        cmp     #UT_SEP + 1
        bcc     @none
@p:     lda     ch
        jsr     RECT
        jmp     CMAKE
@none:  jmp     CHID

; One layer's walk (A's PASSA, which cleared the box: pl the layer, pbx
; its box): each record drawn (A's ONE) that is dirty, whole, or that meets
; the box, clipped to it; the others not placed, while the cache holds.
; (S3) While the cache holds and the dirty list isn't too long, the fast
; walk: the listed records marked (dmark), each placed and drawn as before
; (PREC); any other read only from its entry (the boxes' union, FUNION's,
; then CMEETS), and a REC only for one that is drawn. A listed record
; found moved by its fields (PREC's cmode 2) ends it: the marks cleared,
; the rest of the records walked as before S2 (each placed).
PASS:   stz     cmode                   ; the cache read; if it is stale, filled as each
        lda     #UQ_CSTALE              ;   record is placed
        bit     uany
        beq     @go
        inc     cmode
@go:    lda     #$FE                    ; RECT's sibling cache on for the walk (round 5)
        sta     rcv
        sta     rcp
        stz     ph
        lda     cmode                   ; (S3) the fast walk: the cache read, the list kept
        bne     @slow
        ldx     udn
        cpx     #$FF
        beq     @slow
        jsr     FAST                    ; carry clear: the walk done; set: a record moved, the rest
        bcc     @end                    ;   from ph as before S2
        lda     ph
        jsr     REC
        bra     @rec
@slow:  lda     #0
        jsr     REC
@rec:   lda     ph
        cmp     utot
        bcs     @end
        jsr     PREC                    ; (carry set: RECT or ONE moved UIR)
        inc     ph
        lda     ph
        bcs     @re
        jsr     RNEXT                   ; (U3b, B4) the next record's a step on
        bra     @rec
@re:    jsr     REC                     ; the next found
        bra     @rec
@end:   stz     rcv
        lda     cmode                   ; filled: the cache holds
        cmp     #1
        bne     @r
        lda     #UQ_CSTALE
        trb     uany
        jmp     WLIST                   ; (the covered repaint, U3) the windows found again with it
@r:     rts

; (S3) PASS's fast walk (PASS's comment): the cache holds and the dirty
; list isn't too long. Carry clear when every record is walked; set when a
; listed record was found moved by its fields, the marks cleared and ph the
; next record, which PASS walks on as before S2.
FAST:   ldx     udn
@dm:    dex                             ; the listed records marked
        bmi     @u
        ldy     udl,x
        lda     #1
        sta     dmark,y
        bra     @dm
@u:     jsr     FUNION
@f:     ldy     ph
        cpy     utot
        bcc     @t
        clc                             ; the walk done
        rts
@t:     lda     dmark,y
        bne     @d
        lda     cx0,y                   ; (O6) outside the boxes' union: not drawn
        cmp     cu2
        bcs     @fn
        lda     cy0,y
        cmp     cu3
        bcs     @fn
        lda     cx1,y
        cmp     cu0
        bcc     @fn
        lda     cy1,y
        cmp     cu1
        bcc     @fn
        jsr     CMEETS                  ; it meets a box: placed, drawn clipped to it
        bcs     @fn
        lda     ph
        jsr     RECT
        lda     ph
        XGO     FARA, XA_ONE
@fn:    inc     ph
        bra     @f
@d:     lda     #0                      ; listed: its mark cleared, placed and drawn as before
        sta     dmark,y
        tya
        jsr     REC
        jsr     PREC
        lda     cmode
        bne     @back
        jsr     FUNION                  ; (its rectangle may be in the boxes now)
        bra     @fn
@back:  ldx     udn                     ; moved by its fields: the marks left cleared,
@bc:    dex                             ;   and the rest as before S2
        bmi     @bs
        ldy     udl,x
        lda     #0
        sta     dmark,y
        bra     @bc
@bs:    inc     ph
        sec
        rts

; (S3, O6) cu0-cu3: the union of the boxes CMEETS looks at (pbx's layer's),
; its start (c0, r0) widened by the theme's shadow and less 1, at least 0:
; a record whose cells end before it (cx1 < cu0, or cy1 < cu1) meets no box
; even with its shadow, nor one that starts at its end or past it (cx0 >=
; cu2, or cy0 >= cu3). The end 0 when every box is empty. Keeps nothing.
FUNION: lda     #$FF
        sta     cu0
        sta     cu1
        stz     cu2
        stz     cu3
        lda     pbx                     ; (the boxes' end pbx's layer's, as CMEETS's: the repaint's U1)
        lsr     a
        lsr     a
        tax
        lda     udend,x
        sta     cbnd
        ldx     pbx
@b:     lda     udmg,x                  ; (as CMEETS: a box empty if c0 >= c1)
        cmp     udmg + 2,x
        bcs     @n
        cmp     cu0                     ; the least start, the greatest end
        bcs     @s1
        sta     cu0
@s1:    lda     udmg + 1,x
        cmp     cu1
        bcs     @e0
        sta     cu1
@e0:    lda     udmg + 2,x
        cmp     cu2
        bcc     @e1
        sta     cu2
@e1:    lda     udmg + 3,x
        cmp     cu3
        bcc     @n
        sta     cu3
@n:     txa
        clc
        adc     #8
        tax
        cpx     cbnd
        bcc     @b
        ldy     #TM_SHADOWX             ; the start: plus 1, less the shadow, at least 0
        ldx     #0
@w:     lda     cu0,x
        inc     a
        sec
        sbc     (UIT),y
        bcs     @ws
        lda     #0
@ws:    sta     cu0,x
        iny
        inx
        cpx     #2
        bcc     @w
        rts
.assert TM_SHADOWY = TM_SHADOWX + 1, error, "FUNION's shadow"

; PASS's record ph (UIR on it): drawn by ONE if it is to be; carry set if
; UIR moved (it was placed), clear if not.
PREC:   ldy     #UW_TYPE
        lda     (UIR),y
        beq     @none
        cmp     #UT_MENU
        bcc     @t
        cmp     #UT_SEP + 1
        bcc     @none                   ; the menus: MPASS
@t:     ldy     #UW_FLAGS               ; dirty: placed, and compared with its entry
        lda     (UIR),y
        and     #UF_DIRTY
        bne     @rect
        lda     cmode                   ; filling: every record placed
        cmp     #1
        beq     @rect
        ldx     pbx                     ; clean, and the boxes empty: nothing to draw (B5:
        lda     udmg,x                  ;   the first is empty only when all are, as BOXADD
        cmp     udmg + 2,x              ;   puts a box in the first empty one)
        bcs     @next
        lda     cmode                   ; the cache stale: placed, as before S2
        bne     @rect
        ldy     ph                      ; the cache: drawn only if it meets a box
        jsr     CMEETS
        bcs     @next
        lda     ph
        jsr     RECT
        bra     @one
@none:  jsr     CHID                    ; an unused record or a menu's: hidden in the cache,
        ldx     ph                      ;   so a fill writes every entry (the review's round 8, P1)
        jsr     CSTORE
@next:  clc
        rts
@rect:  lda     ph
        jsr     RECT
        jsr     CMAKE
        ldx     ph
        lda     cmode
        bne     @st
        jsr     CSAME                   ; (the cache read: only a dirty record here)
        beq     @chk
        lda     #UQ_CSTALE | UQ_GEOM    ; moved by its fields: the cache stale, and a
        tsb     uany                    ;   geometry event
        lda     #2
        sta     cmode
@st:    jsr     CSTORE                  ; (filling; or stale, where it does no harm)
@chk:   lda     ph
        jsr     REC
        ldy     #UW_FLAGS
        lda     (UIR),y
        and     #UF_DIRTY
        bne     @dirty
        ldy     ph                      ; clean: if it meets a box
        jsr     CMEETS
        bcs     @back
        bra     @one
@dirty: lda     ce + 4                  ; dirty: if it shows on this layer
        lsr     a
        bcs     @back
        lda     rover
        cmp     pl
        bne     @back
        lda     cmode                   ; (the covered repaint, U3) the cache read: drawn round the
        bne     @one                    ;   windows over it (carry set: whole, as before)
        jsr     COVER
        bcc     @back
@one:   lda     ph
        XGO     FARA, XA_ONE            ; (block A's: it draws)
@back:  sec
        rts

; (The covered repaint, U3) The windows' records, in the table's order
; (WLIST: after the cache is found again whole, PASS's filling or CFILL; a
; record's type changes only with ui_open or ui_redraw, which make it
; stale): wn of them, $FF more than UI_WINS (no window then covers).
WLIST:  stz     wn
        ldx     #0
        txa
        jsr     REC
@l:     cpx     utot
        bcs     @r
        ldy     #UW_TYPE
        lda     (UIR),y
        cmp     #UT_WINDOW
        bne     @n
        ldy     wn
        cpy     #UI_WINS
        bcs     @many
        txa
        sta     wl,y
        inc     wn
@n:     inx
        txa
        jsr     RNEXT
        bra     @l
@many:  lda     #$FF
        sta     wn
@r:     rts

; (The covered repaint, U5) DAMAGE's (XC_TRIM): record A's place er
; (EXTRECT's, RECT just placed it), X its layer's box (LBOX's), added to the
; damage less the windows over it (CUT; none inside the record, which go
; with it): each piece left by BOXADD (XA_BOXADD), none if it is wholly
; covered; er whole when CUT says so, and for a menu's records (a
; drop-down is drawn last, over every window). So hiding a record under a
; window clears none of the window's cells.
TRIM:   sta     cth
        stx     tbx
        lda     rtype
        cmp     #UT_MENU
        bcc     @t
        cmp     #UT_SEP + 1
        bcc     @whole
@t:     lda     rover
        asl     a
        sta     ctl
        ldx     #3
@c:     lda     er,x
        sta     cr,x
        dex
        bpl     @c
        jsr     CUT
        bcs     @whole
        stz     cpi
@p:     lda     cpi
        cmp     cpn
        bcs     @r
        asl     a
        asl     a
        tax
        ldy     #0
@k:     lda     cpc,x
        sta     er,y
        inx
        iny
        cpy     #4
        bne     @k
        ldx     tbx
        XGO     FARA, XA_BOXADD
        inc     cpi
        bra     @p
@whole: ldx     tbx
        XGO     FARA, XA_BOXADD
@r:     rts

; (The covered repaint, U6) Two layers (XC_SHJOIN: A's PAINT, after the
; overlay's own boxes were cleared): the base's boxes joined to the
; overlay's, so what the overlay draws from the base is drawn again, not
; cleared: only where a base box meets a strip of a shown overlay window's
; shadow (whose cells are the base's characters: SHADOW), from the cache,
; the strips taken whole (its right, the corner with it, and below); every
; base box whole when the cache is stale, the window list too long, or a
; menu is down (its drop-down's shadow: no entry in the cache).
SHJOIN: lda     #UQ_CSTALE
        bit     uany
        bne     @all
        lda     wn
        cmp     #UI_WINS + 1
        bcs     @all
        lda     umenu
        cmp     #UI_NONE
        bne     @all
        stz     cwi
@w:     ldx     cwi
        cpx     wn
        bcc     @nw
        rts
@nw:    inc     cwi
        ldy     wl,x
        lda     cfl,y                   ; shown, on the overlay, casting a shadow
        cmp     #CF_OVER | CF_SHAD
        bne     @w
        phy
        ldy     #TM_SHADOWX             ; the strips' ends: the window's, and its shadow's
        lda     (UIT),y
        sta     cq
        iny
        lda     (UIT),y
        ply
        clc
        adc     cy1,y
        bcc     @y
        lda     #$FF
@y:     sta     cq + 3
        lda     cq
        clc
        adc     cx1,y
        bcc     @x
        lda     #$FF
@x:     sta     cq + 2
        lda     cx1,y                   ; its right: from its end, its rows to the shadow's
        sta     cq
        lda     cy0,y
        sta     cq + 1
        jsr     SJ
        lda     cx0,y                   ; below: its columns to the shadow's, from its end
        sta     cq
        lda     cy1,y
        sta     cq + 1
        jsr     SJ
        bra     @w
@all:   ldx     #0                      ; every base box
@a:     stx     cpi
        lda     udmg,x
        cmp     udmg + 2,x
        bcs     @an
        ldy     #0
@c:     lda     udmg,x
        sta     er,y
        inx
        iny
        cpy     #4
        bne     @c
        ldx     #4
        XGO     FARA, XA_BOXADD
@an:    lda     cpi
        clc
        adc     #8
        tax
        cpx     #8 * UI_BOXES
        bcc     @a
@r:     rts

; cq (a strip) and each base box that meets it, the part they share joined
; to the overlay's boxes (XA_BOXADD, X 4). Keeps Y.
SJ:     ldx     #0
@b:     stx     cpi
        cpx     udend
        bcs     @r
        lda     udmg,x                  ; (an empty box: c0 not before c1)
        cmp     udmg + 2,x
        bcs     @n
        lda     udmg,x                  ; the greater starts, the lesser ends
        cmp     cq
        bcs     @1
        lda     cq
@1:     sta     er
        lda     udmg + 1,x
        cmp     cq + 1
        bcs     @2
        lda     cq + 1
@2:     sta     er + 1
        lda     udmg + 2,x
        cmp     cq + 2
        bcc     @3
        lda     cq + 2
@3:     sta     er + 2
        lda     udmg + 3,x
        cmp     cq + 3
        bcc     @4
        lda     cq + 3
@4:     sta     er + 3
        phy
        ldx     #4                      ; (BOXADD adds nothing empty)
        XGO     FARA, XA_BOXADD
        ply
@n:     lda     cpi
        clc
        adc     #8
        tax
        bra     @b
@r:     rts

; (U3, U4) Dirty record ph (PREC's: RECT placed it, ce its entry, the cache
; read) drawn round the windows over it (CUT): each piece left by ONE,
; clipped to it and added to the damage (odn $80: block A's ONE draws
; inside clip, then adds it); wholly covered, ONE once with an empty clip,
; so no cell is drawn and no damage added but the drawing's own work is
; done (a thumb's mark, SPRDRAWN). Carry set: drawn by the caller as
; before (CUT's reasons). Its cells with the shadow are what it can draw.
COVER:  lda     ph
        sta     cth
        lda     ce + 4
        and     #CF_OVER
        sta     ctl
        ldx     #3
@c:     lda     ce,x
        sta     cr,x
        dex
        bpl     @c
        lda     #CF_SHAD
        and     ce + 4
        beq     @h
        ldy     #TM_SHADOWX
        ldx     #0
@s:     lda     (UIT),y
        clc
        adc     cr + 2,x
        bcc     @s1
        lda     #$FF
@s1:    sta     cr + 2,x
        iny
        inx
        cpx     #2
        bcc     @s
@h:     lda     cr + 2                  ; held to the screen
        cmp     #UI_COLS + 1
        bcc     @h1
        lda     #UI_COLS
        sta     cr + 2
@h1:    lda     cr + 3
        cmp     #UI_ROWS + 1
        bcc     @h2
        lda     #UI_ROWS
        sta     cr + 3
@h2:    jsr     CUT
        bcs     @r
        stz     cpi
        lda     cpn
        bne     @p
        ldx     #3                      ; wholly covered: an empty piece
@z:     stz     cpc,x
        dex
        bpl     @z
@p:     lda     cpi                     ; a second piece: placed again (the drawing leaves UI_RECT
        beq     @f                      ;   and rclip as it will, as ONE's second box)
        lda     ph
        jsr     RECT
@f:     lda     cpi
        asl     a
        asl     a
        tax
        ldy     #0
@k:     lda     cpc,x
        sta     clip,y
        inx
        iny
        cpy     #4
        bne     @k
        lda     #$80
        sta     odn
        lda     ph
        XGO     FARA, XA_ONE
        inc     cpi
        lda     cpi
        cmp     cpn
        bcc     @p
        clc
@r:     rts

; (The covered repaint, U3 and U4) cr (c0, r0, c1, r1) less every window
; that covers it, record cth's on its layer ctl (0, or CF_OVER on the
; overlay): a window drawn after it (on its layer later in the table; on
; one layer, any on the overlay over a base record), shown, every cell of
; its place drawn (no frame, or a frame 2 x 2 or more, as BOXD draws it:
; its cached cells hold inside its place, so 2 x 2 of them says so), its
; cached cells meeting cr, and not inside record cth (a window of its own
; is drawn again over it when it is drawn, its damage meeting it, and goes
; with it when it is hidden: a parent shown dirties only itself, so its
; child windows, shown, clean and not yet drawn, are no cover; the review's
; F3). cpc what is left, cpn pieces (0-4). Carry set
; when it is not to be trusted, and the caller does as before: the cache
; stale or the window list too long, no window met it, one that met it is
; dirty (its fields may have moved it: S2's comparison finds that only when
; the walk reaches it), or more than 4 pieces. Keeps nothing.
CNO:    sec
        rts
CUT:    lda     #UQ_CSTALE
        bit     uany
        bne     CNO
        lda     wn
        cmp     #UI_WINS + 1            ; ($FF: too many)
        bcs     CNO
        ldx     #3
@c:     lda     cr,x
        sta     cpc,x
        dex
        bpl     @c
        lda     #1
        sta     cpn
        stz     cmet
        stz     cwi
@w:     ldx     cwi
        cpx     wn
        bcc     @nw
        jmp     @done
@nw:    inc     cwi
        ldy     wl,x                    ; Y the window
        cpy     cth
        beq     @w
        lda     cfl,y
        lsr     a                       ; CF_HID
        bcs     @w
        and     #CF_OVER >> 1           ; its layer: CF_OVER or 0
        asl     a
        cmp     ctl
        beq     @same
        bcc     @w                      ; on the base, the record on the overlay: drawn before it
        lda     uover                   ; on the overlay, the record on the base: drawn after it only
        cmp     #UI_NONE                ;   on one layer (two: another map)
        bne     @w
        bra     @meet
@same:  cpy     cth                     ; the same layer: after it in the table
        bcc     @w
@meet:  lda     cx0,y                   ; its cells meet cr
        cmp     cr + 2
        bcs     @w
        lda     cr
        cmp     cx1,y
        bcs     @w
        lda     cy0,y
        cmp     cr + 3
        bcs     @w
        lda     cr + 1
        cmp     cy1,y
        bcs     @w
        phy                             ; a window inside the record: no cover (its drawing
        tya                             ;   draws it again over the record, as its damage meets
        ldx     cth                     ;   it; hidden with it, it goes with it)
        jsr     INSIDE
        ply
        bcc     @w
        tya
        jsr     REC                     ; (keeps X and Y)
        phy
        ldy     #UW_FLAGS
        lda     (UIR),y
        ply
        bit     #UF_DIRTY
        bne     @no                     ; dirty: not trusted
        and     #UF_NOFRAME
        bne     @cut                    ; no frame: every cell filled
        lda     cx1,y                   ; a frame: 2 x 2 or more
        sec
        sbc     cx0,y
        cmp     #2
        bcc     @nx
        lda     cy1,y
        sec
        sbc     cy0,y
        cmp     #2
        bcs     @cut
@nx:    jmp     @w
@cut:   inc     cmet
        jsr     SUB
        lda     cpm                     ; more than 4 pieces
        cmp     #5
        bcs     @no
        sta     cpn
        tax                             ; cpc = cpo
        asl     a
        asl     a
        tax
        bra     @cpe
@cp:    lda     cpo,x
        sta     cpc,x
@cpe:   dex
        bpl     @cp
        lda     cpn                     ; nothing left: no more to take away
        beq     @done
        jmp     @w
@done:  lda     cmet
        beq     @no
        clc
        rts
@no:    sec
        rts

; cpo, cpm pieces: cpc's cpn less window Y's cells (cx0,y-cy1,y), each in up
; to 4 (above it, below it, left of it, right of it); cpm 5 for more than 4.
; Keeps Y.
SUB:    stz     cpm
        ldx     #0
@p:     txa
        lsr     a
        lsr     a
        cmp     cpn
        bcc     @pc
        rts
@pc:    lda     cpc,x                   ; cq the piece
        sta     cq
        lda     cpc + 1,x
        sta     cq + 1
        lda     cpc + 2,x
        sta     cq + 2
        lda     cpc + 3,x
        sta     cq + 3
        phx
        lda     cx0,y                   ; apart from the window: kept
        cmp     cq + 2
        bcs     @keep
        lda     cq
        cmp     cx1,y
        bcs     @keep
        lda     cy0,y
        cmp     cq + 3
        bcs     @keep
        lda     cq + 1
        cmp     cy1,y
        bcc     @cut
@keep:  ldx     #3
@k:     lda     cq,x
        sta     cn,x
        dex
        bpl     @k
        jsr     PUT
        jmp     @nx
@cut:   lda     cq + 1                  ; the middle rows: the window's inside the piece's
        cmp     cy0,y
        bcs     @m0
        lda     cy0,y
@m0:    sta     cm0
        lda     cq + 3
        cmp     cy1,y
        bcc     @m1
        lda     cy1,y
@m1:    sta     cm1
        lda     cq + 1                  ; above it: c0, r0, c1, the window's r0
        cmp     cy0,y
        bcs     @nt
        sta     cn + 1
        lda     cq
        sta     cn
        lda     cq + 2
        sta     cn + 2
        lda     cy0,y
        sta     cn + 3
        jsr     PUT
@nt:    lda     cy1,y                   ; below it: c0, the window's r1, c1, r1
        cmp     cq + 3
        bcs     @nb
        sta     cn + 1
        lda     cq
        sta     cn
        lda     cq + 2
        sta     cn + 2
        lda     cq + 3
        sta     cn + 3
        jsr     PUT
@nb:    lda     cm0                     ; left of it, right of it: the middle rows
        sta     cn + 1
        lda     cm1
        sta     cn + 3
        lda     cq                      ; left: c0 to the window's c0
        cmp     cx0,y
        bcs     @nl
        sta     cn
        lda     cx0,y
        sta     cn + 2
        jsr     PUT
@nl:    lda     cx1,y                   ; right: the window's c1 to c1
        cmp     cq + 2
        bcs     @nx
        sta     cn
        lda     cq + 2
        sta     cn + 2
        jsr     PUT
@nx:    plx
        inx
        inx
        inx
        inx
        jmp     @p
@r:     rts

; cn put in cpo as its cpm-th piece; cpm 5 if there were 4. Keeps Y.
PUT:    ldx     cpm
        cpx     #4
        bcs     @ovf
        inc     cpm
        txa
        asl     a
        asl     a
        tax
        lda     cn
        sta     cpo,x
        lda     cn + 1
        sta     cpo + 1,x
        lda     cn + 2
        sta     cpo + 2,x
        lda     cn + 3
        sta     cpo + 3,x
        rts
@ovf:   lda     #5
        sta     cpm
        rts

; A the record frontmost at cell mcol, mrowp: the overlay's first, then the
; base's, each from the table's end down, inside its parents' client areas
; (X5); UI_NONE none. Menus aren't looked at. (From UICOM, S2: the cache.)
FRONT:  jsr     CFILL
        stz     rcv                     ; (RECT's sibling cache off after, as before S2)
        jsr     OVERS                   ; the overlay's pass only if something can be on it (Z3)
        sta     hp
@pass:  ldx     utot
@l:     dex
        cpx     #UI_NONE
        beq     @np
        jsr     CON
        bcs     @l
        lda     mcol
        cmp     cx0,x
        bcc     @l
        cmp     cx1,x
        bcs     @l
        lda     mrowp
        cmp     cy0,x
        bcc     @l
        cmp     cy1,x
        bcs     @l
        txa
        rts
@np:    dec     hp
        bpl     @pass
        lda     #UI_NONE
        rts

; A the widget at the pointer's cell: FRONT's, UI_NONE none, or one under a
; modal window. (XC_HIT: uipoll.s's, S2.)
HIT:    jsr     FRONT
        cmp     #UI_NONE
        beq     @r
        sta     hh
        ldx     umodal
        jsr     INSIDE
        lda     hh
        bcc     @r
        lda     #UI_NONE
@r:     rts

; A the record HIT found at the pointer's cell, UI_NONE none: A the record
; the press is for. (U3b, proposed: OO-Amp's targets.) A slider or a scroll
; bar with UF_MARGIN takes a press in its margin too, the cells around it
; that its margin byte names (a slider's UW_TEXT high byte, a scroll bar's
; UW_B high byte): the low four bits the cells on each side across the
; track, the high four (a slider's only) the cells beyond each end along
; it. Only where what HIT found is one of its parents or nothing, so the
; margin never takes a press from another widget, in front of it or behind
; it; inside its parents' client areas and the modal window, as HIT's are.
; The frontmost such one (the table's end first). (XC_MARGIN: uipoll.s's,
; S2; a hidden one refused by RECT.)
MARGIN: sta     mb
        jsr     CFILL
        lda     utot
        sta     mh
@l:     dec     mh
        lda     mh
        cmp     #UI_NONE
        beq     @none
        jsr     MTEST
        bcs     @l
        lda     mh
        rts
@none:  lda     mb
        rts

; Carry clear if record mh takes the press in its margin (MARGIN's).
MTEST:  jsr     REC
        ldy     #UW_TYPE
        lda     (UIR),y
        cmp     #UT_VSCROLL
        bcc     @n0
        cmp     #UT_HSCROLL + 1
        bcc     @t
        cmp     #UT_VSLIDER
        bcc     @n0
        cmp     #UT_HSLIDER + 1
        bcs     @n0
@t:     ldy     #UW_FLAGS
        lda     (UIR),y
        and     #UF_MARGIN
        bne     @m
@n0:    sec
        rts
@m:     lda     mh
        jsr     RECT
        bcs     @n0
        ldy     #UW_TYPE                ; t0 the columns' margin, t1 the rows'
        lda     (UIR),y
        ldy     #UW_B + 1               ; a scroll bar's: across only
        cmp     #UT_VSLIDER
        bcc     @sc
        ldy     #UW_TEXT + 1
@sc:    pha
        lda     (UIR),y
        tax
        and     #$0F
        sta     t0                      ; across
        txa
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     t1                      ; along
        pla
        cmp     #UT_VSLIDER
        bcs     @sl
        stz     t1
@sl:    lsr     a                       ; (the vertical types odd)
        bcs     @v
        ldx     t0
        lda     t1
        sta     t0
        stx     t1
@v:     ldx     #0                      ; the columns, then the rows: the cell less the
@ax:    lda     UI_RECT,x               ;   margin's start, below the size and twice the
        sec                             ;   margin (modulo 256: the screen's edge)
        sbc     t0,x
        sta     t2
        lda     mcol,x
        sec
        sbc     t2
        sta     t2
        lda     t0,x
        asl     a
        clc
        adc     UI_RECT + 2,x
        cmp     t2
        bcc     @no
        beq     @no
        lda     mcol,x                  ; inside its parents' client areas (X5)
        cmp     rclip,x
        bcc     @no
        cmp     rclip + 2,x
        bcs     @r
        inx
        cpx     #2
        bcc     @ax
        lda     mh                      ; what HIT found one of its parents, or nothing
        ldx     mb
        jsr     INSIDE
        bcs     @r
        lda     mh                      ; and inside the modal window
        ldx     umodal
        jmp     INSIDE
@no:    sec
@r:     rts

; Carry clear if the thumb's cells show: its first and last along the
; track (tc, tr, and A, X: the last's; the U3b review's G2), each where the
; record frontmost is slider or scroll bar Y, and no menu that is down
; covers either. One walk in FRONT's order for both (the overlay's pass
; first if something can be on it, each from the table's end down, inside
; the parents' client areas: X5): the first record either cell is on must
; be Y with both on it. (XC_SHOWS: uislider.s's, S2: the cache.)
SHOWS:  sta     stc1
        stx     str1
        sty     sidx
        jsr     CFILL
        stz     rcv                     ; (RECT's sibling cache off, as before S2)
        jsr     OVERS
        sta     hp
@pass:  ldx     utot
@l:     dex
        cpx     #UI_NONE
        beq     @np
        jsr     CON
        bcs     @l
        lda     tc
        ldy     tr
        jsr     INENT
        rol     wk                      ; (bit 0: the first cell not on it)
        lda     stc1
        ldy     str1
        jsr     INENT
        lda     wk
        and     #1
        bcc     @on2
        bne     @l                      ; on neither: on down
        bra     @no                     ; on the first only: covered, or idx not whole
@on2:   bne     @no                     ; on the last only
        cpx     sidx                    ; on both: shown if it is idx
        bne     @no
        lda     umenu                   ; and under no menu that is down (X4)
        cmp     #UI_NONE
        beq     @yes
        jsr     RECT
        bcs     @yes
        lda     tc
        ldx     tr
        jsr     INRECT
        bcc     @no
        lda     stc1
        ldx     str1
        jsr     INRECT
        bcc     @no
@yes:   clc
        rts
@np:    dec     hp
        bmi     @no
        jmp     @pass
@no:    sec
        rts

; Carry clear if cell A, Y is in entry X's cells (INENT); cell A, X in
; UI_RECT (INRECT).
INENT:  cmp     cx0,x
        bcc     @out
        cmp     cx1,x
        bcs     @r
        tya
        cmp     cy0,x
        bcc     @out
        cmp     cy1,x
        rts
@out:   sec
@r:     rts
INRECT: sec
        sbc     UI_RECT
        cmp     UI_RECT + 2
        bcs     @r
        txa
        sec
        sbc     UI_RECT + 1
        cmp     UI_RECT + 3
@r:     rts

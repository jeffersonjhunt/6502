; MEMTEST: the BDOS's memory functions of phase 3c (hw/oodos.md, "The BDOS,
; phase 3"): the DMA segment (51, 52), CP/M-86's memory blocks (53-58), a
; CPU address's physical one (73) and mounting drives (74), a case by the
; command tail's first letter, in the error mode that returns errors ($FF),
; a line a result for test_oodos_sys.cpp. "aa xx" is A and X as the BDOS
; returned them; a block (52's, an MCB, 73's) is its bytes in hex, in order.
; Physical memory is looked at through W2, mapped to its block for the
; moment (blocks 4-23 are banks 1-5), and W2 put back before each BDOS call:
; the BDOS's JMP is at $BFFD.
;
;   D   on M:, with a DMA segment: GET0 (52: 8002FFFF, $0280 and none);
;       block 4's first 512 bytes a pattern, 51 $1000 and 26 0: GET1
;       (00000010); D.DAT made (DMK), 4 records written from $10000 (44 4:
;       DW4 00 00), closed with no segment (DCL); read back to the CPU: DRD
;       Y; records 1-2 by 33 to $1401:$00F0, $14100 (DR2 00 00, DR2CHK Y: the
;       bytes around them as they were); record 0 by 20 to $1FF7:$000F
;       (DRF 00 00, DRFCR 01, DRFCHK Y: MOVE's end is $FFFF, no refusal);
;       record 3 to $1FFC:0, across banks
;       1 and 2 (DRX, DRXCHK Y); again to the CPU (DRC) and to $11000 (DRS),
;       the test's cycles of each; 17 to $1800:0 (D17 0n 00, D17CHK Y: the
;       entry there), 18 (D18 FF 00); refused, FF FF, nothing moved: DRST
;       ($5FF0:$00F0, from block 23 into 24; DRSTCHK Y), DRB6 ($6000), DRM
;       ($C000, M:), DRBD ($F000, the BDOS), DRMED ($E800, the media block)
;       and DRCCP ($EC00, the CCP's; both since interface 19), DR57
;       ($E7F8:0, block 57's last record: 00 00), DRPAST ($FFF0:$0100, past
;       $FFFFF), DRWRAP ($1000:$FFC0, past $FFFF); 44 16 from $5F80:0, to
;       $5FFFF: DRM16 01 04 (4 records, then the end); 44 17: DRM17 FF FF;
;       49's count of 255, three blocks: DR255 01 04 ($2BF8:0, blocks
;       10-12), DR255X FF FF ($5BF8:0, 22-24);
;       DWM (21 to $C000: FF FF) DWMCR (the FCB's CR as it was: 04); D17M
;       (17 to $C000: FF FF); 46 with a segment: DFREE 00 00 DFREECPU Y (to
;       the CPU's DMA buffer); 51 $1234 then 13: GET13 (80023412: 13 keeps
;       the segment, left set for W)
;   W   after a warm boot: WGET (8002FFFF: WARM reset D's segment), WMAX
;       00 00 WMAXM (53 of $FFFF: 0010005000, all 20 blocks free)
;   M   CP/M-86's memory, each "KEY aa xx" then "KEYM" and the MCB (base,
;       length, ext); 53 and 54 allocate their run, freed by 57 (xxF, 00
;       00) where the next needs it: MAX (53 $5000: 0010005000), MXA (55:
;       FF 00, MAX took all), MXF; MAX1 (53 1: 0010000401), M1A (55 1
;       block: 0014000400, not MAX1's), M1F, M1AF; MAX0 (53 0: FF 00, the
;       MCB as it was); AL1 (55 $0800: 0010000800),
;       AL2 (55 $0401, two blocks: 0018000800); AB1 (56 $2000 $0400:
;       0020000400); FF 00 for AB2 ($1C00, taken), AB3 ($1100, not a
;       block's), AB4 ($0C00, bank 0), AB5 ($6000, bank 6), AB6 ($1C00 3
;       blocks, the first taken), AB7 (a length of 0); AM1 (54 $1000, taken:
;       FF 00), AM2 (54 $2400 $FFFF: the 15 free, 0024003C00), AM3 (54
;       $2400 $0801: three, M_EXT 1), AM4 (54 of a taken block: FF 00); MAX2
;       (0024003C00); FR1 (57 $1C00, AL2's second block, a length of 0: FF
;       00), FR2 (57 $1800: 00
;       00), FR3 (again: FF 00); AB8 (56 $1800 3 blocks, the third taken:
;       FF 00); AL3 (55 $5000: FF 00); MAX3 (M_EXT 1:
;       0024003C01); FRALL (57 with M_EXT $FF: 00 00); MAX4 (0010005000); AL4
;       (all 20), AL5 (none left: FF 00); ALLFREE (58: 00 00); MAX5; MHOLE
;       (an MCB in the I/O hole: FF FF); 57 of a tail: TA (55 3 blocks:
;       0010000C00), TS (57 $1400 1 block, short of the end: FF 00), TB
;       (57 $1400 $0801: 00 00), TC (55 2: 0014000800, block 4 kept), TD
;       (57 $1000, the head alone), TE; TX-TXT the same with 57 $1400
;       $0800, just to the end (TXE 00 00, TXC 0014000800); AL6 (a block left for the warm boot)
;   P   73, "KEY aa xx" then "KEYM" and the 4 bytes: P0300 (00003000),
;       P4123 (03001204), P8FFF (0F00FF08), PC900 (000090F8: block 62);
;       PHOLE, PC7FF (the I/O hole: FF FF, the bytes as they were); P37 (W1
;       on block 37: 00000194); PFL (W1 on flash: FF FF); PRO (W1 read-only:
;       00000004); PBLK (the 4 bytes in the I/O hole: FF FF)
;   B   the BIOS's XMOVE with a physical bank, through function 50: BUF's
;       128 bytes (0-127) to $12000 (bank $81): BTO aa xx (MOVE's: the end,
;       $2080); BUF zeroed, back from there: BFROM aa xx (BUF + 128), BEND
;       (BUF + 128, low then high, for the test), BCHK Y
;   N   74, units 1 (A.IMG) only: NA, NM, NH (FF 04); NP1-NP9 (bad paths:
;       FF 10); NLONG (510 bytes: FF 10), NLEN (509: FF 11); NNF, NDIR (FF
;       11); NSZ (/BOOT.BIN: FF 12) NSZSEL (14 of C: FF 04); NSAME
;       (/OODOS/A.IMG: FF 13) NSAMESEL (FF 04); NC (/oodos/b.img: 00 00)
;       NCSEL (00 00) NC17 (FF 00) NCW (X.DAT made, a record, closed: 00 00);
;       SECT? (the test puts Y.DAT in C:'s directory behind OODOS's back);
;       NC2 (the same image again: 00 00) NCY (17 of Y.DAT: 0n 00, the
;       drive read again); NUC (unmounted: 00 00) NUCSEL (FF 04) NUC2 (00
;       00: nothing mounted); NFL (flags 3, bit 1 unknown: FF FF); NRO (read-only: 00 00) NROMK (FF 02); NC3 (00
;       00) NWW (X.DAT's record 0 written again, not closed); FAULT? (the
;       card's writes fail); NWB (FF 01: not written back) NWBSEL (00 00:
;       C: is still there); MEND? (they work again); NWB2 (00 00); NC4 (00
;       00) NWBCHK Y (the record as written); RSCN? (the test takes the
;       card out at 74's rescan); NRS (B.IMG on C:: FF 01, the rescan
;       failed); RMEND? (the card back)
;   A   74 of C: with the tail's path (A /DISKS/CPM.DSK): NAP aa xx (phase
;       6b's apple-do units, test_oodos_apple)
;   Y   C: (test_oodos_apple's apple-do drive) through the BIOS by 50: its
;       track 3 sector 0 read (YR1 00 00); FAULT? (the test has the card's
;       writes fail); written with $A5s (YW 01 00); FIXED? (they work
;       again); read again (YR2 00 00): YSAME Y, the card's bytes, not the
;       ones the failed write left in the BIOS's track buffer
;   O   O: (test_oodos_disk2): README.TXT opened (OOP 0n 00) and read (ORD
;       00 00); SWAP? (the test changes the disk); read again (ORD2 0A 00:
;       Media Change) and closed (OCL 0A 00); opened again (OOP2 FF 00: not
;       on the new disk)
;   T   O:'s tracks 0-34, sector 0 of each, by 50: TERR nn, the reads that
;       failed
;   K   O:, the disk kept (6c's review, F1): NEW.DAT made (MK) and a record
;       written (WR); PAUSE? (the test lets the motor stop); another record
;       (WR2) and the close (CL): all 00 00, the disk taken as the same
;   V   O:, a change under a write not yet on the disk (F3): NEW.DAT made
;       and a record written; SWAP? (the test changes the disk); then the
;       end, whose warm boot's write-back must not land on the new disk
;   C   O:, closed then held (the close's write-back): NEW.DAT made, a
;       record written, closed (CC 00 00); LOOK? (the test reads the image
;       with no warm boot since)
;   U   O: and C: (6c's second review): NEW.DAT on O: and CDATA.DAT on C:
;       made and a record written to each (MK, WR, CMK, CWR); SWAP? (the
;       test changes O:'s disk or takes it out); the end's warm boot
;   R   U, then 13 (RST 00 00) before the end
;   F   E with 64 records written to P: (16 buffers waiting)
;   G   F, BIG.DAT made first (OMK) and a record written to it after each
;       of P:'s, so P:'s waiting buffers and O:'s alternate in age
;   H   (H R, H D, H X: the error mode return, display, default) P:: PEND.DAT
;       made, a record written; WP? (the test write-protects P:'s disk); 55
;       reads of M:'s BIG.BIN; 22 of O:'s README.TXT, which exists: HMK, the
;       call's own error (File Exists, O:) after P:'s held Read Only; then
;       the SCB's error drive (ERRDRV nn)
;   S   76 (6d): refused, A FF, for M: (SM), A: (SA) and past P: (SQ); 1
;       for C:'s track 35 (ST), sector 16 (SS), op 2 (SO); the VTOC of C:'s
;       DOS 3.3 disk read (SR 00 00, SV 7A: its pairs a list), its volume
;       changed and written (SW), read again (SR2, SV2 the new one)
;   L   C:'s CP/M disk logged in (LF, 17 of README.TXT), its directory's
;       first sector read by 76 (LR), README made QEADME, written (LW);
;       17 of QEADME.TXT (LQ 0n 00: found, the drive's buffers were dropped)
;   I   C:'s VTOC read by 76 (IR); SWAP? (the test mounts another image on
;       unit 3 behind OODOS's back); with I S, B: and A: selected (14), with
;       I R, 37 of B:, either of which reads the units again; written back
;       (IW FF 00: its mount count moved since the program's first 76 on C:)
;   J   O:'s VTOC read by 76 (JR); WP? (the test write-protects the disk);
;       written (JW 02 00: write-protected)
;   Q   O:'s track 3 sector 0 (the directory's first) read through the BIOS
;       by 50, no BDOS select before (QRD 00), its first byte (QB nn: 00
;       README.TXT's user, E5 a blank disk's)
;   E   P:: PEND.DAT made, a record written (PMK; PWR 00, the writes'
;       results ORed); SWAP? (the test
;       changes P:'s disk or takes it out); O:: BIG.DAT made, 160 records
;       written (OFAIL nn: the writes that failed; each wants a buffer, and
;       P:'s waiting one is a victim), closed (OCL); PEND.DAT closed (PCL)
;   X   O:: README.TXT opened (XOP); SWAP? (the test changes the disk within
;       the second); 19 of it (XDEL 0A 00: nothing deleted), then opened on
;       the new disk (XOP2); SWAP2? (changed again); 22 of NEW.DAT (XMK 0A
;       00: nothing made)

        .setcpu "65C02"
        .include "oodos.inc"
        .include "system.inc"

        OODOS_HEADER
        .include "printzp.inc"
        .include "fszp.inc"

DRV_M   = 12
DRV_C   = 2                             ; C:, unit 3
DRV_O   = 14                            ; O:, the Disk II's drive 1
DRV_P   = 15                            ; P:, its drive 2
ROMBIT  = $80                           ; a window on flash (backplane.inc's NB_ROM)
WIN2    = $8000

        .zeropage
WP:     .res    2                       ; a byte through W2
PI:     .res    2                       ; the pattern's byte

; "KEY " and the n bytes at addr in hex, CR LF.
.macro BYTES key, addr, n
        SAY     key
        lda     #<(addr)
        sta     PTR
        lda     #>(addr)
        sta     PTR+1
        ldx     #n
        jsr     HEXN
        jsr     CRLF
.endmacro

; W2 on block b.
.macro BLK b
        lda     #b
        sta     NB_WIN2
.endmacro

; The MCB = base, length, ext.
.macro MCB base, len, ext
        lda     #<(base)
        sta     mcb
        lda     #>(base)
        sta     mcb+1
        lda     #<(len)
        sta     mcb+2
        lda     #>(len)
        sta     mcb+3
        lda     #ext
        sta     mcb+4
.endmacro

; TRY fn on the MCB as "KEY aa xx", then its bytes as "KEYM ...".
.macro MTRY key, fn
        TRY     .concat(key, " "), fn, mcb
        BYTES   .concat(key, "M "), mcb, 5
.endmacro

; 51 seg, 26 off.
.macro SEG seg, off
        CALLF   F_DMASEG, seg
        CALLF   F_DMAOFF, off
.endmacro

; R0-R2 of fcb = r.
.macro RREC r
        lda     #<(r)
        sta     fcb+33
        lda     #>(r)
        sta     fcb+34
        stz     fcb+35
.endmacro

; 74 of drive d with the path str (and the flags fl).
.macro MOUNT key, d, str, fl
        .local s
        .pushseg
        .rodata
s:      .byte   str, 0
        .popseg
        lda     #<s
        ldx     #>s
        ldy     #d
        jsr     mtpath
        .ifblank fl
        stz     mblk+1
        .else
        lda     #fl
        sta     mblk+1
        .endif
        TRY     key, O_MOUNT, mblk
.endmacro

        .code
start:  CALLF   F_DMAOFF, BUF
        lda     #$FF                    ; errors come back
        ldy     #F_ERRMODE
        jsr     BDOS
        lda     BP_DMA+2                ; the case
        cmp     #'D'
        bne     :+
        jmp     cased
:       cmp     #'W'
        bne     :+
        jmp     casew
:       cmp     #'M'
        bne     :+
        jmp     casem
:       cmp     #'P'
        bne     :+
        jmp     casep
:       cmp     #'N'
        bne     :+
        jmp     casen
:       cmp     #'B'
        bne     :+
        jmp     caseb
:       cmp     #'A'
        bne     :+
        jmp     casea
:       cmp     #'Y'
        bne     :+
        jmp     casey
:       cmp     #'O'
        bne     :+
        jmp     caseo
:       cmp     #'T'
        bne     :+
        jmp     caset
:       cmp     #'K'
        bne     :+
        jmp     casek
:       cmp     #'V'
        bne     :+
        jmp     casev
:       cmp     #'C'
        bne     :+
        jmp     casec
:       cmp     #'U'
        bne     :+
        jmp     caseu
:       cmp     #'R'
        bne     :+
        jmp     caser
:       cmp     #'X'
        bne     :+
        jmp     casex
:       cmp     #'E'
        bne     :+
        jmp     casee
:       cmp     #'Q'
        bne     :+
        jmp     caseq
:       cmp     #'F'
        bne     :+
        jmp     casef
:       cmp     #'G'
        bne     :+
        jmp     caseg
:       cmp     #'H'
        bne     :+
        jmp     caseh
:       cmp     #'S'
        bne     :+
        jmp     cases
:       cmp     #'L'
        bne     :+
        jmp     casel
:       cmp     #'J'
        bne     :+
        jmp     casej
:       cmp     #'I'
        bne     :+
        jmp     casei
:       SAY     "NO CASE"
        jmp     CRLF

done:   BLK     2
        SAY     "MEMTEST DONE"
        jmp     CRLF

; ---------------------------------------------------------------------------
; D: the DMA segment

cased:  lda     #DRV_M
        sta     TDRV
        CALLF   F_DMAOFF, $0280
        CALLF   F_DMAGET, get
        BYTES   "GET0 ", get, 4
        BLK     4                       ; $10000-$101FF the pattern, $10200-$103FF $E7
        jsr     patw
        lda     #$E7
        ldx     #2
        ldy     #2
        jsr     fillw
        BLK     2
        SEG     $1000, 0
        CALLF   F_DMAGET, get
        BYTES   "GET1 ", get, 4
        NAME    fcb, "D       DAT"
        TRY     "DMK ", F_MAKE, fcb
        CALLF   F_MULTISEC, 4
        TRY     "DW4 ", F_WRITE, fcb
        CALLF   F_MULTISEC, 1
        CALLF   F_DMASEG, $FFFF
        TRY     "DCL ", F_CLOSE, fcb
        NAME    fcb, "D       DAT"
        CALLF   F_OPEN, fcb
        CALLF   F_DMAOFF, BUF           ; read back to the CPU
        stz     PI
        stz     PI+1
        ldx     #4
@rd:    phx
        CALLF   F_READ, fcb
        ldy     #0
:       jsr     pat
        cmp     BUF,y
        bne     @rdbad
        iny
        bpl     :-
        plx
        dex
        bne     @rd
        clc
        bra     :+
@rdbad: plx
        sec
:       SAY     "DRD "
        jsr     YESNO
; records 1-2 to $14100
        BLK     5
        lda     #$E7
        ldx     #0
        ldy     #4
        jsr     fillw
        BLK     2
        SEG     $1401, $00F0
        CALLF   F_MULTISEC, 2
        RREC    1
        TRY     "DR2 ", F_READRAND, fcb
        CALLF   F_MULTISEC, 1
        BLK     5
        lda     #0                      ; $14000-$140FF E7, then the pattern from 128, then E7
        ldx     #1
        jsr     e7w
        bcs     @dr2
        lda     #128
        sta     PI
        stz     PI+1
        lda     #<(WIN2 + $100)
        sta     WP
        lda     #>(WIN2 + $100)
        sta     WP+1
        ldx     #1
        jsr     patcmp
        bcs     @dr2
        lda     #2
        ldx     #2
        jsr     e7w
@dr2:   php
        BLK     2
        plp
        SAY     "DR2CHK "
        jsr     YESNO
; record 0 by 20 to $1FF7F: MOVE's end, $FFFF, is no refusal
        SEG     $1FF7, $000F
        stz     fcb+32
        TRY     "DRF ", F_READ, fcb
        BYTES   "DRFCR ", fcb+32, 1
        BLK     7
        lda     #<(WIN2 + $3F7F)
        sta     WP
        lda     #>(WIN2 + $3F7F)
        sta     WP+1
        stz     PI
        stz     PI+1
        lda     #128
        jsr     patn
        php
        BLK     2
        plp
        SAY     "DRFCHK "
        jsr     YESNO
; record 3 across $1FFFF/$20000
        BLK     7
        lda     #$E7
        ldx     #$3F
        ldy     #1
        jsr     fillw
        BLK     8
        lda     #$E7
        ldx     #0
        ldy     #1
        jsr     fillw
        BLK     2
        SEG     $1FFC, 0
        RREC    3
        TRY     "DRX ", F_READRAND, fcb
        BLK     7                       ; $1FF00-$1FFBF E7, then record 3's first 64
        lda     #<(WIN2 + $3F00)
        sta     WP
        lda     #>(WIN2 + $3F00)
        sta     WP+1
        lda     #$C0
        jsr     e7n
        bcs     @drx
        lda     #<384
        sta     PI
        lda     #>384
        sta     PI+1
        lda     #64
        jsr     patn
        bcs     @drx
        BLK     8                       ; then its last 64 from $20000, then E7
        lda     #<WIN2
        sta     WP
        lda     #>WIN2
        sta     WP+1
        lda     #64
        jsr     patn
        bcs     @drx
        lda     #$C0
        jsr     e7n
@drx:   php
        BLK     2
        plp
        SAY     "DRXCHK "
        jsr     YESNO
        CALLF   F_DMASEG, $FFFF         ; record 3 again, buffered: to the CPU, then to $11000
        CALLF   F_DMAOFF, BUF
        RREC    3
        TRY     "DRC ", F_READRAND, fcb
        SEG     $1100, 0
        RREC    3
        TRY     "DRS ", F_READRAND, fcb
; 17 and 18 to $18000
        BLK     6
        lda     #$E7
        ldx     #0
        ldy     #1
        jsr     fillw
        BLK     2
        SEG     $1800, 0
        NAME    sfcb, "D       DAT"
        TRY     "D17 ", F_SFIRST, sfcb
        and     #3
        asl     a
        asl     a
        asl     a
        asl     a
        asl     a
        sta     WP
        lda     #>WIN2
        sta     WP+1
        BLK     6
        ldy     #11
:       lda     (WP),y
        and     #$7F
        cmp     sfcb,y
        bne     :+
        dey
        bne     :-
        lda     (WP)                    ; user 0
        bne     :+
        clc
        bra     :++
:       sec
:       php
        BLK     2
        plp
        SAY     "D17CHK "
        jsr     YESNO
        TRY     "D18 ", F_SNEXT, 0
; refused
        BLK     23
        lda     #$E7
        ldx     #$3F
        ldy     #1
        jsr     fillw
        BLK     2
        RREC    0
        SEG     $5FF0, $00F0
        TRY     "DRST ", F_READRAND, fcb
        BLK     23
        lda     #<(WIN2 + $3F00)
        sta     WP
        lda     #>(WIN2 + $3F00)
        sta     WP+1
        lda     #0
        jsr     e7n
        php
        BLK     2
        plp
        SAY     "DRSTCHK "
        jsr     YESNO
        SEG     $6000, 0
        TRY     "DRB6 ", F_READRAND, fcb
        SEG     $C000, 0
        TRY     "DRM ", F_READRAND, fcb
        SEG     $F000, 0
        TRY     "DRBD ", F_READRAND, fcb
        SEG     $E800, 0                ; the media block (58: interface 19)
        TRY     "DRMED ", F_READRAND, fcb
        SEG     $EC00, 0                ; the CCP's (59)
        TRY     "DRCCP ", F_READRAND, fcb
        SEG     $E7F8, 0                ; block 57's last record: the program's
        TRY     "DR57 ", F_READRAND, fcb
        SEG     $FFF0, $0100
        TRY     "DRPAST ", F_READRAND, fcb
        SEG     $1000, $FFC0
        TRY     "DRWRAP ", F_READRAND, fcb
        SEG     $5F80, 0
        CALLF   F_MULTISEC, 16
        TRY     "DRM16 ", F_READRAND, fcb
        CALLF   F_MULTISEC, 17
        TRY     "DRM17 ", F_READRAND, fcb
        lda     #$4A                    ; 49: a count of 255, three blocks' span
        sta     get
        lda     #$FF
        sta     get+1
        sta     get+2
        CALLF   S_SCB, get
        SEG     $2BF8, 0                ; blocks 10-12
        TRY     "DR255 ", F_READRAND, fcb
        SEG     $5BF8, 0                ; blocks 22-24
        TRY     "DR255X ", F_READRAND, fcb
        CALLF   F_MULTISEC, 1
        SEG     $C000, 0
        BYTES   "DWMCR0 ", fcb+32, 1
        TRY     "DWM ", F_WRITE, fcb
        BYTES   "DWMCR ", fcb+32, 1
        NAME    sfcb, "D       DAT"
        TRY     "D17M ", F_SFIRST, sfcb
        SEG     $1000, BUF              ; 46: the CPU's buffer
        ldx     #2
        lda     #$E7
:       sta     BUF,x
        dex
        bpl     :-
        TRY     "DFREE ", DRV_SPACE, DRV_M
        lda     BUF
        and     BUF+1
        and     BUF+2
        cmp     #$E7
        clc
        bne     :+
        sec
:       SAY     "DFREECPU "
        jsr     YESNO
        CALLF   F_DMASEG, $FFFF
        CALLF   F_DMAOFF, BUF
        CALLF   F_CLOSE, fcb
        CALLF   F_DMASEG, $1234
        CALLF   DRV_ALLRESET, 0
        CALLF   F_DMAGET, get
        BYTES   "GET13 ", get, 4
        jmp     done                    ; the segment left set: W sees WARM reset it

; ---------------------------------------------------------------------------
; W: what the warm boot left

casew:  CALLF   F_DMAOFF, $0280
        CALLF   F_DMAGET, get
        BYTES   "WGET ", get, 4
        MCB     0, $FFFF, 0
        MTRY    "WMAX", MC_MAX
        jmp     done

; ---------------------------------------------------------------------------
; M: CP/M-86's memory functions

casem:  MCB     0, $5000, 0
        MTRY    "MAX", MC_MAX
        MCB     0, $0400, 0             ; 53 allocated all 20
        MTRY    "MXA", MC_ALLOC
        MCB     $1000, 0, 0             ; and 57 frees it
        MTRY    "MXF", MC_FREE
        MCB     0, 1, 0
        MTRY    "MAX1", MC_MAX
        MCB     0, $0400, 0             ; 55 doesn't get 53's block
        MTRY    "M1A", MC_ALLOC
        MCB     $1000, 0, 0
        MTRY    "M1F", MC_FREE
        MCB     $1400, 0, 0
        MTRY    "M1AF", MC_FREE
        MCB     $1234, 0, 7
        MTRY    "MAX0", MC_MAX
        MCB     0, $0800, 0
        MTRY    "AL1", MC_ALLOC
        MCB     0, $0401, 0
        MTRY    "AL2", MC_ALLOC
        MCB     $2000, $0400, 0
        MTRY    "AB1", MC_ABSALLOC
        MCB     $1C00, $0400, 0
        MTRY    "AB2", MC_ABSALLOC
        MCB     $1100, $0400, 0
        MTRY    "AB3", MC_ABSALLOC
        MCB     $0C00, $0400, 0
        MTRY    "AB4", MC_ABSALLOC
        MCB     $6000, $0400, 0
        MTRY    "AB5", MC_ABSALLOC
        MCB     $1C00, $0C00, 0         ; 7, then 8 taken by AB1
        MTRY    "AB6", MC_ABSALLOC
        MCB     $2400, 0, 0
        MTRY    "AB7", MC_ABSALLOC
        MCB     $1000, $0400, 0
        MTRY    "AM1", MC_ABSMAX
        MCB     $2400, $FFFF, 0
        MTRY    "AM2", MC_ABSMAX
        MCB     $2400, 0, 0
        MTRY    "AM2F", MC_FREE
        MCB     $2400, $0801, 0
        MTRY    "AM3", MC_ABSMAX
        MCB     $2400, 0, 0
        MTRY    "AM3F", MC_FREE
        MCB     $1C00, $FFFF, 0
        MTRY    "AM4", MC_ABSMAX
        MCB     0, $FFFF, 0
        MTRY    "MAX2", MC_MAX
        MCB     $2400, 0, 0
        MTRY    "MAX2F", MC_FREE
        MCB     $1C00, 0, 0             ; AL2's second block, a length of 0
        MTRY    "FR1", MC_FREE
        MCB     $1800, 0, 0
        MTRY    "FR2", MC_FREE
        MCB     $1800, 0, 0
        MTRY    "FR3", MC_FREE
        MCB     $1800, $0C00, 0         ; 6 and 7 free, 8 taken by AB1: no shrinking
        MTRY    "AB8", MC_ABSALLOC
        MCB     0, $5000, 0
        MTRY    "AL3", MC_ALLOC
        MCB     0, $FFFF, 0
        MTRY    "MAX3", MC_MAX
        MCB     0, 0, $FF
        MTRY    "FRALL", MC_FREE
        MCB     0, $FFFF, 0
        MTRY    "MAX4", MC_MAX
        MCB     $1000, 0, 0
        MTRY    "MAX4F", MC_FREE
        MCB     0, $5000, 0
        MTRY    "AL4", MC_ALLOC
        MCB     0, $0001, 0
        MTRY    "AL5", MC_ALLOC
        TRY     "ALLFREE ", MC_ALLFREE, 0
        MCB     0, $FFFF, 0
        MTRY    "MAX5", MC_MAX
        TRY     "MHOLE ", MC_MAX, $C000
        MCB     $1000, 0, 0
        MTRY    "MAX5F", MC_FREE
        MCB     0, $0C00, 0             ; 57 of a tail: blocks 4-6
        MTRY    "TA", MC_ALLOC
        MCB     $1400, $0400, 0         ; 5 only: short of the end
        MTRY    "TS", MC_FREE
        MCB     $1400, $0801, 0         ; 5 and 6, rounded past the end: freed
        MTRY    "TB", MC_FREE
        MCB     0, $0800, 0             ; 4 kept: 5 and 6 the lowest two free
        MTRY    "TC", MC_ALLOC
        MCB     $1000, 0, 0             ; the head alone
        MTRY    "TD", MC_FREE
        MCB     $1400, 0, 0
        MTRY    "TE", MC_FREE
        MCB     0, $0C00, 0             ; a tail exactly to the end: blocks 4-6
        MTRY    "TX", MC_ALLOC
        MCB     $1400, $0800, 0         ; 5 and 6, just reaching the end: freed
        MTRY    "TXE", MC_FREE
        MCB     0, $0800, 0             ; 4 kept: 5 and 6 the lowest two free
        MTRY    "TXC", MC_ALLOC
        MCB     $1000, 0, 0
        MTRY    "TXH", MC_FREE
        MCB     $1400, 0, 0
        MTRY    "TXT", MC_FREE
        MCB     0, $0400, 0             ; one left for the warm boot to free
        MTRY    "AL6", MC_ALLOC
        jmp     done

; ---------------------------------------------------------------------------
; P: 73

.macro PHYS key, addr
        lda     #<(addr)
        sta     get
        lda     #>(addr)
        sta     get+1
        stz     get+2
        stz     get+3
        TRY     .concat(key, " "), O_PHYSADDR, get
        BYTES   .concat(key, "M "), get, 4
.endmacro

casep:  PHYS    "P0300", $0300
        PHYS    "P4123", $4123
        PHYS    "P8FFF", $8FFF
        PHYS    "PC900", $C900
        PHYS    "PHOLE", $C000
        PHYS    "PC7FF", $C7FF
        lda     #37                     ; W1, not W2: the BDOS's JMP is at $BFFD
        sta     NB_WIN1
        PHYS    "P37", $4010
        lda     #ROMBIT | 31
        sta     NB_WIN1
        PHYS    "PFL", $4000
        lda     #NB_RO | 1
        sta     NB_WIN1
        PHYS    "PRO", $4000
        lda     #1
        sta     NB_WIN1
        TRY     "PBLK ", O_PHYSADDR, $C001
        jmp     done

; ---------------------------------------------------------------------------
; B: XMOVE's physical bank

caseb:  ldx     #127
:       txa
        sta     BUF,x
        dex
        bpl     :-
        lda     #1                      ; XMOVE: from bank 1, the program's, to $1xxxx
        ldx     #$81
        jsr     xmove
        lda     #<BUF
        sta     bpb+4
        lda     #>BUF
        sta     bpb+5
        lda     #$00
        sta     bpb+6
        lda     #$20
        sta     bpb+7
        jsr     move
        SAY     "BTO "
        lda     RA
        ldx     RX
        jsr     RES
        ldx     #127
:       stz     BUF,x
        dex
        bpl     :-
        lda     #$81
        ldx     #1
        jsr     xmove
        stz     bpb+4
        lda     #$20
        sta     bpb+5
        lda     #<BUF
        sta     bpb+6
        lda     #>BUF
        sta     bpb+7
        jsr     move
        SAY     "BFROM "
        lda     RA
        ldx     RX
        jsr     RES
        BYTES   "BEND ", bend, 2
        ldx     #127
:       txa
        cmp     BUF,x
        bne     :+
        dex
        bpl     :-
        clc
        bra     :++
:       sec
:       SAY     "BCHK "
        jsr     YESNO
        jmp     done

        .rodata
bend:   .word   BUF + 128               ; BFROM's A/X: the end of the move to BUF
        .code

; Function 50's XMOVE, A the source bank, X the destination.
xmove:  sta     bpb+1
        stx     bpb+2
        lda     #29
        sta     bpb
        CALLF   S_BIOS, bpb
        rts
; Function 50's MOVE of 128 bytes, bpb+4 the source, +6 the destination; RA, RX its A/X.
move:   lda     #25
        sta     bpb
        lda     #128
        sta     bpb+1
        stz     bpb+2
        CALLF   S_BIOS, bpb
        sta     RA
        stx     RX
        rts

; ---------------------------------------------------------------------------
; N: 74

casen:  MOUNT   "NA ", 0, "/OODOS/B.IMG"
        MOUNT   "NM ", DRV_M, "/OODOS/B.IMG"
        MOUNT   "NH ", 7, "/OODOS/B.IMG"
        MOUNT   "NP1 ", DRV_C, "OODOS/B.IMG"
        MOUNT   "NP2 ", DRV_C, "/OODOS//B.IMG"
        MOUNT   "NP3 ", DRV_C, "/OODOS/./B.IMG"
        MOUNT   "NP4 ", DRV_C, "/OODOS/../OODOS/B.IMG"
        MOUNT   "NP5 ", DRV_C, "/OODOS/B.IMG/"
        MOUNT   "NP6 ", DRV_C, "/"
        MOUNT   "NP7 ", DRV_C, "/OODOS/B IMG"
        MOUNT   "NP8 ", DRV_C, "/OODOS/B#.IMG"
        MOUNT   "NP9 ", DRV_C, {"/OODOS/B", 9, ".IMG"}
        lda     #<510                   ; "/" and 509 more: 510 bytes
        ldx     #>510
        jsr     longpath
        TRY     "NLONG ", O_MOUNT, mblk
        lda     #<509
        ldx     #>509
        jsr     longpath
        TRY     "NLEN ", O_MOUNT, mblk
        MOUNT   "NNF ", DRV_C, "/OODOS/NONE.IMG"
        MOUNT   "NDIR ", DRV_C, "/OODOS"
        MOUNT   "NSZ ", DRV_C, "/BOOT.BIN"
        TRY     "NSZSEL ", DRV_SET, DRV_C
        MOUNT   "NSAME ", DRV_C, "/OODOS/A.IMG"
        TRY     "NSAMESEL ", DRV_SET, DRV_C
        MOUNT   "NC ", DRV_C, "/oodos/b.img"
        TRY     "NCSEL ", DRV_SET, DRV_C
        lda     #DRV_C
        sta     TDRV
        NAME    sfcb, "???????????"
        TRY     "NC17 ", F_SFIRST, sfcb
        NAME    fcb, "X       DAT"
        CALLF   F_MAKE, fcb
        CALLF   F_WRITE, fcb
        TRY     "NCW ", F_CLOSE, fcb
        KEYWAIT "SECT?"
        MOUNT   "NC2 ", DRV_C, "/OODOS/B.IMG"
        NAME    sfcb, "Y       DAT"
        TRY     "NCY ", F_SFIRST, sfcb
        MOUNT   "NUC ", DRV_C, ""
        TRY     "NUCSEL ", DRV_SET, DRV_C
        MOUNT   "NUC2 ", DRV_C, ""
        MOUNT   "NFL ", DRV_C, "/OODOS/B.IMG", 3
        MOUNT   "NRO ", DRV_C, "/OODOS/B.IMG", 1
        NAME    fcb, "Z       DAT"
        TRY     "NROMK ", F_MAKE, fcb
        MOUNT   "NC3 ", DRV_C, "/OODOS/B.IMG"
        NAME    fcb, "X       DAT"
        CALLF   F_OPEN, fcb
        ldx     #127                    ; record 0 again: $C3s
        lda     #$C3
:       sta     BUF,x
        dex
        bpl     :-
        TRY     "NWW ", F_WRITE, fcb
        KEYWAIT "FAULT?"
        MOUNT   "NWB ", DRV_C, ""
        TRY     "NWBSEL ", DRV_SET, DRV_C
        KEYWAIT "MEND?"
        MOUNT   "NWB2 ", DRV_C, ""
        MOUNT   "NC4 ", DRV_C, "/OODOS/B.IMG"
        NAME    fcb, "X       DAT"
        CALLF   F_OPEN, fcb
        CALLF   F_READ, fcb
        ldx     #127
:       lda     BUF,x
        cmp     #$C3
        bne     :+
        dex
        bpl     :-
        clc
        bra     :++
:       sec
:       SAY     "NWBCHK "
        jsr     YESNO
        CALLF   DRV_SET, 0
        KEYWAIT "RSCN?"                 ; the test takes the card out at the rescan
        MOUNT   "NRS ", DRV_C, "/OODOS/B.IMG"
        KEYWAIT "RMEND?"                ; and puts it back, A.IMG on unit 1
        jmp     done

; mblk: the drive Y, the path at A/X (to its NUL) from +2.
; Y: through the BIOS (50), C:'s track 3 sector 0 read, then written with
; $A5s while the card's writes fail, then read again once they work.
casey:  lda     #DRV_C
        sta     ydrv
        lda     #3
        sta     ytrk
        jsr     yplace
        lda     #BIOS::READ
        jsr     ybios
        sta     yra
        SAY     "YR1 "
        lda     yra
        jsr     yres
        ldx     #0                      ; kept, and the buffer all $A5
:       lda     ybuf,x
        sta     ysave,x
        lda     ybuf+256,x
        sta     ysave+256,x
        lda     #$A5
        sta     ybuf,x
        sta     ybuf+256,x
        inx
        bne     :-
        KEYWAIT "FAULT?"
        jsr     yplace
        stz     bpb+1                   ; WRITE: a normal write
        lda     #BIOS::WRITE
        jsr     ybios
        sta     yra
        SAY     "YW "
        lda     yra
        jsr     yres
        KEYWAIT "FIXED?"
        jsr     yplace
        lda     #BIOS::READ
        jsr     ybios
        sta     yra
        SAY     "YR2 "
        lda     yra
        jsr     yres
        ldx     #0
:       lda     ybuf,x
        cmp     ysave,x
        bne     ydiff
        lda     ybuf+256,x
        cmp     ysave+256,x
        bne     ydiff
        inx
        bne     :-
        SAY     "YSAME Y"
        bra     yend
ydiff:  SAY     "YSAME N"
yend:   jsr     CRLF
        jmp     done

; SELDSK ydrv (selected before), SETTRK ytrk, SETSEC 0, SETDMA ybuf, SETBNK 1.
yplace: lda     ydrv
        sta     bpb+1
        lda     #1
        sta     bpb+2
        lda     #BIOS::SELDSK
        jsr     ybios
        lda     ytrk
        sta     bpb+1
        stz     bpb+2
        lda     #BIOS::SETTRK
        jsr     ybios
        stz     bpb+1
        lda     #BIOS::SETSEC
        jsr     ybios
        lda     #<ybuf
        sta     bpb+1
        lda     #>ybuf
        sta     bpb+2
        lda     #BIOS::SETDMA
        jsr     ybios
        lda     #1
        sta     bpb+1
        lda     #BIOS::SETBNK
        ; fall through
; Function 50's BIOS function A, bpb+1 and +2 as they are.
ybios:  sta     bpb
        CALLF   S_BIOS, bpb
        rts
; A as "aa", CR LF.
yres:   ldx     #0
        jmp     RES

; O: a file of O: open while the test changes the disk (6c).
caseo:  lda     #DRV_O
        sta     TDRV
        NAME    fcb, "README  TXT"
        TRY     "OOP ", F_OPEN, fcb
        TRY     "ORD ", F_READ, fcb
        KEYWAIT "SWAP?"
        TRY     "ORD2 ", F_READ, fcb
        TRY     "OCL ", F_CLOSE, fcb
        NAME    fcb, "README  TXT"
        TRY     "OOP2 ", F_OPEN, fcb
        lda     #$FF
        sta     TDRV
        jmp     done

; K, V, C: NEW.DAT on O:, made and a record of $5As written (6c's review).
newdat: lda     #DRV_O
        sta     TDRV
        NAME    fcb, "NEW     DAT"
        TRY     "MK ", F_MAKE, fcb
        ldx     #0
        lda     #$5A
:       sta     BUF,x
        inx
        cpx     #128
        bne     :-
        TRY     "WR ", F_WRITE, fcb
        lda     #$FF
        sta     TDRV
        rts
casek:  jsr     newdat
        KEYWAIT "PAUSE?"
        TRY     "WR2 ", F_WRITE, fcb
        TRY     "CL ", F_CLOSE, fcb
        jmp     done
casev:  jsr     newdat
        KEYWAIT "SWAP?"
        jmp     done
casec:  jsr     newdat
        TRY     "CC ", F_CLOSE, fcb
        KEYWAIT "LOOK?"
        jmp     done

; U, R: O:'s record and then C:'s waiting together (6c's second review).
twodat: jsr     newdat
        lda     #DRV_C
        sta     TDRV
        NAME    fcbc, "CDATA   DAT"
        TRY     "CMK ", F_MAKE, fcbc
        ldx     #0
        lda     #$C3
:       sta     BUF,x
        inx
        cpx     #128
        bne     :-
        TRY     "CWR ", F_WRITE, fcbc
        lda     #$FF
        sta     TDRV
        KEYWAIT "SWAP?"
        rts
caseu:  jsr     twodat
        jmp     done
caser:  jsr     twodat
        TRY     "RST ", DRV_ALLRESET, 0
        jmp     done

; Q: O:'s first directory sector through the BIOS by 50.
caseq:  lda     #DRV_O
        sta     ydrv
        lda     #3
        sta     ytrk
        jsr     yplace
        lda     #BIOS::READ
        jsr     ybios
        pha
        SAY     "QRD "
        pla
        jsr     yres
        BYTES   "QB ", ybuf, 1
        jmp     done

; E, F: P:'s records waiting (1, 64), then O:'s writes evicting them.
casee:  lda     #1
        bra     :+
casef:  lda     #64
:       stz     ymix
        bra     eprec
caseg:  lda     #DRV_O                  ; G: O:'s file made first, a record
        sta     TDRV                    ; to it after each of P:'s
        NAME    fcb, "BIG     DAT"
        TRY     "OMK ", F_MAKE, fcb
        lda     #1
        sta     ymix
        lda     #64
eprec:  sta     yra                     ; P:'s records
        lda     #DRV_P
        sta     TDRV
        NAME    fcbc, "PEND    DAT"
        TRY     "PMK ", F_MAKE, fcbc
        ldx     #0
        lda     #$5A
:       sta     BUF,x
        inx
        cpx     #128
        bne     :-
        stz     yerr
:       CALLF   F_WRITE, fcbc
        ora     yerr
        sta     yerr
        lda     ymix
        beq     :+
        CALLF   F_WRITE, fcb
        ora     yerr
        sta     yerr
:       dec     yra
        bne     :--
        BYTES   "PWR ", yerr, 1
        KEYWAIT "SWAP?"
        lda     ymix
        bne     :+
        lda     #DRV_O
        sta     TDRV
        NAME    fcb, "BIG     DAT"
        TRY     "OMK ", F_MAKE, fcb
:       stz     ytrk                    ; the records
        stz     yerr                    ; the writes that failed
:       CALLF   F_WRITE, fcb
        cmp     #0
        beq     :+
        inc     yerr
:       inc     ytrk
        lda     ytrk
        cmp     #160
        bne     :--
        BYTES   "OFAIL ", yerr, 1
        TRY     "OCL ", F_CLOSE, fcb
        TRY     "PCL ", F_CLOSE, fcbc
        lda     #$FF
        sta     TDRV
        jmp     done

; H: a held Read Only (P:'s) and the call's own error (File Exists, O:'s).
caseh:  lda     BP_DMA+4                ; the error mode: R return, D display, else the default
        ldx     #$FF
        cmp     #'R'
        beq     :+
        ldx     #$FE
        cmp     #'D'
        beq     :+
        ldx     #0
:       txa
        ldy     #F_ERRMODE
        jsr     BDOS
        lda     #DRV_P
        sta     TDRV
        NAME    fcbc, "PEND    DAT"
        TRY     "PMK ", F_MAKE, fcbc
        TRY     "PWR ", F_WRITE, fcbc
        KEYWAIT "WP?"
        lda     #DRV_M
        sta     TDRV
        NAME    sfcb, "BIG     BIN"
        TRY     "MOP ", F_OPEN, sfcb
        lda     #55                     ; reads enough that O:'s login evicts P:'s buffer
        sta     yra
:       CALLF   F_READ, sfcb
        dec     yra
        bne     :-
        lda     #DRV_O
        sta     TDRV
        NAME    fcb, "README  TXT"
        TRY     "HMK ", F_MAKE, fcb     ; it exists: File Exists, O:'s
        lda     #$FF
        sta     TDRV
        SAY     "ERRDRV "
        CALLF   S_SCB, hpb
        jsr     HEX2
        jsr     CRLF
        jmp     done

        .pushseg
        .rodata
hpb:    .byte   $51, 0                  ; 49: the SCB's error drive
        .popseg

; S, L, J: function 76 (6d).
.macro SECT key, d, t, s, op
        lda     #d
        sta     sblk
        lda     #t
        sta     sblk + 1
        lda     #s
        sta     sblk + 2
        lda     #op
        sta     sblk + 3
        lda     #<ybuf
        sta     sblk + 4
        lda     #>ybuf
        sta     sblk + 5
        TRY     key, O_SECTOR, sblk
.endmacro
cases:  SECT    "SM ", DRV_M, 17, 0, 0          ; M:: not an Apple disk
        SECT    "SA ", 0, 17, 0, 0              ; A: neither
        SECT    "SQ ", 16, 17, 0, 0             ; past P:
        SECT    "ST ", DRV_C, 35, 0, 0          ; past the disk
        SECT    "SS ", DRV_C, 17, 16, 0
        SECT    "SO ", DRV_C, 17, 0, 2          ; neither read nor write
        SECT    "SR ", DRV_C, 17, 0, 0          ; the VTOC: read
        BYTES   "SV ", ybuf + $27, 1            ; its pairs a list: 7A
        lda     ybuf + 6                        ; the volume, changed and written
        eor     #$FF
        sta     ybuf + 6
        SECT    "SW ", DRV_C, 17, 0, 1
        SECT    "SR2 ", DRV_C, 17, 0, 0
        BYTES   "SV2 ", ybuf + 6, 1
        jmp     done
; L: a CP/M disk on C: logged in (17 of README.TXT), its directory's first
; sector changed by 76 (README to QEADME), then 17 of QEADME.TXT: found
; only if 76 dropped the drive's buffers, so the BDOS read the disk again.
casel:  lda     #DRV_C
        sta     TDRV
        NAME    fcb, "README  TXT"
        TRY     "LF ", F_SFIRST, fcb
        SECT    "LR ", DRV_C, 3, 0, 0
        ldx     #0
lscan:  lda     ybuf + 1,x                      ; README's entry: 'R' to 'Q'
        cmp     #'R'
        bne     lnext
        lda     ybuf + 2,x
        cmp     #'E'
        bne     lnext
        lda     #'Q'
        sta     ybuf + 1,x
        bra     lfound
lnext:  txa
        clc
        adc     #32
        tax
        bne     lscan
lfound: SECT    "LW ", DRV_C, 3, 0, 1
        NAME    fcb, "QEADME  TXT"
        TRY     "LQ ", F_SFIRST, fcb
        lda     #$FF
        sta     TDRV
        jmp     done
; I: C:'s unit swapped behind OODOS's back between 76's read and write.
casei:  SECT    "IR ", DRV_C, 17, 0, 0
        KEYWAIT "SWAP?"
        lda     BP_DMA+4                ; I S: B: then A: selected first; I R: 37 on B:
        cmp     #'S'                    ; (each reads the units again: 6d's third review)
        bne     :+
        lda     #1
        ldy     #DRV_SET
        jsr     BDOS
        lda     #0
        ldy     #DRV_SET
        jsr     BDOS
:       lda     BP_DMA+4
        cmp     #'R'
        bne     :+
        lda     #2
        ldx     #0
        ldy     #DRV_RESET
        jsr     BDOS
:       SECT    "IW ", DRV_C, 17, 0, 1
        jmp     done
; J: O:'s disk write-protected (the test does it at its WP?): 76's answer.
casej:  SECT    "JR ", DRV_O, 17, 0, 0
        KEYWAIT "WP?"
        SECT    "JW ", DRV_O, 17, 0, 1
        jmp     done

; X: O:'s directory written by 19 and 22 after a change within the second.
casex:  lda     #DRV_O
        sta     TDRV
        NAME    fcb, "README  TXT"
        TRY     "XOP ", F_OPEN, fcb
        KEYWAIT "SWAP?"
        NAME    fcb, "README  TXT"
        TRY     "XDEL ", F_DELETE, fcb
        TRY     "XOP2 ", F_OPEN, fcb
        KEYWAIT "SWAP2?"
        NAME    fcb, "NEW     DAT"
        TRY     "XMK ", F_MAKE, fcb
        lda     #$FF
        sta     TDRV
        jmp     done

; T: O:'s tracks 0-34, sector 0 of each, read through the BIOS by 50.
caset:  lda     #DRV_O
        sta     ydrv
        stz     ytrk
        stz     yerr
:       jsr     yplace
        lda     #BIOS::READ
        jsr     ybios
        cmp     #0
        beq     :+
        inc     yerr
:       inc     ytrk
        lda     ytrk
        cmp     #35
        bne     :--
        BYTES   "TERR ", yerr, 1
        jmp     done

; A: 74 of C: with the tail's path, from its fourth byte to its end.
casea:  lda     #DRV_C
        sta     mblk
        stz     mblk+1
        ldx     #0
        ldy     #4
:       cpy     BP_DMA
        beq     :+
        bcs     :++
:       lda     BP_DMA,y
        sta     mblk+2,x
        inx
        iny
        bra     :--
:       stz     mblk+2,x
        TRY     "NAP ", O_MOUNT, mblk
        jmp     done

mtpath: sty     mblk
        sta     PTR
        stx     PTR+1
        ldy     #0
:       lda     (PTR),y
        sta     mblk+2,y
        beq     :+
        iny
        bra     :-
:       rts

; mblk: C:, "/" and A/X - 1 'A's, its NUL.
longpath:
        sta     WP
        stx     WP+1
        lda     #DRV_C
        sta     mblk
        stz     mblk+1
        lda     #<(mblk+2)
        sta     PTR
        lda     #>(mblk+2)
        sta     PTR+1
        lda     #'/'
@byte:  sta     (PTR)
        inc     PTR
        bne     :+
        inc     PTR+1
:       lda     WP
        bne     :+
        dec     WP+1
:       dec     WP
        lda     WP
        ora     WP+1
        beq     @end
        lda     #'A'
        bra     @byte
@end:   lda     #0
        sta     (PTR)
        rts

; ---------------------------------------------------------------------------
; Through W2

; The pattern's byte PI (then PI + 1): (PI + PI / 128 x $11) ^ $A5. Keeps X, Y.
pat:    lda     PI+1
        asl     a
        sta     HEXB                    ; PI / 128: PI+1 x 2 + bit 7
        lda     PI
        asl     a
        lda     HEXB
        adc     #0
        sta     HEXB
        asl     a
        asl     a
        asl     a
        asl     a
        adc     HEXB                    ; x $11
        clc
        adc     PI
        eor     #$A5
        inc     PI
        bne     :+
        inc     PI+1
:       rts

; W2's first 512 bytes the pattern from 0.
patw:   stz     PI
        stz     PI+1
        lda     #<WIN2
        sta     WP
        lda     #>WIN2
        sta     WP+1
        ldx     #2
@page:  ldy     #0
:       jsr     pat
        sta     (WP),y
        iny
        bne     :-
        inc     WP+1
        dex
        bne     @page
        rts

; Carry set if the X pages at WP aren't the pattern from PI.
patcmp: ldy     #0
:       jsr     pat
        cmp     (WP),y
        bne     @bad
        iny
        bne     :-
        inc     WP+1
        dex
        bne     patcmp
        clc
        rts
@bad:   sec
        rts

; Carry set if the A bytes at WP (0: 256) aren't the pattern from PI; WP on past them.
patn:   sta     HEXC
        ldy     #0
:       jsr     pat
        cmp     (WP),y
        bne     @bad
        iny
        cpy     HEXC
        bne     :-
        tya
        clc
        adc     WP
        sta     WP
        bcc     :+
        inc     WP+1
:       clc
        rts
@bad:   sec
        rts

; Carry set if the A bytes at WP (0: 256) aren't all $E7; WP on past them.
e7n:    sta     HEXC
        ldy     #0
:       lda     (WP),y
        cmp     #$E7
        bne     @bad
        iny
        cpy     HEXC
        bne     :-
        tya
        clc
        adc     WP
        sta     WP
        bcc     :+
        inc     WP+1
:       clc
        rts
@bad:   sec
        rts

; Carry set if the X pages from W2's page A aren't all $E7.
e7w:    clc
        adc     #>WIN2
        sta     WP+1
        stz     WP
@page:  lda     #0
        phx
        jsr     e7n
        plx
        bcs     @bad
        dex
        bne     @page
        clc
@bad:   rts

; Y pages from W2's page X all A.
fillw:  sta     HEXC
        txa
        clc
        adc     #>WIN2
        sta     WP+1
        stz     WP
        lda     HEXC
@page:  phy
        ldy     #0
:       sta     (WP),y
        iny
        bne     :-
        ply
        inc     WP+1
        dey
        bne     @page
        rts

        .include "print.inc"
        .include "fs.inc"

        .bss
fcb:    .res    36
fcbc:   .res    36
sfcb:   .res    36
get:    .res    4
mcb:    .res    5
bpb:    .res    8
mblk:   .res    2 + 512
ybuf:   .res    512
ysave:  .res    512
yra:    .res    1
ydrv:   .res    1
ytrk:   .res    1
yerr:   .res    1
ymix:   .res    1
sblk:   .res    6                       ; 76's block

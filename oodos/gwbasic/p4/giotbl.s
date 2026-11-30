; Derived from Microsoft GW-BASIC (1983).
; Copyright (c) Microsoft Corporation. MIT licence, see LICENSE.
;
; GIOTBL.ASM's device tables, translated, in block P4 (hw/oodos.md, "The
; plan, phase 7": 7c, the devices as files):
;
;   DEVTBL    the devices' names, each followed by its number (bit 7 set:
;             $FF KYBD, -2 SCRN, ... -8 COM2), a 0 at the end (PARDEV's
;             DEVSRC, p4/gio86.s)
;   DVPTR     each device's functions by its number (CDEVID's place): the
;             disk's first. OO-1: an entry is the device's own jump, which
;             indexes its table (DSKDSP, KYBDSP, ...) by GFCODE, as the 8086's
;             TBLDSP indexes it; 0 is Device unavailable (TBLDSP)
;   DVINI     each device's initialisation (GIOINI's DOALDV, p4/gio86.s)
;
; The table is OEM.H's: KYBD, SCRN and CONS, then NMLPT (3) printers, no
; cassette (GWCASS 0), NMCOMT (2) ports. OO-1: LPT1 is LST: (function 5) and
; COM1 and COM2 the serial card's two ports (7g's G1, function 85); LPT2
; and LPT3 have no driver, so their entries are 0: Device unavailable at
; OPEN. Their names stay in the
; table, so the name is known and the answer is the source's for a device
; with no driver. GIOTRM's termination table (_DVTRM) isn't kept: every end
; is a RET on the OO-1 (ledger.txt).

.include "gwbasic.inc"

.export DEVTBL, DVPTR, DVINI
.import GFCODE, DSKDSP, KYBDSP, SCNDSP, CONDSP, LPTDSP, COMDSP
.import KYBINI, SCNINI, LPTINI, COMINI, COMIN2, GCMDCB

.rodata

; _DVTBL: each name, then its number, $_KYBD ($FF) down.
DEVTBL:         .byte   "KYBD", DEVKYB
                .byte   "SCRN", DEVSCN
                .byte   "CONS", DEVCON
                .byte   "LPT1", DEVLP1
                .byte   "LPT2", DEVLP1 - 1
                .byte   "LPT3", DEVLP1 - 2
                .byte   "COM1", DEVCM1
                .byte   "COM2", DEVCM1 - 1
                .byte   0              ; 0 ends the table
.assert DEVCM1 - 1 = $100 - NDEV, error, "DEVTBL: NDEV devices"

; _DVPTR: the disk's, then one for each device, in DEVTBL's order.
DVPTR:          .word   DSKJ           ; the disk
                .word   KYBJ           ; KYBD
                .word   SCNJ           ; SCRN
                .word   CONJ           ; CONS
                .word   LPTJ           ; LPT1
                .word   0, 0           ; LPT2, LPT3 (OO-1: no driver)
                .word   COMJ           ; COM1
                .word   COM2J          ; COM2 (OO-1: since 7g's G1c)

; _DVINI: each device's initialisation, KYBD first (DOALDV calls them from
; the last). OO-1: LPT2's and LPT3's are RETs, as they have no DCB.
DVINI:          .word   KYBINI, SCNINI, DVRET
                .word   LPTINI, DVRET, DVRET
                .word   COMINI, COMIN2

.code

; The jumps DVPTR names: the function GFCODE of the device's table (the
; 8086's TBLDSP, ADD DI,AX; JMP IOJUMP).
DSKJ:           LDX     GFCODE
                JMP     (DSKDSP,X)
KYBJ:           LDX     GFCODE
                JMP     (KYBDSP,X)
SCNJ:           LDX     GFCODE
                JMP     (SCNDSP,X)
CONJ:           LDX     GFCODE
                JMP     (CONDSP,X)
LPTJ:           LDX     GFCODE
                JMP     (LPTDSP,X)
; OO-1 (7g's G1c): COM1's and COM2's, the unit's DCB made CM1DCB's first
; (GCMDCB, p4/giocom.s: the 8086's GCMDCB at each function), A kept.
COMJ:           PHA
                LDA     #0
COMJ1:          JSR     GCMDCB
                PLA
                LDX     GFCODE
                JMP     (COMDSP,X)
COM2J:          PHA
                LDA     #1
                BRA     COMJ1
; _RET (GIOCON.ASM's): CONS's initialisation, and the drivers' absent.
DVRET:          RTS

; Function 50's BIOS functions, the block's +0 (the Programmer's Guide,
; bdos-50): BIOS::name, CP/M 3's 30 in CP/M 3's order. oodos.inc includes
; this for programs; system.inc for OODOS.SYS, whose jump table at $F800
; serves them in this order (the table itself is OODOS's: a program calls
; function 50, never $F800).

.ifndef BIOSFN_INC
BIOSFN_INC = 1

.enum BIOS
        BOOT
        WBOOT
        CONST
        CONIN
        CONOUT
        LIST
        AUXOUT
        AUXIN
        HOME
        SELDSK
        SETTRK
        SETSEC
        SETDMA
        READ
        WRITE
        LISTST
        SECTRN
        CONOST
        AUXIST
        AUXOST
        DEVTBL
        DEVINI
        DRVTBL
        MULTIO
        FLUSH
        MOVE
        TIME
        SELMEM
        SETBNK
        XMOVE
        COUNT
.endenum

.endif

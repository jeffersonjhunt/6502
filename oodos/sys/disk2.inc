; The Disk II card's switches in native mode: backplane.inc's DISK2_x (the
; Technical Reference's entries, chapter 10), which disk2.s and common.s's
; NMI use by name. What follows is the rule for touching them.
;
; A read of an even one gives the data register, of an odd one $FF; any
; access works the switch, a write puts its byte on the card's bus. Only
; plain absolute loads and stores may touch them, or an absolute,X load
; that stays inside the card's page (the W65C02S makes it once, no read
; before it): an indexed access across a page reads another address
; first, and a read-modify-write touches it twice.

; The sequencer's times in native cycles (disk2.s's write loop, counted to the cycle): it steps at OSC / 7 whatever
; the CPU's clock, eight steps a bit cell, 64 a byte. At 7.16 MHz (OSC / 2) a step is 3.5 cycles, at 8.18 MHz
; (OSC x 4 / 7) 4. No other clock is counted for: the loop's waits are whole cycles.
.if HZ = 7159090
D2_BYTE         = 224                  ; a disk byte, 64 steps
D2_SYNC         = 280                  ; a sync byte's ten bits, 80 steps
D2_HOLD         = 28                   ; a load held, the sequencer's eight steps
.elseif HZ = 8181818
D2_BYTE         = 256
D2_SYNC         = 320
D2_HOLD         = 32
.else
.error "disk2.inc: the write loop is counted for 7,159,090 and 8,181,818 Hz only"
.endif

; OODOS.SYS's own layout (hw/oodos.md, "The system, phase 2"): what the
; BDOS, the BIOS, common memory and the resident code share. system.inc has
; what OOLDR and the tests share too; backplane.inc the cards' registers.
;
; The system block (31) is W0 while the BDOS or the BIOS runs:
;
;   $0000-$00EF  zero page, handed out by ld65 (sys.cfg's ZP)
;   $00F0-$00FF  the BDOS stub's copy of the program's state, and the
;                BIOS's two word parameters (fixed: common memory and
;                both blocks use them)
;   $0100-$01FF  the system's stack, fresh at each BDOS entry
;   $0200-$0263  the SCB, CP/M 3's offsets
;   $0300-$07FF  the BDOS's and the BIOS's variables (sys.cfg's SYSBSS)
;   $0800-$09FF  SECBUF: a sector, for IDENTIFY, M:'s format and READ or
;                WRITE through a buffer that crosses a window
;   $0A00-$0A0F  the way to the monitor (common.s: TRAMP), written there
;                each time
;   $0B00-$0CFF  function 10's line and the previous line (bdossys.s)
;   $0D00-$0DFF  RXBUF: the serial line's receive ring, COM1's (serial.s);
;                $0E00-$0EFF kept for COM2's
;   $1000-$2FFF  the drives' allocation vectors (ALV), 1 KB a drive's slot
;                (bdosdisk.s), made at each login
;   $3000-$37FF  and O:'s and P:'s (slots 8 and 9, 6c)
;
; Cold boot clears $0000-$0CFF.

.include "backplane.inc"                ; first: system.inc defers to it
.include "system.inc"

; The program's state while it is in the BDOS (common.s's stub)
ST_A            = $F0                  ; A and X as the program passed them
ST_X            = $F1
ST_S            = $F2                  ; its S after the stub's PHP
ST_WIN          = $F3                  ; its WIN0-WIN3, in order
ST_W0           = ST_WIN
ST_W1           = ST_WIN + 1
ST_W2           = ST_WIN + 2
ST_W3           = ST_WIN + 3
ST_W1H          = $FE                  ; its WIN1H (B7): the BDOS
                                       ; runs with WIN1H 0, and refuses an address in W1 while this isn't 0
; The BIOS's word parameters, beside A, X and Y (bios.s's header): function
; 50's +4-5 and +6-7.
BW1             = $F8
BW2             = $FA
; The jump table's entries (common.s): W2 as its caller had it, which bank
; 0's $8000-$BFFF means to the BIOS (bios.s's PHYSOF), and A for a moment.
CALLW2          = $FC
JTA             = $FD

; A jump table entry as an operand: system.inc's BIOS_ENTRY is in brackets,
; which ca65 takes as JMP's and JSR's indirect mode.
.define JT(n) COMMON + 3 * (n)

SCB             = $0200
SECBUF          = $0800
SECBUF_PHYS     = SYS_BLOCK * $4000 + SECBUF
DPH_DPB         = 12                   ; a DPH's DPB pointer (bios.s)
DPB_BSH         = 2                    ; a DPB's BSH, and its DSM (a word)
DPB_DSM         = 5
TRAMP           = $0A00
LINEBUF         = $0B00                ; function 10's line, 255 bytes
PREVBUF         = $0C00                ; the previous line
SYS_CLEAR_END   = $0D00
RXBUF           = $0D00                ; COM1's receive ring (serial.s): 256 bytes, 255 usable;
RXBUF2          = $0E00                ; COM2's, the same
RXSIZE          = 256                  ;   COM2's at RXBUF2. Not cleared: its indices (SYSBSS) are
.assert RXBUF >= SYS_CLEAR_END && RXBUF + 2 * RXSIZE <= ALV_BASE, error, "the rings are outside what cold boot clears and the ALVs"

; The SCB's fields (CP/M 3's offsets: the Programmer's Guide, Appendix A)
SCB_VERSION     = SCB + $05            ; $31
SCB_USERFLAGS   = SCB + $06            ; 4 bytes, the program's
SCB_RETCODE     = SCB + $10            ; the program return code (108)
SCB_CCPFLAGS    = SCB + $17            ; OODOS's, in a reserved byte: function 47's
CCP_CHAIN       = $80                  ;   a command waits at $0280
CCP_CHAINDU     = $40                  ;   with the program's drive and user
CCP_CMD         = $40                  ; SCB $19 (loader.s's CCPST): bit 7 the CCP runs, bit 6 a
CCP_COUNT       = $3F                  ;   command runs, bits 0-5 the count of commands started
SCB_CCPDISP     = SCB + $18            ; OODOS's, reserved in CP/M 3: bit 7 SETDEF's [DISPLAY]
SCB_WIDTH       = SCB + $1A            ; console width - 1
SCB_COLUMN      = SCB + $1B            ; the console's column
SCB_PAGELEN     = SCB + $1C
SCB_CIVEC       = SCB + $22            ; redirection vectors: bit 15 device 0
SCB_COVEC       = SCB + $24
SCB_AIVEC       = SCB + $26
SCB_AOVEC       = SCB + $28
SCB_LOVEC       = SCB + $2A
SCB_PAGEMODE    = SCB + $2C
SCB_CTLH        = SCB + $2E            ; $FF: ^H is rub/del (echoes what it takes)
SCB_RUBOUT      = SCB + $2F            ; $FF: rub/del is ^H (takes back, erased)
SCB_CONMODE     = SCB + $33            ; the console mode (109), a word
CM_CTLC         = $01                  ;   11 reports only ^C
CM_NOSTOP       = $02                  ;   no ^S, ^Q, ^P handling
CM_RAW          = $04                  ;   no tabs or printer echo for 2, 9, 111
CM_NOCTLC       = $08                  ;   no ^C ending the program
SCB_DELIM       = SCB + $37            ; function 9's end, '$'
SCB_LISTFLAG    = SCB + $38            ; printer echo (^P): non-zero on
SCB_DMA         = SCB + $3C            ; the program's DMA address
SCB_DISK        = SCB + $3E            ; the current drive
SCB_USER        = SCB + $44
SCB_MULTI       = SCB + $4A            ; the multi-sector count, 1-128: 44 sets it, 49 too; 1 by default
SCB_ERRMODE     = SCB + $4B            ; function 45's: $FF return, $FE return and say, else default
SCB_DRVCHAIN    = SCB + $4C            ; the drive search chain, 4 bytes, $FF ends it
SCB_TEMPDRV     = SCB + $50
SCB_ERRDRV      = SCB + $51            ; the drive of the last error
SCB_FLAGS       = SCB + $57            ; bit 7: the long error messages
SCB_DATE        = SCB + $58            ; days, 1 January 1978 day 1
SCB_HOUR        = SCB + $5A            ; BCD
SCB_MIN         = SCB + $5B
SCB_SEC         = SCB + $5C
SCB_COMBASE     = SCB + $5D            ; common memory's base, $F800
SCB_LEN         = $64

; Character devices (DEVTBL's order) and their bits in a vector's high byte
DEV_CRT         = 0
DEV_TTY         = 1
DEV_LPT         = 2
DEV_TTY2        = 3                    ; COM2 (OODOS 0.23)
DEV_COUNT       = 4
VEC_CRT         = $80
VEC_TTY         = $40
VEC_LPT         = $20
VEC_TTY2        = $10                  ; (OODOS 0.23)

; Drives
DRV_M           = 12                   ; M:, the RAM disk
DRV_O           = 14                   ; O: and P:, the Disk II's drives 1 and 2 (6c)
DRV_P           = 15
SD_DRIVES       = 7                    ; A-G, units 1-7
SD_SECTORS_8M   = 16384
SD_SECTORS_32M  = 65536
SD_SECTORS_APPLE = 280                 ; a 140 KB .dsk: apple-do (cpmtools's, the SoftCard's)
SPT_PHYS        = 16                   ; 512-byte sectors a track, OODOS's own formats
SPT_APPLE       = 8                    ; apple-do's: 16 of 256 bytes, two to a sector
APPLE_TRACKS    = 35

; The BDOS's memory in banks 6-7 (hw/oodos.md, "The BDOS, phase 3")
HASH_BLOCK      = 24                   ; 24-27: the directory hash, 8 KB a drive's slot
BCB_BLOCK       = 28                   ; 32 sector buffers of 512 bytes
TRKBUF_PHYS     = 29 * $4000           ; block 29: the BIOS's apple-do track buffers, 4 KB each: an SD unit's, O:'s, P:'s
DIRBUF_PHYS     = DISK_BLOCK * $4000 + $2000 ; block 30's top half: O:'s and P:'s directory-track buffers,
                                       ;   4 KB each (6c); the Disk II's code is below them
DIR_TRACK       = 3                    ; apple-do's directory track: its first after the 3 boot tracks
RHASH_BLOCK     = 29                   ; and from $3000 O:'s and P:'s directory hashes, 256 bytes each (6c)
RHASH_BASE      = $3000
ALV_BASE        = $1000                ; the allocation vectors, in the system block
AMAP_LEN        = 20                   ; the memory functions' blocks: banks 1-5 (bdosmem.s)

; Versions
OODOS_MAJOR     = SYS_MAJOR
OODOS_MINOR     = SYS_MINOR
BIOS_MAJOR      = 1                    ; function 72's +2-3: function 50's BIOS interface version (the owner's
BIOS_MINOR      = 0                    ;   answer 2, 2026-11-29): 1.0 since OODOS 1.0, raised when a BIOS function is
                                       ;   added (0.9 at OODOS 0.25; 0.2, fixed, before it)

; The clocks (irq.s; hw/oolib.md, "The plan", L1)
TICK_CYCLES     = HZ / 1000            ; the CPU's whole cycles a millisecond, 8,181 at 8.18 MHz (the bridge's tick is HZ / 1000:
                                       ; the debug build's whole-tick constant, and DMAGO's piece's bound)
; The piece rule (DMA revision 3, hw/design.md's "16-bit transfers": pieces sized by cycles, not bytes). A DMA piece the CPU
; waits through holds it this long at most: 2,048 cycles with interrupts masked (a port piece, so the vertical
; blank's handler is kept waiting no longer than before WIDE), 4,096 with them on. With WIDE a piece of the same
; cycles carries twice the bytes. Each piece's size has its .assert against these (below, video.s, sound.s).
PIECE_MASKED    = 2048
PIECE_UNMASKED  = 4096
.assert PIECE_UNMASKED + 400 < TICK_CYCLES, error, "an unmasked DMA piece and its setting up within a tick"
; DMAGO's block by the piece rule (move.s): unmasked, 2 cycles a transfer. Channel 3's CARD is $18 (WIDE, DMAWARM's
; table), so with the source and destination of one parity it moves words: 4 KB. Of different parities the
; controller moves bytes: 2 KB.
DMA_CHUNK_W     = 4096
DMA_CHUNK_B     = 2048
.assert DMA_CHUNK_W / 2 * 2 <= PIECE_UNMASKED, error, "DMAGO's block in words: 2 cycles a word"
.assert DMA_CHUNK_B * 2 <= PIECE_UNMASKED, error, "DMAGO's block in bytes: 2 cycles a byte"
CLK_FRAME       = VIDEO_IRQ_VBLANK     ; CLOCKS: the frame counter runs (VIDEO_IEN's bit, for crt.s)
CLK_MS          = $02                  ; CLOCKS: the millisecond counter runs
CLK_T1          = $04                  ; CLOCKS: the VIA's timer 1 is the program's (a VIA is there)
OOLIB_IFACE     = 24                   ; OOLIB's interface version: function 80's FT_INFO (L2: 2, L3: 3, L4: 4, L4b: 5, L5a: 6, EV_SFLAGS: 7, video card revision 2: 8, 72's ROM BIOS version: 9, 75's diagnostics: 10, 75's Apple II mode by image: 11, 83's DM_BANK8 and WIN1H in the W1 contract: 12, 83's DM_VFILLW and the 640x480 colour layers: 13, 83's full-resolution pointer and SPRCTL cleared at the warm boot: 14, 15 adds nothing a program uses, 85's serial receive buffer and EV_RXCNT: 16, 78's random source, FC_T1 and FT_CLOCK: 17, 82 renumbered for the sound card as a device, OODOS 0.17: 18, functions 51, 82 and 83 no longer reach blocks 58-63, the media and CCP blocks, OODOS 0.19: 19, the event area's EV_MS written by north bridge revision 4's mirror, no tick interrupt without a hook or a layout-2 area, FT_DELAY polled, OODOS 0.20: 20, 83's DM_MOVE and function 82's source endpoints, OODOS 0.22: 21, the serial card's TL16C552A: DEVICE's TTY baud rate, then COM2, function 85 laid out afresh and LST: on the LPT, OODOS 0.23: 22, FT_INFO's block gains the native clock in Hz at +5-8, OODOS 0.24: 23, the interface audit before 1.0 (F_SIZE in the user f8' says, F_TESTWRITE named, OA_VIDEO retired, OF_NOT816 accepted, unknown values refused by 49, 74, 81, 82, 85 and the loader, 72's BIOS version 0.9), OODOS 0.25: 24; OODOS 1.0: 24, unchanged, with two name-only touches that raise nothing: oodos.inc's BP_LOADDRV, a name for the base page's load drive at $0250, and six graphics names moved from oolib.inc into lib/gx.inc, the linked library's source)
OOLIB_AREAS     = $2F                  ; the service areas there are (FT_INFO's): frame and timing (80),
                                       ; input (81), sound (82), DMA and loading (83), the serial line (85)
EVON_L2         = $80                  ; EVON: a layout-2 area open (1: layout 1)
PAD_MS          = 4                    ; the paddles read this many ms after PTRIG (255 counts: 2.8 ms)
UBATCH          = 16                   ; the USB FIFO's events taken an interrupt at most (input.s)
R62_ID6         = 0                    ; irq.s's CALL62: input.s's R62TAB, SERID6 (serial.s): the serial
                                       ;   line's byte, or DEAFEN
R62_OTHER       = 2                    ;   IRQOTH: a card's interrupt not the VIA's or the video card's
R62_TICK        = 4                    ;   L2TICK: the sticks and the paddles
R62_COLD        = 6                    ;   COLD62 (move.s): cold boot's door (cold.s, in the CCP's block), Y:
C62_CLK         = 0                    ;     CLKINIT, the clocks
C62_BINIT       = 2                    ;     BINIT (its screen cleared by DMAGO)
C62_MFMT        = 4                    ;     MFORMAT (M:'s directory, by COPY and DMAGO)
C62_PUT         = 6                    ;     COLDCH to the console (its scroll by DMAGO)
R62_DEAF        = 8                    ;   DEAFEN: ID 6 with no serial card (irq.s)
DRV_HEAD        = $8000                ; a driver block's head in W2: JMP (its table,X) (CALL61, CALLDSK)
D2_INIT         = 0                    ; irq.s's CALLDSK: disk2.s's D2TAB, D2INIT (block 30)
D2_START        = 2                    ;   D2START, drive D2DRV
D2_STOP         = 4                    ;   D2STOP
D2_TRACK        = 6                    ;   D2TRACK: track D2TGT to page Y
D2_WSEC         = 8                    ;   D2WSEC: D2FS of track D2TGT from page Y
D2_MEDIA        = 10                   ;   D2MEDIA, drive D2DRV
D2_SPIN         = 12                   ;   SPIN
R61_IRQ         = 0                    ; irq.s's CALL61: sound.s's R61TAB, SNDIRQ (the media block, 58)
R61_FRAME       = 2                    ;   SFRAME: the sound part's status asked for, once a frame
R61_QUIET       = 4                    ;   SNDQUIET: the warm boot's
R61_INIT        = 6                    ;   SNDINIT: cold boot's
R61_VB          = 8                    ;   VBWORK: the vertical-blank copies and the pointer (video.s, L4)
R61_WARM        = 10                   ;   VBQUIET: the warm boot's video part
R61_BELL        = 12                   ;   SBELL: the console's bell (crt.s's BEL)
R61_HKON        = 14                   ;   a debug build's HKON and HOOKCOST: a hook's cycles
R61_HKCOST      = 16                   ;   counted (irq.s)

; The serial line (serial.s): RXFLG's, and the ring's flow control
RX_STOPPED      = $80                  ; RXFLG: the ring full, COM1's data interrupt off (bit 7: BIT tests it)
RX_RTSHELD      = $02                  ; RXFLG: RTS held low, the ring's room at RX_LOW or less
RX_LOW          = 48                   ; room at which RTS drops: the sender's FIFO, ours, a margin
RX_HIGH         = 128                  ; room at which it rises again
SER_FCR         = UART_FCR_ON | UART_FCR_T8 ; COM1's FCR under OODOS: the FIFOs on, the trigger 8 bytes
SER_MCR         = UART_MCR_DTR | UART_MCR_RTS | UART_MCR_OUT2 ; COM1's MCR, RTS not held

; Block 62's routine `target` from block 60 or 61 (the BDOS's or the BIOS's
; code: not W3), with W3 on block 62 for the call and back after. Uses A.
.macro CALLRES target
                LDA     NB_WIN3
                PHA
                LDA     #RES_BLOCK
                STA     NB_WIN3
                JSR     target
                PLA
                STA     NB_WIN3
.endmacro

; A hook's record in irq.s's HK (L1; the ES5503's, L3)
HK_ON           = 0                    ; 1: set
HK_ADDR         = 1                    ; its address less 1, for RTS
HK_WIN          = 3                    ; its windows, W0-W3
HK_S            = 7                    ; the dispatcher's S while it runs
HK_C0           = 8                    ; debug: the bridge's TBSUB at its call,
HK_M0           = 10                   ;   and MS0, from the same latch
HK_MAX          = 11                   ;   the most cycles it took, since the warm boot
HK_ZP           = 13                   ; the ES5503 hook's: the byte of its zero page that gets $E0's value
HK_W1H          = 14                   ; its WIN1H, with HK_WIN's W1 (B7)
HK_LEN          = 16
HF              = 0                    ; the frame hook's
HT              = HK_LEN               ; the tick hook's
HD              = 2 * HK_LEN           ; the ES5503 hook's (sound.s): called masked, in HT's place

; BIOS banks (SETBNK, SELMEM, XMOVE)
BANK_SYS        = 0                    ; the system's windows: 31, 60, 61, 62
BANK_PROG       = 1                    ; the program's, as the stub saved them

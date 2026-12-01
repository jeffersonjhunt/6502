; OODOS for programs (hw/oodos.md): the program header, the base page and the
; BDOS's function numbers. Link with cfg/com.cfg or cfg/prl.cfg.
;
; Call the BDOS with JSR BDOS: the function in Y, a byte parameter in A, a
; word parameter in A (low) and X (high). The result comes back in A and X.

.ifndef OODOS_INC
OODOS_INC = 1

; The header (hw/oodos.md, "The program header"). The configs supply the
; flags and the layout; one module of a program says OODOS_HEADER, once.
.define OODOS_MAGIC $4F, $4F, $44, $1A ; "OOD", then ^Z so TYPE stops there
OH_FLAGS        = 4                    ; offsets in the header
OH_PAGE         = 5
OH_SIZE         = 6
OH_BSS          = 8
OH_ZPBASE       = 10
OH_ZPSIZE       = 11
OH_RSXCOUNT     = 12
OH_RESERVED     = 13                   ; reserved, 0: a header with anything else is refused
OH_RSXREC       = 14
OH_LEN          = 16
OF_RELOC        = $01                  ; flag: a .PRL, with its bitmaps
OF_RSX          = $02                  ; flag: the image starts with the RSX prefix
OF_NOT816       = $80                  ; flag: breaks the 65C816 rules (never set by these tools); accepted on
                                       ;   this machine's 65C02. Any other flag bit is refused
OH_ZPMAX        = $F0                  ; OH_ZPSIZE's most for a program (.COM): its zero page is $00-$EF

.macro OODOS_HEADER
        .import __OODOS_FLAGS__, __TPA_START__, __BSS_RUN__, __BSS_SIZE__
        .import __ZP_START__, __ZEROPAGE_SIZE__
        .pushseg
        .segment "HEADER"
        .byte   OODOS_MAGIC
        .byte   <__OODOS_FLAGS__
        .byte   >__TPA_START__          ; the link page
        .word   __BSS_RUN__ - __TPA_START__ ; the image's size
        .word   __BSS_SIZE__
        .byte   <__ZP_START__, <__ZEROPAGE_SIZE__
        .byte   0                       ; attached RSXs (GENCOM)
        .byte   0                       ; reserved
        .word   0                       ; the RSX table's record
        .popseg
.endmacro

; The RSX prefix, at the start of an RSX's image (CP/M 3's offsets).
RSX_SERIAL      = 0                    ; 6 bytes, filled in by the loader
RSX_START       = 6                    ; JMP to the RSX's BDOS entry
RSX_NEXT        = 9                    ; JMP to the next RSX or the BDOS
RSX_PREV        = 12                   ; the previous entry's address
RSX_REMOVE      = 14                   ; $FF: remove at the next warm boot
RSX_NONBANK     = 15                   ; $FF: load only in a non-banked system
RSX_NAME        = 16                   ; 8 bytes, space padded
RSX_LOADER      = 24                   ; the loader's flag
RSX_PREFIX_LEN  = 27                   ; 2 bytes reserved before here

; RSX_PREFIX name, entry, remove{, nonbank}: the prefix, in the RSXHDR
; segment that cfg/rsx.cfg puts first in the image. name is up to 8
; characters (space padded); entry the RSX's code, where every BDOS call
; arrives; remove the remove flag as the file has it: $FF for an RSX that
; serves one program (the warm boot after it removes it), 0 for one that
; stays until it sets $FF itself; nonbank $FF for an RSX that loads only in
; a non-banked system (OODOS is banked: it is passed over), 0 if omitted.
; The loader writes the serial number, offset 9's operand, offset 12 and
; the loader flag. The RSX passes on what it doesn't take, and makes its own
; BDOS calls, by JMP or JSR to its offset 9 (RSX_NEXT), never $0203.
.macro RSX_PREFIX name, entry, remove, nonbank
        .assert .strlen(name) >= 1 && .strlen(name) <= 8, error, "an RSX's name is 1-8 characters"
        .pushseg
        .segment "RSXHDR"
        .byte   0, 0, 0, 0, 0, 0        ; the serial number (the loader's)
        jmp     entry                   ; RSX_START
        .byte   $4C, 0, 0               ; RSX_NEXT: JMP to the next (the loader's)
        .word   0                       ; RSX_PREV (the loader's)
        .byte   remove                  ; RSX_REMOVE
.ifblank nonbank
        .byte   0                       ; RSX_NONBANK
.else
        .byte   nonbank
.endif
        .byte   name                    ; RSX_NAME
        .res    8 - .strlen(name), ' '
        .byte   0                       ; RSX_LOADER (the loader's: 0)
        .byte   0, 0                    ; reserved
        .popseg
.endmacro

; The attached RSX table (GENCOM, hw/oodos.md "The program header"): 16-byte
; entries from the header's OH_RSXREC record, OH_RSXCOUNT of them.
RT_REC          = 0                    ; the record the RSX's file starts at (2 bytes)
RT_FLAGS        = 2
RT_NONBANK      = $01                  ;   load only in a non-banked system: passed over
RT_SCB          = $02                  ;   not an RSX: an SCB byte to set (ours)
RT_NAME         = 3                    ; 8 bytes, space padded
RT_LEN          = 16
RT_SCBOFF       = 0                    ; an SCB entry's offset and value, in place of RT_REC
RT_SCBVAL       = 1

; The function bytes of 60 OODOS's RSXs take (rsx.inc's RSXs, GET.COM, PUT.COM) (128-255, the system's: the
; Programmer's Guide, bdos-60), the block's first byte:

RXF_GETFILE     = $80                  ; GET.COM: an input file (GET's RSX)
RXF_GETSTOP     = $81                  ; GET CONSOLE: the newest active GET's ends
RXF_PUTFILE     = $90                  ; PUT.COM: an output file (PUT's RSX)
RXF_PUTSTOP     = $91                  ; PUT ... TO CONSOLE/PRINTER: the active PUT of the kind ends
RXF_PUTASK      = $92                  ; is a PUT of the kind sending output to a file?
RXF_PUTCMD      = $93                  ; PUT.COM runs: a PUT armed for the next command waits for the one after
RXF_SUBFILE     = $A0                  ; SUBMIT.COM: its temporary file (SUBMIT's RSX)
RXF_SUBASK      = $A1                  ; does a SUBMIT RSX serve a file?

SCB_CCPST       = $19                  ; the CCP's state: bit 7 it runs, bit 6 a command does,
RX_CCP          = $80                  ;   bits 0-5 the commands' count (hw/oodos.md, 5a, 5b)
RX_CMD          = $40
RX_COUNT        = $3F

; The base page: CP/M's page 0 at $0200.
BP_WBOOT        = $0200                ; JMP warm boot
BP_BDOS         = $0203                ; JMP to the BDOS or the top RSX
BP_TOP          = $0204                ; its operand: the top of the TPA + 1
BP_LOADDRV      = $0250                ; the drive the program was loaded from, 1-16 (A: 1)
BP_FCB          = $025C                ; the default FCB
BP_FCB2         = $026C                ; the second FCB
BP_DMA          = $0280                ; the default DMA buffer, the command tail
BP_TPA          = $0300                ; where a .COM's image runs
WBOOT           = BP_WBOOT
BDOS            = BP_BDOS

; What OODOS's services are (hw/oolib.md, question 1): function 80's FT_INFO,
; A = OOLIB's interface version (it marks OODOS's additions too; what each
; version added: the Programmer's Guide, chapter 8, "Asking what there is"),
; X = a bit for each service area, bit n function 80 + n. An OODOS without
; them answers 80 with A = X = $FF.
OA_FRAME        = $01                  ;   80, frame and timing
OA_INPUT        = $02                  ;   81, input (L2)
OA_SOUND        = $04                  ;   82, sound (L3)
OA_DMA          = $08                  ;   83, DMA and loading (L4)
                                       ;   bit 4 ($10) and function 84: reserved (for the OO-AP), 0
OA_SERIAL       = $20                  ;   85, the serial card's two ports (interface 16; COM2 from 22)

; Function 80's operations. X = 0: A is the operation, with no block. Else
; A/X is a block, its +0 the operation and its parameters after.
FT_INFO         = 0                    ; A = OOLIB's version, X = OA_*; a block gets +1 those, +3 FC_*, +4 layout,
                                       ; +5-8 the CPU's native clock in Hz, low byte first (interface 23)
FT_COUNT        = 1                    ; A/X = the ms counter's low word; a block gets +1-4 ms, +5-8 frames
FT_OPEN         = 2                    ; block: +1-2 the event area, +3 its size (EV_LEN at least; 0 is 256)
FT_CLOSE        = 3                    ; the event area closed
FT_WAIT         = 4                    ; the next frame; a block's +1 a count of frames; A/X = frames
FT_DELAY        = 5                    ; block: +1-2 a count of milliseconds
FT_FRAMEHOOK    = 6                    ; block: +1-2 the frame hook, 0 none; no block: none
FT_TICKHOOK     = 7                    ; block: +1-2 the tick hook, 0 none, +3-4 every n ms; no block: none
FT_COSTS        = 8                    ; block: +1-2, +3-4 each hook's most cycles, +5-6 frame hooks missed
FT_CLOCK        = 9                    ; block (interface 17): +1-4 a DAT as T_GET's, +5 seconds (BCD), +6-7 the ms
                                       ;   into the second (0-999), +8 FK_*; one latch; $FF $FF past 2155
FT_OPS          = 10
FC_FRAME        = $01                  ; FT_INFO's A, EV_CLOCKS: the frame counter runs (a video card)
FC_MS           = $02                  ;   the millisecond counter runs (the north bridge's)
FC_T1           = $04                  ;   the VIA's timer 1 is the program's, polled (interface 17): never set before
FK_SYNC         = $01                  ; FT_CLOCK's +8: the ms are in step with the clock chip's second
FK_LOST         = $02                  ;   the clock chip's time is invalid (its oscillator stopped): set it

; The event area (FT_OPEN): the program's memory, which OODOS's interrupt
; handlers write. Layout 1 (L1); a later layout only adds after EV_LEN. An
; area of EV_LEN2 bytes or more is layout 2 (L2, input), less layout 1.
EV_LAYOUT       = 0                    ; the layout OODOS writes: 1 or 2
EV_CLOCKS       = 1                    ; FC_* as at the open
EV_SIZE         = 2                    ; the size it was opened with (0: 256)
EV_MS           = 4                    ; the millisecond counter, 4 bytes, low first
EV_FRAMES       = 8                    ; the frame counter, 4 bytes
EV_VBGO         = 12                   ; the vertical-blank copies' go bits (L4): bit n starts slot n
                                       ;   (set it with TSB; OODOS clears it when the copy is done)
EV_RXCNT        = 13                   ; COM1's bytes received, modulo 256 (interface 16): 0 at the open,
                                       ;   +1 each byte the serial line's ring takes while it is open
EV_RXCNT2       = 14                   ; COM2's, the same (interface 22)
EV_LEN          = 16                   ; layout 1's size: +3 and +15 reserved, 0
EV_LAYOUT1      = 1
; Layout 2 (L2): input. Reserved bytes are 0. Layout 2 is final (OODOS 1.0's
; audit, the owner 2026-11-29): its fields keep their places and meanings, a
; new one goes only in its reserved bytes, and a layout past 2 only adds, so a
; reader of layout 2 takes any EV_LAYOUT from 2 up (OOUI's ui_open does).
EV_QHEAD        = 16                   ; the queue: the next slot OODOS writes (OODOS's)
EV_QTAIL        = 17                   ;   the next slot the program reads (the program's)
EV_QSLOTS       = 18                   ;   its slots, 8 bytes each from EV_QUEUE; one stays empty
EV_QLOST        = 20                   ;   events lost to a full queue, 2 bytes (the program may clear it)
EV_MODS         = 24                   ; the modifiers held, MODS's bits (L-Ctrl, L-Shift, L-Alt, L-GUI, then right)
EV_DEVICES      = 25                   ; what is plugged in: ED_* (the USB card's DEVICES)
EV_MX           = 32                   ; the mouse: X, 2 bytes (relative mode: movement summed, wrapping)
EV_MY           = 34                   ;   Y, 2 bytes
EV_MBUTTONS     = 36                   ;   its buttons, bits 0-4
EV_MWHEEL       = 37                   ;   the wheel's steps, signed, summed until the program clears it
EV_CTL          = 40                   ; four controllers, EC_LEN bytes each: controller 1 first
EV_PADDLES      = 56                   ; the game port's four paddles, 0-255
EV_KEYS         = 64                   ; the keys held: 32 bytes, bit (usage AND 7) of byte usage / 8
EV_SOUND        = 96                   ; the sound part (L3), 32 bytes, written once a frame while its part is claimed:
EV_SSTATE       = 96                   ;   the stream's state (STREAM_STATUS's: 0 idle ... 5 ended, $80 up errors)
EV_SBUFS        = 97                   ;   the two buffers: bit 0 buffer 0 free, bit 1 buffer 1 (function 82)
EV_SFREE        = 98                   ;   the ring's room, 256-byte units, 2 bytes (the card's last NEED's)
EV_SPOS         = 100                  ;   the frames played, 4 bytes
EV_SKBPS        = 104                  ;   an MP3's bitrate, kbit/s, 2 bytes
EV_SUNDER       = 106                  ;   underruns, 2 bytes (from the stream's start)
EV_SNEED        = 108                  ;   the card's last NEED for the stream: SNF_* (urgent cleared by SN_END's
                                       ;   STREAM_END; 0 at the stream's start and close, and the warm boot)
EV_SBUFMS       = 109                  ;   and the ms it had buffered then, 4 bytes; +113-115 reserved, 0
SNF_URGENT      = $01                  ; EV_SNEED, SN_STATUS's +15: under 1 s buffered (read the stream's data first)
EV_TSTATE       = 116                  ;   the tune's state (SN_TSTATUS's +1), while SC_TUNE is claimed
EV_TMS          = 117                  ;   its ms played, 3 bytes (paused time out)
EV_MSTATE       = 120                  ;   music's state (SN_MSTATUS's +1), while SC_MUSIC is claimed
EV_MBLOCKS      = 121                  ;   the blocks queued behind the one playing
EV_MWAIT        = 122                  ;   the notes waiting (not begun), all voices, 2 bytes; +124-127 reserved, 0
EV_QUEUE        = 128                  ; the queue's slots
EV_LEN2         = EV_QUEUE + 16        ; layout 2's least size: two slots (EQ_LEN each), one event waiting
EV_LAYOUT2      = 2
EC_BITS         = 0                    ; a controller: CB_* now
EC_X            = 1                    ;   X and Y, 0-255 (a digital stick: 0, 128 or 255)
EC_Y            = 2
EC_HW           = 3                    ;   which hardware it is: CH_*
EC_LEN          = 4
CB_UP           = $01                  ; a controller's bits: the directions,
CB_DOWN         = $02
CB_LEFT         = $04
CB_RIGHT        = $08
CB_FIRE         = $10                  ;   fire buttons from bit 4 (the game port's three: bits 4-6)
CH_STICK1       = 1                    ; the hardware: the DE-9 on the VIA's port A,
CH_STICK2       = 2                    ;   the DE-9 on port B,
CH_GAMEPORT     = 3                    ;   the USB card's game port (paddles 0 and 1 as X and Y),
CH_GAMEPAD      = 4                    ;   a USB gamepad (reserved: nothing plugged in reads 0, X and Y 128)
GP_LOW          = 64                   ; the game port's directions: a paddle below 64 is up or left,
GP_HIGH         = 192                  ;   192 or more down or right
ED_KEYBOARD     = $01                  ; EV_DEVICES
ED_MOUSE        = $02
ED_GAMEPAD      = $04
; An event in the queue: EQ_LEN bytes.
EQ_KIND         = 0                    ; EK_*
EQ_CODE         = 1                    ; the key's HID usage, the button (0-4), the controller (1-4); else 0
EQ_VALUE        = 2                    ; 1 pressed, 0 released; a controller's new CB_* bits; the wheel's
                                       ; steps (signed); the devices now (ED_*)
EQ_MODS         = 3                    ; the modifiers held then
EQ_MS           = 4                    ; the millisecond counter then, 4 bytes
EQ_LEN          = 8
EK_KEY          = 1                    ; a key pressed or released
EK_BUTTON       = 2                    ; a mouse button
EK_WHEEL        = 3                    ; the mouse's wheel
EK_CTL          = 4                    ; a controller's bits changed
EK_DEVICE       = 5                    ; a device plugged in or out
EK_SOUND        = 6                    ; the sound card's event: code its kind (SK_*), value its object
SK_TUNE_STARTED = $20                  ; EK_SOUND's codes: the card's event kinds it passes on (the
SK_TUNE_STALL   = $21                  ;   Technical Reference, chapter 7). The value: the tune slot,
SK_TUNE_JAM     = $22
SK_TUNE_ENDED   = $23
SK_VOICE_DONE   = $30                  ;   the voice handle,
SK_VOICE_STOLEN = $31
SK_MUSIC_MARK   = $40                  ;   the marker (MUSIC_MARK's own byte),
SK_MUSIC_COUNT  = $41                  ;   0,
SK_MUSIC_DONE   = $42                  ;   the last block's slot,
SK_UNDERRUN     = $51                  ;   the stream,
SK_UNDERRUN_END = $52
SK_TRACK        = $53                  ;   the stream now playing,
SK_STREAM_ENDED = $54
SK_BEEP_DONE    = $60                  ;   0

; Function 81's operations (L2, input), as 80's: X = 0, A is the operation;
; else A/X is a block, its +0 the operation. A = X = $FF for one that isn't,
; a block needed and not given, or what it can't do (no USB card).
IN_INFO         = 0                    ; A = ED_* plugged in, X = the layout L2 writes (2); a block +1, +2 those
IN_FLUSH        = 1                    ; the queue emptied (its tail put at the head), its lost count 0
IN_MAP          = 2                    ; block: +1-4 get the hardware (CH_*) of controllers 1-4
IN_SWAP         = 3                    ; block: +1, +2 two controllers (1-4) whose hardware is swapped
IN_MOUSE        = 4                    ; block: +1 the mode (0 relative, 1 absolute), +2-3 X's limit, +4-5 Y's
IN_LEDS         = 5                    ; block: +1 the keyboard's LEDs (bit 0 Num, 1 Caps, 2 Scroll Lock; 3-7 refused)
IN_REPEAT       = 6                    ; block: +1 the console's key repeat: bits 0-3 rate, 4-5 delay (REPEAT; 6-7 refused)
IN_NEXT         = 7                    ; block: +1-8 get the next event, taken; A = its kind, 0 if none waits
IN_OPS          = 8

; Function 82's operations (L3, sound; revision 3, the card as a device,
; OOLIB interface 18: one clean table, grouped by job, renumbered before
; OODOS 1.0 on the owner's word), as 80's: X = 0, A is the operation; else
; A/X is a block, its +0 the operation. A = X = $FF for one that isn't, a
; block needed and not given, a part not claimed, an address refused (as 51's
; segment), or no revision 3 card; A = $FE, X = $FF (SN_BUSY) when the card
; doesn't answer in 100 ms, channel 2 is busy with the stream, or a load
; finds no DMA controller: try again later; A = $FD (SN_REFUSED), X = the card's error (SOUND_E_*) when the
; card refused the command. [part] is the claim (SC_*) an operation needs.
; A physical address is 3 bytes, a length 3 (0 refused) unless said. A
; load's source (SN_FIRMWARE, SN_TUNE, SN_SAMPLE, SN_EFFECTS, SN_MUSIC;
; interface 21) is an endpoint, 6 bytes (EP_*, function 83's): EP_RAM and a
; physical address, or EP_FILE, an open FCB and its first record; its lent
; buffer (4 bytes after the last field: +0-2 its physical address, even,
; +3 its size in 512-byte sectors, 1-8) is read only for a file. A file
; that ends first (a record past its end, a block never written): the
; card's transfer closed, A = 1; 33's 3 or 6 the same way.
SN_INFO         = 0                    ; A = the card's revision (3, or 0: none), X = its FEATURES; a block +1,
                                       ;   +2 those, +3 the parts (SC_*) no one has claimed
SN_CLAIM        = 1                    ; block: +1 the parts (SC_*), all of them or none
SN_RELEASE      = 2                    ; block: +1 the parts, each stopped and given back
SN_IDENTIFY     = 3                    ; block: +1-32 get IDENTIFY's 32 bytes (the firmware, the store, ...)
SN_FIRMWARE     = 4                    ; block: +1-6 the source, +7-9 the length, +10 0 a piece, 1 begin (+11-14
                                       ;   the image's length), 2 commit (FWRESULT awaited), +15-18 the buffer:
                                       ;   no claim, refused while any part is claimed
SN_TUNE         = 5                    ; block: +1-6 a .sid file's source, +7-9 its length, +10 a slot (0-3),
                                       ;   +11-14 the buffer: loaded by DMA, its header checked [SC_TUNE]
SN_PLAY         = 6                    ; block: +1 the slot, +2 the song (0 the file's), +3 flags (bit 0 PAL, bit 1
                                       ;   NTSC), +4-7 a length in ms (0 until stopped), +8-9 a fade in ms [SC_TUNE]
SN_STOP         = 7                    ; the tune stopped, its chips silenced [SC_TUNE]
SN_TPAUSE       = 8                    ; the tune held, its chips silent [SC_TUNE]
SN_TRESUME      = 9                    ; [SC_TUNE]
SN_TSTATUS      = 10                   ; block: +1-16 get TUNE_STATUS's 16 bytes
SN_TINFO        = 11                   ; block: +1 a slot, +2-105 get TUNE_INFO's 104 bytes
SN_STREAM       = 12                   ; block: +1 the codec, +2-3 the rate, +4 the format: a stream started
                                       ;   afresh, both buffers free [SC_STREAM]
SN_BUFFER       = 13                   ; block: +1-3 a physical address, +4-5 its length (0: 65,536): A = the
                                       ;   buffer it took (0 or 1), sent to the card by DMA when it asks [SC_STREAM]
SN_PAUSE        = 14                   ; [SC_STREAM]
SN_RESUME       = 15                   ; [SC_STREAM]
SN_SEEK         = 16                   ; the ring emptied and both buffers dropped, free; a stream SN_NEXT
                                       ;   queued closed [SC_STREAM]
SN_END          = 17                   ; no more data (EOF): what is in plays out [SC_STREAM]
SN_STATUS       = 18                   ; A = the state, X = the buffers free (EV_SBUFS); a block +1 those,
                                       ;   +3-4 the ring's room, +5-8 frames, +9-10 kbit/s, +11-12 underruns,
                                       ;   +13-14 the rate in Hz, +15 the last NEED's SNF_*, +16-19 its ms
                                       ;   buffered (SN_STATLEN bytes after +0) [SC_STREAM]
SN_STATLEN      = 19                   ; SN_STATUS's block after its +0
SN_NEXT         = 19                   ; block: +1 the codec, +2-3 the rate, +4 the format: the next stream
                                       ;   opened and queued behind the one playing; SN_BUFFER feeds the new one
                                       ;   from then on [SC_STREAM]
SN_SAMPLE       = 20                   ; block: +1 a slot, +2-7 the source, +8-10 the length, +11 the flags,
                                       ;   +12-13 the rate, +14-16 the loop's start, +17-19 its end, +20-23 the
                                       ;   buffer
SN_EFFECTS      = 21                   ; block: +1 the first effect, +2-7 the source, +8-10 the length, +11-14 the
                                       ;   buffer
SN_EFFECT       = 22                   ; block: +1 the effect, +2 the volume, +3 the pan, +4 the priority, +5-6
                                       ;   cents, +7 the chip: A = the voice handle
SN_ESTOP        = 23                   ; block: +1 a voice handle, 0 every effect voice
SN_MUSIC        = 24                   ; block: +1 a slot (0-31), +2-7 a note block's source, +8-10 its length, +11
                                       ;   MUSIC_PLAY's flags (bit 0 queued, bit 1 freed when done), +12-15 the
                                       ;   buffer [SC_MUSIC]
SN_MCTL         = 25                   ; block: +1 0 stop, 1 pause, 2 resume, 3 the threshold (+2 n) [SC_MUSIC]
SN_MSTATUS      = 26                   ; block: +1-24 get MUSIC_STATUS's 24 bytes
SN_BEEP         = 27                   ; block: +1-2 the pitch in Hz (20-20,000), +3-4 the length in ms: on the
                                       ;   card, returning when it has ended
SN_VOLUME       = 28                   ; block: +1 left, +2 right, the master volumes (255 unity)
SN_MIX          = 29                   ; block: +1 a source (0 tunes, 1 music, 2 effects, 3 streams, 4 the beep),
                                       ;   +2 its level (255 unity)
SN_EQ           = 30                   ; block: +1 a band (0 the preamp, 1-10) and +2 its gain; or +1 $FF and
                                       ;   +2-12 all eleven; or +1 $FE and +2 0 off, 1 on (else refused)
SN_VIS          = 31                   ; block: +1-98 get the vis page
SN_SIDREGS      = 32                   ; block: +1-50 get both SIDs' registers as last written
SN_LEVELS       = 33                   ; block: +1-10 get eight bands and the VU pair, for every source
SN_OPS          = 34
SN_BUSY         = $FE                  ; A when the card didn't answer, or channel 2 is busy (X $FF)
SN_REFUSED      = $FD                  ; A when the card refused (X its error)
SC_TUNE         = $01                  ; the parts: the tune player (the 6510 and the SIDs a tune holds),
SC_STREAM       = $02                  ;   the streams,
SC_MUSIC        = $04                  ;   music (bits 3-7: no part's yet; SN_CLAIM refuses them)

; Function 83's operations (L4, DMA and loading; video card revision 2,
; interface version 8: hw/oolib.md, "Video card revision 2"), as 80's: X =
; 0, A is the operation; else A/X is a block, its +0 the operation. A
; physical address is 3 bytes (function 73 makes one of a CPU address); a
; card address, in the video card's own memory (vmem.inc), 3 bytes too. A
; physical destination must be memory a DMA segment may reach (51) and not
; an aperture window that shows OODOS's card memory: slot 0's, $80000-$83FFF
; (the console's), nor slots 2 and 3's, $88000-$8FFFF; only slot 1's,
; $84000-$87FFF, is the program's; after DM_BANK8 (interface version 12,
; B7) bank 8 is the program's RAM, all of it. A card destination must be in
; the program's part, $040000-$1BFFFF; a card source anywhere in the fitted
; memory; the card operations (4, 7-10) need the DMA controller. A = X = $FF
; for one that isn't, a block needed and not given, or a refusal: nothing
; done; and for a transfer through the card's port that didn't end, only
; the pieces before it done. A length of 0 is 65,536.
DM_INFO         = 0                    ; A = the card's memory in 64 KB units (0: no video card), X =
                                       ;   the slots (4); a block +1, +2 those, +3 the slots' budget in
                                       ;   256-byte pages (4), +4 the pointer's sprite ($FF off), +5-12 the
                                       ;   W1 map: bit n & 7 of byte n / 8 set for each block n that OOLIB
                                       ;   may put in W1 now (block 1, the program's allocated blocks, 33
                                       ;   and 36-47; never 32, 34 or 35 but after DM_BANK8, when 32-39
                                       ;   are all in it), +13-14 the program's first card
                                       ;   page, +15-16 the page past its last (0, 0 with no card)
DM_LOAD         = 1                    ; block: +1-2 an open FCB, +3-5 its first record, +6-7 a count of
                                       ;   records (1-512), +8-10 the destination (physical): A = 0; 1 the
                                       ;   file ended or a block was never written; else 33's error. +6-7
                                       ;   rewritten with the records loaded
DM_COPY         = 2                    ; block: +1-3 the source, +4-6 the destination (physical), +7-8 the
                                       ;   length, by DMA, in the BDOS's time
DM_FILL         = 3                    ; block: +1 the byte, +2-4 the destination (physical), +5-6 the length
DM_VBSET        = 4                    ; block: +1 a slot (0-3), +2-4 the source (physical), +5-7 the
                                       ;   destination (card), +8-9 the length (1-1,024, the four 1,024 at
                                       ;   most; 0 frees it): copied through the card's port at the vertical
                                       ;   blank after the program sets the slot's EV_VBGO bit
DM_POINTER      = 5                    ; block: +1 a sprite (0-63; $FF off), +2 and +3 the hotspot: its X and
                                       ;   Y set from the mouse's at each vertical blank (a layout-2 area),
                                       ;   in the table SPRBASE names, when that is in the program's part;
                                       ;   +1 DM_PTRFULL + the sprite (interface version 14): the same, its
                                       ;   entry's byte 3 bit 7 set too (full resolution while SPRCTL's FULL
                                       ;   is set, hw/sprites640.md); 128-254 refused
DM_PTRFULL      = 64                   ; DM_POINTER's +1: DM_PTRFULL + a sprite, a full-resolution pointer
DM_CONSOLE      = 6                    ; the console's screen shown again, as the warm boot shows it
DM_VWRITE       = 7                    ; block: +1-3 the source (physical), +4-6 the destination (card),
                                       ;   +7-8 the length: through the card's port, by channel 1
DM_VREAD        = 8                    ; block: +1-3 the source (card), +4-6 the destination (physical),
                                       ;   +7-8 the length: the same, from the card
DM_VFILL        = 9                    ; block: +1 the byte, +2-4 the destination (card), +5-6 the length
DM_VCOPY        = 10                   ; block: +1-3 the source (card), +4-6 the destination (card), +7-8 the
                                       ;   length: card to card through aperture slots 2 and 3 (borrowed
                                       ;   inside the call, put back), forward: down over itself exact
DM_BANK8        = 11                   ; block (interface version 12; B7): bank 8, $80000-$8FFFF, the
                                       ;   program's RAM until the warm boot (MAP's AP8 cleared), and +1
                                       ;   WIN1H, +2 the block that put aperture slot 1's window in W1
                                       ;   ($0E, 1: $E04000; 0, 0 with no video card): A = 0.
DM_VFILLW       = 12                   ; block (interface version 13; hw/video640.md): +1-2 a word (low
                                       ;   byte first), +3-5 the destination (card), +6-7 the length in
                                       ;   bytes (0: 65,536): the low byte at the destination's even offsets
                                       ;   from it, the high byte at the odd, through the port at PSTEP 2
DM_MOVE         = 13                   ; block (interface version 21; the transfer framework): +1-3 the length in
                                       ;   bytes (0 refused), +4-9 the source and +10-15 the destination, each an
                                       ;   endpoint (EP_*: a kind, then 5 bytes by kind), +16-18 a lent buffer's
                                       ;   physical address and +19 its size in 512-byte sectors (1-8), read only
                                       ;   when the path needs one (video or a file to a file): A = 0; 1 the file
                                       ;   ended first; 3 or 6 as 33 gives them; a write's 2 (the drive full), 3,
                                       ;   5 or 6 as 34 gives them; $FE busy (X $FF), nothing done; A = X = $FF
                                       ;   refused, nothing done, or a port piece that didn't end. +1-3 rewritten
                                       ;   with the bytes moved
DM_OPS          = 14
EP_RAM          = 0                    ; an endpoint's kind: +1-3 a physical address (a source or a destination)
EP_FILE         = 1                    ;   +1-2 an open FCB, +3-5 its first record (a source or a destination: a
                                       ;   destination through the BDOS's random write, as 34's)
EP_VIDEO        = 2                    ;   +1-3 a card address: a source anywhere in the fitted memory, a
                                       ;   destination in the program's part
EP_SOUND        = 3                    ;   the sound card: only function 82's loads name it, never DM_MOVE
EP_OOAP         = 4                    ;   the OO-AP's vector memory: reserved (refused)
EP_LEN          = 6                    ; an endpoint's bytes
DM_PAGE0        = $0400                ; DM_INFO's +13-14 on a 2 MB card: the program's first card page
DM_PAGEEND      = $1C00                ;   and +15-16, the page past its last (Apple II mode's from there)
DM_SLOTS        = 4                    ; DM_INFO's X
DM_BUDGET       = 1024                 ; the slots' bytes, all four

; Function 85's operations (OODOS 0.23, OOLIB interface 22: the serial card's TL16C552A; laid out afresh):
; X = 0, A is the operation, COM1's (for SR_INFO, SR_STATUS and SR_FLUSH, as before); else A/X a block, +0
; the operation, +1 the port (0 COM1, 1 COM2), its parameters after. A = X = $FF for an operation that isn't
; one, a port that isn't fitted, or a value refused. Nothing waits: a caller times out itself (FT_DELAY, or
; the event area's EV_MS). The warm boot puts each port's line back as CHRTBL has TTY and TTY2.
SR_INFO         = 0                    ; A = the ports (SR_COM1 | SR_COM2; 0 no card), X = the ring's size less
                                       ;   1 (255); a block +1 those, +2 that, +3 a FIFO's bytes (16)
SR_STATUS       = 1                    ; the FIFO's bytes taken first; A = bytes waiting, X = SF_*; a block +2
                                       ;   waiting, +3 room, +4-5 lost, +6 SF_*, +7 SF_OVERRUN.. (cleared when a block
                                       ;   is told them; the register form keeps them),
                                       ;   +8 the transmit FIFO's room
SR_FLUSH        = 2                    ; the ring emptied, the lost count and errors 0, RTS up; A = X = 0
SR_SETLINE      = 3                    ; +2-3 the divisor of 115,200 (1: 115,200, 12: 9,600; 0 refused), +4 LCR's
                                       ;   bits 0-5 (SL_*; 6-7 refused), +5 flow (SL_NONE, SL_RTSCTS); A = X = 0
SR_GETLINE      = 4                    ; the same, read back into +2-5; A = X = 0
SR_MODEM        = 5                    ; +2 SM_DTR, SM_RTS (RTS by this only with flow off; other bits refused); A = the lines now
                                       ;   (SF_CTS, SF_DSR, SF_RI, SF_DCD), X = 0
SR_READ         = 6                    ; a byte, no wait: A = it and X = 0, or X = $FF with none waiting
SR_WRITE        = 7                    ; +2 the byte, no wait: A = 0 sent, 1 not (no room, or CTS low while DSR
                                       ;   is asserted, flow on); X = 0
SR_OPS          = 8
SR_COM1         = $01                  ; SR_INFO's ports: bit n port n
SR_COM2         = $02
SR_PORTS        = 2                    ; the ports there can be: 0 COM1, 1 COM2
SF_STOPPED      = $01                  ; SR_STATUS's +6 (and X): the ring full, the receiver stopped till read
SF_RTSHELD      = $02                  ;   RTS held low: the ring's room down to 48 (flow control on)
SF_CTS          = $10                  ;   the modem lines, asserted (MSR's bits 4-7): CTS
SF_DSR          = $20                  ;   DSR
SF_RI           = $40                  ;   RI
SF_DCD          = $80                  ;   DCD
SF_OVERRUN      = $02                  ; SR_STATUS's +7, the errors seen since the last block SR_STATUS (or flush):
SF_PARITY       = $04                  ;   a byte lost to the FIFO's overrun, a parity error, a framing
SF_FRAMING      = $08                  ;   error, a break (LSR's bits 1-4)
SF_BREAK        = $10
SL_5BITS        = $00                  ; SR_SETLINE's +4, LCR's bits: the data bits (5-8)
SL_6BITS        = $01
SL_7BITS        = $02
SL_8BITS        = $03
SL_2STOP        = $04                  ;   two stop bits (1.5 with 5 data bits)
SL_PARITY       = $08                  ;   parity on: odd,
SL_EVEN         = $10                  ;   or even,
SL_STICK        = $20                  ;   or stuck (mark with odd, space with even)
SL_NONE         = 0                    ; its +5: no flow control
SL_RTSCTS       = 1                    ;   RTS/CTS (COM1's at the warm boot)
SM_DTR          = $01                  ; SR_MODEM's +2
SM_RTS          = $02

; Function 78's operations (OODOS 0.16, interface 17; the random source on
; north bridge revision 3): X = 0, A is the operation; else A/X a block, +0
; the operation. A = X = $FF for one that isn't, or refused.
RN_INFO         = 0                    ; A = RS_* (0: no chip), X = 0
RN_FILL         = 1                    ; a block: +1 n (1-255), n bytes to +2 on; A = X = 0, or $FF $FF refused
RS_CHIP         = $01                  ; RN_INFO: a locked chip: a source
RS_UNLOCKED     = $02                  ; RN_INFO: a chip that isn't locked: no source
RS_FAULT        = $04                  ; RN_INFO: its last draw failed

; Function 50's BIOS functions (BIOS::DEVTBL and the rest)
.include "biosfn.inc"

; BDOS functions, in Y. CP/M 3's, then CP/M-86's memory functions, then
; OODOS's own from 72.
P_TERMCPM       = 0
C_READ          = 1
C_WRITE         = 2
A_READ          = 3
A_WRITE         = 4
L_WRITE         = 5
C_RAWIO         = 6
A_STATIN        = 7
A_STATOUT       = 8
C_WRITESTR      = 9                    ; the string ends with '$'
C_READSTR       = 10
C_STAT          = 11
S_BDOSVER       = 12
DRV_ALLRESET    = 13
DRV_SET         = 14
F_OPEN          = 15
F_CLOSE         = 16
F_SFIRST        = 17
F_SNEXT         = 18
F_DELETE        = 19
F_READ          = 20
F_WRITE         = 21
F_MAKE          = 22
F_RENAME        = 23
DRV_LOGINVEC    = 24
DRV_GET         = 25
F_DMAOFF        = 26
DRV_ALLOCVEC    = 27
DRV_SETRO       = 28
DRV_ROVEC       = 29
F_ATTRIB        = 30
DRV_DPB         = 31
F_USERNUM       = 32
F_READRAND      = 33
F_WRITERAND     = 34
F_SIZE          = 35
F_RANDREC       = 36
DRV_RESET       = 37
DRV_ACCESS      = 38                   ; MP/M's: here, as CP/M 3, nothing done, A = 0
DRV_FREEDRV     = 39                   ; MP/M's: here, as CP/M 3, nothing done, A = 0
F_WRITEZF       = 40
F_TESTWRITE     = 41                   ; MP/M's test and write: not supported, A = $FF, X = 0 (as CP/M 3)
F_LOCK          = 42
F_UNLOCK        = 43
F_MULTISEC      = 44
F_ERRMODE       = 45
DRV_SPACE       = 46
P_CHAIN         = 47
DRV_FLUSH       = 48
S_SCB           = 49
S_BIOS          = 50
F_DMASEG        = 51
F_DMAGET        = 52
MC_MAX          = 53
MC_ABSMAX       = 54
MC_ALLOC        = 55
MC_ABSALLOC     = 56
MC_FREE         = 57
MC_ALLFREE      = 58
P_LOAD          = 59
P_RSX           = 60
DRV_FREE        = 98
F_TRUNCATE      = 99
DRV_SETLABEL    = 100
DRV_GETLABEL    = 101
F_TIMEDATE      = 102
F_WRITEXFCB     = 103
T_SET           = 104
T_GET           = 105
F_PASSWD        = 106
S_SERIAL        = 107
P_CODE          = 108
C_MODE          = 109
C_DELIMIT       = 110
C_WRITEBLK      = 111
L_WRITEBLK      = 112
F_PARSE         = 152
O_VERSION       = 72                   ; OODOS's own
O_PHYSADDR      = 73
O_MOUNT         = 74
O_ROM           = 75                   ; leave OODOS for the ROM: A = 0 its monitor, 1 Apple II mode, 2 its diagnostics (X the options; interface 10), 3 Apple II mode with ROM A's image X (interface 11)
O_SECTOR        = 76                   ; an Apple disk's DOS 3.3 sector (6d)
O_ROMVER        = 77                   ; the ROM BIOS's version: A major, X minor; $FF $FF unknown (interface 9)
O_RANDOM        = 78                   ; the random source: the ATECC608B on north bridge revision 3 (interface 17)
O_FRAME         = 80                   ; frame and timing (OOLIB's first area: hw/oolib.md, L1)
O_INPUT         = 81                   ; input (OOLIB's second: hw/oolib.md, L2)
O_SOUND         = 82                   ; sound (OOLIB's third: hw/oolib.md, L3)
O_DMA           = 83                   ; DMA and loading (OOLIB's fourth: hw/oolib.md, L4)
O_SERIAL        = 85                   ; the serial card's two ports (OOLIB's sixth area, interface 16)

.endif

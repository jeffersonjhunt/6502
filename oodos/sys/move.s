; OODOS's transfers (the DMA campaign's transfer framework, hw/oodos.md, "OODOS 0.22"), in block 62's resident code
; (RES2, after the rest of block 62's code, so that nothing before it moves): W3 is block 62 in every BDOS and
; BIOS call, so the BDOS's file side (block 60, W1), the BIOS (block 61, W2) and the media block's drivers (58, W2)
; all reach it.
;
; DMAGO and DMA3W, memory to memory on channel 3: the one copy since OODOS 0.22 (before it, dmago.inc made two,
; block 61's and the media block's). Its callers: the BIOS (COPY's chunks, RDRUN for M:, crt.s's scroll and
; erase) and the media block's function 83.
;
; Cold boot runs in the CCP's block, 59, with W3 on it, so it reaches DMAGO's callers only through COLD62, its door
; (irq.s's CALL62 with X = R62_COLD, input.s's R62TAB): BINIT (its CRTINIT clears the screen), MFORMAT (M:'s
; directory, by COPY) and its own PUT (the console). After the boot W3 is 62 wherever the BIOS runs.

.setcpu "65C02"
.include "sys.inc"
.include "oodos.inc"
.include "vmem.inc"
.importzp SRCP, DSTP, DCOUNT           ; bios.s's
.importzp T0, T1, T2, T3, SG          ; the BDOS's (bdos.inc)
.importzp PA, PX, PP, FUNC             ; the BDOS's: the call (MVFAIL)
.import BINIT, MFORMAT, CLKINIT, RDRUN ; bios.s's
.import PGET, PPUT, SEGOK, OSWIN, W2OWN ; the BDOS's (block 60)
.import LDOPEN, LDSTEP, LDADV, LDEND, LDIOERR ; bdosfile.s's: the file side
.import WROPEN, WRSTEP, WRDONE         ; bdosfile.s's: the file side's writes
.import LFCB, LREC                     ; video.s's (SYSBSS): the file side's
.import PORTGO, CSRCOK, CDSTOK, VLEN, VLEFT ; video.s's (the media block): the video row's
.import CVA                            ; crt.s's: the aperture's bank for DMA
.import PIECE, CADR, CLEFT, DMODE, SDMA, XABORT ; sound.s's (the media block): the sound row's
.export DMAGO, COLD62, COLDCH
.export DMMOVE, MPORT, MVCOPY, MFILE, MLEN, MDONE, MSA, MDA, MDK
.export MVFAIL                         ; bdos.s's DERR's: a DM_MOVE's +1-3 after a physical error
.export MSK, MSE, XOPEN, ENGFAIL, SNSRC, SNBUF, MSOPEN, MSOUND, RAMSG ; function 82's loads (sound.s), DERR's

.segment "SYSBSS"
COLDCH:         .res    1              ; cold boot's PUT: its character, through the door (CALL62 uses A)
XOPEN:          .res    1              ; not 0: a function 82 load is in this call, the card's transfer open or
                                       ;   about to be (bdos.s's DERR and ABORT call ENGFAIL then)

.segment "RESBSS"
; The engine's (block 62, RESBSS: not in SYSBSS, which has little room)
MLEN:           .res    3              ; the bytes still to move
MSK:            .res    1              ; DM_MOVE's source: its kind (EP_*) and its +1-5,
MSE:            .res    EP_LEN - 1
MDK:            .res    1              ;   its destination (the file path's too: EP_RAM or EP_VIDEO)
MDE:            .res    EP_LEN - 1
MDONE:          .res    3              ; the bytes moved
MSA:            .res    3              ; the source's and the destination's addresses as a path goes (card
MDA:            .res    3              ;   addresses for video, physical ones for RAM)
MMODE:          .res    1              ; the port's path: channel 1's mode, the port's PCTL and PSTEP,
MPCTL:          .res    1
MSTEP:          .res    1
MPIECE:         .res    1              ;   and a piece's high byte (the video copy's too)
MFLAG:          .res    1              ; RAMCK's: bit 7 a destination
MRLEFT:         .res    1              ; the file path's: the record's bytes still to move (MWFILL's: to write)
MSLOT:          .res    2              ; aperture slot 3 as the file path found it
MBUF:           .res    3              ; the lent buffer: its physical address and its size in 512-byte
MBSZ:           .res    1              ;   sectors (1-8), a load's from a file (sound.s's SNBUF)
MREST:          .res    3              ; the paths through the buffer: the bytes after this buffer's worth
MCHUNK:         .res    2              ;   and this buffer's worth
MWP:            .res    3              ; the write side's source as it goes (physical)
MSREC:          .res    3              ; a file to a file: each file's next record between its turns
MDREC:          .res    3
MWROTE:         .res    3              ; a file to a file: the bytes written, while MDONE counts a read (MRDON)
MRDON:          .res    1              ; not 0: PFFILE's read side runs, MWROTE the bytes moved (MVFAIL's)
.assert MSK = MLEN + 3 && MSE = MSK + 1 && MDK = MSE + EP_LEN - 1 && MDE = MDK + 1, error, "DMMOVE reads +1-15 in one run"
.assert MDA = MSA + 3, error, "the addresses' helpers reach MDA from MSA"
DLEFT:          .res    2              ; DMAGO's bytes still to copy, less 1
DSAVE:          .res    4              ; and SRCP's and DSTP's +1-2 as it was given them
DPIECE:         .res    1              ; DMAGO's block's high byte: >DMA_CHUNK_W or >DMA_CHUNK_B

.segment "RES2"

; DCOUNT bytes (0: 65,536) from SRCP to DSTP, physical, by DMA channel 3, in block transfers of DMA_CHUNK_W bytes
; at most (words: SRCP and DSTP of one parity) or DMA_CHUNK_B (bytes), 4,096 cycles either way (the piece rule,
; sys.inc), each waited for: programmed stopped in channel 3's own block (revision 3: no SELECT, so nothing is
; saved, and an interrupt between blocks can't move what is set here; the master enable stays on); each given up
; after about 0.1 s. The CPU waits through a block transfer and can take no interrupt in it: blocks under a tick
; (7,159 cycles) let the tick due be taken between them, on time. Between blocks a pending interrupt is taken, if
; the caller has them on. A copy up over itself (crt.s's erase, a word at a time; DM_FILL's, a byte at a time) comes
; out as one transfer's would: each block starts where the last ended. DCOUNT, SRCP and DSTP are kept, as they were
; before the blocks: the addresses are stepped for each block and put back after (DSAVE). Uses A, X, Y.
DMAGO:          LDA     SRCP           ; the block: 4 KB with the two of one parity (words), 2 KB if not
                EOR     DSTP
                LSR     A
                LDA     #>DMA_CHUNK_W
                BCC     @piece
                LDA     #>DMA_CHUNK_B
@piece:         STA     DPIECE
                LDX     #1             ; the addresses' high two bytes kept: a block
@save:          LDA     SRCP + 1,X     ; steps only them
                STA     DSAVE,X
                LDA     DSTP + 1,X
                STA     DSAVE + 2,X
                DEX
                BPL     @save
                SEC
                LDA     DCOUNT
                SBC     #1
                STA     DLEFT
                LDA     DCOUNT + 1
                SBC     #0
                STA     DLEFT + 1      ; $FFFF: 65,536
@block:         LDA     #DMA_CH3       ; channel 3's own block: no SELECT to save
                STA     DMA_ABORT
                LDX     #2
@regs:          LDA     SRCP,X
                STA     DMA_ADDR + DMA_B3,X
                LDA     DSTP,X
                STA     DMA_DEST + DMA_B3,X
                DEX
                BPL     @regs
                LDA     DLEFT + 1
                CMP     DPIECE
                BCC     @last          ; a block's bytes or fewer left
                STZ     DMA_COUNT + DMA_B3
                LDA     DPIECE
                STA     DMA_COUNT + DMA_B3 + 1
                JSR     DMA3W
                SEC
                LDA     DLEFT + 1
                SBC     DPIECE
                STA     DLEFT + 1
                CLC
                LDA     SRCP + 1
                ADC     DPIECE
                STA     SRCP + 1
                BCC     @src
                INC     SRCP + 2
@src:           CLC
                LDA     DSTP + 1
                ADC     DPIECE
                STA     DSTP + 1
                BCC     @block
                INC     DSTP + 2
                BRA     @block
@last:          CLC
                LDA     DLEFT
                ADC     #1
                STA     DMA_COUNT + DMA_B3
                LDA     DLEFT + 1
                ADC     #0
                STA     DMA_COUNT + DMA_B3 + 1
                JSR     DMA3W
                LDX     #1
@back:          LDA     DSAVE,X
                STA     SRCP + 1,X
                LDA     DSAVE + 2,X
                STA     DSTP + 1,X
                DEX
                BPL     @back
                RTS
.assert <DMA_CHUNK_W = 0 && <DMA_CHUNK_B = 0, error, "DMAGO steps the addresses' middle bytes alone"

; Channel 3 started as programmed, memory to memory, and waited for: given up (stopped) after 65,536 polls. Only
; inside DMAGO's stretch.
DMA3W:          LDA     #DMA_M2M
                STA     DMA_MODE + DMA_B3
                LDA     #DMA_GO
                STA     DMA_CTRL + DMA_B3
                LDX     #0
                LDY     #0
@wait:          LDA     DMA_CTRL + DMA_B3
                LSR     A
                BCC     @done
                DEX
                BNE     @wait
                DEY
                BNE     @wait
                LDA     #DMA_CH3
                STA     DMA_ABORT
@done:          RTS

; Cold boot's door (irq.s's CALL62, X = R62_COLD; cold.s, in the CCP's block, with W3 on it): Y one of the C62_*
; (sys.inc), the routine run with W3 on block 62, so that what it calls reaches DMAGO. W2 is block 61 then (OOLDR's).
COLD62:         TYA
                TAX
                JMP     (C62TAB,X)
C62TAB:         .word   CLKINIT, BINIT, MFORMAT, COLDPUT
.assert C62_CLK = 0 && C62_BINIT = 2 && C62_MFMT = 4 && C62_PUT = 6, error, "C62TAB is in sys.inc's C62_* order"

; Cold boot's PUT: COLDCH to the console, by the jump table's CONOUT.
COLDPUT:        LDA     COLDCH
                JMP     JT(BIOS::CONOUT)

; ---------------------------------------------------------------------------
; The engine (the transfer framework, function 83's DM_MOVE and its shorthands; the DMA campaign's branch (b)). A
; source and a destination, each an endpoint (oodos.inc's EP_*), and a length in bytes: the engine checks both
; ends, finds the path, tests the channels it needs (ACTIVE), and runs it a piece at a time. Each path's own
; routine is entered directly by the shorthands (video.s), which keep their blocks and their checks:
;
;   RAM to RAM            MEMRUN: DMAGO, channel 3 (DM_COPY calls DMAGO itself)
;   RAM to and from video MPORT: fly-by through the card's port on channel 1, each piece armed and masked
;                         (DM_VWRITE, DM_VREAD; DM_VFILL and DM_VFILLW's passes, a held source)
;   video to video        MVCOPY: memory to memory through aperture slots 2 and 3, borrowed (DM_VCOPY)
;   a file to RAM, video  MFILE: the file side's steps (bdosfile.s), whole sectors straight to the destination
;                         on channel 0 (RDRUN), other records from the BDOS's buffer by DMAGO; video by aperture
;                         slot 3, borrowed for each, unmasked (DM_LOAD)
;
; Every path is entered with W2 and W2OWN on the media block (function 83's thunk), and leaves them there: the
; file path moves them to the BIOS's block for the file side, as the BDOS runs, and puts them back before it
; returns into the media block. The paths are never an interrupt's.

; DMMOVE, DM_MOVE (video.s's DM_MOVEX; PP at the block's +1): carry clear, A the result (0; 1 the file ended first; 3 or 6
; as 33) and MDONE the bytes moved, the path run; carry set, nothing done, A = $FE and X = $FF busy, A = X = $FF
; refused. In DM_MOVE a kind is EP_RAM, EP_FILE (a source: as a destination from F4) or EP_VIDEO; EP_SOUND is
; only function 82's, and EP_OOAP is reserved.
DMMOVE:         LDX     #0
@blk:           JSR     PGET           ; +1-3 the length, +4-15 the endpoints
                STA     MLEN,X
                INX
                CPX     #3 + 2 * EP_LEN
                BNE     @blk
                STZ     MDONE
                STZ     MDONE + 1
                STZ     MDONE + 2
                STZ     MRDON
                LDA     DMA_ID         ; every path's bytes go by DMA
                CMP     #DMA_ID_V3
                BNE     MREFUSE
                LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BEQ     MREFUSE
                LDA     MDK
                CMP     #MKINDS
                BCS     MREFUSE
                LDA     MSK
                CMP     #MKINDS
                BCS     MREFUSE
                ASL     A              ; the path: MPATHS[source x MKINDS + destination]
                ADC     MSK            ; (carry clear: the kind under MKINDS)
                ADC     MDK
                TAX
                LDA     MPATHS,X
                BEQ     MREFUSE
                TAX
                JMP     (MPJUMP - 2,X)
MKINDS          = 3                    ; EP_RAM, EP_FILE, EP_VIDEO
.assert EP_RAM = 0 && EP_FILE = 1 && EP_VIDEO = 2 && MKINDS = 3, error, "MPATHS is by EP_RAM, EP_FILE, EP_VIDEO"
MPATHS:         .byte   2, 14, 4       ; from RAM: to RAM, a file, video
                .byte   8, 18, 10      ; from a file: to RAM, a file, video
                .byte   6, 16, 12      ; from video: to RAM, a file, video
MPJUMP:         .word   PMEM, PPORTW, PPORTR, PFRAM, PFVID, PVCOPY, PRFILE, PVFILE, PFFILE

MREFUSE:        LDA     #$FF
                TAX
                SEC
                RTS
MBUSY:          LDA     #$FE
                LDX     #$FF
                SEC
                RTS
; Carry set (busy: MBUSY's) if a channel of A's (DMA_CH*) is running.
MCHAN:          AND     DMA_ACTIVE
                CLC
                BEQ     @free
                SEC
@free:          RTS
MOK:            LDA     #0
                TAX
                CLC
                RTS

; RAM to RAM.
PMEM:           JSR     SRCRAM
                BCS     MREFUSE
                JSR     DSTRAM
                BCS     MREFUSE
                LDA     #DMA_CH3
                JSR     MCHAN
                BCS     MBUSY
                LDX     #2
@a:             LDA     MSE,X
                STA     SRCP,X
                LDA     MDE,X
                STA     DSTP,X
                DEX
                BPL     @a
                JSR     MEMRUN
                BRA     MOK
; RAM to video, through the port.
PPORTW:         JSR     SRCRAM
                BCS     MREFUSE
                JSR     DSTVID
                BCS     MREFUSE
                LDA     #DMA_CH1
                JSR     MCHAN
                BCS     MBUSY
                LDX     #2
@a:             LDA     MSE,X          ; SRCP physical, DSTP the card's
                STA     SRCP,X
                LDA     MDE,X
                STA     DSTP,X
                DEX
                BPL     @a
                LDA     #DMA_DEMAND_OUT
                LDX     #VIDEO_PCTL_DRQ
MPORT1:         JSR     MPORTN
                BCC     MOK
                LDA     #$FF           ; a piece that didn't end: refused, the pieces before it done
                TAX
                CLC
                RTS
; Video to RAM, through the port.
PPORTR:         JSR     SRCVID
                BCS     MREFUSE
                JSR     DSTRAM
                BCS     MREFUSE
                LDA     #DMA_CH1
                JSR     MCHAN
                BCS     MBUSY
                LDX     #2
@a:             LDA     MDE,X          ; SRCP physical (the destination), DSTP the card's
                STA     SRCP,X
                LDA     MSE,X
                STA     DSTP,X
                DEX
                BPL     @a
                LDA     #DMA_DEMAND_IN
                LDX     #VIDEO_PCTL_DRQ | VIDEO_PCTL_FROM
                BRA     MPORT1
; Video to video.
PVCOPY:         JSR     SRCVID
                BCS     @no
                JSR     DSTVID
                BCS     @no
                LDA     #DMA_CH3
                JSR     MCHAN
                BCS     @busy
                LDX     #2
@a:             LDA     MSE,X
                STA     MSA,X
                LDA     MDE,X
                STA     MDA,X
                DEX
                BPL     @a
                JSR     MVCOPY
                JMP     MOK
@no:            JMP     MREFUSE
@busy:          JMP     MBUSY
; A file to RAM, or to video.
PFRAM:          JSR     DSTRAM
                BRA     PFILE
PFVID:          JSR     DSTVID
PFILE:          BCS     @no
                LDA     #DMA_CH0 | DMA_CH3 ; the SD card's and M:'s and the records'
                JSR     MCHAN
                BCS     @busy
                LDX     #4
@fcb:           LDA     MSE,X          ; +1-2 the FCB, +3-5 the record
                STA     LFCB,X
                DEX
                BPL     @fcb
                LDX     #2
@a:             LDA     MDE,X
                STA     MDA,X
                DEX
                BPL     @a
                JSR     MFILE
                LDX     #0
                CLC
                RTS
@no:            JMP     MREFUSE
@busy:          JMP     MBUSY
.assert LREC = LFCB + 2, lderror, "PFILE copies the FCB and the record in one run"

; The endpoints' checks: carry set if refused. SRCRAM and DSTRAM: MSE's or MDE's MLEN bytes all memory a DMA
; segment may reach (51: SEGOK, 64 KB at a time), and for a destination none of an aperture window that shows
; OODOS's card memory (OSWIN). SRCVID and DSTVID: MSE's or MDE's MLEN bytes all in the fitted card memory, and for a
; destination in the program's part (CSRCOK, CDSTOK; with no video card or no DMA controller, refused).
SRCRAM:         LDX     #MSE - MSE
                CLC
                BRA     RAMCK
DSTRAM:         LDX     #MDE - MSE
                SEC
RAMCK:          ROR     MFLAG
                JSR     MSG
                BRA     RAMGO
; SG's MLEN bytes (24 bits, not 0) checked as a source (sound.s's SN_BUFFER). SG kept, as RAMCK keeps it.
RAMSG:          CLC
                ROR     MFLAG
RAMGO:          LDA     SG + 2
                PHA
                JSR     @run
                PLA                    ; (the carry kept)
                STA     SG + 2
                RTS
@run:           LDX     MLEN + 2       ; whole 64 KBs first (SEGOK and OSWIN keep X)
                BEQ     @tail
@whole:         LDA     #$FF
                TAY
                JSR     SEGOK
                BCS     @out
                BIT     MFLAG
                BPL     @next
                LDA     #$FF
                TAY
                JSR     OSWIN
                BCS     @out
@next:          INC     SG + 2
                DEX
                BNE     @whole
@tail:          LDA     MLEN
                ORA     MLEN + 1
                CLC
                BEQ     @out
                JSR     @last
                JSR     SEGOK
                BCS     @out
                BIT     MFLAG
                BPL     @out
                JSR     @last
                JMP     OSWIN
@out:           RTS
@last:          LDA     MLEN           ; A/Y: the rest less 1, its last byte's offset
                SEC
                SBC     #1
                PHA
                LDA     MLEN + 1
                SBC     #0
                TAY
                PLA
                RTS
SRCVID:         LDX     #MSE - MSE
                JSR     VIDCK
                JMP     CSRCOK
DSTVID:         LDX     #MDE - MSE
                JSR     VIDCK
                JMP     CDSTOK
VIDCK:          JSR     MSG            ; VLEN (video.s's, 24 bits here): the length less 1
                SEC
                LDA     MLEN
                SBC     #1
                STA     VLEN
                LDA     MLEN + 1
                SBC     #0
                STA     VLEN + 1
                LDA     MLEN + 2
                SBC     #0
                STA     VLEN + 2
                RTS
; SG = the endpoint's address at MSE + X.
MSG:            LDA     MSE,X
                STA     SG
                LDA     MSE + 1,X
                STA     SG + 1
                LDA     MSE + 2,X
                STA     SG + 2
                RTS

; SRCP to DSTP, physical, MLEN bytes, by DMAGO (64 KB a call at most). MDONE on by them.
MEMRUN:         LDA     MLEN + 2
                BEQ     @last
                STZ     DCOUNT         ; 65,536
                STZ     DCOUNT + 1
                JSR     DMAGO
                INC     SRCP + 2
                INC     DSTP + 2
                DEC     MLEN + 2
                INC     MDONE + 2
                BRA     MEMRUN
@last:          LDA     MLEN
                STA     DCOUNT
                ORA     MLEN + 1
                BEQ     @done
                LDA     MLEN + 1
                STA     DCOUNT + 1
                JSR     DMAGO
                JMP     MADV
@done:          RTS

; DCOUNT = A pages (256 bytes each), or MLEN if that is less.
MCOUNT:         STA     T0
                LDA     MLEN + 2
                BNE     @full
                LDA     MLEN + 1
                CMP     T0
                BCS     @full
                LDA     MLEN
                STA     DCOUNT
                LDA     MLEN + 1
                STA     DCOUNT + 1
                RTS
@full:          STZ     DCOUNT
                LDA     T0
                STA     DCOUNT + 1
                RTS

; MLEN less DCOUNT (1-65,535), MDONE more; Z set when none is left.
MADV:           SEC
                LDA     MLEN
                SBC     DCOUNT
                STA     MLEN
                LDA     MLEN + 1
                SBC     DCOUNT + 1
                STA     MLEN + 1
                BCS     @done
                DEC     MLEN + 2
@done:          CLC
                LDA     MDONE
                ADC     DCOUNT
                STA     MDONE
                LDA     MDONE + 1
                ADC     DCOUNT + 1
                STA     MDONE + 1
                BCC     @left
                INC     MDONE + 2
@left:          LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                RTS

; SRCP (physical) and DSTP (card) on, VLEFT bytes (video.s's, 0: 65,536) through the video card's port by channel
; 1, A its mode and X the port's PCTL, Y its step (1, or 2: DM_VFILLW's passes, each piece's card address on by twice
; its bytes): in pieces of PORT_PIECE_W at most (words: channel 1's CARD is $19, WIDE) or, for a fill (HOLD moves
; bytes), PORT_PIECE_B, 2,048 cycles either way (the piece rule for a masked piece, sys.inc), each masked, the port
; and the channel set for it (video.s's PORTGO), so that the frame handler's copies may come between and never meet
; the port half set. Carry set if a piece didn't end (PORTGO), the pieces after it not run, VLEFT the bytes left
; with it; clear when all ran, VLEFT 0. The shorthands' one count (DM_VWRITE, DM_VREAD, DM_VFILL, DM_VFILLW), in
; the video row's own variable, so that a short call (GW-BASIC's PEEK and POKE of its screen page) pays little more
; than it did before the engine; DM_MOVE's MPORTN gives it 64 KB at a time. W2 on the media block.
PORT_PIECE_W    = 4096                 ; words, a cycle each (the port takes a word as two PDATA accesses)
PORT_PIECE_B    = 2048                 ; bytes: a fill
.assert PORT_PIECE_W / 2 <= PIECE_MASKED && PORT_PIECE_B <= PIECE_MASKED, error, "a port piece is masked"
.assert <PORT_PIECE_W = 0 && <PORT_PIECE_B = 0, error, "the port's pieces are whole pages"
MPORT:          STA     MMODE
                STX     MPCTL
                STY     MSTEP
                AND     #DMA_HOLD      ; the piece: words, or a fill's bytes
                BEQ     @words
                LDA     #>PORT_PIECE_B
                BRA     @size
@words:         LDA     #>PORT_PIECE_W
@size:          STA     MPIECE
@piece:         LDA     VLEFT + 1      ; this piece: MPIECE pages, or what is left
                BEQ     @last          ; (0: 65,536 left, a whole piece)
                CMP     MPIECE
                BCC     @last
                STZ     DCOUNT
                LDA     MPIECE
                STA     DCOUNT + 1
                BRA     @go
@last:          LDA     VLEFT
                ORA     VLEFT + 1
                BEQ     @full
                LDA     VLEFT
                STA     DCOUNT
                LDA     VLEFT + 1
                STA     DCOUNT + 1
                BRA     @go
@full:          STZ     DCOUNT
                LDA     MPIECE
                STA     DCOUNT + 1
@go:            PHP
                SEI
                LDX     #2             ; channel 1's own block
@regs:          LDA     SRCP,X
                STA     DMA_ADDR + DMA_B1,X
                LDA     DSTP,X
                STA     VIDEO_PADDR,X
                DEX
                BPL     @regs
                LDA     DCOUNT
                STA     DMA_COUNT + DMA_B1
                LDA     DCOUNT + 1
                STA     DMA_COUNT + DMA_B1 + 1
                LDA     MSTEP
                STA     VIDEO_PSTEP
                STZ     VIDEO_PSTEP + 1
                LDA     MMODE
                LDX     MPCTL
                JSR     PORTGO
                BCS     @late
                PLP
                LDY     MSTEP          ; on by the piece, times the step: the card's address
@step:          CLC
                LDA     DSTP
                ADC     DCOUNT
                STA     DSTP
                LDA     DSTP + 1
                ADC     DCOUNT + 1
                STA     DSTP + 1
                BCC     @stepped
                INC     DSTP + 2
@stepped:       DEY
                BNE     @step
                LDA     MMODE          ; and the physical one, unless held (a fill)
                AND     #DMA_HOLD
                BNE     @left
                CLC
                LDA     SRCP
                ADC     DCOUNT
                STA     SRCP
                LDA     SRCP + 1
                ADC     DCOUNT + 1
                STA     SRCP + 1
                BCC     @left
                INC     SRCP + 2
@left:          SEC
                LDA     VLEFT
                SBC     DCOUNT
                STA     VLEFT
                LDA     VLEFT + 1
                SBC     DCOUNT + 1
                STA     VLEFT + 1
                ORA     VLEFT
                BEQ     @end
                JMP     @piece
@end:           CLC
                RTS
@late:          PLP                    ; a piece that didn't end: carry set
                SEC
                RTS

; DM_MOVE's port path: MLEN bytes by MPORT at step 1, 64 KB a call at most, A the mode and X the PCTL. Carry set if a
; piece didn't end. MDONE the bytes moved: each call's, less what it left when a piece didn't end.
MPORTN:         STA     MMODE
                STX     MPCTL
@call:          LDA     MLEN           ; this call's: 65,536 while MLEN has more, else MLEN
                STA     VLEFT
                STA     DCOUNT
                LDA     MLEN + 1
                STA     VLEFT + 1
                STA     DCOUNT + 1
                LDA     MLEN + 2
                BEQ     @last
                STZ     VLEFT
                STZ     VLEFT + 1
                DEC     MLEN + 2
                INC     MDONE + 2
                BRA     @go
@last:          STZ     MLEN
                STZ     MLEN + 1
                JSR     MDONEUP
@go:            LDA     MMODE
                LDX     MPCTL
                LDY     #1
                JSR     MPORT
                BCS     @late
                LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BNE     @call
                RTS                    ; (carry clear: MPORT's)
@late:          SEC                    ; the bytes it left (VLEFT; 0: 65,536) back off MDONE
                LDA     MDONE
                SBC     VLEFT
                STA     MDONE
                LDA     MDONE + 1
                SBC     VLEFT + 1
                STA     MDONE + 1
                BCS     @dec
                DEC     MDONE + 2
@dec:           LDA     VLEFT
                ORA     VLEFT + 1
                BNE     @no
                DEC     MDONE + 2
@no:            SEC
                RTS
; MDONE more by DCOUNT.
MDONEUP:        CLC
                LDA     MDONE
                ADC     DCOUNT
                STA     MDONE
                LDA     MDONE + 1
                ADC     DCOUNT + 1
                STA     MDONE + 1
                BCC     @done
                INC     MDONE + 2
@done:          RTS

; MSA to MDA, card addresses, MLEN bytes: a piece at a time, none crossing a bank of either, the source's bank in
; aperture slot 2 and the destination's in slot 3, by DMAGO from one window to the other, masked, the slots put
; back after each. A piece is VC_PIECE_W with the two of one parity (words), else VC_PIECE_B (bytes): masked, so
; it keeps the masked piece's bound, 2,048 cycles; within DMAGO's block, so DMAGO runs it as one. Forward: a copy
; down over itself comes out exact. MDONE on by each piece. W2 on the media block.
VC_PIECE_W      = 2048
VC_PIECE_B      = 1024
.assert VC_PIECE_W / 2 * 2 <= PIECE_MASKED && VC_PIECE_B * 2 <= PIECE_MASKED, error, "DM_VCOPY's piece is masked"
.assert VC_PIECE_W <= DMA_CHUNK_W && VC_PIECE_B <= DMA_CHUNK_B, error, "DMAGO runs a DM_VCOPY piece as one block"
MVCOPY:         LDA     MSA            ; the piece, by the parities (both move on alike)
                EOR     MDA
                LSR     A
                LDA     #>VC_PIECE_W
                BCC     @size
                LDA     #>VC_PIECE_B
@size:          STA     MPIECE
@piece:         LDA     MPIECE
                JSR     MCOUNT
                LDX     #MSA - MSA
                JSR     BANKLIM
                LDX     #MDA - MSA
                JSR     BANKLIM
                LDA     MSA            ; the windows: slots 2 and 3's + the offsets (CVA the bank)
                STA     SRCP
                LDA     MSA + 1
                AND     #$3F
                ORA     #>(VM_APERTURE + 2 * VM_BANK)
                STA     SRCP + 1
                LDA     CVA
                STA     SRCP + 2
                JSR     MWIN3
                PHP
                SEI
                LDX     #3
@save:          LDA     VIDEO_SLOT2,X
                PHA
                DEX
                BPL     @save
                LDX     #MSA - MSA
                LDY     #0
                JSR     SLOTSET
                LDX     #MDA - MSA
                LDY     #2
                JSR     SLOTSET
                JSR     DMAGO
                LDX     #0
@back:          PLA
                STA     VIDEO_SLOT2,X
                INX
                CPX     #4
                BNE     @back
                PLP
                LDX     #MSA - MSA
                JSR     MSTEPA
                LDX     #MDA - MSA
                JSR     MSTEPA
                JSR     MADV
                BNE     @piece
                RTS
.assert VIDEO_SLOT3 = VIDEO_SLOT2 + 2, error, "MVCOPY keeps slots 2 and 3 as four bytes"
.assert ((VM_APERTURE + 2 * VM_BANK) & $3FFF) = 0 && ((VM_APERTURE + 3 * VM_BANK) & $3FFF) = 0, error, "the windows on banks"

; The video row's: DCOUNT no more than the bytes from the card address at MSA + X to its bank's end (an aperture
; slot shows a 16 KB bank).
BANKLIM:        JSR     BANKLEFT
                LDA     T0
                CMP     DCOUNT
                LDA     T1
                SBC     DCOUNT + 1
                BCS     @keep
                LDA     T0
                STA     DCOUNT
                LDA     T1
                STA     DCOUNT + 1
@keep:          RTS
; T0/T1 = $4000 - (the card address at MSA + X AND $3FFF): its bank's bytes left, 1-16,384.
BANKLEFT:       SEC
                LDA     #0
                SBC     MSA,X
                STA     T0
                LDA     MSA + 1,X
                AND     #$3F
                STA     T1
                LDA     #>VM_BANK
                SBC     T1
                STA     T1
                RTS
; Aperture slot Y / 2 + 2 (Y 0 slot 2, 2 slot 3) on the bank of the card address at MSA + X: the address / $4000,
; its top two bytes shifted, 10 bits.
SLOTSET:        LDA     MSA + 1,X
                ASL     A
                LDA     MSA + 2,X
                ROL     A
                STA     T0
                LDA     #0
                ROL     A
                STA     T1
                LDA     MSA + 1,X
                ASL     A
                ASL     A
                LDA     T0
                ROL     A
                STA     VIDEO_SLOT2,Y
                LDA     T1
                ROL     A
                STA     VIDEO_SLOT2 + 1,Y
                RTS
; DSTP = slot 3's window's address for the card address MDA.
MWIN3:          LDA     MDA
                STA     DSTP
                LDA     MDA + 1
                AND     #$3F
                ORA     #>(VM_APERTURE + 3 * VM_BANK)
                STA     DSTP + 1
                LDA     CVA
                STA     DSTP + 2
                RTS
; The address at MSA + X on by DCOUNT.
MSTEPA:         CLC
                LDA     MSA,X
                ADC     DCOUNT
                STA     MSA,X
                LDA     MSA + 1,X
                ADC     DCOUNT + 1
                STA     MSA + 1,X
                BCC     @done
                INC     MSA + 2,X
@done:          RTS

; LFCB's file from its record LREC to MDK's destination, MDA (EP_RAM: a physical address; EP_VIDEO: a card
; address), MLEN bytes, by the file side's steps (bdosfile.s's LDOPEN, LDSTEP, LDADV, LDEND, in block 60, with W2
; and W2OWN on the BIOS's block, as the BDOS runs: put back on the media block before this returns into it). A run
; of whole sectors goes straight to the destination by the BIOS's RDRUN (channel 0; DMAGO for M:), a record from
; the BDOS's buffer by DMAGO; only the length's bytes are moved, the rest of the last record dropped. To video, by
; aperture slot 3, borrowed for each run or record and put back after it, unmasked (no interrupt touches slots 2
; and 3): no run or record crosses a 16 KB bank, and a run is 4 sectors at most (2 KB, 2,048 cycles on channel 0,
; the masked bound). A physical error ends the call (Disk I/O, DERR) with the slot put back. A = 0; 1 the file
; ended first; 3 or 6 as 33. MDONE on by the bytes moved. LDONE the records.
MVRUN           = 16                   ; a run's records at most into slot 3: 4 sectors
.assert MVRUN / 4 * 512 <= PIECE_MASKED, error, "an SD run into the aperture keeps the masked bound"
MFILE:          JSR     MFOPEN
                JSR     MFFILL
                JMP     MFEND
; The file side opened (LDOPEN), W2 and W2OWN on the BIOS's block; slot 3 as it is kept (for video; read, harmless,
; else).
MFOPEN:         LDA     #BIOS_BLOCK
                STA     W2OWN
                STA     NB_WIN2
                JSR     LDOPEN
                LDA     VIDEO_SLOT3
                STA     MSLOT
                LDA     VIDEO_SLOT3 + 1
                STA     MSLOT + 1
                RTS
; MLEN bytes to MDA, a step at a time: A = 0 when they have all gone (MLEN 0), else the file's end (1, 3 or 6),
; MLEN what was left. W2 and W2OWN on the BIOS's block.
MFFILL:
@step:          LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BNE     @more
                JMP     @all
@more:          JSR     MRUNCAP
                JSR     LDSTEP
                BCC     @got
                JMP     @end           ; 1, 3 or 6
@got:           TXA
                BNE     @rec
                JSR     @runlen        ; a run: T2 sectors, from BW1, the drive selected
                JSR     MDEST
                LDX     #2
@d:             LDA     DSTP,X         ; RDRUN's destination is SRCP
                STA     SRCP,X
                DEX
                BPL     @d
                LDA     #BIOS_BLOCK    ; (GETBUF moves W2)
                STA     NB_WIN2
                LDA     T2
                JSR     RDRUN
                PHA
                JSR     MUNSLOT
                PLA
                BEQ     @ran
                JMP     LDIOERR        ; the slot back first
@ran:           JSR     @runlen
                LDA     T2             ; 4 records a sector
                ASL     A
                ASL     A
                JSR     LDADV
                LDX     #MDA - MSA
                JSR     MSTEPA
                JSR     MADV
                BRA     @step
@rec:           LDA     #128           ; a record, SRCP its physical address: MLEN's bytes of it at most
                LDX     MLEN + 2
                BNE     @rlen
                LDX     MLEN + 1
                BNE     @rlen
                CMP     MLEN
                BCC     @rlen
                LDA     MLEN
@rlen:          STA     MRLEFT
@part:          LDA     MRLEFT
                STA     DCOUNT
                STZ     DCOUNT + 1
                LDA     MDK
                CMP     #EP_VIDEO
                BNE     @go
                LDX     #MDA - MSA     ; to its bank's end at most
                JSR     BANKLIM
@go:            JSR     MDEST
                JSR     DMAGO
                JSR     MUNSLOT
                CLC
                LDA     SRCP
                ADC     DCOUNT
                STA     SRCP
                BCC     @src
                INC     SRCP + 1
@src:           SEC
                LDA     MRLEFT
                SBC     DCOUNT
                STA     MRLEFT
                LDX     #MDA - MSA
                JSR     MSTEPA
                JSR     MADV
                LDA     MRLEFT
                BNE     @part          ; the rest of a record a bank's end cut
                LDA     #1
                JSR     LDADV
                JMP     @step
@all:           LDA     #0
@end:           RTS
@runlen:        STZ     DCOUNT         ; T2 sectors' bytes
                LDA     T2
                ASL     A
                STA     DCOUNT + 1
                RTS
; The file side's end: the FCB back (LDEND), W2 and W2OWN on the media block again. A kept.
MFEND:          JSR     LDEND
MEDIA2:         LDX     #MEDIA_BLOCK
                STX     W2OWN
                STX     NB_WIN2
                RTS

; A = the records LDSTEP's run may take: the whole records MLEN holds (255 at most); to video MVRUN at most, and
; no more than the destination's bank has.
MRUNCAP:        LDA     MLEN + 2
                BNE     @max
                LDA     MLEN + 1
                BMI     @max           ; 32 KB or more: 255
                LDA     MLEN           ; MLEN / 128
                ASL     A
                LDA     MLEN + 1
                ROL     A
                BRA     @have
@max:           LDA     #$FF
@have:          LDX     MDK
                CPX     #EP_VIDEO
                BNE     @done
                CMP     #MVRUN
                BCC     @bank
                LDA     #MVRUN
@bank:          PHA
                LDX     #MDA - MSA     ; the bank's whole records left: T0/T1 / 128
                JSR     BANKLEFT
                ASL     T0
                ROL     T1
                PLA
                CMP     T1
                BCC     @done
                LDA     T1
@done:          RTS

; DSTP = the file path's destination for DCOUNT bytes: MDA (RAM), or slot 3's window with slot 3 on MDA's bank
; (video). MUNSLOT: slot 3 back as the path found it (video).
MDEST:          LDA     MDK
                CMP     #EP_VIDEO
                BEQ     @vid
                LDX     #2
@c:             LDA     MDA,X
                STA     DSTP,X
                DEX
                BPL     @c
                RTS
@vid:           LDX     #MDA - MSA
                LDY     #2
                JSR     SLOTSET
                JMP     MWIN3
MUNSLOT:        LDA     MDK
                CMP     #EP_VIDEO
                BNE     @done
                LDA     MSLOT
                STA     VIDEO_SLOT3
                LDA     MSLOT + 1
                STA     VIDEO_SLOT3 + 1
@done:          RTS

; ---------------------------------------------------------------------------
; The sound row (EP_SOUND, only function 82's loads name it: sound.s's LOAD and SN_FIRMWARE's pieces). sound.s keeps
; the busy test (C2ON, SDPEND), XBUSY, the record and the row's close (XFERDONE awaited, XDONE, XST) and abort
; (XABORT); the engine moves the data: from RAM (EP_RAM) by channel 2 into the card's DATA (sound.s's PIECE, a piece at
; a time, each waited for), or from a file (EP_FILE) through the lent buffer, a buffer's worth at a time: the file
; side's steps into the buffer, then the buffer into DATA.

; SNSRC: the load's source (MSK, MSE) and length (MLEN) checked: carry set if refused: MLEN 0, a kind not EP_RAM or
; EP_FILE, or RAM's not all memory a DMA segment may reach (51: SRCRAM).
SNSRC:          LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BEQ     @no
                LDA     MSK
                CMP     #EP_FILE
                BEQ     @ok            ; (carry set: CMP equal)
                CMP     #EP_RAM
                BNE     @no
                JMP     SRCRAM
@ok:            CLC
                RTS
@no:            SEC
                RTS

; SNBUF: a load from a file's lent buffer: its 4 bytes from the block (PP on), +0-2 its physical address (MBUF), +3
; its size in sectors (MBSZ), then checked: carry set if refused. Nothing read for a RAM source. The buffer rule: 1-8
; sectors; an even address (every piece word-aligned); memory a DMA segment may reach (51: SEGOK) and no aperture
; window that shows OODOS's card memory (OSWIN), as a destination is; and not over the FCB, which the file side reads
; and writes in the call (BUFFCB).
SNBUF:          LDA     MSK
                CMP     #EP_FILE
                BEQ     BUFRD
                CLC
                RTS
; BUFRD: the lent buffer's 4 bytes from the block (PP on), then checked (BUFOK): carry set if refused. A file end's
; FCB (the source's, the destination's) is the one the buffer mustn't meet (BUFFCB).
BUFRD:          LDX     #0
@get:           JSR     PGET
                STA     MBUF,X
                INX
                CPX     #4
                BNE     @get
BUFOK:          LDA     MBSZ           ; 1-8
                BEQ     @no
                CMP     #9
                BCS     @no
                LDA     MBUF           ; even
                LSR     A
                BCS     @no
                LDX     #2
@sg:            LDA     MBUF,X
                STA     SG,X
                DEX
                BPL     @sg
                JSR     @size          ; A/Y: its size less 1
                JSR     SEGOK
                BCS     @done
                JSR     @size
                JSR     OSWIN
                BCS     @done
                LDA     MSK
                CMP     #EP_FILE
                BNE     @dst
                LDX     #MSE - MSE
                JSR     BUFFCB
                BCS     @done
@dst:           LDA     MDK
                CMP     #EP_FILE
                CLC
                BNE     @done
                LDX     #MDE - MSE
                JMP     BUFFCB
@no:            SEC
@done:          RTS
@size:          LDA     MBSZ           ; MBSZ x 512 - 1
                ASL     A
                TAY
                DEY
                LDA     #$FF
                RTS

; Carry set if the lent buffer (MBUF, MBSZ sectors) meets the 36 bytes of an FCB (the endpoint's at MSE + X: its
; CPU address, in the program's windows: ST_WIN's block for its top two bits). An FCB in W1 while the program's WIN1H
; isn't 0 is past 1 MB, where no buffer reaches.
BUFFCB:         TXA                    ; Y: the endpoint
                TAY
                LDA     MSE + 1,Y      ; T0-T2: the FCB's physical address
                ROL     A
                ROL     A
                ROL     A
                AND     #3
                TAX
                CPX     #1
                BNE     @win
                LDA     ST_W1H
                BNE     @clear
@win:           LDA     ST_WIN,X
                AND     #$3F           ; the block: A14-A19
                STA     T3
                LSR     A
                LSR     A
                STA     T2
                LDA     T3             ; its low two bits to A14-A15
                ASL     A
                ASL     A
                ASL     A
                ASL     A
                ASL     A
                ASL     A
                STA     T1
                LDA     MSE + 1,Y
                AND     #$3F
                ORA     T1
                STA     T1
                LDA     MSE,Y
                STA     T0
                CLC                    ; the FCB ends past the buffer's start: T0-T2 + 36 > MBUF
                LDA     T0
                ADC     #36
                STA     SG
                LDA     T1
                ADC     #0
                STA     SG + 1
                LDA     T2
                ADC     #0
                STA     SG + 2
                LDA     MBUF           ; (MBUF - (FCB + 36): a borrow means the FCB ends past it)
                CMP     SG
                LDA     MBUF + 1
                SBC     SG + 1
                LDA     MBUF + 2
                SBC     SG + 2
                BCS     @clear         ; the buffer starts at or after the FCB's end
                CLC                    ; and the buffer ends past the FCB's start: MBUF + size > T0-T2
                LDA     MBSZ
                ASL     A
                ADC     MBUF + 1
                STA     SG + 1
                LDA     MBUF + 2
                ADC     #0
                STA     SG + 2
                LDA     T0             ; (FCB - (MBUF + size): a borrow means the buffer ends past it)
                CMP     MBUF
                LDA     T1
                SBC     SG + 1
                LDA     T2
                SBC     SG + 2
                BCS     @clear         ; the FCB starts at or after the buffer's end
                SEC
                RTS
@clear:         CLC
                RTS

; MSOPEN: a load from a file: its FCB and first record (MSE) to the file side, which opens it (MFOPEN: the FCB read,
; its drive's changed buffers written back); W2 and W2OWN back on the media block. sound.s's LOAD, after XBUSY and
; XOPEN are set, before the card's transfer is opened.
MSOPEN:         LDX     #4
@fcb:           LDA     MSE,X
                STA     LFCB,X
                DEX
                BPL     @fcb
                JSR     MFOPEN
                JMP     MEDIA2

; MSOUND: the load's MLEN bytes into the card's DATA, the transfer open (its record sent): from RAM, MSE on; from a
; file (MSOPEN done), MBUF's MBSZ sectors at a time. Carry set if a piece never ended (no DMA controller, or one that
; doesn't run: MSEND), the file side ended (its FCB back); else A = 0, or the file's end (1, 3 or 6: a record past
; its end, a block never written; 33's errors), nothing of that buffer's worth sent. W2 and W2OWN on the media block
; at the end; on the BIOS's block for the file side meanwhile.
MSOUND:         LDA     MSK
                CMP     #EP_FILE
                BEQ     @file
                LDX     #2
@ram:           LDA     MSE,X
                STA     CADR,X
                LDA     MLEN,X
                STA     CLEFT,X
                DEX
                BPL     @ram
                JSR     MSEND
                LDA     #0             ; (the carry MSEND's)
                RTS
@file:          LDA     #EP_RAM        ; the buffer is the file side's destination
                STA     MDK
                LDA     #BIOS_BLOCK
                STA     W2OWN
                STA     NB_WIN2
@chunk:         LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BNE     @more
                JMP     @end           ; (A = 0)
@more:          LDA     MBSZ           ; the buffer's bytes: MBSZ x 512
                ASL     A
                STA     T0
                LDA     MLEN + 2
                BNE     @full
                LDA     MLEN + 1
                CMP     T0
                BCS     @full
                STZ     MREST          ; MLEN is less: all of it, none after
                STZ     MREST + 1
                STZ     MREST + 2
                BRA     @fill
@full:          SEC                    ; a buffer's worth, MREST the rest
                LDA     MLEN
                STA     MREST
                LDA     MLEN + 1
                SBC     T0
                STA     MREST + 1
                LDA     MLEN + 2
                SBC     #0
                STA     MREST + 2
                STZ     MLEN
                LDA     T0
                STA     MLEN + 1
                STZ     MLEN + 2
@fill:          LDA     MLEN
                STA     MCHUNK
                LDA     MLEN + 1
                STA     MCHUNK + 1
                LDX     #2
@to:            LDA     MBUF,X
                STA     MDA,X
                DEX
                BPL     @to
                JSR     MFFILL
                CMP     #0
                BNE     @end           ; the file's end: nothing of this buffer's worth sent
                JSR     MEDIA2         ; the buffer into DATA
                LDX     #2
@from:          LDA     MBUF,X
                STA     CADR,X
                DEX
                BPL     @from
                LDA     MCHUNK
                STA     CLEFT
                LDA     MCHUNK + 1
                STA     CLEFT + 1
                STZ     CLEFT + 2
                JSR     MSEND
                BCS     @fail
                LDX     #2
@rest:          LDA     MREST,X
                STA     MLEN,X
                DEX
                BPL     @rest
                LDA     #BIOS_BLOCK
                STA     W2OWN
                STA     NB_WIN2
                JMP     @chunk
@fail:          LDA     #BIOS_BLOCK    ; the file side ended all the same
                STA     W2OWN
                STA     NB_WIN2
                JSR     MFEND
                SEC
                RTS
@end:           JSR     MFEND          ; (A kept)
                CLC
                RTS

; MSEND: CADR's CLEFT bytes (17 bits) into the card's DATA by channel 2 (the card asks while its transfer is open and
; it has room), by sound.s's PIECE a piece at a time (CADR and CLEFT borrowed: no stream buffer moves during a load),
; each waited for by its terminal count, interrupts on between: no interrupt of its own (DMODE 0). Carry set if a piece
; never ended (no DMA controller, or one that doesn't run): the channel aborted. W2 on the media block. (sound.s's
; DMALOAD until OODOS 0.22.)
MSEND:          LDA     SDMA
                BEQ     @fail
                STZ     DMODE
@piece:         LDA     #DMA_CH2
                STA     DMA_STATUS     ; (no count left from before)
                PHP
                SEI
                JSR     PIECE
                PLP
                LDX     #0
                LDY     #0
@wait:          LDA     DMA_STATUS
                AND     #DMA_CH2
                BNE     @done
                DEX
                BNE     @wait
                DEY
                BNE     @wait
                LDA     #DMA_CH2
                STA     DMA_ABORT
@fail:          SEC
                RTS
@done:          STA     DMA_STATUS     ; its count cleared
                LDA     CLEFT
                ORA     CLEFT + 1
                ORA     CLEFT + 2
                BNE     @piece
                CLC
                RTS

; MVFAIL: bdos.s's DERR, in error modes $FE and $FF, before it returns to the program (review b F2): in a DM_MOVE
; (function 83, a block, its +0 DM_MOVE: DMMOVE has cleared MDONE before any path's disk call), the block's +1-3 get
; the bytes moved before the error, as every other end gives them: MDONE, or MWROTE while a file to a file reads.
; Uses A, X, PP.
MVFAIL:         LDA     FUNC
                CMP     #O_DMA
                BNE     @done
                LDX     PX
                BEQ     @done
                LDA     PA
                STA     PP
                STX     PP + 1
                JSR     PGET           ; +0 (F_DMAOP read it: it is the program's); PP then at +1
                CMP     #DM_MOVE
                BNE     @done
                LDA     MRDON
                BEQ     @moved
                LDX     #2
@w:             LDA     MWROTE,X
                STA     MDONE,X
                DEX
                BPL     @w
@moved:         LDX     #0
@put:           LDA     MDONE,X
                JSR     PPUT
                INX
                CPX     #3
                BNE     @put
@done:          RTS

; ENGFAIL: bdos.s's DERR and ABORT, when XOPEN is set (an error that ends a function 82 load's call: a physical error
; in a run, the program's memory refused): the card's transfer closed and XBUSY cleared (sound.s's XABORT, in the media
; block), so the next load, and the stream's next buffer, find no transfer open; W2 and W2OWN put back as they were.
; Uses A, X, Y.
ENGFAIL:        STZ     XOPEN
                LDA     NB_WIN2
                PHA
                LDA     W2OWN
                PHA
                LDA     #MEDIA_BLOCK
                STA     W2OWN
                STA     NB_WIN2
                JSR     XABORT
                PLA
                STA     W2OWN
                PLA
                STA     NB_WIN2
                RTS

; ---------------------------------------------------------------------------
; A file as the destination (F4): the BDOS's random write, as function 34 writes, a record at a time (bdosfile.s's
; WROPEN, WRSTEP, WRDONE), each record's bytes put into its buffer by DMAGO from their physical address (the record's
; physical address in the buffer handed back, as LDSTEP's are: 24 bits, and no DMA segment of the program's
; borrowed). Only the length's bytes are written: the rest of a last record that isn't whole is the file's own, or
; zeros in a block the write takes. A = 0; 34's 2 (the drive full: +1-3 the bytes written before it), 3, 5 or 6. RAM
; straight; video and another file through the lent buffer, a buffer's worth at a time.

; RAM to a file.
PRFILE:         JSR     SRCRAM
                BCS     @no
                LDA     #DMA_CH3
                JSR     MCHAN
                BCS     @busy
                LDX     #2
@a:             LDA     MSE,X
                STA     MWP,X
                DEX
                BPL     @a
                JSR     MWOPEN
                JSR     MWFILL
                JSR     MFEND
                LDX     #0
                CLC
                RTS
@no:            JMP     MREFUSE
@busy:          JMP     MBUSY

; Video to a file, through the buffer: card to memory by the port (MPORT), then the buffer to the file.
PVFILE:         JSR     BUFRD
                BCC     :+
                JMP     @no
:
                JSR     SRCVID
                BCC     :+
                JMP     @no
:
                LDA     #DMA_CH1 | DMA_CH3
                JSR     MCHAN
                BCS     @busy
                LDX     #2
@a:             LDA     MSE,X          ; the card address as it goes
                STA     MSA,X
                DEX
                BPL     @a
                JSR     MWOPEN
                JSR     MEDIA2
@chunk:         JSR     MBUFLEN        ; MLEN this buffer's worth, MREST the rest; Z: none left
                BEQ     @done
                LDA     MCHUNK         ; the card's bytes into the buffer: VLEFT bytes, SRCP the buffer
                STA     VLEFT
                LDA     MCHUNK + 1
                STA     VLEFT + 1
                LDX     #2
@p:             LDA     MBUF,X
                STA     SRCP,X
                STA     MWP,X
                LDA     MSA,X
                STA     DSTP,X
                DEX
                BPL     @p
                LDA     #DMA_DEMAND_IN
                LDX     #VIDEO_PCTL_DRQ | VIDEO_PCTL_FROM
                LDY     #1
                JSR     MPORT
                BCS     @late
                LDA     MCHUNK         ; the card address on by it
                STA     DCOUNT
                LDA     MCHUNK + 1
                STA     DCOUNT + 1
                LDX     #MSA - MSA
                JSR     MSTEPA
                JSR     MBIOS
                JSR     MWFILL         ; the buffer to the file
                PHA
                JSR     MEDIA2
                PLA
                BNE     @end
                JSR     MRESTLEN
                BRA     @chunk
@done:          LDA     #0
@end:           PHA                    ; the FCB back
                JSR     MBIOS
                PLA
                JSR     MFEND
                LDX     #0
                CLC
                RTS
@late:          JSR     MBIOS          ; a port piece that didn't end: refused, the file's FCB back
                JSR     MFEND
                LDA     #$FF
                TAX
                CLC
                RTS
@no:            JMP     MREFUSE
@busy:          JMP     MBUSY

; A file to a file, through the buffer: the source's records into it (MFFILL), then it to the destination (MWFILL),
; each file opened for its turn and its FCB put back after it (the BDOS has one FCB in hand, FC), its next record kept
; between turns. A file that ends first: what was read written, then A = 1.
PFFILE:         JSR     BUFRD
                BCC     :+
                JMP     @no
:
                LDA     #DMA_CH0 | DMA_CH3
                JSR     MCHAN
                BCC     :+
                JMP     @busy
:
                LDX     #2
@a:             LDA     MSE + 2,X      ; each file's first record
                STA     MSREC,X
                LDA     MDE + 2,X
                STA     MDREC,X
                DEX
                BPL     @a
@chunk:         JSR     MBUFLEN
                BNE     @read
                LDA     #0
                JMP     @end
@read:          LDA     MSE            ; the source's turn: its FCB and record, the buffer its destination
                STA     LFCB
                LDA     MSE + 1
                STA     LFCB + 1
                LDX     #2
@sr:            LDA     MSREC,X
                STA     LREC,X
                LDA     MBUF,X
                STA     MDA,X
                STA     MWP,X
                DEX
                BPL     @sr
                LDA     #EP_RAM
                STA     MDK
                JSR     MFOPEN
                LDX     #2             ; MDONE kept through the read (it counts what is written): in MWROTE,
@sv:            LDA     MDONE,X        ;   where a physical error's MVFAIL finds it
                STA     MWROTE,X
                DEX
                BPL     @sv
                INC     MRDON
                JSR     MFFILL         ; A: 0, or the file's end
                STZ     MRDON
                PHA
                LDX     #2
@rs:            LDA     MWROTE,X
                STA     MDONE,X
                DEX
                BPL     @rs
                JSR     LDEND
                LDX     #2
@sk:            LDA     LREC,X
                STA     MSREC,X
                DEX
                BPL     @sk
                SEC                    ; MLEN: what it read of this buffer's worth (MCHUNK less what was left)
                LDA     MCHUNK
                SBC     MLEN
                STA     MLEN
                LDA     MCHUNK + 1
                SBC     MLEN + 1
                STA     MLEN + 1
                STZ     MLEN + 2
                LDA     #EP_FILE
                STA     MDK
                LDA     MDE            ; the destination's turn
                STA     LFCB
                LDA     MDE + 1
                STA     LFCB + 1
                LDX     #2
@dr:            LDA     MDREC,X
                STA     LREC,X
                DEX
                BPL     @dr
                JSR     WROPEN
                JSR     MWFILL
                TAX                    ; the write's end first, then the read's
                BNE     @wend
                PLA
                PHA
@wend:          STA     MFLAG
                JSR     LDEND
                LDX     #2
@dk:            LDA     LREC,X
                STA     MDREC,X
                DEX
                BPL     @dk
                PLA
                LDA     MFLAG
                BNE     @end
                JSR     MRESTLEN
                JMP     @chunk
@end:           JSR     MEDIA2         ; (A kept)
                LDX     #0
                CLC
                RTS
@no:            JMP     MREFUSE
@busy:          JMP     MBUSY

; The write side opened (WROPEN) for MDE's FCB from its record: W2 and W2OWN on the BIOS's block.
MWOPEN:         LDX     #4
@f:             LDA     MDE,X
                STA     LFCB,X
                DEX
                BPL     @f
                JSR     MBIOS
                JMP     WROPEN
; W2 and W2OWN on the BIOS's block (the file side's). Uses X.
MBIOS:          LDX     #BIOS_BLOCK
                STX     W2OWN
                STX     NB_WIN2
                RTS

; MWP's MLEN bytes (physical) to the file, a record at a time (128 bytes, or the last's MLEN): A = 0 when all are
; written, else the end (2, 3, 5 or 6; carry set). MDONE on by the bytes written. W2 and W2OWN on the BIOS's block.
MWFILL:
@rec:           LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BEQ     @all
                JSR     WRSTEP         ; SRCP: the record's place in its buffer
                BCS     @end
                LDA     #128           ; this record's bytes: 128, or MLEN if less
                LDX     MLEN + 2
                BNE     @n
                LDX     MLEN + 1
                BNE     @n
                CMP     MLEN
                BCC     @n
                LDA     MLEN
@n:             STA     MRLEFT         ; (kept: WRDONE's directory write, on M: or an apple-do drive, goes
                STA     DCOUNT         ;   through COPY, which leaves DCOUNT its own: review b F1)
                STZ     DCOUNT + 1
                LDX     #2
@d:             LDA     SRCP,X         ; to the record, from MWP
                STA     DSTP,X
                LDA     MWP,X
                STA     SRCP,X
                DEX
                BPL     @d
                JSR     DMAGO
                JSR     WRDONE
                LDA     #1
                JSR     LDADV
                LDA     MRLEFT         ; the record's bytes again
                STA     DCOUNT
                STZ     DCOUNT + 1
                CLC                    ; MWP on by them
                LDA     MWP
                ADC     DCOUNT
                STA     MWP
                BCC     @adv
                INC     MWP + 1
                BNE     @adv
                INC     MWP + 2
@adv:           JSR     MADV
                BRA     @rec
@all:           LDA     #0
@end:           RTS

; A path through the buffer: MLEN this buffer's worth (MBSZ x 512, or MLEN if less), MCHUNK the same, MREST what is
; left after it. Z set (A 0) if MLEN was 0. MRESTLEN: MLEN = MREST, for the next.
MBUFLEN:        LDA     MLEN
                ORA     MLEN + 1
                ORA     MLEN + 2
                BEQ     @done
                LDA     MBSZ
                ASL     A
                STA     T0
                LDA     MLEN + 2
                BNE     @full
                LDA     MLEN + 1
                CMP     T0
                BCS     @full
                STZ     MREST
                STZ     MREST + 1
                STZ     MREST + 2
                BRA     @set
@full:          SEC
                LDA     MLEN
                STA     MREST
                LDA     MLEN + 1
                SBC     T0
                STA     MREST + 1
                LDA     MLEN + 2
                SBC     #0
                STA     MREST + 2
                STZ     MLEN
                LDA     T0
                STA     MLEN + 1
                STZ     MLEN + 2
@set:           LDA     MLEN
                STA     MCHUNK
                LDA     MLEN + 1
                STA     MCHUNK + 1
                LDA     #1             ; (Z clear)
@done:          RTS
MRESTLEN:       LDX     #2
@r:             LDA     MREST,X
                STA     MLEN,X
                DEX
                BPL     @r
                RTS

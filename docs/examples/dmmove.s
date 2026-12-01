; DMMOVE: moves the first 16 bytes of its own file into memory by BDOS
; function 83's DM_MOVE, from a file endpoint to a RAM one, prints them in
; hex, then ends by the warm boot. The Programmer's Guide's example for
; function 83. The 16 bytes are the program header (OH_LEN), so what it
; prints is the same at every run.

        .include "oodos.inc"

        OODOS_HEADER

        .zeropage
i:      .res    1                       ; the byte being printed

        .code
start:  lda     BP_LOADDRV              ; the drive it was loaded from, 1-16
        sta     fcb
        lda     #<fcb                   ; DMMOVE.COM opened
        ldx     #>fcb
        ldy     #F_OPEN
        jsr     BDOS
        cmp     #4
        bcs     fail                    ; $FF: not there
        lda     #<buf                   ; the buffer's physical address
        sta     phys
        lda     #>buf
        sta     phys + 1
        lda     #<phys
        ldx     #>phys
        ldy     #O_PHYSADDR
        jsr     BDOS
        lda     phys + 2                ; the paragraph x 16 + the offset,
        asl     a                       ; into the endpoint's 3 bytes
        asl     a
        asl     a
        asl     a
        ora     phys
        sta     dest
        lda     phys + 3
        asl     a
        asl     a
        asl     a
        asl     a
        sta     dest + 1
        lda     phys + 2
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        ora     dest + 1
        sta     dest + 1
        lda     phys + 3
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     dest + 2
        lda     #<move                  ; the file's bytes to the buffer
        ldx     #>move
        ldy     #O_DMA
        jsr     BDOS
        cmp     #0
        bne     fail                    ; 1: the file ended first; $FF: refused
        lda     #<head
        ldx     #>head
        ldy     #C_WRITESTR
        jsr     BDOS
        lda     #0
        sta     i
@byte:  ldx     i
        lda     buf,x
        jsr     hex
        lda     #' '
        ldy     #C_WRITE
        jsr     BDOS
        inc     i
        lda     i
        cmp     #OH_LEN
        bne     @byte
        lda     #<crlf
        ldx     #>crlf
        ldy     #C_WRITESTR
        jsr     BDOS
        jmp     WBOOT
fail:   lda     #<nomove
        ldx     #>nomove
        ldy     #C_WRITESTR
        jsr     BDOS
        jmp     WBOOT

; A as two hex digits.
hex:    pha
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jsr     digit
        pla
        and     #$0F
digit:  cmp     #10
        bcc     @num
        adc     #'A' - '0' - 10 - 1     ; (carry set)
@num:   adc     #'0'
        ldy     #C_WRITE
        jmp     BDOS

        .data
fcb:    .byte   0, "DMMOVE  COM"        ; the drive, the name, the type
        .res    24, 0                   ; the rest of the FCB: 36 bytes
move:   .byte   DM_MOVE
        .byte   OH_LEN, 0, 0            ; the length in bytes
        .byte   EP_FILE                 ; from the file:
        .word   fcb                     ;   its open FCB
        .byte   0, 0, 0                 ;   from record 0
        .byte   EP_RAM                  ; to RAM:
dest:   .byte   0, 0, 0                 ;   the buffer's physical address
        .byte   0, 0
        .byte   0, 0, 0, 0              ; no lent buffer: a file to RAM needs none
phys:   .res    4                       ; function 73's 4 bytes

        .bss
buf:    .res    OH_LEN

        .rodata
head:   .byte   "Its header: $"
crlf:   .byte   13, 10, '$'
nomove: .byte   "Not moved", 13, 10, '$'

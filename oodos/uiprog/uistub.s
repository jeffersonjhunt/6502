; OOUI's calls in the program (hw/ooui.md, "U3a: OOUI as a banked library"):
; a 7-byte stub each, in ui/uiimp.inc's order, which ui_load fills as JSR
; FARCALL, the block, the call's address in it, RTS. Until then each says
; UX_VERSION, carry set: a call before ui_load goes nowhere. After them,
; UI_NOIMP and UI_BANKIF (the review's F1, F2): resident with the stubs, so
; what ui_load gave outlives an overlay that ran ui_load (hw/ooui.md,
; "Overlays").

        .setcpu "65C02"
        .include "oodos.inc"
        .include "ooui.inc"
        .include "../ui/uiimp.inc"
        .export UI_STUBS, UI_NOIMP, UI_BANKIF

.macro UIENT name
        .export name
name:   lda     #UX_VERSION
        sec
        rts
        .byte   0, 0, 0
.endmacro

        .data
UI_STUBS:
        UI_ENTRIES
.assert (* - UI_STUBS) .mod UI_STUB_LEN = 0, error, "a stub is 7 bytes"

; (F7) What ui_load gives an import of a later bank's that this program
; hasn't: the bank turns off what needs it (UISTATE + UI_IMPSAT holds the
; program's count), and a call that comes here anyway is refused: carry set,
; A = X = $FF, D clear. At UI_STUBS + UI_STUB_LEN x the calls, where an
; overlay's list of the core's addresses works it out (OO-Amp's coreexp.py).
UI_NOIMP:
        cld
        lda     #$FF
        tax
        sec
        rts
.assert * - UI_NOIMP = UI_NOIMP_LEN, error, "UI_NOIMP is UI_NOIMP_LEN bytes"

; (The review's F2) the loaded bank's interface version (its +4), which
; ui_load sets: here, so a program sees it after an overlay that ran ui_load
; is gone. At UI_NOIMP + UI_NOIMP_LEN.
UI_BANKIF: .byte 0

# GW-BASIC against the IBM BASIC Reference 3.0: the pass, entry by entry

The record of 7g's G6 (2026-11-30): every entry of the IBM Personal Computer BASIC Reference, third edition (May
1984, BASIC 3.0), GW-BASIC's specification ([hw/oodos.md, "GW-BASIC"](oodos.md#gw-basic)), set against the port as
it stood on main `edb72184` (7g's branches A and B merged). Kept here, out of the session it was made in, as the
source of the User's Guide's list of the OO-1's differences
([its chapter 7, GW-BASIC](../docs/oodos-users-guide/07-gwbasic.md)). What branch C then did
with each finding is in [hw/oodos.md's 7g branch C](oodos.md#the-sub-phases) ("As built, branch C") and, row by
row, in the tables' last column below.

Nothing of the manual's text is here: each row says in our words what the entry means and what the port did, and
cites the manual by its printed page (an appendix's as A-n to E-n). The manual itself is outside the repository
(`~/workspace/references/ibm-basic-3.0/`), read for meaning only.

## How it was done

Each entry was read for its meaning, a probe program written fresh from that meaning, and the probe run on the
emulator in both of GW-BASIC's modes where both apply: the console (the serial line, the rig's CON: on TTY) and
GW-BASIC's own screen, with LPT1: captured. The probes and their driver (a `CcpRig` program built against the
port's fast build) lived in the session's scratchpad and are not kept; the **Probe** column names them as a
record, `NAME:LINE` for a probe program's line, and beside them the suites' cases that already cover the entry.
Those are durable:

- **T-core, T-stmts, T-files, T-screen, T-gfx, T-sound, T-com:** `emulator/test/host/test_gwbasic_core.cpp`,
  `_stmts`, `_files`, `_screen`, `_gfx`, `_sound`, `_com`, a case by its name (or its record's label, N31, G12);
- **`gwbasic/NAME`:** `emulator/test/host/gwbasic/NAME.bas`, with its `.out` (PC-BASIC's) or `.differ` (the
  source's, or the manual's).

**hw:n** is hw/oodos.md's line *n* as it was at `edb72184` (`git show edb72184:hw/oodos.md`); the record has
moved since, so read the line there. A screen statement in console mode is Advanced feature by the recorded rule
(7d1's answer 7, 7f's answer 4), and the rows don't repeat it.

**The port column** names where the entry is built: `res` the resident core, `p1`-`p8` the banked blocks, then the
file, then the source module it was translated from (or OEM, the OO-1's own layer).

## The endings

- **AM:** as the manual says.
- **RD:** a recorded OO-1 deviation, the record cited.
- **EXT:** an OO-1 extension past the manual, the record cited.
- **G7:** after 1.0 (the list in [hw/oodos.md](oodos.md#the-sub-phases), "For after 1.0").
- **FINDING Fn:** different from the manual and not recorded at the time; the number is the findings' list's
  below, and the row says how branch C settled it.
- **Q1, Q2:** a question the pass put to the owner; the row says the answer.

## What it found

184 rows: 145 as the manual, 21 recorded deviations, 7 after 1.0, 2 questions (A-8 and A-13), and 11 findings in
9 rows. None critical or major. Appendix A's 49 numbered messages and its unprintable error all matched. Not
probed afresh: the editor's keys, ON COM's timing, CIRCLE's, PAINT's and DRAW's pixels, PRINT USING's fields.

| Finding | What | What came of it (branch C) |
|---|---|---|
| F1 (minor) | Under ON ERROR the port traps a float division by zero (ERR 11) and a float overflow (ERR 6), as the source's TRAPER does; A-8 and A-13 say neither can be trapped. The record called this the same in effect, which it isn't | C6: kept as the source has it (answer 2 (b)), recorded as a deviation, the record's wording corrected |
| F2 (minor) | CLEAR kept DEF SEG and DEF USR, where p. 33 says CLEAR loses them | C2: the CLEAR statement sets DEF SEG back to 0 and every DEF USR to undefined; RUN keeps DEF SEG (p. 62); CHAIN checked against pp. 20-22 |
| F3 (minor) | PEN(n) with the pen off gave 0, where p. 247 makes it Illegal function call | C1: Illegal function call unless PEN ON |
| F4 (minor) | PLAY in MF seemed to return a note early, and a session's first note to come late | C1: no PLAY race (traced at the BDOS); the measure was TIMER's, whose fraction could be a second off: TIMER's base, taken at a turn of the clock's second |
| F5 (minor) | Text-mode COLOR refused a foreground past 31 and a background or border past 15; p. 41 refuses only past 255 | C3: 0-255 for each, the low bits kept (answer 3 (a)) |
| F6 (nit) | `COLOR 1,7,` gave no error; p. 41's note makes a trailing comma Missing operand | C3: the colours set, then Missing operand |
| F7 (nit) | `TIME$=":30"` was taken; p. 343 rules it out | C4: a part with no digit, or a separator with nothing after it, Illegal function call |
| F8 (nit) | Alt with - and = gave no INKEY$ code; Appendix D gives 0 + 130 and 0 + 131 | C4: both given |
| F9 (nit) | RENUM's message for a missing line differed from p. 293's wording (the source's and PC-BASIC's) | C6: the manual's wording (answer 4) |
| F10 (nit) | `OPEN "COM2:...,CS70000"` was taken, its 16 bits wrapped; pp. 227-228 make it Bad file name | C5: Bad file name past 65,535 |
| F11 (nit) | APPEND to a file whose last record has no ^Z wrote after the whole 128-byte record, not after its bytes | C5: after the bytes OODOS counts in that record |

The owner's answers (2026-11-30, "as recommended"): Q1, RANDOMIZE 3 and 4 not giving p. 287's numbers, kept (the
source's generator) and closed as a recorded deviation; Q2, the float traps kept as the source's and recorded
(above); Q3, text COLOR's 0-255 by the low bits; Q4, RENUM's message the manual's, with `.differ` files for
`renum` and `renumu2`; Q5, the command line's /C: left read and ignored, and named in the User's Guide. All eleven
findings went through branch C's units C1-C6.

## Statements, functions, commands

| Entry | Page | Port (source / OEM) | Probe | Result against the manual | Ending |
|---|---|---|---|---|---|
| ABS | 4 | res math (MATH1 VABS) | fn1:10 | -7.25, 0, -32768 → 32768 as the entry | AM |
| ASC | 5 | p1 strfn (BISTRS ASC) | fn1:20 | null string Illegal function call (FC) as p.5 | AM |
| ATN | 6 | p1 trans (MATH1) | fn1:30 | single precision results; /D's double ATN not built | AM; /D G7 (hw:5209) |
| AUTO | 8 | p2 (GWMAIN AUTO) | T-stmts `auto_offers_numbers_by_hand`, T-screen `auto_and_edit_on_the_screen` | numbers, "*" on an existing line, ended by ^C | AM |
| BEEP | 10 | p7 sound (SN_BEEP, 800 Hz 250 ms) | snd:330; T-sound `beep_and_ctrl_g_sound_the_bell` | both modes | AM (hw:6168, 6194) |
| BLOAD | 11 | p8 far4 + p4 (DSKCOM BLOAD), DEF SEG routes | T-files `bload_*`, T-screen `bsave_and_bload_the_screen_page`, T-gfx `screen_13_def_seg_page` | segment/offset, header; bank 8 refused; screen page | AM; RD (bank 8 and OODOS memory refused, hw:6462-6470; ^Z cut, 7d3) |
| BSAVE | 15 | p8 far4 + p4 | T-files `bsave_writes_the_header_and_the_bytes`, `bload_and_bsave_errors` | as BLOAD | AM; RD (as BLOAD) |
| CALL | 17 | p8 call.s (CALL86 CALLS), JSR below $0C000 | cmd (WAIT/OUT); T-files `call_*` (9 cases) | numvar a simple variable, DEF SEG + offset, list in CALL's order; 6502 convention. CALLS (not in 3.0) is the source's | RD (convention and address rule, hw:6348-6362, 6387-6394) |
| CDBL | 19 | res (CSD) | fn1:40 | `.1428571492433548` (the single's digits) as the source | AM |
| CHAIN | 20 | p8 chain.s (FIVEO CHAINP) | T-files `chain_and_common_print_what_pc_basic_prints`, `chain_merge_of_a_tokenised_file_*` | line, ALL, MERGE, DELETE; missing line Undefined line number (C-3) | AM |
| CHDIR | 23 | p4 oem (directory hook) | cmd | `CHDIR "\"` Ok; no tree directories | RD (hook, C-5; hw:4254-4270) |
| CHR$ | 25 | p1 strfn | fn1:50 | 256 and -1 FC | AM |
| CINT | 27 | res (FRCINT) | fn1:60 | rounding as the entry; 32767.5 Overflow | AM |
| CIRCLE | 28 | p5 advgrp + p3 CIRCA (ADVGRP, translated) | g1:100-160; T-gfx G12-G13, `circle_breaks_and_keeps_its_centre` | angle 7 FC (±2π), cursor at the centre after, aspect 213/107, clipped; negative radius the source's | AM; RD (ring and arc pixels the source's, G7/G9, hw:5407; colour clamp G5) |
| CLEAR | 32 | res bimisc CLEARC (BIMISC) | st2; clr; clr2 | n, m; m under 240 Out of memory; sound off and MF (AM); DEFtype reset (AM); **DEF SEG and DEF USR survive CLEAR** | RD (stack fixed 512, C-5); FINDING F2, fixed in C2 (CLEAR sets DEF SEG and DEF USR back, p. 33) |
| CLOSE | 34 | p4 gio86 | fil:50-80; T-files `open_close_and_reset_*` | CLOSE alone closes all | AM |
| CLS | 36 | p6 scndrv + p5 GCLS | T-screen `color_and_cls`, T-gfx `run_and_cls_centre_the_graphics_cursor` | home, graphics cursor centred; CLS n | AM; EXT (CLS n, G3, hw:5181) |
| COLOR (text) | 38-41 | p8 far6 COLOR stub, p6 gwsts COLORP (OEM SETCLR) | t1:80-110, t2:10-50 | blink 16-31 Ok; **fg 32-255, bg 16-255, border 16-255 FC (manual: FC only past 255)**; **`COLOR 1,7,` no Missing operand** | FINDING F5, F6, fixed in C3 (0-255, the low bits kept; `COLOR 1,7,` Missing operand) |
| COLOR (graphics) | 43-44 | p5 gfx GCOLOR, p3 vpal VCOLOR | t2:60-100, g1:490-520 | palette even/odd, 16 and 255 taken, 256 FC, alone Ok, third parameter FC, SCREEN 2 FC | AM (G4); EXT (SCREEN 10-13's `COLOR [background]`, hw:5815, 6324) |
| COM(n) | 46 | p3/p8 SEVSTT | T-com `com_stop_remembers_and_com_off_forgets` | ON/OFF/STOP, n 1-2 (200 FC, B16) | AM |
| COMMON | 47 | p8 chain | T-files `chain_and_common_*`; gwbasic/c_e5, c_e7 | arrays by `()`; format-only cases the source's (Q10) | AM; RD (Q10 default, hw:5199) |
| CONT | 48 | p8 gwmain | st2 | after STOP goes on; after END nothing to do | AM |
| COS | 50 | p1 trans | fn1:70 | single; /D not built | AM; /D G7 |
| CSNG | 51 | res | fn1:80 | 1.234568 | AM |
| CSRLIN | 52 | p6 (CSRLIN) | t1:10, 70 | row 1-25 (30 under WIDTH n,30) | AM; EXT (30 rows, G3) |
| CVI, CVS, CVD | 53 | p3 dskcom (moved CVI-MKD$) | fil:160-175 | round trips; short string FC | AM |
| DATA | 55 | res (DATA) | st1:10-40 | null item 0, quoted strings; bad type Syntax error in the DATA line | AM |
| DATE$ | 57 | p7 time.s (DATES's parse, function 104/105) | ev:250-300; T-sound `date_and_time_by_hand` | mm-dd-yyyy, `-` and `/`; **1980-1999 and 2-digit years FC** | RD (OO-1 limit, 7f answer 8, hw:6112-6115) |
| DEF FN | 59 | res/p3 (GWEVAL) | st1:240; T-stmts `def_fn_and_fn_*` | undefined FN error 18; scope rules C-3 | AM |
| DEF SEG | 62 | res/p5/p8 (DEF SEG routes) | cmd; T-files `def_seg_sets_the_segment_and_alone_is_segment_0` | `&H10000` Overflow, -1 taken; reset by CLEAR not done (F2) | RD (routes, hw:6457-6488); see F2 |
| DEFtype | 64 | res | st1:230, clr:50 | DEFINT/DEFSTR; CLEAR resets | AM |
| DEF USR | 66 | p3 gweval USRTAB | cmd (USR10 Syntax error, USR7 undefined FC) | digit 0-9; segment + offset; survives CLEAR (F2) | RD (G3c address rule, hw:6364-6367); see F2 |
| DELETE | 68 | p2 gwlist DELETP | cmd | missing line FC (AM); `DELETE -10` Ok; `DELETE 110-` FC | AM; G7 (`line-`, hw:5208) |
| DIM | 70 | res | st1:60-100 | redimension Duplicate definition; implicit 10 | AM |
| DRAW | 72-77 | p3 draw/maclng + p5 DRWOP | g1:220-320; T-gfx G16-G18 | S0/S256/A4/TA361 FC, TA-360 Ok, P alone FC, unknown FC, `=v;`, X, VARPTR$; C past range clamped | AM; RD (C clamp G5; TA arithmetic hw:5480; `;;` source D6-D9) |
| EDIT | 79 | p2/p6 | T-stmts `edit_offers_its_line_by_hand`, T-screen `auto_and_edit_on_the_screen` | | AM |
| END | 80 | res | st2 | closes files, CONT possible | AM |
| ENVIRON, ENVIRON$ | 81, 84 | not built | — | | G7 (out of scope, O11, hw:5216-5218) |
| EOF | 87 | p4 | fil:20, 150 | sequential -1 at end; random file the source's (silent item 27); EOF(0) not built | AM; G7 (EOF(0), hw:5210) |
| ERASE | 89 | res | st1:80-90 | not-dimensioned FC | AM |
| ERDEV, ERDEV$ | 91 | p4 giodsk ERDVGT, home ERDEVP | rnd (ERDEV=1 Syntax error; ` 4 <H:>`) | read-only; values OODOS's error code and drive | RD (values OO-1's, hw:5246-5249) |
| ERR, ERL | 94 | res | st1, st2 | | AM |
| ERROR | 96 | res | st1:220, 280-290 | 0 and 256 FC; 200 Unprintable/trappable | AM |
| EXP | 98 | p1 trans | fn1:90, dz:50 | past 88.03 Overflow message, infinity, goes on; **trapped under ON ERROR** | AM without ON ERROR; under ON ERROR RD since C6 (A-13, answer 2 (b)) |
| FIELD | 99 | p4 dskcom FIELDP | fil:90-110 | past the record Field overflow | AM |
| FILES | 102 | p8 far4 + p4 FILESP | fil:320 | heading `M:\`, names, bytes free | AM (U5; heading form RD hw:5222-5229) |
| FIX | 105 | res | fn1:100 | | AM |
| FOR, NEXT | 106 | res | st1:130-140, 320 | skipped loop keeps start; STEP 0 loops (C-3) | AM |
| FRE | 111 | res | st1:250, st2 | FRE("") collects | AM |
| GET (files) | 113 | p4 DSKRND/RECNUM (F3) | fil:110-150, 240-250; T-files N1-N6 | 0 and past 16,777,215 Bad record number; closed file 54 | AM; RD (32 MB reach, hw:5929-5936) |
| GET (graphics) | 115 | p5 GPUTG + p3 GPUTA | g1:430-470; T-gfx G21-G24 | size header, small array FC, string array Type mismatch | AM; RD (E-table hw:5641-5646) |
| GOSUB, RETURN | 118 | res | st1:150, 330 | RETURN without GOSUB | AM |
| GOTO | 120 | res | st2 | Undefined line number | AM |
| HEX$ | 122 | p1 strfn | fn1:110 | -1 FFFF, 65536 Overflow | AM |
| IF | 123 | res | st1:190-212 | THEN/ELSE/GOTO forms | AM |
| INKEY$ | 127 | res EVPOLL, p6 KEYEV | kc, kc2; T-screen `inkey_gives_the_pcs_two_byte_codes` | see Appendix D row | AM but F8 |
| INP | 129 | FUNDSP NOTSPK | cmd | FC | RD (G3d, hw:6368-6369) |
| INPUT | 130 | res/p2 | T-core `input_typed_lines_*` | Redo from start etc. | AM |
| INPUT # | 133 | p4 | fil:20-30; T-files `input_line_input_and_input_s_*` | past end 62; LF ends an item (C-1 #3) | AM |
| INPUT$ | 135 | p4/res | fil:40 | at end 62 | AM |
| INSTR | 137 | p1 strfn | fn1:240 | n 1-255 (0, 256 FC), null y$ gives n | AM |
| INT | 138 | res | fn1:100 | | AM |
| IOCTL, IOCTL$ | 139, 141 | Advanced feature | T-files `the_com_statement_lcopy_erdev_and_ioctl` | | G7 (hw:5214) |
| KEY | 142-147 | p8 far6 stub, p6 key.s | t1:220-250, ev:10-50; T-screen `key_*`, T-sound `key_15_to_20_trap_their_own_keys` | 0 and 11 FC, 15-char cut, KEY OFF frees row 25, 15-20 with flags+scan; Num Lock ignored | AM; RD (Num Lock, 7f answer 15, hw:6094-6096) |
| KEY(n) | 148 | p8, TRPTBL keys 1-20 | ev:60-90; T-sound `key_n_s_range_is_1_to_20` | 0 and 21 FC | AM |
| KILL | 150 | p4 giodsk | fil:50-60 | open file 55, missing 53 | AM |
| LEFT$ | 152 | p1 | fn1:200 | 256 FC | AM |
| LEN | 153 | p1 | fn1:230 | | AM |
| LET | 154 | res | st1:215 | | AM |
| LINE | 155-159 | p5 gengrp (clipped on its own slope) | g1:70-90; T-gfx `lines_off_the_screen_are_clipped_on_their_own_slope`, G34 | B with style Ok, BF with style Syntax error, `-(x,y)` from the cursor | AM; RD (style bit order, hw:5705) |
| LINE INPUT | 159 | res | T-core `input_semicolon_lprint_and_later_forms` | | AM |
| LINE INPUT # | 161 | p4 | fil:20 | | AM |
| LIST | 163 | p2 gwlist | cmd | `-20`, `30-`, `.` | AM |
| LLIST | 166 | p8 gwmain | cmd; T-core `llist_*` | name form Syntax error (C-1 #14) | AM |
| LOAD | 167 | p4 dskcom | cmd; T-files `load_save_and_merge_*` | `,R`; protected program lists FC | AM |
| LOC | 170 | p4 DSKLOC (F3), COM ring | fil:90-110; T-files N5, T-com `loc_lof_and_eof_count_the_ring` | random: last record; COM: bytes waiting | AM |
| LOCATE | 172 | p8 far6 + p6 | t1:30-70; T-screen `locate_*` | row 26, col 81, cursor 2, start 32 FC | AM; EXT (row 30, G3) |
| LOF | 175 | p4 (byte count kept at CLOSE) | lof; T-files N5 | bytes for input and random files; **APPEND to a file whose last record has no ^Z appends after the 128-byte record (LOF 128, not 60)** | AM; FINDING F11, fixed in C5 (after the counted bytes) |
| LOG | 177 | p1 | fn1:130 | 0 and -1 FC | AM |
| LPOS | 178 | p4 giolpt | t1:260; T-files `lpt1_files_go_to_lst_*` | LPOS(0)/(1) LPT1's column; 2, 3 give 1; >3 FC | RD (Q8 default, hw:5202) |
| LPRINT, LPRINT USING | 179 | p4 giolpt | all screen probes (LPT1 to LST:) | | AM |
| LSET, RSET | 182 | p3 dskcom | fil:90-110 | left/right justified | AM |
| MERGE | 184 | p4 | cmd | tokenised file Bad file mode, program kept | AM |
| MID$ (function, statement) | 186 | p1, res LHSMID | fn1:220, st1:215 | 0 and 256 FC | AM |
| MKDIR | 189 | p4 oem hook | cmd | Path/file access error | RD (hook, C-5) |
| MKI$, MKS$, MKD$ | 191 | p3 | fil:160 | | AM |
| MOTOR | 193 | Cassette only | — | not in Advanced (Cassette BASIC); no word on the OO-1 | AM (not applicable) |
| NAME | 194 | p4 giodsk | fil:70-80 | open file 55, existing target 58 | AM |
| NEW | 196 | res | st2/cmd | | AM |
| OCT$ | 197 | p1 | fn1:120 | | AM |
| ON COM(n) | 198 | resident gate + p8 HPOLL + p3 EVTRP | T-com `on_com_traps_when_bytes_come_in` and 7 more | traps on bytes arriving (the edge), 256-burst missed | RD (edge reading, R18, A4: hw:6310-6314) |
| ON ERROR | 201 | res | st1, T-stmts `error_trapping_*` | disables traps in the handler | AM |
| ON GOSUB, ON GOTO | 203 | res | st1:160-180 | 0 and past the list fall through, -1 and 256 FC | AM |
| ON KEY(n) | 205 | p3 SEVSTT + p6 KEYEV | ev:80; T-sound `on_key_traps_the_function_and_cursor_keys` | 21 FC | AM |
| ON PEN | 209 | p8 HPENST | T-sound N31 | taken, never fires (no pen) | RD (no pen, 7e4 answer 1, hw:5719, 6098) |
| ON PLAY(n) | 211 | p7 SNDEV, MU_THRESH | snd:310-320; T-sound `on_play_fires_when_the_buffer_falls_to_n_minus_1` and 2 more | 0 and 33 FC, n→n-1, MF none, empty at PLAY ON none | AM |
| ON STRIG(n) | 214 | p7 STREV | ev:150-160; T-sound `strig_latches_a_press_and_on_strig_traps_it` | odd n FC | AM |
| ON TIMER | 217 | resident TIMHK + p3 | ev:170-190; T-sound `on_timer_fires_every_n_seconds` | 0 and 86,401 FC | AM |
| OPEN | 220 | p4 gio86/giodsk | fil:190-310 | bad mode 54, missing 53, #0/#16 52, twice 55, LEN on sequential Syntax error, LEN 0 FC, past /S: FC | AM; RD (f_errs v; /S: hw:5922) |
| OPEN "COM | 226-231 | p4 giocom + p7 com (TL16C552A by function 85) | com; T-com 28 cases | defaults 300 7-E-1, positional fields, bad speed/parity/data/stop/option Bad file name; 4 data bits and 1.5 stop FC; 19,200 taken; PE refused; **CS/DS/CD n past 65,535 wraps (70000 taken)** | RD (R10, speeds, PE refused, hw:6252-6255, 6315-6316); PE G7 (hw:5213); FINDING F10, fixed in C5 (Bad file name) |
| OPTION BASE | 233 | res | st1:270 | after arrays Duplicate definition | AM |
| OUT | 234 | STMDSP FCERR | cmd | FC | RD (G3d) |
| PAINT | 236-245 | p5 advgrp (ADVGRP PAINT) | g1:170-215; T-gfx G14, G35 | off screen no error; tile 1-64, default background CHR$(0) refusals | AM; RD (E14 cursor, answer 13 default background, hw:5713-5716, 5758) |
| PEEK | 246 | res/p5/p8 routes | cmd (PEEK(65536) Overflow); T-files `peek_*` | | RD (routes, BASVAR words not built, 7c-tail answer 1) |
| PEN | 247-249 | p7 event JOYFP (no pen) | ev:100-120; T-sound N31 | PEN(10) FC; **PEN(n) with the pen off returns 0, the manual's FC** | RD (no pen); FINDING F3, fixed in C1 (Illegal function call unless PEN ON) |
| PLAY | 250-254 | p7 play.s (PLYTAB translated) | snd, snd3-snd5; T-sound N13-N19 | B#/E+/C-/F- FC, > and < stop at 6/0, ranges, `MF;` FC, blanks, `=v;`, X, VARPTR$, MF one note deep, MB 32; **MF can return one note early** | AM; RD (P0 FC, gate in one entry, hw:6088, 6192-6197); FINDING F4, C1: no PLAY race; TIMER's base fixed instead |
| PLAY(n) | 255 | p7 PLAYN (card count) | snd:270-280, snd6 | 0 in MF, 32 at most | AM; RD (the sounding note counted, hw:6194-6195) |
| PMAP | 256 | home ERDEVP → p1 PMAPP | g1:390-420; T-gfx G31 | n 4 FC, SCREEN 0 FC | AM; RD (inverse map, hw:5691-5698) |
| POINT | 257-259 | p5 gengrp POINTP | g1:20-50, 160, 330-340; T-gfx G32 | -1 off, STEP Syntax error, n 0-3, 4 FC, SCREEN 0 FC | AM (A7, E9) |
| POKE | 260 | routes | cmd (POKE 0,256 FC) | OODOS memory refused | RD (hw:6462) |
| POS | 261 | resident | t1:10, 260 | dummy argument | AM |
| PRINT | 262 | res/p1 | fn1 | zones, `.3333334` (source) | AM (decision 3 record corrected) |
| PRINT USING | 266-272 | p3 biprtu + p1 fout | T-stmts `print_using_prints_what_pc_basic_prints` (puexp, pusng, pudbl, pufc*) | C-1 #7-9 to the manual | AM |
| PRINT #, PRINT # USING | 273 | p4 | fil:10 | | AM |
| PSET, PRESET | 277 | p5 | g1:20-65 | default colours, off screen clipped | AM; RD (clamp G5) |
| PUT (files) | 279 | p4 | fil:90, 140 | | AM; RD (32 MB) |
| PUT (graphics) | 281-285 | p5/p3 | g1:440-480; T-gfx G23-G24 | five actions, too large FC, trailing comma Syntax error | AM; RD (trailing comma, hw:5633-5636) |
| RANDOMIZE | 286-287 | p3 gwmain RANDOMP (source's generator, single/double folded) | rnd, rnd2; T-stmts `randomize_*`, T-sound `randomize_timer_seeds_from_the_clock` | prompt text the manual's; RUN repeats a seed's sequence; 70000.5 and 1D+30 taken; **seeds 3 and 4 not p.287's numbers** | RD (option A, hw:5203-5206); Q1 answered: closed as RD |
| READ | 289 | res | st1:20-40 | | AM |
| REM | 291 | res | st2 | `'` form | AM |
| RENUM | 293 | p2 gwmain RESEQP | cmd; T-stmts `renum_prints_what_pc_basic_prints` | order or 0 increment FC; **message "Undefined line n in m", manual "Undefined line number ..."** | AM; FINDING F9 (nit), fixed in C6 (the manual's wording) |
| RESET | 295 | p4 | fil:270 | | AM |
| RESTORE | 296 | res | st1:30, 50 | missing line 8 | AM |
| RESUME | 297 | res | st1:300; T-stmts `error_resume_and_their_errors_*` | | AM |
| RETURN | 299 | res | st1:330 | RETURN line form | AM |
| RIGHT$ | 300 | p1 | fn1:210 | -1 FC | AM |
| RMDIR | 301 | p4 hook | cmd | Path not found | RD (hook) |
| RND | 303-305 | res (MATH2) | rnd | RND(0) repeats, RND(-x) a fixed sequence unaffected by RANDOMIZE; numbers the source's | AM; RD (generator, option A) |
| RUN | 306 | res/p4 | clr2; T-files `w4_*` | closes files, clears; keeps DEF SEG (F2) | AM; see F2 |
| SAVE | 308 | p4 | cmd | `,A`, `,P` (protected: LIST FC) | AM |
| SCREEN (function) | 310 | p6 SCRINP | t1:10-20; T-gfx `point_and_screen_in_a_graphics_mode_are_the_manual_s` | ranges FC, z nonzero attribute, 0 over graphics | AM (G6) |
| SCREEN (statement) | 312-314 | p8 far6 + p6 SCRSTT | t2:110-150, g1:560-570 | modes 0-2, 3 FC, burst, pages 0-3/0-7, same mode nothing | AM; EXT (SCREEN 10-13, hw:5786-5839, 6321-6328, 6383-6387) |
| SGN | 316 | res | fn1:140 | | AM |
| SHELL | 317 | not built | — | | G7 (O11) |
| SIN | 322 | p1 | fn1:150 | /D not built | AM; /D G7 |
| SOUND | 323-325 | p7 sound (tone generator, us lengths) | snd, snd2; T-sound block F | 37-32,767; 32767 a rest; .0015-65535; x,0 stops; waits for the previous sound only; 32768 Overflow (FRCINT) | AM; RD (past 20 kHz a rest, tick 54,925 us, hw:6177-6181, 6192) |
| SPACE$ | 326 | p1 | fn1:250 | 256 FC | AM |
| SPC | 327 | p1 | fn1:270 | negative / past 255 FC | AM (item 19 default, hw:5200) |
| SQR | 328 | p1 | fn1:160 | -1 FC | AM |
| STICK | 329 | p7 | ev:140 | 4 FC | AM |
| STOP | 331 | res | st2 | Break in n | AM |
| STR$ | 333 | p1 | fn1:190 | | AM |
| STRIG (statement, function) | 334-335 | p7 | ev:130 | ON/OFF taken; STRIG(n) without STRIG ON reads (the source's own comment says it is there for the syntax alone; the manual names no error); 8 FC | AM |
| STRIG(n) statement | 336 | SEVSTT | ev:160 | odd n FC | AM |
| STRING$ | 337 | p1 | fn1:260 | 256 FC; null x$ FC (Q9 source) | AM; RD (Q9, hw:5198-5199) |
| SWAP | 338 | res | st1:110 | type mismatch 13 | AM |
| SYSTEM | 339 | res | cl | | AM |
| TAB | 340 | p1 | fn1:270; gwbasic/tabneg | below 1 / past 255 FC | AM (item 19) |
| TAN | 341 | p1 | fn1:170 | /D not built | AM; /D G7 |
| TIME$ | 342-343 | p7 time.s (TIMES/PRSTIM translated) | ev:210-240 | forms h, h:m, h:m:s; 24 FC; number Type mismatch; **`":30"` taken** | AM; RD (seconds 0 after a set, hw:6113-6115); FINDING F7, fixed in C4 (a part with no digit refused) |
| TIMER | 344 | p7 time.s | ev:200; T-sound `timer_counts_the_seconds_since_midnight` | single, 0-86,399.99 | AM |
| TRON, TROFF | 345 | p8 | st2 | `[10]` | AM |
| USR | 346-350 | p3 USR (G3c) | cmd; T-files `usr_runs_where_def_seg_names_the_cpu_s_own` | undefined FC; below $0C000 by JSR; survives CLEAR (F2) | RD (hw:6364-6367, 6393-6394) |
| VAL | 351 | p1 | fn1:180 | blanks skipped, &H/&O, D exponent | AM |
| VARPTR | 352 | res | st1:260 | unassigned FC | AM |
| VARPTR$ | 354 | res | g1:320, snd:260 | in DRAW and PLAY | AM |
| VIEW | 356-361 | home stub + p5 GVIEW | g1:350-380; T-gfx G29-G30 | off screen and x1=x2 FC; fill, border; VIEW SCREEN absolute | AM; RD (E1-E18, hw:5753-5760) |
| WAIT | 362 | STMDSP FCERR | cmd | FC | RD (G3d) |
| WHILE, WEND | 363 | res | st1:120, 310 | WEND without WHILE | AM |
| WIDTH | 366-368 | p6 SWIDTH, p4 devices | t1:150-215; T-screen `width_*`, T-files `width_of_a_file_lprint_and_a_device` | 40/80 only, clears and border black (A9), device 0-255, #n not open 52, bad device 64 | AM; EXT (WIDTH n,m G3) |
| WINDOW | 370-374 | home stub + p1 window.s | g1:390-420; T-gfx G31-G33 | zero span FC, y up, SCREEN form | AM; RD (inverse map choice) |
| WRITE | 375 | res | T-stmts `write_prints_what_pc_basic_prints` | | AM |
| WRITE # | 377 | p4 | fil:10 | | AM |

## Appendices, the keyboard, the command line

| Entry | Page | Port | Probe | Result | Ending |
|---|---|---|---|---|---|
| Appendix A: message texts | A-3 to A-17 | p2 gwdata.s ERRTAB (U2, G15) | table compared line by line with the OCR list | all 49 numbered messages and Unprintable error match (71 Disk not ready, 75, 76 included) | AM |
| A-8 Division by zero (11) | A-8 | res math1.s DIV0S (MATH1 TRAPER) | dz (no ON ERROR: message, infinity, goes on); fn1:290, 350-360 (ON ERROR: trapped as ERR 11) | manual: can't be trapped; port traps a float division under ON ERROR (source; PC-BASIC agrees: gwbasic/trapnext, trapinh, trapdeep) | RD since C6 (answer 2 (b)); was Q2 (the record's "same in effect" was not so) |
| A-13 Overflow (6) | A-13 | res math1.s OVFLS | fn1:280, dz:40-50 | manual: only integer overflow can be trapped; port traps a float overflow under ON ERROR | RD since C6 (answer 2 (b)); was Q2 (not recorded: part of F1) |
| Appendix A other rules | A-3 to A-17 | various | fil, st1 | 52 not open, 54 GET/PUT closed, 62 reading output file, 63 range, 64, 55, 58 | AM |
| Appendix B: CALL, USR, memory | B-1 to B-29 | p8 call.s, p3 USR, DEF SEG routes | T-files `call_*`, `usr_*` | 8086 segment rules replaced by the 6502 convention; BLOAD into an array | RD (hw:6348-6394) |
| Appendix B: /M: max blocksize | B-5 | p2 SCANSW | cl (`/m:40000,4096` refused at the command line) | | G7 (hw:5211) |
| Appendix C: opening, I/O, LOC/LOF/EOF | C-1 to C-3 | p4 giocom, p7 com | T-com `com1_files_send_and_receive_as_the_source_says`, `loc_lof_and_eof_count_the_ring` | | AM |
| Appendix C: control signals | C-6 to C-8 | p7 com (function 85) | T-com `rs_holds_rts_low_and_cs0_turns_flow_off`, `cs_ds_and_cd_time_out` | RTS on unless RS; CS/DS/CD waits | AM; RD (a line lost between writes: timeout, hw:6297-6300) |
| Appendix C: errors | C-9 | p7 com | T-com `lost_bytes_are_a_communication_buffer_overflow`, `a_framing_error_or_a_break_is_a_device_io_error`, `dsr_lost_while_reading_is_a_device_fault` | | AM; RD (16-byte lag, no marked byte, hw:6314-6315) |
| Appendix D: ASCII and CHR$ | D-1 to D-5 | the console font; KX_pad | fn1:50 | the characters as the table; **Alt with the keypad's digits types the digits, not a character's code (D-1)**: not probed by the pass, found by phase 4's branch D | AM; G7 for the Alt code entry (the owner, 2026-11-30, review D's D2) |
| Appendix D: extended codes | D-6 to D-7 | p6 key.s KXLAT, ALTLET | kc, kc2 | Alt letters, Alt-digits 120-129, Shift-Tab 15, F1-F10 and Shift/Ctrl/Alt 84-113, Ctrl-arrows 115-119, 132, Home..Del: all as the table; **Alt-`-` and Alt-`=` (130, 131) give nothing** | FINDING F8, fixed in C4 (130 and 131) |
| Appendix E: scan codes (KEY 15-20) | E-1 | p6 KEYEV, usage→scan | T-sound `key_15_to_20_trap_their_own_keys` | | AM; RD (Num Lock) |
| Ctrl-PrtSc | p. 145, v | not built | — | | G7 (hw:5212) |
| Ctrl-Break | (Handbook) | ^C and the break | T-core `ctrl_c_breaks_*`, T-screen `ctrl_c_breaks_a_running_program` | | AM |
| Command line: program name | (Handbook) | p2 | cl (`m:gwbasic m:cl /f:15`) | runs it | AM |
| /F: | pp. 220, 222 | p2 SCANSW | cl | taken; buffers at OPEN, not start-up (F3's F4) | RD (hw:6014-6016) |
| /S: | p. 221 | p2 WASS | cl (/s:0 command-line error); T-files `the_command_line_s_switches_*` | 1-32,767 | AM (hw:5922) |
| /C: | pp. 170, 175, A-5, A-7, C-4 | p2 SCANSW (read, ignored) | cl (`/c:0` then OPEN "COM2:" works) | the manual's /C:0 disables COM devices; the port ignores /C: | RD (hw:4347, gwinit.s:205) |
| /M: | B-5, p. 316 | p2 (CLEAR's n) | cl (`/m:40000` FRE 25,624) | | AM; RD (start-up guard, hw:5537-5546) |
| /D | pp. 6, 50... | not built | cl (refused) | | G7 (hw:5209) |
| `<stdin` `>stdout` | v, p. 87 | not built | — | | G7 (hw:5210) |

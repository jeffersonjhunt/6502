# OODOS Programmer's Guide

For anyone writing a program for OODOS: a `.COM` or `.PRL` file on the card, in ca65 or cc65, that calls the BDOS.
It follows the outline of CP/M 3's Programmer's Guide and keeps the meaning of every function number, in our own
words, with what the 6502 and the OO-1 change. The machine underneath, without OODOS, is the
[OO-1 Technical Reference](../oo1-technical-reference/README.md); the commands at the prompt are the
[User's Guide](../oodos-users-guide/README.md). How the books are kept is in [docs/README.md](../README.md).

1. [Introduction](01-introduction.md): what OODOS is, its CP/M 3 heritage, what's ours, the memory a program sees
2. [The system interface](02-system-interface.md): calling the BDOS, the program header, the base page, the
   command tail, FCBs, return and error codes, error modes
3. [The file system](03-file-system.md): drives, users, attributes, passwords, XFCBs, labels, date stamps, random
   records, multi-sector I/O
4. [Console, devices and the SCB](04-console-devices-scb.md): console modes, DEVTBL, BIOS function 50, the SCB,
   the time
5. [Memory and banking](05-memory-and-banking.md): blocks, allocation, a program that takes many blocks, functions
   72-74 and FARCALL, the DMA segment, physical addresses, the W1 contract, video memory and `vmem.inc`'s names,
   the lent buffer
6. [Program formats](06-program-formats.md): `.COM`, `.PRL`, overlays, the 65C816 rules; RSXs and chaining
7. [Function reference](07-function-reference.md): one entry per function
8. [Game services (OOLIB)](08-game-services.md): OODOS's services for games, functions 80-85, and OOLIB's linked
   library: the clocks and the event area, hooks, input, sound, graphics, the asset format, the serial line
9. [User interface (OOUI)](09-user-interface.md): OOUI, the toolkit for windows: loading it, the widget table,
   one entry per call, the events, the errors, the themes and the `OOUI.BNK` format

Appendices:

- A. [Error codes](appendix-a-errors.md)
- B. [The PRL format](appendix-b-prl-format.md)
- C. [The SCB](appendix-c-scb.md)
- D. [Function summary](appendix-d-function-summary.md)
- E. [Control characters](appendix-e-control-characters.md)
- F. [Building with ca65 and cc65](appendix-f-building.md)
- G. [How OODOS differs from CP/M 3](appendix-g-differences.md)

**Written so far:** the skeleton (G0), and G1: chapters 1-7 and the appendices, for what OODOS phases 0-4 have
built, and phase 5a's loader: functions 59 and 60, RSXs. Chapter 8, OOLIB, came with G3. G4, roadmap phase 4, the
books for OODOS 1.0, wrote chapter 9, OOUI: an entry for each of OOUI's 23 calls, and every name `ooui.inc`
defines; and named the rest of what `oodos.inc` and `oolib.inc` define, and the files they include, where each is
defined (the RSX prefix and table, the operation counts, function 85's line bits, function 50's BIOS numbers, the
`.sid` fields and errors, the asset format, playback's state, `vmem.inc`'s card memory), with function 83's example
and chapter 5's note on a program that takes many blocks. The sprite shadow, `GX_SPR`, is interface (the owner,
2026-11-30); the graphics modules' other shared state moved out of `oolib.inc` into the library's own
`oodos/lib/gx.inc`, its names kept.

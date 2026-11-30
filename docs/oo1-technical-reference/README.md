# OO-1 Technical Reference

The machine without OODOS: the backplane, memory and banking, the boot, interrupts, DMA and each card's
registers. For whoever writes a BIOS, a driver, OOLIB, or a program that runs on the bare machine or from ROM.
Every section carries a status tag: **built** (on a real card), **emulated** (in the emulator, not yet built) or
**proposed** (designed only). Programs under OODOS should go through the
[Programmer's Guide](../oodos-programmers-guide/README.md) instead, and leave the hardware that OODOS owns alone
([AGENTS.md](../../AGENTS.md)). How the books are kept is in [docs/README.md](../README.md).

No card is built yet, so the book describes the emulator ([emulator/](../../emulator/)). Where the emulator and the
design record ([hw/design.md](../../hw/design.md)) differ, the book says what the emulator does and notes the
difference; [chapter 14](14-emulator-notes.md#what-differs) has them all in one list.

| Chapter | Covers | Proposed, designed only |
|---|---|---|
| 1 [Overview](01-overview.md) | the backplane's signals, slots and module IDs, the clocks | the physical bus (the 98-pin draft); ÷1 |
| 2 [Memory and banking](02-memory-and-banking.md) | physical memory, the four windows, the I/O hole, flash and read-only windows, zero page | reprogramming the flash, two chips (emulated as step B5); the IIe images in ROM A (B5); revision 2's bank 8 aperture |
| 3 [Boot](03-boot.md) | reset and the BIOS's copy of itself, /BOOTSEL, the entry points, the Woz Monitor, booting the SD card | the bus spy; the dispatching entry `$C818` and the flash update, writing the IIe images in ROM A (B5) |
| 4 [Interrupts](04-interrupts.md) | IRQ and NMI, IRQL and IRQH, VEC, Pause/Break | the serial card's INTSTAT |
| 5 [DMA](05-dma.md) | the controller, `$C400`: memory to memory, transfers for a card | revision 3's controller (a block of registers for each channel, CARD and WIDE, the poll and /WAIT), emulated as steps B2, B3 (eight channels) and B4 (16-bit transfers) and revision 3's map; the video port on channel 1 |
| 6 [Video](06-video.md) | the VGA card, `$C480`: layers, sprites, the palette, video memory, interrupts, the splash | revision 2: the card's own 2 MB, the aperture, the data port |
| 7 [Sound](07-sound.md) | the sound card as a device, `$C500`: command records, events, DATA by DMA, `.sid` tunes | |
| 8 [USB](08-usb.md) | the keyboard, mouse, game port and speaker, `$C580` | other layouts, a gamepad, device events, the event FIFO on DMA, a real 558 |
| 9 [Serial and the VIA](09-serial-and-via.md) | the TL16C552A's COM1, COM2 and LPT at `$C300`, the card's registers, the VIA at `$C340` and the joysticks | the user port |
| 10 [Storage](10-storage.md) | the SD card, `$C380`: commands, FAT mounts, DMA; the Disk II in both modes, and how OODOS drives it | |
| 11 [The north bridge and the clock](11-north-bridge-and-rtc.md) | the windows, VEC, MODE, STATUS, the wait states, the interrupt poll, the DS3231, `$C680` | revision 4's other registers: the high windows and MAP, the timebase with its mirror and divider, the window shadow, the random number chip, the common hole; turbo |
| 12 [The front panel](12-front-panel.md) | the console card, `$C700`: switches, keys, lights, the breakpoint | the design's bus-cycle step, breakpoint cycle, EXAM and DEP on the bus, AMODE handling and ISR; the BE lamp; the ESP32's SPI header |
| 13 [Apple II mode](13-apple-ii-mode.md) | entering it, the IIe's memory map and switches, the display, the clock, the Disk II, Ctrl-Reset, what isn't there | the long cycle; the display and character ROM in revision 2's card memory; the IIe images in ROM A, by image (B5) |
| 14 [Emulator notes](14-emulator-notes.md) | the machines and the apps, what the emulator models, every difference from the design, running a program | what isn't there, gathered from the chapters; revision 2 of the video card |
| 15 [Diagnostics](15-diagnostics.md) | the ROM's diagnostics (since BIOS 0.14; as BIOS 0.26 has them): the three entries, the stages, the lights, the report, the way back, the times | |

Everything else is **emulated**: each chapter's other sections, and 155 of the 218 register equates in
[`backplane/bios/backplane.inc`](../../backplane/bios/backplane.inc), each with its entry
([docs/templates/register.md](../templates/register.md); [docs/index/registers.json](../index/registers.json)
lists them). The other 63 are tagged **proposed** though the emulator has them: revision 3's DMA controller's 14
(chapter 5), revision 2's video card's 22 (chapter 6), and the north bridge's 27 that its revisions 2–4 added
(chapter 11: the high windows and MAP, the random number chip, the timebase, the common hole, the mirror, the
divider and the window shadow). Their sections say so under their status ("Emulated as step B2"), as chapter 2's
24-bit bus does for B1. Written in G2; the Disk II's native switches after
OODOS's phase 6.

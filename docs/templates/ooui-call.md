# Template: an OOUI call

One entry for each `ui_` call on [`oodos/include/ooui.inc`](../../oodos/include/ooui.inc)'s `.global` lines, in
the Programmer's Guide's [chapter 9](../oodos-programmers-guide/09-user-interface.md), in ooui.inc's order. Copy
the block below. The headings are fixed, in this order: `check_docs.py` fails an entry that leaves one out, renames
one or moves one. Only **Example** may be left out.

- **The anchor** is `ui-` and the call's name after `ui_` (`ui-load` for `ui_load`), on its own line just before
  the heading.
- **The heading** is `### ui_name: what it does`, with ooui.inc's name.
- **Entry** and **Exit** give every register and record field the call reads or sets, as
  [docs/README.md](../README.md#conventions) writes them.
- **Refusals:** each `UX_` error it gives, carry set and the error in A, and what causes it; or "None."
- **Side effects:** what else changes. Every call changes A, X and Y, W1 and aperture slot 1, and returns with D
  clear; say what else: what is drawn, the focus, the card memory, the pointer.
- **Since:** `UI_IFACE n`, the interface version that first had the call as it is now. A proposed call has
  "Not yet."
- **Status:** `**built**` (in OOUI.BNK and tested) or `**proposed**` (specified, not built).
- **Example** (optional): a tested program, shown with a listing marker so the check holds the listing to the file.

```markdown
<a id="ui-name"></a>
### ui_name: what it does

#### Entry

#### Exit

#### Refusals

#### Side effects

#### Since

#### Status

#### Example <!-- optional -->
```

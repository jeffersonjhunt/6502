#!/usr/bin/env python3
"""check_docs.py's own test (docs/README.md, "Checking the books").

    python3 -I -B docs/tools/test_check_docs.py

Copies what the check reads (docs/, hw/, AGENTS.md, README.md, oodos.inc,
oolib.inc, ooui.inc and backplane.inc, the utilities' sources, ccp.s and
the files the books link to) into a scratch directory, checks the copy as
it is (it must pass), then breaks a fresh copy one way at a time and expects the check to fail, saying
what it found. Python 3's standard library only.
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CHECK = os.path.join(HERE, "check_docs.py")
PG7 = "docs/oodos-programmers-guide/07-function-reference.md"
TR12 = "docs/oo1-technical-reference/12-front-panel.md"
TR10 = "docs/oo1-technical-reference/10-storage.md"
INC = "oodos/include/oodos.inc"
BP = "backplane/bios/backplane.inc"
UNWRITTEN = "docs/tools/unwritten.txt"
UTILS = "oodos/utils"
CCP = "oodos/sys/ccp.s"
SYSINC = "oodos/sys/sys.inc"
APPA = "docs/oodos-programmers-guide/appendix-a-errors.md"
APPD = "docs/oodos-programmers-guide/appendix-d-function-summary.md"
PG8 = "docs/oodos-programmers-guide/08-game-services.md"
PG5 = "docs/oodos-programmers-guide/05-memory-and-banking.md"
PG9 = "docs/oodos-programmers-guide/09-user-interface.md"
PG6 = "docs/oodos-programmers-guide/06-program-formats.md"
OOLIB = "oodos/include/oolib.inc"
OOUI = "oodos/include/ooui.inc"
VMEM = "oodos/include/vmem.inc"
BIOSFN = "oodos/include/biosfn.inc"

# An OOUI call's entry as its template has it (guard D3).
UILOAD = """
<a id="ui-load"></a>
### ui_load: OOUI.BNK loaded

#### Entry

A/X an FCB, or 0.

#### Exit

Carry clear.

#### Refusals

None.

#### Side effects

A, X and Y.

#### Since

`UI_IFACE` 1

#### Status

**built**
"""

# A utility entry as the template has it, for a command that isn't one.
FROB = """
<a id="util-frob"></a>
### FROB: nothing

#### Forms

```
FROB
```

#### Options

None.

#### Output

None.

#### Errors

None.

#### Since

Not yet.

#### Status

**proposed**

#### CP/M 3

None.
"""


def links_out(root):
    """The files outside docs/ and hw/ that docs/ and AGENTS.md link to."""
    out = set()
    for dirpath, _, files in os.walk(os.path.join(root, "docs")):
        for f in files:
            if f.endswith(".md"):
                out |= targets(root, os.path.join(dirpath, f))
    out |= targets(root, os.path.join(root, "AGENTS.md"))
    return {p for p in out if not p.startswith(("docs" + os.sep, "hw" + os.sep))}


def targets(root, path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    out = set()
    found = re.findall(r"\]\(([^)\s#]+)(?:#[^)]*)?\)", text)
    # A listing's file too, if it is there: docs/README.md shows the marker itself, in a code block.
    found += [t for t in re.findall(r"^<!--\s*listing:\s*(\S+?)(?::\d+-\d+)?\s*-->\s*$", text, re.M)
              if os.path.isfile(os.path.join(os.path.dirname(path), t))]
    for t in found:
        if not re.match(r"^[a-z][a-z0-9+.-]*:", t):
            p = os.path.relpath(os.path.normpath(os.path.join(os.path.dirname(path), t)), root)
            if not p.startswith(".."):
                out.add(p)
    return out


def copy_tree(dest):
    ignore = shutil.ignore_patterns("build", "__pycache__")
    for d in ("docs", "hw", UTILS):
        shutil.copytree(os.path.join(REPO, d), os.path.join(dest, d), ignore=ignore)
    for f in sorted({"AGENTS.md", "README.md", INC, OOLIB, OOUI, VMEM, BIOSFN, BP, CCP, SYSINC} | links_out(REPO)):
        src = os.path.join(REPO, f)
        if os.path.isdir(src):
            os.makedirs(os.path.join(dest, f), exist_ok=True)  # a link to a directory: it need only exist
            continue
        os.makedirs(os.path.dirname(os.path.join(dest, f)), exist_ok=True)
        shutil.copy2(src, os.path.join(dest, f))


def run(root, *args):
    p = subprocess.run([sys.executable, "-I", "-B", CHECK, "--root", root, *args],
                       capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def edit(root, rel, old, new, count=1):
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if old not in text:
        raise AssertionError(f"the case's own text isn't in {rel}: {old!r}")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text.replace(old, new, count))


def edit_re(root, rel, pattern, new):
    """The first match of `pattern` in `rel` replaced by `new` (re.sub's), so a case needn't name text, such as
    a version, that the books change."""
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if not re.search(pattern, text):
        raise AssertionError(f"the case's own pattern isn't in {rel}: {pattern!r}")
    with open(path, "w", encoding="utf-8") as f:
        f.write(re.sub(pattern, new, text, count=1))


def append(root, rel, text):
    with open(os.path.join(root, rel), "a", encoding="utf-8") as f:
        f.write(text)


def write(root, rel, text):
    with open(os.path.join(root, rel), "w", encoding="utf-8") as f:
        f.write(text)


def drop_line(root, rel, pattern):
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines(keepends=True)
    kept = [l for l in lines if not re.match(pattern, l)]
    if len(kept) == len(lines):
        raise AssertionError(f"no line {pattern!r} in {rel}")
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(kept)


def oolib_iface(root):
    """sys.inc's OOLIB_IFACE in the copy, so a case needn't name a version the books change."""
    with open(os.path.join(root, SYSINC), encoding="utf-8") as f:
        return int(re.search(r"^OOLIB_IFACE\s*=\s*(\d+)", f.read(), re.M).group(1))


def ui_iface(root):
    """ooui.inc's UI_IFACE in the copy (guard D5)."""
    with open(os.path.join(root, OOUI), encoding="utf-8") as f:
        return int(re.search(r"^UI_IFACE\s*=\s*(\d+)", f.read(), re.M).group(1))


def unlist(root, line):
    """A line taken off unwritten.txt, as a writer does when the entry or the name is written."""
    drop_line(root, UNWRITTEN, rf"^{re.escape(line)}\n")


def listed(root, line):
    with open(os.path.join(root, UNWRITTEN), encoding="utf-8") as f:
        return line in f.read().splitlines()


def unwrite_call(root, anchor):
    """An OOUI call's entry taken out of chapter 9 and its anchor put on unwritten.txt, as before it was written, so
    a case can write it again whether or not the books have it now (roadmap phase 4's branch B wrote them all).
    The books mustn't link to the anchor (#ui-load, #ui-open), which this takes away."""
    path = os.path.join(root, PG9)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    m = re.search(rf'^<a id="{re.escape(anchor)}"></a>\n.*?(?=^<a id="ui-|^## |\Z)', text, re.M | re.S)
    if m:
        # its text kept as plain paragraphs at the chapter's end, anchor and headings gone, so the names it
        # names stay named (guard D4) and only the entry is unwritten
        kept = re.sub(r"^#+ ", "", m.group(0).split("\n", 1)[1], flags=re.M)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text[:m.start()] + text[m.end():] + "\n" + kept)
    if not listed(root, anchor):
        append(root, UNWRITTEN, anchor + "\n")


def unwrite_name(root, name):
    """A name taken out of the Programmer's Guide's code spans (made another word there) and put on unwritten.txt,
    as before it was written, whether or not the books name it now."""
    d = os.path.join(root, "docs", "oodos-programmers-guide")
    for f in os.listdir(d):
        if f.endswith(".md"):
            path = os.path.join(d, f)
            with open(path, encoding="utf-8") as fh:
                text = fh.read()
            cut = re.sub(r"`[^`\n]+`", lambda m: re.sub(rf"\b{re.escape(name)}\b", "x" + name, m.group(0)), text)
            if cut != text:
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(cut)
    if not listed(root, "name-" + name):
        append(root, UNWRITTEN, f"name-{name}\n")


def add_uiload(root, rel, text):
    """UILOAD (or a broken copy) appended to a book, ui_load's own entry taken out and listed first."""
    unwrite_call(root, "ui-load")
    append(root, rel, text)


def coverage_adds_up(root, out):
    """make coverage's lines for guard D4's names add up, with D3's calls, to the names the check counted: so no
    call is counted twice, as a name in the books too."""
    total = int(re.search(r"(\d+) include names", out).group(1))
    calls = int(re.search(r"(\d+) OOUI calls", out).group(1))
    lines = re.findall(r"^(\S+)'s names: (\d+) in the books, (\d+) to write$", out, re.M)
    files = {f for f, _, _ in lines}
    return ({"oodos.inc", "biosfn.inc", "oolib.inc", "vmem.inc", "ooui.inc"} <= files
            and sum(int(a) + int(b) for _, a, b in lines) + calls == total)


def ooui_row(root, out):
    """ooui.json's row for ui_load is its entry's: written, its anchor, file, Since and Status."""
    import json
    with open(os.path.join(root, "docs/index/ooui.json"), encoding="utf-8") as f:
        rows = {r["name"]: r for r in json.load(f)}
    return (rows.get("ui_load") == {"name": "ui_load", "documented": True, "anchor": "ui-load",
                                    "file": "oodos-programmers-guide/09-user-interface.md",
                                    "since": "`UI_IFACE` 1", "status": "built"}
            and rows.get("ui_open", {}).get("documented") is False)


def pruned(root, out):
    """--prune took off unwritten.txt the call and the name written now, and only those: what it took off"""
    with open(os.path.join(root, UNWRITTEN), encoding="utf-8") as f:
        lines = set(f.read().splitlines())
    return ("ui-load" not in lines and "name-RSX_PREFIX_LEN" not in lines and "ui-open" in lines
            and "name-OH_LEN" in lines and "pruned 2 written entries and names" in out)


def drop_listings(root):
    """Every listing marker in the books gone, wherever the books have them."""
    for dirpath, _, files in os.walk(os.path.join(root, "docs")):
        for f in files:
            if f.endswith(".md"):
                path = os.path.join(dirpath, f)
                with open(path, encoding="utf-8") as fh:
                    text = fh.read()
                cut = re.sub(r"^<!--\s*listing:[^\n]*-->\n", "", text, flags=re.M)
                if cut != text:
                    with open(path, "w", encoding="utf-8") as fh:
                        fh.write(cut)


def edit_entry(root, rel, anchor, old, new):
    """edit(), but only within the entry whose anchor is `anchor`, up to the next entry's."""
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    start = text.index(f'<a id="{anchor}"></a>')
    end = text.find('<a id="', start + 1)
    end = len(text) if end < 0 else end
    if old not in text[start:end]:
        raise AssertionError(f"the case's own text isn't in {rel}'s {anchor}: {old!r}")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text[:start] + text[start:end].replace(old, new, 1) + text[end:])


def drop_entry(root, rel, anchor):
    """An entry taken out of its chapter: from its anchor to the next anchor, or the end."""
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    start = text.index(f'<a id="{anchor}"></a>')
    end = text.find('<a id="', start + 1)
    end = len(text) if end < 0 else end
    with open(path, "w", encoding="utf-8") as f:
        f.write(text[:start] + text[end:])


# (name, what breaks the copy, a message the check must give; None: the check must pass)
CASES = [
    ("the tree as it is", lambda r: None, None),
    ("a function in oodos.inc with no entry",
     lambda r: edit(r, INC, "F_PARSE         = 152", "F_PARSE         = 152\nF_NEWONE        = 200"),
     "no entry bdos-200 (F_NEWONE)"),
    ("a function in hex in oodos.inc with no entry",
     lambda r: edit(r, INC, "F_PARSE         = 152", "F_PARSE         = 152\nF_NEWONE        = $C8"),
     "no entry bdos-200 (F_NEWONE)"),
    ("a function in oodos.inc the check can't read",
     lambda r: edit(r, INC, "F_PARSE         = 152", "F_PARSE         = 152\nF_NEWONE        = 2OO"),
     "can't evaluate F_NEWONE = 2OO"),
    ("oodos.inc renames a function an entry names",
     lambda r: edit(r, INC, "C_WRITESTR      = 9", "C_PRINTSTR      = 9"),
     "oodos.inc calls function 9 C_PRINTSTR, not C_WRITESTR"),
    ("an entry for a function oodos.inc hasn't",
     lambda r: drop_line(r, INC, r"^C_WRITESTR\s*="), "function 9 isn't in oodos.inc"),
    ("an I/O equate in backplane.inc with no entry",
     lambda r: edit(r, BP, "NB_ID           = NB + $7F", "NB_ID           = NB + $7F\nNB_NEW          = NB + $27"),
     "no entry reg-c6a7 (NB_NEW)"),
    ("a register with no entry, on the unwritten list",
     lambda r: (drop_entry(r, TR12, "reg-c77f"), append(r, UNWRITTEN, "reg-c77f\n"), run(r, "--write-index")), None),
    ("a written register put back on unwritten.txt",
     lambda r: append(r, UNWRITTEN, "reg-c77f\n"), "reg-c77f is written now: take it off the list"),
    ("a register entry at an address no equate has",
     lambda r: (edit(r, TR12, '<a id="reg-c77f">', '<a id="reg-c77e">'),
                edit(r, TR12, "### $C77F CONSOLE_ID", "### $C77E CONSOLE_ID")),
     "no equate in backplane.inc is $C77E"),
    ("a register entry naming an equate of another address",
     lambda r: edit_entry(r, TR12, "reg-c77f", "`CONSOLE_ID`", "`CONSOLE_ID`, `CONSOLE_IEN`"),
     "CONSOLE_IEN is $C718 in backplane.inc, not $C77F"),
    ("a register entry leaving out an equate of its address",
     lambda r: edit(r, BP, "CONSOLE_ID      = $C77F", "CONSOLE_ID      = $C77F\nCONSOLE_TWO     = $C77F"),
     "CONSOLE_TWO is $C77F too, and its Equates don't name it"),
    ("a register entry with the wrong module",
     lambda r: edit_entry(r, TR12, "reg-c77f", "E, the console card", "D, the north bridge"),
     "$C77F is module E's"),
    ("a register entry with the wrong module name",
     lambda r: edit_entry(r, TR12, "reg-c77f", "E, the console card", "E, the north bridge"),
     "module E is the console card"),
    ("a Disk II register entry with the wrong module name",
     lambda r: edit_entry(r, TR10, "reg-c67f", "C, the Disk II card", "C, the video card"),
     "module C is the Disk II card"),
    ("a written entry still on the unwritten list",
     lambda r: append(r, UNWRITTEN, "bdos-9\n"), "bdos-9 is written now: take it off the list"),
    ("an unwritten name that names nothing",
     lambda r: append(r, UNWRITTEN, "bdos-201\n"), "bdos-201 names nothing in the sources"),
    ("a utility with no entry and off the list",
     lambda r: edit(r, "docs/oodos-users-guide/04-built-in-commands.md", '<a id="util-type"></a>\n', ""),
     "no entry util-type (oodos/utils/type.s)"),
    ("a utility misspelled on the list",
     lambda r: append(r, UNWRITTEN, "util-setdeff\n"), "util-setdeff names nothing in the sources"),
    ("a new utility's source with no entry",
     lambda r: write(r, UTILS + "/newone.s", "; a new utility\n"), "no entry util-newone (oodos/utils/newone.s)"),
    ("a utility entry for a command that isn't one",
     lambda r: append(r, "docs/oodos-users-guide/05-utilities.md", FROB),
     "util-frob: no oodos/utils/frob.s, built-in or planned command"),
    ("a built-in with a hex length and no entry",
     lambda r: edit(r, CCP, '                .byte   2, "GO"',
                    '                .byte   $04, "HELP"\n                .word   B_HELP\n                .byte   2, "GO"'),
     "no entry util-help (a built-in in ccp.s)"),
    ("a line in BINAMES the check can't read",
     lambda r: edit(r, CCP, '                .byte   2, "GO"',
                    '                .byte   4 "HELP"\n                .word   B_HELP\n                .byte   2, "GO"'),
     "BINAMES: '.byte   4 \"HELP\"' isn't"),
    ("an entry missing a template heading",
     lambda r: edit(r, PG7, "#### Cycles\n\nNot measured.", "Not measured."), "no '#### Cycles'"),
    ("an entry's headings out of order",
     lambda r: edit_re(r, PG7, r"#### Since\n\n(OODOS \d+\.\d+)\n\n#### Status\n\n\*\*built\*\*",
                       r"#### Status\n\n**built**\n\n#### Since\n\n\1"),
     "no '#### Since' where the function template has it"),
    ("an entry with a heading the template hasn't",
     lambda r: edit(r, PG7, "#### CP/M 3\n", "#### Notes\n\nSome.\n\n#### CP/M 3\n"), "no '#### CP/M 3'"),
    ("an entry with an unknown status", lambda r: edit(r, PG7, "**built**", "**done**"), "its Status is"),
    ("an entry whose heading has another number",
     lambda r: edit(r, PG7, "### 9 C_WRITESTR:", "### 8 C_WRITESTR:"), "bdos-9: the heading says function 8"),
    ("a function entry in another book",
     lambda r: (edit(r, PG7, '<a id="bdos-2"></a>\n', ""),
                append(r, "docs/oodos-users-guide/06-errors.md",
                       "\n<a id=\"bdos-2\"></a>\n### 2 C_WRITE: a character\n")), "a function entry belongs in"),
    ("the same entry twice",
     lambda r: append(r, "docs/oodos-programmers-guide/appendix-a-errors.md",
                      "\n<a id=\"bdos-9\"></a>\n### 9 C_WRITESTR: again\n"), "entry bdos-9 twice"),
    ("an anchor twice in a file",
     lambda r: append(r, "docs/oodos-users-guide/06-errors.md", '\n<a id="here"></a>\n\n<a id="here"></a>\n'),
     "anchor here twice"),
    ("a link to a file that isn't there",
     lambda r: append(r, "docs/oodos-users-guide/06-errors.md", "\nSee [nothing](no-such-file.md).\n"),
     "link to no-such-file.md: no docs/oodos-users-guide/no-such-file.md"),
    ("a link to an anchor that isn't there",
     lambda r: append(r, "docs/oodos-users-guide/06-errors.md",
                      "\nSee [it](../oodos-programmers-guide/07-function-reference.md#bdos-201).\n"),
     "no anchor bdos-201 in docs/oodos-programmers-guide/07-function-reference.md"),
    ("a link to a heading of hw/ that isn't there",
     lambda r: append(r, "docs/oodos-users-guide/06-errors.md", "\nSee [it](../../hw/oodos.md#no-such-heading).\n"),
     "no anchor no-such-heading in hw/oodos.md"),
    ("a link from hw/ into docs/ to a file that isn't there",
     lambda r: append(r, "hw/oodos.md", "\nSee [nothing](../docs/no-such-file.md).\n"),
     "link to ../docs/no-such-file.md: no docs/no-such-file.md"),
    ("a link from README.md into docs/ to an anchor that isn't there",
     lambda r: edit(r, "README.md", "](docs/README.md)", "](docs/README.md#no-such-heading)"),
     "no anchor no-such-heading in docs/README.md"),
    ("a listing that isn't its file",
     lambda r: edit(r, "docs/examples/writestr.s", "; the function in Y", "; Y: the function"),
     "listing of ../examples/writestr.s differs from the file at its line 11"),
    ("a listing marker that isn't one",
     lambda r: edit(r, PG7, "<!-- listing: ../examples/writestr.out -->", "<!-- listing ../examples/writestr.out -->"),
     "a listing marker that isn't"),
    ("no listings", drop_listings, "examined no listings"),
    ("an example's code with no listing marker",
     lambda r: edit(r, PG7, "At the prompt, with WRITESTR.COM", "```\n        lda     #0\n```\n\nAt the prompt, with WRITESTR.COM"),
     "a code block under #### Example with no listing marker"),
    ("a heading under an entry's field is part of that field",
     lambda r: edit(r, PG7, "#### Errors\n\nNone.\n", "#### Errors\n\nNone.\n\n##### In each error mode\n\nThe same.\n"),
     None),
    ("an example's code under a deeper heading with no listing marker",
     lambda r: edit(r, PG7, "At the prompt, with WRITESTR.COM",
                    "##### Another\n\n```\n        lda     #0\n```\n\nAt the prompt, with WRITESTR.COM"),
     "a code block under #### Example with no listing marker"),
    ("a listed example with no expected output",
     lambda r: os.remove(os.path.join(r, "docs/examples/writestr.out")),
     "an example with no expected output isn't tested"),
    ("an example with a utility's name",
     lambda r: (write(r, "docs/examples/date.s", "; not DATE.COM\n"), write(r, "docs/examples/date.out", "")),
     "date is a utility's name"),
    ("a C example with no expected output",
     lambda r: write(r, "docs/examples/cnoout.c", "int main(void) { return 0; }\n"),
     "docs/examples/cnoout.c: no expected output beside it"),
    ("a C example and a ca65 one with one name",
     lambda r: (write(r, "docs/examples/writestr.c", "int main(void) { return 0; }\n")),
     "writestr.s and writestr.c: two programs"),
    ("an example with a name longer than 8",
     lambda r: (write(r, "docs/examples/longnamed.s", "; LONGNAMED\n"), write(r, "docs/examples/longnamed.out", "")),
     "a name longer than 8 characters"),
    ("a Technical Reference section with no status tag",
     lambda r: append(r, "docs/oo1-technical-reference/14-emulator-notes.md", "\n## Untagged\n\nText.\n"),
     "section 'Untagged' doesn't start with 'Status:"),
    ("no Technical Reference sections",
     lambda r: [os.remove(os.path.join(r, "docs/oo1-technical-reference", f))
                for f in os.listdir(os.path.join(r, "docs/oo1-technical-reference")) if f != "README.md"],
     "examined no Technical Reference sections"),
    ("an index edited by hand",
     lambda r: edit_re(r, "docs/index/functions.json", r'"since": "OODOS \d+\.\d+"', '"since": "OODOS 9.9"'),
     "docs/index/functions.json: isn't what the entries generate"),
    ("a register index edited by hand",
     lambda r: edit(r, "docs/index/registers.json", '"status": "emulated"', '"status": "proposed"'),
     "docs/index/registers.json: isn't what the entries generate"),
    ("an index naming an anchor that isn't there",
     lambda r: edit(r, "docs/index/functions.json", '"anchor": "bdos-9"', '"anchor": "bdos-999"'),
     "anchor bdos-999 isn't in oodos-programmers-guide/07-function-reference.md"),
    ("appendix A's unassigned numbers with 77-97 back in them (guard D1)",
     lambda r: edit_re(r, APPA, r"the unassigned 61–71, \d+–97 and", "the unassigned 61–71, 77–97 and"),
     "listed but not free"),
    ("appendix D's unassigned numbers missing one (guard D1)",
     lambda r: edit_re(r, APPD, r"the unassigned 61-71, 86-97 and", "the unassigned 61-71, 87-97 and"),
     "free but not listed"),
    ("chapter 5's table with 84 no longer reserved (guard D1)",
     lambda r: edit(r, PG5, "| 79, 84 | reserved for OODOS", "| 79 | reserved for OODOS"),
     "chapter 5's reserved numbers aren't oodos.inc's and the policy's: [] listed reserved but not, [84]"),
    ("chapter 5's table giving 86 away (guard D1)",
     lambda r: edit(r, PG5, "| 86–97 | OODOS's reserve, unassigned", "| 87–97 | OODOS's reserve, unassigned"),
     "chapter 5's unassigned numbers aren't oodos.inc's and the policy's: [] listed unassigned but not, [86]"),
    ("a reserved number given a function in oodos.inc (guard D1)",
     lambda r: edit(r, INC, "F_PARSE         = 152", "F_PARSE         = 152\nO_RESERVED      = 79"),
     "79 is reserved, but oodos.inc names it O_RESERVED"),
    ("chapter 8's current interface version behind sys.inc's (guard D2)",
     lambda r: edit_re(r, PG8, r"\*\*The current interface version is \d+\*\*",
                       "**The current interface version is 22**"),
     "says the current interface version is 22"),
    ("chapter 8's table of versions short of sys.inc's (guard D2)",
     lambda r: drop_line(r, PG8, rf"^\| {oolib_iface(r)} \| "), "the table of interface versions ends at"),
    # Guard D3: OOUI's calls
    ("a ui_ call on ooui.inc's .global lines with no entry (guard D3)",
     lambda r: edit(r, OOUI, ".global ui_setrange,", ".global ui_newone, ui_setrange,"),
     "no entry ui-newone (ooui.inc's ui_newone), and it isn't in docs/tools/unwritten.txt"),
    ("a call's entry written and taken off the list (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD), unlist(r, "ui-load"), run(r, "--write-index")), None),
    ("a call's entry written and still on the list (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD), run(r, "--write-index")), "ui-load is written now: take it off the list"),
    ("an entry for a call ooui.inc hasn't (guard D3)",
     lambda r: append(r, PG9, UILOAD.replace("ui-load", "ui-frob").replace("ui_load", "ui_frob")),
     "ui-frob: ooui.inc's .global lines have no ui_frob"),
    ("a call on the list that names nothing (guard D3)",
     lambda r: append(r, UNWRITTEN, "ui-frob\n"), "ui-frob names nothing in the sources"),
    ("a call's entry with a heading that isn't its name (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD.replace("### ui_load:", "### UI_LOAD:")), unlist(r, "ui-load")),
     "ui-load: the heading isn't '### ui_name: what'"),
    ("a call's entry missing a template heading (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD.replace("#### Refusals\n\nNone.\n\n", "")), unlist(r, "ui-load")),
     "ui-load: no '#### Refusals' where the call template has it"),
    ("a built call's Since that isn't a UI_IFACE (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD.replace("`UI_IFACE` 1", "OODOS 0.9")), unlist(r, "ui-load")),
     "ui-load: a built call's Since is 'UI_IFACE n'"),
    ("a call's entry outside chapter 9 (guard D3)",
     lambda r: (add_uiload(r, PG8, UILOAD), unlist(r, "ui-load")),
     "ui-load: an OOUI call's entry belongs in oodos-programmers-guide's 09-user-interface.md"),
    ("no ui_ calls on ooui.inc's .global lines (guard D3)",
     lambda r: [drop_line(r, OOUI, r"^\.global ui_")] and [unlist(r, f"ui-{n}") for n in (
         "open close poll show hide flags settext setvalue getvalue dirty redraw focus getfocus rect info theme "
         "suspend resume setrange msgbox pick relist").split() if listed(r, f"ui-{n}")],
     "examined no ui_ calls on ooui.inc's .global lines"),
    ("ooui.json says what a call's entry says (guard D3)",
     lambda r: (unwrite_call(r, "ui-open"), add_uiload(r, PG9, UILOAD), unlist(r, "ui-load"),
                run(r, "--write-index")), ooui_row),
    ("a call's Since past ooui.inc's UI_IFACE (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD.replace("`UI_IFACE` 1", "`UI_IFACE` 99")), unlist(r, "ui-load")),
     "ui-load: its Since is UI_IFACE 99, and ooui.inc's UI_IFACE is"),
    ("a call's Since of UI_IFACE 0 (guard D3)",
     lambda r: (add_uiload(r, PG9, UILOAD.replace("`UI_IFACE` 1", "`UI_IFACE` 0")), unlist(r, "ui-load")),
     "ui-load: its Since is UI_IFACE 0"),
    ("a .global line with a token that isn't a name (guard D3, D4)",
     lambda r: edit(r, OOUI, ".global ui_setrange,", ".global ui_x+1, ui_setrange,"),
     "can't read 'ui_x+1' on a .global line"),
    # Guard D4: the includes' names
    ("a name in oolib.inc nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, OOLIB, ".global GX_FONT, GX_TEXT, GX_ASSET", ".global GX_FONT, GX_TEXT, GX_ASSET, GX_NEWONE"),
     "GX_NEWONE isn't in the Programmer's Guide as a code span, and name-GX_NEWONE isn't in docs/tools/unwritten.txt"),
    ("an equate in oodos.inc nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, INC, "F_PARSE         = 152", "F_PARSE         = 152\nSL_NEWONE       = 3"),
     "SL_NEWONE isn't in the Programmer's Guide as a code span"),
    ("a macro in ooui.inc not in chapter 9 and off the list (guard D4)",
     lambda r: edit(r, OOUI, ".endmacro\n\n.endif", ".endmacro\n.macro UI_NEWONE id\n        .byte id\n.endmacro\n.endif"),
     "UI_NEWONE isn't in the Programmer's Guide's 09-user-interface.md as a code span"),
    ("a name written in a code span and taken off the list (guard D4)",
     lambda r: (append(r, PG6, "\nThe prefix is `RSX_PREFIX_LEN` bytes.\n"), unlist(r, "name-RSX_PREFIX_LEN")), None),
    ("a name written in a code span and still on the list (guard D4)",
     lambda r: append(r, PG6, "\nThe prefix is `RSX_PREFIX_LEN` bytes.\n"),
     "name-RSX_PREFIX_LEN is in the Programmer's Guide now: take it off the list"),
    ("an ooui.inc name in chapter 9 and still on the list (guard D4)",
     lambda r: (unwrite_name(r, "UW_LEN"), append(r, PG9, "\nA record is `UW_LEN` bytes.\n")),
     "name-UW_LEN is in the Programmer's Guide's 09-user-interface.md now: take it off the list"),
    ("an ooui.inc name only outside chapter 9, taken off the list (guard D4)",
     lambda r: (unwrite_name(r, "UW_LEN"), append(r, PG8, "\nA record is `UW_LEN` bytes.\n"), unlist(r, "name-UW_LEN")),
     "UW_LEN isn't in the Programmer's Guide's 09-user-interface.md as a code span"),
    ("a name only in a fenced block, taken off the list (guard D4)",
     lambda r: (append(r, PG6, "\n```\n        lda     #RSX_PREFIX_LEN ; `RSX_PREFIX_LEN` bytes\n```\n"), unlist(r, "name-RSX_PREFIX_LEN")),
     "RSX_PREFIX_LEN isn't in the Programmer's Guide as a code span"),
    ("a name only in prose, not a code span, taken off the list (guard D4)",
     lambda r: (append(r, PG6, "\nThe prefix is RSX_PREFIX_LEN bytes.\n"), unlist(r, "name-RSX_PREFIX_LEN")),
     "RSX_PREFIX_LEN isn't in the Programmer's Guide as a code span"),
    ("a listed name that no include defines (guard D4)",
     lambda r: append(r, UNWRITTEN, "name-NO_SUCH\n"), "name-NO_SUCH names nothing in oodos.inc, oolib.inc, ooui.inc or the files they include"),
    ("a name listed twice (guard D4)",
     lambda r: (unwrite_name(r, "UW_LEN"), append(r, UNWRITTEN, "name-UW_LEN\n")), "name-UW_LEN twice"),
    ("a private name and the include guard aren't asked for (guard D4)",
     lambda r: edit(r, OOLIB, ".endif", "_OOLIB_OWN      = 1\n.endif"), None),
    ("a line in an include the check can't read (guard D4)",
     lambda r: edit(r, OOLIB, ".endif", "        lda     #1\n.endif"), "can't read 'lda     #1'"),
    ("a name defined twice in an include (guard D4)",
     lambda r: edit(r, OOUI, ".endmacro\n\n.endif", ".endmacro\nUW_LEN          = 16\n.endif"), "UW_LEN twice"),
    ("a .define nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\n.define OO_TWO 2'), "OO_TWO isn't in"),
    ("a label nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\nOO_LABEL:'), "OO_LABEL isn't in"),
    ("a := equate nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\nOO_COLON := 3'), "OO_COLON isn't in"),
    ("a .set equate nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\nOO_SET .set 4'), "OO_SET isn't in"),
    ("a .macro inside a macro (guard D4)",
     lambda r: edit(r, OOUI, ".macro UI_DESKTOP id\n", ".macro UI_DESKTOP id\n.macro UI_INNER\n"),
     ".macro inside a macro"),
    ("a macro ended by .endmac, then a name off the list (guard D4)",
     lambda r: edit(r, OOUI, ".endmacro\n\n.endif", ".endmac\nUX_NEWONE       = 99\n.endif"),
     "UX_NEWONE isn't in the Programmer's Guide's 09-user-interface.md"),
    ("a macro ended by an indented .endmacro, then a name off the list (guard D4)",
     lambda r: edit(r, OOUI, ".endmacro\n\n.endif", "        .endmacro\nUX_NEWONE       = 99\n.endif"),
     "UX_NEWONE isn't in the Programmer's Guide's 09-user-interface.md"),
    ("a macro with no .endmacro (guard D4)",
     lambda r: edit(r, OOUI, ".endmacro\n\n.endif", "\n.endif"), ".macro with no .endmacro"),
    ("a name only in an HTML comment, taken off the list (guard D4)",
     lambda r: (unwrite_name(r, "UW_LEN"), append(r, PG9, "\n<!-- TODO: `UW_LEN` -->\n"), unlist(r, "name-UW_LEN")),
     "UW_LEN isn't in the Programmer's Guide's 09-user-interface.md as a code span"),
    ("a name only in an HTML comment over lines, taken off the list (guard D4)",
     lambda r: (unwrite_name(r, "UW_LEN"), append(r, PG9, "\n<!-- TODO:\nA record is `UW_LEN` bytes.\n-->\n"),
                unlist(r, "name-UW_LEN")),
     "UW_LEN isn't in the Programmer's Guide's 09-user-interface.md as a code span"),
    # Guard D4: the files the includes include, read under the includer's rule
    ("a name of vmem.inc, through oolib.inc, nowhere in the Programmer's Guide and off the list (guard D4)",
     lambda r: unlist(r, "name-VM_PROG"), "VM_PROG isn't in the Programmer's Guide as a code span"),
    ("a member added to biosfn.inc's .enum, through oodos.inc (guard D4)",
     lambda r: edit(r, BIOSFN, "        COUNT\n", "        COUNT\n        NEWONE\n"),
     "BIOS::NEWONE isn't in the Programmer's Guide as a code span"),
    ("an .enum member written as NAME::MEMBER and still on the list (guard D4)",
     lambda r: append(r, PG6, "\nThe first is `BIOS::BOOT`.\n"),
     "name-BIOS::BOOT is in the Programmer's Guide now: take it off the list"),
    ("an .enum with no .endenum (guard D4)",
     lambda r: edit(r, BIOSFN, ".endenum\n", ""), ".enum BIOS with no .endenum"),
    ("an include from outside oodos/include (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "../sys/sys.inc"'),
     '.include "../sys/sys.inc": not a file in oodos/include'),
    ("an include of a file that isn't there (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\n.include "nosuch.inc"'),
     '.include "nosuch.inc": not a file in oodos/include'),
    ("a top-level .assert in an include (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\n.assert 1 = 1, error, "one"'), None),
    ("a .define with arguments is its name (guard D4)",
     lambda r: edit(r, OOLIB, '.include "vmem.inc"', '.include "vmem.inc"\n.define OO_MAX(a, b) ((a) > (b))'),
     "OO_MAX isn't in the Programmer's Guide as a code span, and name-OO_MAX isn't"),
    ("make coverage's names add up, D3's calls apart (guard D4)",
     lambda r: None, coverage_adds_up, ("--coverage",)),
    # --prune (make prune): the list shrunk by the check, not by hand
    ("--prune takes what is written now off the list",
     lambda r: (unwrite_call(r, "ui-open"), add_uiload(r, PG9, UILOAD),
                append(r, PG6, "\nThe prefix is `RSX_PREFIX_LEN` bytes.\n"), run(r, "--write-index")), pruned,
     ("--prune",)),
    ("--prune leaves a listed name that names nothing, which fails",
     lambda r: append(r, UNWRITTEN, "name-NO_SUCH\n"), "name-NO_SUCH names nothing", ("--prune",)),
    # Guard D5: OOUI's version
    ("chapter 9's UI_IFACE behind ooui.inc's (guard D5)",
     lambda r: edit_re(r, PG9, r"\*\*The current `UI_IFACE` is \d+\*\*",
                       f"**The current `UI_IFACE` is {ui_iface(r) - 1}**"),
     "says the current UI_IFACE is"),
    ("ooui.inc's UI_IFACE raised and chapter 9 not (guard D5)",
     lambda r: edit_re(r, OOUI, r"(?m)^UI_IFACE        = \d+", f"UI_IFACE        = {ui_iface(r) + 1}"),
     "says the current UI_IFACE is"),
    ("ooui.inc with no UI_IFACE = n (guard D5)",
     lambda r: drop_line(r, OOUI, r"^UI_IFACE\s*="), "no UI_IFACE = n (guard D5)"),
    ("chapter 9 with no UI_IFACE line (guard D5)",
     lambda r: edit_re(r, PG9, r"\*\*The current `UI_IFACE` is (\d+)\*\*", r"The current `UI_IFACE` is \1"),
     "no one line '**The current `UI_IFACE` is N**' (guard D5)"),
    ("no function numbers in oodos.inc",
     lambda r: edit(r, INC, "; BDOS functions", "; (no functions)"), "examined no function numbers in oodos.inc"),
    ("no I/O equates in backplane.inc",
     lambda r: open(os.path.join(r, BP), "w").close(), "examined no I/O equates in backplane.inc"),
]


def main():
    failed = 0
    with tempfile.TemporaryDirectory(prefix="check_docs.") as tmp:
        for i, (name, breaks, want, *args) in enumerate(CASES):
            root = os.path.join(tmp, str(i))
            copy_tree(root)
            breaks(root)
            code, out = run(root, *(args[0] if args else ()))
            if callable(want):  # a check of what it printed, the copy as it is
                ok = code == 0 and want(root, out)
            elif want is None:
                ok = code == 0 and "check_docs: OK" in out
            else:
                ok = code == 1 and want in out
            print(f"{'ok  ' if ok else 'FAIL'} {name}")
            if not ok:
                failed += 1
                wanted = ("a pass" if want is None else want.__doc__.split(":")[0].strip() if callable(want)
                          else repr(want))
                print(f"     exit {code}; wanted {wanted}; it said:")
                print("     " + out.strip().replace("\n", "\n     "))
            shutil.rmtree(root)
    print(f"test_check_docs: {len(CASES)} cases, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

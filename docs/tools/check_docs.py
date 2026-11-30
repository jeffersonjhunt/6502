#!/usr/bin/env python3
"""The books' drift check (docs/README.md, "Checking the books").

    python3 -I -B docs/tools/check_docs.py              # check; exit 1 on any failure
    python3 -I -B docs/tools/check_docs.py --coverage   # and list what isn't written yet
    python3 -I -B docs/tools/check_docs.py --write-index  # regenerate docs/index/*.json
    python3 -I -B docs/tools/check_docs.py --prune     # and take what is written now off unwritten.txt

Checks, against the sources the books describe:

  - every BDOS function number in oodos/include/oodos.inc has an entry in the
    Programmer's Guide, and every entry's number and name are there;
  - every I/O register equate in backplane/bios/backplane.inc (an address in
    $C000-$C7FF) has an entry in the Technical Reference, and every register
    entry's address and equates are an equate's, and its Module the module's
    ID and name (MODULES);
  - every utility (oodos/utils/NAME.s), every built-in command (ccp.s's
    BINAMES, by its long name) and each command PLANNED has a util- entry,
    and every util- entry is one of them; a line among oodos.inc's functions
    or in BINAMES that it can't read fails;
  - an entry not written yet is named in docs/tools/unwritten.txt, and a name
    there that is written now (or names nothing) fails, so the list shrinks;
  - entries follow their template's headings (docs/templates/), in order;
  - every anchor the indexes name exists; no anchor twice; every relative link
    in docs/ and AGENTS.md, and every one in hw/*.md and README.md into docs/,
    resolves, to a file and to its anchor;
  - a listing marked <!-- listing: path --> is that file, byte for byte, and
    a listed example under docs/examples has its expected output beside it;
    a marker that isn't one fails, and so does a code block under an entry's
    #### Example (or a deeper heading under it) with no marker before it;
    no example has a utility's name (oodos/Makefile would build the utility)
    or a name longer than 8 characters;
  - every section of the Technical Reference carries a status tag, and it
    examined some;
  - docs/index/*.json are what the entries generate;
  - appendices A and D list the function numbers OODOS hasn't: their
    unassigned numbers are 0-152 less oodos.inc's functions and the reserved
    79 and 84, which they name apart; and chapter 5's table of function
    numbers agrees: its assigned rows are oodos.inc's functions, its reserved
    row 79 and 84, its unassigned rows the rest of 0-152 (the interface
    audit's guard D1);
  - chapter 8's line "The current interface version is N" says sys.inc's
    OOLIB_IFACE, and so does the last row of its table of versions (guard D2);
  - every ui_ call on ooui.inc's .global lines has a ui- entry in chapter 9,
    and every ui- entry is one of them (guard D3);
  - every name oodos.inc, oolib.inc and ooui.inc define is in the
    Programmer's Guide as a code span, ooui.inc's in chapter 9, or listed in
    unwritten.txt as name-NAME, and a listed one that is there now (or names
    nothing) fails (guard D4); a line of theirs it can't read fails;
  - chapter 9's line "The current `UI_IFACE` is N" says ooui.inc's UI_IFACE
    (guard D5).

It says how many of each it examined, and fails if it examined none of the
sources, files or entries. Python 3's standard library only.
"""

import argparse
import json
import os
import re
import sys

BOOKS = ("oodos-programmers-guide", "oo1-technical-reference", "oodos-users-guide")
SW_STATUS = ("built", "proposed")              # OODOS's functions and utilities
HW_STATUS = ("built", "emulated", "proposed")  # the machine's registers and sections
# Commands with no source yet, from the plan (hw/oodos.md, "Phases"): SUBMIT, GET and PUT, phase 5's, as RSXs.
# (PIP, phase 4b2's, is oodos/utils/pip.s now.)
PLANNED: tuple = ()
MODULES = {0x6: "serial", 0x7: "storage", 0x8: "DMA", 0x9: "video", 0xA: "sound", 0xB: "USB",
           0xC: "Disk II", 0xD: "north bridge", 0xE: "console"}

ANCHOR_LINE = re.compile(r'^<a id="([^"]+)"></a>\s*$')
ANCHOR_ANY = re.compile(r'<a\s+(?:id|name)="([^"]+)"')
ENTRY_ID = re.compile(r"^(bdos-\d+|reg-[0-9a-f]{4}|util-[a-z0-9]+|ui-[a-z0-9]+)$")
NAME_ID = re.compile(r"^name-([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)$")  # guard D4's lines in unwritten.txt
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)|!\[[^\]]*\]\(([^)\s]+)\)")
LISTING = re.compile(r"^<!--\s*listing:\s*(\S+?)(?::(\d+)-(\d+))?\s*-->\s*$")
LISTING_ANY = re.compile(r"^\s*<!--\s*listing")
STATUS_LINE = re.compile(r"^Status: \*\*(\w+)\*\*")
FN_HEAD = re.compile(r"^### (\d+) ([A-Z][A-Z0-9_]*): \S.*$")
REG_HEAD = re.compile(r"^### \$([0-9A-F]{4}) ([A-Z][A-Z0-9_]*): \S.*$")
UTIL_HEAD = re.compile(r"^### ([A-Z][A-Z0-9]*): \S.*$")
UI_HEAD = re.compile(r"^### (ui_[a-z0-9]+): \S.*$")
# Function numbers with no function that the books call reserved, not unassigned (chapter 5, "Function numbers"):
# 84 for the OO-AP, with FT_INFO's bit 4, and 79. The rest of 0-152 that oodos.inc doesn't name is unassigned.
RESERVED_FNS = frozenset({79, 84})
UNASSIGNED_LINE = re.compile(r"returns A = X = `\$FF`: the unassigned ([0-9–, and-]+?), the reserved\s+([0-9, and]+?), "
                             r"and 153 on")
NUMS = re.compile(r"(\d+)(?:[–-](\d+))?")
IFACE_LINE = re.compile(r"\*\*The current interface version is (\d+)\*\*")
UI_IFACE_LINE = re.compile(r"\*\*The current `UI_IFACE` is (\d+)\*\*")
# Guard D4's includes, each with the Programmer's Guide's file that must name its names (None: any of its files).
NAME_INCS = (("oodos.inc", None), ("oolib.inc", None), ("ooui.inc", "09-user-interface.md"))
PG9 = "09-user-interface.md"


class Check:
    def __init__(self, root):
        self.root = root
        self.docs = os.path.join(root, "docs")
        self.failures = []
        self.counts = {}
        self.prune = False
        self.pruned = set()  # unwritten.txt's lines written now, for --prune to take off

    def fail(self, where, what):
        self.failures.append(f"{where}: {what}")

    def rel(self, path):
        return os.path.relpath(path, self.root)

    def read(self, path):
        with open(path, encoding="utf-8") as f:
            return f.read()

    # ---- the sources ------------------------------------------------------------------------

    def functions(self):
        """oodos.inc's BDOS function numbers: {number: name}, from its "BDOS functions" comment on. An equate there
        it can't evaluate fails."""
        path = os.path.join(self.root, "oodos", "include", "oodos.inc")
        out, on = {}, False
        for n, line in enumerate(self.read(path).splitlines(), 1):
            if line.startswith("; BDOS functions"):
                on = True
            elif on:
                m = re.match(r"^([A-Za-z_]\w*)\s*=\s*([^;]*?)\s*(?:;.*)?$", line)
                if m:
                    num = self.value(m.group(2), {})
                    if num is None:
                        self.fail(f"{self.rel(path)}:{n}", f"can't evaluate {m.group(1)} = {m.group(2)}")
                        continue
                    if num in out:
                        self.fail(f"{self.rel(path)}:{n}", f"function {num} twice ({out[num]}, {m.group(1)})")
                    out[num] = m.group(1)
                elif line.startswith(".endif"):
                    break
        return out

    def equates(self):
        """backplane.inc's equates whose value is an I/O address: {name: address}."""
        path = os.path.join(self.root, "backplane", "bios", "backplane.inc")
        values, out = {}, {}
        for n, line in enumerate(self.read(path).splitlines(), 1):
            m = re.match(r"^([A-Z][A-Z0-9_]*)\s*=\s*([^;]+?)\s*(?:;.*)?$", line)
            if not m:
                continue
            v = self.value(m.group(2), values)
            if v is None:
                self.fail(f"{self.rel(path)}:{n}", f"can't evaluate {m.group(1)} = {m.group(2)}")
                continue
            values[m.group(1)] = v
            if 0xC000 <= v <= 0xC7FF:
                out[m.group(1)] = v
        return out

    @staticmethod
    def value(expr, values):
        total = 0
        term_re = r"[A-Za-z_][A-Za-z0-9_]*|\$[0-9A-Fa-f]+|%[01]+|\d+"
        for sign, term in re.findall(rf"([+-]?)\s*({term_re})", expr):
            if term.startswith("$"):
                v = int(term[1:], 16)
            elif term.startswith("%"):
                v = int(term[1:], 2)
            elif term.isdigit():
                v = int(term)
            elif term in values:
                v = values[term]
            else:
                return None
            total += -v if sign == "-" else v
        stripped = re.sub(rf"[+\-\s]|{term_re}", "", expr)
        return None if stripped else total

    def utilities(self):
        """The transient utilities: each oodos/utils/NAME.s's NAME, sorted."""
        path = os.path.join(self.root, "oodos", "utils")
        return sorted(f[:-2] for f in os.listdir(path) if f.endswith(".s")) if os.path.isdir(path) else []

    def builtins(self):
        """The CCP's built-in commands, lower case: BINAMES in oodos/sys/ccp.s, each handler's first name, which is
        its long one (DIRSYS, not DIRS). A line there it can't read fails."""
        path = os.path.join(self.root, "oodos", "sys", "ccp.s")
        out, handlers, name, on = [], set(), None, False
        for n, line in enumerate(self.read(path).splitlines(), 1):
            if line.startswith("BINAMES:"):
                on = True
                line = line[len("BINAMES:"):]
            elif not on:
                continue
            body = line.split(";", 1)[0].strip()
            if not body:
                continue
            m = re.match(r'^\.byte\s+([^,"]+?)\s*,\s*"([A-Z0-9]+)"$', body)
            if m and self.value(m.group(1), {}) is not None:
                name = m.group(2)
                continue
            m = re.match(r"^\.word\s+(\w+)$", body)
            if m:
                if name and m.group(1) not in handlers:
                    handlers.add(m.group(1))
                    out.append(name.lower())
                name = None
                continue
            m = re.match(r"^\.byte\s+(\S+)$", body)
            if m and self.value(m.group(1), {}) == 0:
                break
            self.fail(f"{self.rel(path)}:{n}", f"BINAMES: '{body}' isn't '.byte length, \"NAME\"', '.word handler' "
                                               f"or the '.byte 0' that ends it")
        return out

    def inc_names(self, name, seen=None):
        """Guard D4's names in oodos/include/<name> and the files it includes, in order: {name: (file, line,
        kind)}. The rule: a name the file defines or declares for a program, outside a macro's body, as
          NAME = value, NAME := value, NAME .set value   an equate ("equate"),
          NAME:                                          a label ("label"),
          .define NAME ..., .define NAME(args) ...       ("define"),
          .macro NAME ... to .endmacro or .endmac         ("macro"),
          .global / .globalzp a, b, ...                  the library's names ("global"),
          .enum NAME, its members to .endenum            NAME ("enum"), and each member as NAME::MEMBER ("member"),
        less its include guard (the name its first .ifndef tests) and a name starting with _, which is the file's
        own (_UI_REC, _UI_N). An .include of another file in oodos/include is read the same way, its names under
        the including file's rule (oolib.inc's vmem.inc, oodos.inc's biosfn.inc); one from anywhere else fails.
        .ifndef, .endif and .assert are passed over; any other line that isn't blank or a comment fails, so nothing
        is passed over unread."""
        incdir = os.path.join(self.root, "oodos", "include")
        path = os.path.join(incdir, name)
        seen = set() if seen is None else seen
        out, guard, macro, enum = {}, None, False, None
        if not os.path.isfile(path):
            self.fail(self.rel(path), "missing")
            return out
        seen.add(os.path.normpath(path))

        def add(nm, n, kind):
            if nm == guard or nm.startswith("_"):
                return
            if nm in out:
                self.fail(f"{self.rel(path)}:{n}", f"{nm} twice ({out[nm][0]}:{out[nm][1]})")
                return
            out[nm] = (self.rel(path), n, kind)

        for n, line in enumerate(self.read(path).splitlines(), 1):
            body = line.split(";", 1)[0].rstrip()
            where = f"{self.rel(path)}:{n}"
            m = re.match(r"^\s*\.macro\s+([A-Za-z_]\w*)", body)
            if m:
                if macro:
                    self.fail(where, ".macro inside a macro")
                macro = n
                found = [(m.group(1), "macro")]
            elif re.match(r"^\s*\.endmac(ro)?\b", body):  # ca65 takes either, indented or not
                macro = False
                continue
            elif macro or not body.strip():
                continue
            elif enum is not None:
                if re.match(r"^\s*\.endenum\s*$", body):
                    enum = None
                    continue
                m = re.match(r"^\s+([A-Za-z_]\w*)\s*(=.*)?$", body)
                if not m:
                    self.fail(where, f"can't read '{body.strip()}' in .enum {enum} (guard D4)")
                    continue
                found = [(f"{enum}::{m.group(1)}", "member")]
            elif re.match(r"^\.enum\s+[A-Za-z_]\w*\s*$", body):
                enum = body.split()[1]
                found = [(enum, "enum")]
            elif re.match(r"^\.ifndef\s+\w+\s*$", body):
                guard = guard or body.split()[1]
                continue
            elif re.match(r"^\.endif\s*$", body) or re.match(r"^\s*\.assert\b", body):
                continue
            elif re.match(r'^\.include\s+"[^"]+"\s*$', body):
                file = body.split('"')[1]
                sub = os.path.normpath(os.path.join(incdir, file))
                if os.path.dirname(sub) != os.path.normpath(incdir) or not os.path.isfile(sub):
                    self.fail(where, f".include \"{file}\": not a file in oodos/include, whose names guard D4 "
                                     f"reads (guard D4)")
                    continue
                if sub in seen:
                    continue
                for nm, (f, k, kind) in self.inc_names(os.path.basename(sub), seen).items():
                    if nm in out:
                        self.fail(f"{f}:{k}", f"{nm} twice ({out[nm][0]}:{out[nm][1]})")
                    else:
                        out[nm] = (f, k, kind)
                continue
            elif re.match(r"^\.global(zp)?\s", body):
                found = []
                for t in body.split(None, 1)[1].split(","):
                    t = t.strip()
                    if not re.match(r"^[A-Za-z_]\w*$", t):
                        self.fail(where, f"can't read '{t}' on a .global line (guard D4)")
                        continue
                    found.append((t, "global"))
            elif re.match(r"^\.define\s+[A-Za-z_]\w*", body):
                found = [(re.match(r"^\.define\s+([A-Za-z_]\w*)", body).group(1), "define")]
            elif re.match(r"^[A-Za-z_]\w*\s*(=|:=|\.set\b)", body):
                found = [(re.match(r"^\w+", body).group(0), "equate")]
            elif re.match(r"^[A-Za-z_]\w*:(\s|$)", body):
                found = [(body.split(":", 1)[0], "label")]
            else:
                self.fail(where, f"can't read '{body.strip()}': not a name's definition, a .global line, a macro, "
                                 f"an .enum, .ifndef, .endif, .assert or .include (guard D4)")
                continue
            for nm, kind in found:
                add(nm, n, kind)
        if enum is not None:
            self.fail(self.rel(path), f".enum {enum} with no .endenum (guard D4)")
        if macro:
            self.fail(f"{self.rel(path)}:{macro}", ".macro with no .endmacro: the rest of the file unread (guard D4)")
        return out

    # ---- the books --------------------------------------------------------------------------

    def md_files(self):
        out = []
        for dirpath, dirnames, filenames in os.walk(self.docs):
            dirnames.sort()
            out += [os.path.join(dirpath, f) for f in sorted(filenames) if f.endswith(".md")]
        agents = os.path.join(self.root, "AGENTS.md")
        if os.path.exists(agents):
            out.append(agents)
        return out

    @staticmethod
    def lines_outside_code(text):
        """(line number, line, in a fence) for each line."""
        fence = None
        for n, line in enumerate(text.splitlines(), 1):
            m = re.match(r"^\s*(```+|~~~+)", line)
            if m:
                if fence is None:
                    fence = m.group(1)
                    yield n, line, True
                    continue
                if re.match(rf"^\s*{re.escape(fence[0])}{{{len(fence)},}}\s*$", line):
                    fence = None
                    yield n, line, True
                    continue
            yield n, line, fence is not None

    @staticmethod
    def slug(text):
        """GitHub's anchor for a heading's text."""
        text = re.sub(r"`([^`]*)`", r"\1", text)
        text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
        text = re.sub(r"<[^>]+>", "", text).strip().lower()
        text = "".join(c for c in text if c.isalnum() or c in " -_")
        return text.replace(" ", "-")

    def anchors(self, path, report=True):
        """A file's anchors: explicit ids and its headings' slugs. Duplicates fail when reporting."""
        if path in self._anchor_cache and not report:
            return self._anchor_cache[path]
        found, explicit, slugs = set(), {}, {}
        for n, line, code in self.lines_outside_code(self.read(path)):
            if code:
                continue
            for a in ANCHOR_ANY.findall(line):
                if a in explicit and report:
                    self.fail(f"{self.rel(path)}:{n}", f"anchor {a} twice (line {explicit[a]})")
                explicit.setdefault(a, n)
            h = HEADING.match(line)
            if h:
                s = self.slug(h.group(2))
                k = slugs.get(s, 0)
                slugs[s] = k + 1
                found.add(s if k == 0 else f"{s}-{k}")
        for a, n in explicit.items():
            if a in found and report:
                self.fail(f"{self.rel(path)}:{n}", f"anchor {a} is also a heading's")
        found |= set(explicit)
        self._anchor_cache[path] = found
        return found

    def templates(self):
        """Each kind's headings: [(heading, optional)], the #### lines of docs/templates/<kind>.md's skeleton
        (its fenced block)."""
        out = {}
        for kind, file in (("function", "function"), ("register", "register"), ("utility", "utility"),
                           ("call", "ooui-call")):
            path = os.path.join(self.docs, "templates", f"{file}.md")
            heads = []
            for _, line, code in self.lines_outside_code(self.read(path)):
                m = re.match(r"^#### (.+?)\s*(<!--\s*optional\s*-->)?\s*$", line)
                if m and code:
                    heads.append((m.group(1), bool(m.group(2))))
            if not heads:
                self.fail(self.rel(path), "no #### headings")
            out[kind] = heads
        return out

    def entries(self, path):
        """The entries in a book's file: dicts of id, line, heading, fields {heading: text}, order."""
        lines = self.read(path).splitlines()
        out, cur = [], None
        code = dict((n, c) for n, _, c in self.lines_outside_code("\n".join(lines)))
        for i, line in enumerate(lines):
            n = i + 1
            if code.get(n):
                if cur and cur["field"]:
                    cur["fields"][cur["field"]].append(line)
                continue
            a = ANCHOR_LINE.match(line)
            h = HEADING.match(line)
            if a and ENTRY_ID.match(a.group(1)):
                cur = {"id": a.group(1), "line": n, "heading": None, "fields": {}, "order": [], "field": None}
                out.append(cur)
                continue
            if cur and cur["heading"] is None:
                if line.strip() == "":
                    continue
                if line.startswith("### "):
                    cur["heading"] = line
                    continue
                self.fail(f"{self.rel(path)}:{n}", f"entry {cur['id']}: its ### heading must follow the anchor")
                cur = None
                continue
            if cur and h and len(h.group(1)) <= 4:
                if len(h.group(1)) == 4:
                    cur["order"].append(h.group(2))
                    cur["fields"][h.group(2)] = []
                    cur["field"] = h.group(2)
                    continue
                cur = None
                continue
            if cur and cur["field"]:
                cur["fields"][cur["field"]].append(line)
        for e in out:
            e["fields"] = {k: "\n".join(v).strip() for k, v in e["fields"].items()}
        return out

    # ---- the checks -------------------------------------------------------------------------

    def run(self, coverage=False, write_index=False):
        self._anchor_cache = {}
        fns = self.functions()
        regs = self.equates()
        addrs = {}
        for name, a in regs.items():
            addrs.setdefault(a, []).append(name)
        self.utils = self.utilities()
        builtins = self.builtins()
        commands = {f"util-{u}": f"oodos/utils/{u}.s" for u in self.utils}
        for b in builtins:
            commands.setdefault(f"util-{b}", "a built-in in ccp.s")
        for p in PLANNED:
            commands.setdefault(f"util-{p}", "planned")
        self.commands = commands
        self.names = {inc: self.inc_names(inc) for inc, _ in NAME_INCS}
        self.ui_iface = self.ui_iface_value()
        # Guard D3: OOUI's calls, the ui_ names on ooui.inc's .global lines
        self.calls = {f"ui-{n[3:]}": n for n, (_, _, kind) in self.names["ooui.inc"].items()
                      if kind == "global" and n.startswith("ui_")}
        templates = self.templates()
        files = self.md_files()
        self.counts.update(functions=len(fns), equates=len(regs), addresses=len(addrs), files=len(files),
                           utilities=len(self.utils), builtins=len(builtins), calls=len(self.calls),
                           names=sum(len(v) for v in self.names.values()))
        for what, n in (("function numbers in oodos.inc", len(fns)), ("I/O equates in backplane.inc", len(regs)),
                        ("utilities in oodos/utils", len(self.utils)), ("built-ins in ccp.s", len(builtins)),
                        ("ui_ calls on ooui.inc's .global lines", len(self.calls)),
                        *((f"names in {inc}", len(self.names[inc])) for inc, _ in NAME_INCS),
                        ("Markdown files", len(files))):
            if n == 0:
                self.fail("check_docs", f"examined no {what}")

        # Entries, by book
        written = {}
        for book in BOOKS:
            for path in sorted(p for p in files if os.path.dirname(p) == os.path.join(self.docs, book)):
                for e in self.entries(path):
                    e["file"] = path
                    where = f"{self.rel(path)}:{e['line']}"
                    if e["id"] in written:
                        self.fail(where, f"entry {e['id']} twice ({self.rel(written[e['id']]['file'])}:"
                                         f"{written[e['id']]['line']})")
                        continue
                    written[e["id"]] = e
                    self.entry(e, where, book, templates, fns, regs, addrs)
        n_entries = len(written)
        self.counts["entries"] = n_entries
        if n_entries == 0:
            self.fail("check_docs", "examined no entries")

        # What should exist, what is allowlisted
        expected = {f"bdos-{n}" for n in fns} | {f"reg-{a:04x}" for a in addrs} | set(commands) | set(self.calls)
        unwritten, unnamed = self.unwritten()
        for anchor in sorted(expected - set(written), key=sort_key):
            if anchor not in unwritten:
                self.fail("coverage", f"no entry {anchor} ({self.describe(anchor, fns, addrs)}), and it isn't in "
                                      f"docs/tools/unwritten.txt")
        for anchor, n in sorted(unwritten.items(), key=lambda kv: sort_key(kv[0])):
            if anchor in written and self.prune:
                self.pruned.add(n)
            elif anchor in written:
                self.fail(f"docs/tools/unwritten.txt:{n}", f"{anchor} is written now: take it off the list")
            elif anchor not in expected:
                self.fail(f"docs/tools/unwritten.txt:{n}", f"{anchor} names nothing in the sources")
        self.counts["unwritten"] = len(unwritten)
        self.d4 = self.names_in_books(files, unnamed)
        if self.pruned:
            path = os.path.join(self.docs, "tools", "unwritten.txt")
            lines = self.read(path).splitlines(keepends=True)
            with open(path, "w", encoding="utf-8") as f:
                f.writelines(l for k, l in enumerate(lines, 1) if k not in self.pruned)
            print(f"pruned {len(self.pruned)} written entries and names from docs/tools/unwritten.txt")
            self.counts["unwritten"] -= sum(1 for k in unwritten.values() if k in self.pruned)
        self.counts["unnamed"] = sum(1 for k in unnamed.values() if k not in self.pruned)

        self.links_and_listings(files)
        self.status_tags()
        self.unassigned(fns)
        self.iface_version()
        self.ui_iface_version()
        self.index(fns, regs, written, write_index)

        if coverage:
            for kind, prefix in (("functions", "bdos-"), ("registers", "reg-"), ("utilities", "util-"),
                                 ("OOUI calls", "ui-")):
                done = sorted((a for a in written if a.startswith(prefix)), key=sort_key)
                todo = sorted((a for a in unwritten if a.startswith(prefix)), key=sort_key)
                print(f"{kind}: {len(done)} written, {len(todo)} to write")
                if done:
                    print("  written: " + " ".join(done))
                if todo:
                    print("  to write: " + " ".join(todo))
            # Guard D4's names by the file that defines them; ooui.inc's ui_ calls are D3's, counted above
            by_file = {}
            for nm, (_, _, there, file) in self.d4.items():
                by_file.setdefault(file, []).append((nm, there))
            for file, names in by_file.items():
                todo = [nm for nm, there in names if not there]
                print(f"{os.path.basename(file)}'s names: {len(names) - len(todo)} in the books, {len(todo)} to write")
                if todo:
                    print("  to write: " + " ".join(todo))
        return self.report()

    def code_names(self, path):
        """The names in a file's code spans, outside its fenced blocks and its HTML comments: each word of each span
        (`UI_BEGIN name` names UI_BEGIN). A listing, in a fenced block, names nothing: it shows a name, it doesn't
        say what it is; nor does a comment, which the reader doesn't see."""
        out = set()
        prose = "\n".join("" if code else line for _, line, code in self.lines_outside_code(self.read(path)))
        prose = re.sub(r"<!--.*?-->", "", prose, flags=re.S)
        for line in prose.splitlines():
            for span in re.findall(r"`([^`]+)`", line):
                out |= set(re.findall(r"[A-Za-z_]\w*", span))
                out |= set(re.findall(r"[A-Za-z_]\w*::[A-Za-z_]\w*", span))  # an .enum's member, BIOS::SELDSK
        return out

    def names_in_books(self, files, unnamed):
        """Guard D4: every name of NAME_INCS is in the Programmer's Guide (or, for ooui.inc's, its chapter 9) as a
        code span, or listed in unwritten.txt as name-NAME; and a listed name that is there now, or that the
        includes don't define, fails. ooui.inc's ui_ calls are guard D3's, held by their entries' headings, and
        aren't asked again here."""
        pg = os.path.join(self.docs, BOOKS[0])
        spans = {}
        for path in files:
            if os.path.dirname(path) == pg:
                spans[os.path.basename(path)] = self.code_names(path)
        everywhere = set().union(*spans.values()) if spans else set()
        names = {}
        for inc, where in NAME_INCS:
            have = spans.get(where, set()) if where else everywhere
            book = f"the Programmer's Guide's {where}" if where else "the Programmer's Guide"
            for nm, (file, n, _) in self.names[inc].items():
                if inc == "ooui.inc" and self.calls.get(f"ui-{nm[3:]}") == nm:
                    continue
                names.setdefault(nm, (f"{file}:{n}", book, nm in have, file))
        for nm, (where, book, there, _) in names.items():
            if not there and nm not in unnamed:
                self.fail(where, f"{nm} isn't in {book} as a code span, and name-{nm} isn't in "
                                 f"docs/tools/unwritten.txt (guard D4)")
        for nm, n in sorted(unnamed.items(), key=lambda kv: kv[1]):
            if nm not in names:
                self.fail(f"docs/tools/unwritten.txt:{n}", f"name-{nm} names nothing in oodos.inc, oolib.inc, "
                                                           f"ooui.inc or the files they include (guard D4)")
            elif names[nm][2] and self.prune:
                self.pruned.add(n)
            elif names[nm][2]:
                self.fail(f"docs/tools/unwritten.txt:{n}", f"name-{nm} is in {names[nm][1]} now: take it off the "
                                                           f"list (guard D4)")
        return names

    def ui_iface_value(self):
        """ooui.inc's UI_IFACE, or None."""
        inc = os.path.join(self.root, "oodos", "include", "ooui.inc")
        m = re.search(r"^UI_IFACE\s*=\s*(\d+)", self.read(inc), re.M) if os.path.isfile(inc) else None
        return int(m.group(1)) if m else None

    def ui_iface_version(self):
        """Guard D5: chapter 9's line "The current `UI_IFACE` is N" says ooui.inc's UI_IFACE."""
        if self.ui_iface is None:
            self.fail("oodos/include/ooui.inc", "no UI_IFACE = n (guard D5)")
            return
        path = os.path.join(self.docs, BOOKS[0], PG9)
        lines = UI_IFACE_LINE.findall(self.read(path)) if os.path.isfile(path) else []
        if len(lines) != 1:
            self.fail(self.rel(path), "no one line '**The current `UI_IFACE` is N**' (guard D5)")
        elif int(lines[0]) != self.ui_iface:
            self.fail(self.rel(path), f"says the current UI_IFACE is {lines[0]}; ooui.inc's is {self.ui_iface} "
                                      f"(guard D5)")

    @staticmethod
    def numbers(text):
        out = set()
        for a, b in NUMS.findall(text):
            out |= set(range(int(a), int(b or a) + 1))
        return out

    def numbering(self, fns, want):
        """Guard D1's third part: chapter 5's "Function numbers" table, its Numbers column, against oodos.inc and
        the reserved numbers. A row is reserved if its What starts so (153-255's row, past 152, is passed over),
        unassigned if its What says so, and assigned otherwise."""
        path = os.path.join(self.docs, BOOKS[0], "05-memory-and-banking.md")
        text = self.read(path) if os.path.isfile(path) else ""
        m = re.search(r"^## Function numbers\s*$(.*?)^## ", text, re.M | re.S)
        rows = re.findall(r"^\| ([0-9–, -]+?) \| (.+?) \|\s*$", m.group(1), re.M) if m else []
        if not rows:
            self.fail(self.rel(path), "no table of function numbers under '## Function numbers' (guard D1)")
            return
        kinds = {"assigned": set(), "reserved": set(), "unassigned": set()}
        for nums, what in rows:
            ns = self.numbers(nums)
            if min(ns) > 152:
                continue
            kind = ("reserved" if what.startswith("reserved") else "unassigned" if "unassigned" in what
                    else "assigned")
            for k, v in kinds.items():
                if v & ns:
                    self.fail(self.rel(path), f"{sorted(v & ns)} in two rows of chapter 5's table")
            kinds[kind] |= ns
        for kind, have, should in (("assigned", kinds["assigned"], set(fns)),
                                   ("reserved", kinds["reserved"], set(RESERVED_FNS)),
                                   ("unassigned", kinds["unassigned"], want)):
            if have != should:
                self.fail(self.rel(path), f"chapter 5's {kind} numbers aren't oodos.inc's and the policy's: "
                                          f"{sorted(have - should)} listed {kind} but not, "
                                          f"{sorted(should - have)} {kind} but not listed so")

    def unassigned(self, fns):
        """Guard D1: appendices A's and D's lists of the numbers OODOS hasn't, and chapter 5's table, against
        oodos.inc."""
        want = set(range(153)) - set(fns) - RESERVED_FNS
        self.numbering(fns, want)
        for name in ("appendix-a-errors.md", "appendix-d-function-summary.md"):
            path = os.path.join(self.docs, BOOKS[0], name)
            if not os.path.isfile(path):
                self.fail(self.rel(path), "missing")
                continue
            text = re.sub(r"\s+", " ", self.read(path))
            found = UNASSIGNED_LINE.findall(text)
            if len(found) != 1:
                self.fail(self.rel(path), "no one line 'returns A = X = `$FF`: the unassigned ..., the reserved ..., "
                                          "and 153 on' (guard D1)")
                continue
            got, reserved = self.numbers(found[0][0]), self.numbers(found[0][1])
            if got != want:
                extra, missing = sorted(got - want), sorted(want - got)
                self.fail(self.rel(path), f"the unassigned numbers aren't 0-152 less oodos.inc's functions and the "
                                          f"reserved: {extra} listed but not free, {missing} free but not listed")
            if reserved != RESERVED_FNS:
                self.fail(self.rel(path), f"the reserved numbers are {sorted(reserved)}, not "
                                          f"{sorted(RESERVED_FNS)}")
            for n in sorted(RESERVED_FNS & set(fns)):
                self.fail(self.rel(path), f"{n} is reserved, but oodos.inc names it {fns[n]}")

    def iface_version(self):
        """Guard D2: chapter 8's current interface version, and its table's last row, are sys.inc's OOLIB_IFACE."""
        inc = os.path.join(self.root, "oodos", "sys", "sys.inc")
        m = re.search(r"^OOLIB_IFACE\s*=\s*(\d+)", self.read(inc), re.M) if os.path.isfile(inc) else None
        if not m:
            self.fail(self.rel(inc), "no OOLIB_IFACE = n")
            return
        iface = int(m.group(1))
        path = os.path.join(self.docs, BOOKS[0], "08-game-services.md")
        text = self.read(path) if os.path.isfile(path) else ""
        lines = IFACE_LINE.findall(text)
        if len(lines) != 1:
            self.fail(self.rel(path), "no one line '**The current interface version is N**' (guard D2)")
        elif int(lines[0]) != iface:
            self.fail(self.rel(path), f"says the current interface version is {lines[0]}; sys.inc's OOLIB_IFACE "
                                      f"is {iface}")
        rows = re.findall(r"^\| (\d+) \| (?:L\d\w*|OODOS \d+\.\d+) \|", text, re.M)
        if not rows or int(rows[-1]) != iface:
            self.fail(self.rel(path), f"the table of interface versions ends at {rows[-1] if rows else 'nothing'}; "
                                      f"sys.inc's OOLIB_IFACE is {iface}")

    def describe(self, anchor, fns, addrs):
        if anchor.startswith("bdos-"):
            return fns.get(int(anchor[5:]), "?")
        if anchor.startswith("util-"):
            return self.commands.get(anchor, "?")
        if anchor.startswith("ui-"):
            return f"ooui.inc's {self.calls.get(anchor, '?')}"
        return ", ".join(addrs.get(int(anchor[4:], 16), ["?"]))

    def unwritten(self):
        """unwritten.txt's entries ({anchor: line}) and guard D4's names ({NAME: line}, from name-NAME)."""
        path = os.path.join(self.docs, "tools", "unwritten.txt")
        out, names = {}, {}
        for n, line in enumerate(self.read(path).splitlines(), 1):
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            m = NAME_ID.match(line)
            if m:
                if m.group(1) in names:
                    self.fail(f"docs/tools/unwritten.txt:{n}", f"{line} twice")
                names[m.group(1)] = n
                continue
            if not ENTRY_ID.match(line):
                self.fail(f"docs/tools/unwritten.txt:{n}", f"{line} isn't an entry's anchor or a name-NAME")
            elif line in out:
                self.fail(f"docs/tools/unwritten.txt:{n}", f"{line} twice")
            out[line] = n
        return out, names

    def entry(self, e, where, book, templates, fns, regs, addrs):
        kind = {"bdos": "function", "reg": "register", "util": "utility", "ui": "call"}[e["id"].split("-")[0]]
        home = {"function": BOOKS[0], "register": BOOKS[1], "utility": BOOKS[2], "call": BOOKS[0]}[kind]
        if book != home:
            self.fail(where, f"{e['id']}: a {kind} entry belongs in {home}")
        elif kind == "call" and os.path.basename(e["file"]) != PG9:
            self.fail(where, f"{e['id']}: an OOUI call's entry belongs in {home}'s {PG9}")
        if e["heading"] is None:
            self.fail(where, f"{e['id']}: no ### heading after the anchor")
            return
        # The template's headings, in order; the optional ones may be left out
        want = templates[kind]
        got, i = e["order"], 0
        for head, optional in want:
            if i < len(got) and got[i] == head:
                i += 1
            elif not optional:
                self.fail(where, f"{e['id']}: no '#### {head}' where the {kind} template has it "
                                 f"(it has {', '.join(got) or 'none'})")
                return
        if i < len(got):
            self.fail(where, f"{e['id']}: '#### {got[i]}' isn't the {kind} template's, or is out of order")
            return
        for head, _ in want:
            if head in e["fields"] and not e["fields"][head]:
                self.fail(where, f"{e['id']}: '#### {head}' is empty")
        status = self.status(e, where, HW_STATUS if kind == "register" else SW_STATUS)
        e["status"] = status
        if kind == "function":
            m = FN_HEAD.match(e["heading"])
            if not m:
                self.fail(where, f"{e['id']}: the heading isn't '### N NAME: what'")
                return
            num, name = int(m.group(1)), m.group(2)
            e["number"], e["name"] = num, name
            if e["id"] != f"bdos-{num}":
                self.fail(where, f"{e['id']}: the heading says function {num}")
            if num not in fns:
                self.fail(where, f"{e['id']}: function {num} isn't in oodos.inc")
            elif fns[num] != name:
                self.fail(where, f"{e['id']}: oodos.inc calls function {num} {fns[num]}, not {name}")
            since = e["fields"].get("Since", "")
            # An OODOS version, or (since function 77, hw/diag.md's EE1) the interface version that brought it.
            if status == "built" and not re.match(r"^(OODOS \d+\.\d+|Interface version \d+)\b", since):
                self.fail(where, f"{e['id']}: a built function's Since is 'OODOS major.minor' or 'Interface version n'")
            e["since"] = since.split("\n")[0] if since else None
        elif kind == "register":
            m = REG_HEAD.match(e["heading"])
            if not m:
                self.fail(where, f"{e['id']}: the heading isn't '### $ADDR NAME: what'")
                return
            addr, name = int(m.group(1), 16), m.group(2)
            e["address"] = addr
            if e["id"] != f"reg-{addr:04x}":
                self.fail(where, f"{e['id']}: the heading says ${addr:04X}")
            if addr not in addrs:
                self.fail(where, f"{e['id']}: no equate in backplane.inc is ${addr:04X}")
                return
            named = re.findall(r"`([A-Z][A-Z0-9_]*)`", e["fields"].get("Equates", ""))
            e["equates"] = named
            if name not in named:
                self.fail(where, f"{e['id']}: {name}, the heading's, isn't in its Equates")
            for q in named:
                if q not in regs:
                    self.fail(where, f"{e['id']}: {q} isn't an I/O equate in backplane.inc")
                elif regs[q] != addr:
                    self.fail(where, f"{e['id']}: {q} is ${regs[q]:04X} in backplane.inc, not ${addr:04X}")
            for q in addrs[addr]:
                if q not in named:
                    self.fail(where, f"{e['id']}: {q} is ${addr:04X} too, and its Equates don't name it")
            module = e["fields"].get("Module", "")
            mod = (addr - 0xC000) >> 7
            if not re.match(rf"^{mod:X}\b", module):
                self.fail(where, f"{e['id']}: ${addr:04X} is module {mod:X}'s; its Module says '{module[:20]}'")
            elif mod not in MODULES:
                self.fail(where, f"{e['id']}: module {mod:X} has no name in check_docs.py's MODULES")
            elif MODULES[mod].lower() not in module.lower():
                self.fail(where, f"{e['id']}: module {mod:X} is the {MODULES[mod]} card; its Module says "
                                 f"'{module[:30]}'")
            e["module"] = f"{mod:X}"
        elif kind == "call":
            m = UI_HEAD.match(e["heading"])
            if not m:
                self.fail(where, f"{e['id']}: the heading isn't '### ui_name: what'")
                return
            e["name"] = m.group(1)
            if e["id"] != f"ui-{m.group(1)[3:]}":
                self.fail(where, f"{e['id']}: the heading says {m.group(1)}")
            if e["id"] not in self.calls:
                self.fail(where, f"{e['id']}: ooui.inc's .global lines have no {m.group(1)}")
            since = e["fields"].get("Since", "")
            m = re.match(r"^`?UI_IFACE`? (\d+)\b", since)
            if status == "built" and not m:
                self.fail(where, f"{e['id']}: a built call's Since is 'UI_IFACE n'")
            elif m and not 1 <= int(m.group(1)) <= (self.ui_iface or 0):
                self.fail(where, f"{e['id']}: its Since is UI_IFACE {m.group(1)}, and ooui.inc's UI_IFACE is "
                                 f"{self.ui_iface}")
            e["since"] = since.split("\n")[0] if since else None
        else:
            m = UTIL_HEAD.match(e["heading"])
            if not m:
                self.fail(where, f"{e['id']}: the heading isn't '### NAME: what'")
                return
            if e["id"] != f"util-{m.group(1).lower()}":
                self.fail(where, f"{e['id']}: the heading says {m.group(1)}")
            if e["id"] not in self.commands:
                self.fail(where, f"{e['id']}: no oodos/utils/{e['id'][5:]}.s, built-in or planned command")

    def status(self, e, where, allowed):
        text = e["fields"].get("Status", "")
        m = re.match(r"^\*\*(\w+)\*\*", text)
        if not m or m.group(1) not in allowed:
            self.fail(where, f"{e['id']}: its Status is **{'**, **'.join(allowed)}**, not '{text[:30]}'")
            return None
        return m.group(1)

    def links_in(self, path, lines, code, into=None):
        """Check a file's relative links (with into, only those to a file under it); how many."""
        # Links, whose text may run over lines: code blocks and code spans blanked first
        prose = "\n".join("" if code[n] else re.sub(r"`[^`]*`", "", line) for n, line in enumerate(lines, 1))
        links = 0
        for m in LINK.finditer(prose):
            target = m.group(1) or m.group(2)
            if re.match(r"^[a-z][a-z0-9+.-]*:", target):
                continue  # http:, mailto:
            if into:
                file = target.partition("#")[0]
                dest = os.path.normpath(os.path.join(os.path.dirname(path), file)) if file else path
                if not dest.startswith(into + os.sep):
                    continue
            links += 1
            self.link(path, prose.count("\n", 0, m.start()) + 1, target)
        return links

    def links_and_listings(self, files):
        links = listings = 0
        examples = os.path.join(self.docs, "examples")
        # The design record and the repository's README, for their links into the books only
        hw = os.path.join(self.root, "hw")
        others = [os.path.join(hw, f) for f in sorted(os.listdir(hw)) if f.endswith(".md")] if os.path.isdir(hw) else []
        others += [p for p in (os.path.join(self.root, "README.md"),) if os.path.isfile(p)]
        for path in others:
            text = self.read(path)
            links += self.links_in(path, text.splitlines(), {n: c for n, _, c in self.lines_outside_code(text)},
                                   into=self.docs)
        for path in files:
            text = self.read(path)
            self.anchors(path)  # duplicates
            lines = text.splitlines()
            code = {n: c for n, _, c in self.lines_outside_code(text)}
            links += self.links_in(path, lines, code)
            example = False  # under an entry's #### Example (and its deeper headings), whose code must be a listing
            for n, line in enumerate(lines, 1):
                if code[n]:
                    if example and not code.get(n - 1):
                        before = next((l for l in reversed(lines[:n - 1]) if l.strip()), "")
                        if not LISTING.match(before):
                            self.fail(f"{self.rel(path)}:{n}", "a code block under #### Example with no listing "
                                                               "marker: show a file in docs/examples, so it's tested")
                    continue
                h = HEADING.match(line)
                if h and len(h.group(1)) <= 4:
                    example = h.group(1) == "####" and h.group(2) == "Example"
                m = LISTING.match(line)
                if m:
                    listings += 1
                    self.listing(path, n, lines, m, examples)
                elif LISTING_ANY.match(line):
                    self.fail(f"{self.rel(path)}:{n}", "a listing marker that isn't '<!-- listing: path -->' or "
                                                       "'<!-- listing: path:A-B -->'")
        stems = set()
        for name in sorted(os.listdir(examples)) if os.path.isdir(examples) else []:
            stem, ext = os.path.splitext(name)
            if ext not in (".s", ".c"):  # a program in ca65, or in C (the C target)
                continue
            if stem in stems:
                self.fail(f"docs/examples/{name}", f"{stem}.s and {stem}.c: two programs, one {stem}.COM")
            stems.add(stem)
            if not os.path.exists(os.path.join(examples, stem + ".out")):
                self.fail(f"docs/examples/{name}", "no expected output beside it (.out): it isn't tested")
            if len(stem) > 8:
                self.fail(f"docs/examples/{name}", "a name longer than 8 characters: the test puts it on M:, "
                                                   "whose names are 8.3")
            if stem in self.utils:
                self.fail(f"docs/examples/{name}", f"{stem} is a utility's name: oodos/Makefile builds "
                                                   f"oodos/utils/{stem}.s for it, so the book would show this file "
                                                   f"and the test run that one")
        self.counts.update(links=links, listings=listings)
        if links == 0:
            self.fail("check_docs", "examined no links")
        if listings == 0:
            self.fail("check_docs", "examined no listings")

    def link(self, path, n, target):
        where = f"{self.rel(path)}:{n}"
        file, _, frag = target.partition("#")
        dest = os.path.normpath(os.path.join(os.path.dirname(path), file)) if file else path
        if not os.path.exists(dest):
            self.fail(where, f"link to {target}: no {self.rel(dest)}")
            return
        if frag:
            if not dest.endswith(".md") or os.path.isdir(dest):
                self.fail(where, f"link to {target}: an anchor in a file that isn't Markdown")
            elif frag not in self.anchors(dest, report=False):
                self.fail(where, f"link to {target}: no anchor {frag} in {self.rel(dest)}")

    def listing(self, path, n, lines, m, examples):
        where = f"{self.rel(path)}:{n}"
        src = os.path.normpath(os.path.join(os.path.dirname(path), m.group(1)))
        if not os.path.isfile(src):
            self.fail(where, f"listing of {m.group(1)}: no such file")
            return
        want = self.read(src).splitlines()
        if m.group(2):
            a, b = int(m.group(2)), int(m.group(3))
            if not 1 <= a <= b <= len(want):
                self.fail(where, f"listing of {m.group(1)}: lines {a}-{b} aren't in its {len(want)}")
                return
            want = want[a - 1:b]
        i = n
        while i < len(lines) and not lines[i].strip():
            i += 1
        if i >= len(lines) or not re.match(r"^```", lines[i]):
            self.fail(where, f"listing of {m.group(1)}: no fenced block after the marker")
            return
        j = i + 1
        while j < len(lines) and not lines[j].startswith("```"):
            j += 1
        got = lines[i + 1:j]
        if got != want:
            k = next((k for k in range(max(len(got), len(want)))
                      if k >= len(got) or k >= len(want) or got[k] != want[k]), 0)
            self.fail(where, f"listing of {m.group(1)} differs from the file at its line {k + 1}: "
                             f"{(got[k] if k < len(got) else '<end>')!r} against "
                             f"{(want[k] if k < len(want) else '<end>')!r}")
        if os.path.dirname(src) == examples and src.endswith((".s", ".c")) and not os.path.exists(src[:-2] + ".out"):
            self.fail(where, f"listing of {m.group(1)}: an example with no expected output isn't tested")

    def status_tags(self):
        """Every ## and ### section of the Technical Reference starts with 'Status: **tag**'."""
        book = os.path.join(self.docs, BOOKS[1])
        sections = 0
        for name in sorted(os.listdir(book)) if os.path.isdir(book) else []:
            if not name.endswith(".md") or name == "README.md":
                continue
            path = os.path.join(book, name)
            text = self.read(path)
            lines = text.splitlines()
            code = {n: c for n, _, c in self.lines_outside_code(text)}  # the same lines, a trailing blank one too
            for i, line in enumerate(lines):
                h = HEADING.match(line)
                if code[i + 1] or not h or len(h.group(1)) not in (2, 3):
                    continue
                before = next((l for l in reversed(lines[:i]) if l.strip()), "")
                a = ANCHOR_LINE.match(before)
                if a and ENTRY_ID.match(a.group(1)):
                    continue  # an entry: its own #### Status
                sections += 1
                nxt = next((l for l in lines[i + 1:] if l.strip()), "")
                m = STATUS_LINE.match(nxt)
                if not m or m.group(1) not in HW_STATUS:
                    self.fail(f"{self.rel(path)}:{i + 1}", f"section '{h.group(2)}' doesn't start with "
                                                           f"'Status: **built**', '**emulated**' or '**proposed**'")
        self.counts["sections"] = sections
        if sections == 0:
            self.fail("check_docs", "examined no Technical Reference sections")

    def index(self, fns, regs, written, write):
        def where(e):
            return os.path.relpath(e["file"], self.docs) if e else None

        functions = []
        for num in sorted(fns):
            e = written.get(f"bdos-{num}")
            functions.append({"number": num, "name": fns[num], "documented": e is not None,
                              "anchor": e["id"] if e else None, "file": where(e),
                              "since": e.get("since") if e else None, "status": e.get("status") if e else None})
        registers = []
        for name, addr in sorted(regs.items(), key=lambda kv: (kv[1], kv[0])):
            e = written.get(f"reg-{addr:04x}")
            registers.append({"equate": name, "address": f"${addr:04X}", "module": f"{(addr - 0xC000) >> 7:X}",
                              "documented": e is not None, "anchor": e["id"] if e else None, "file": where(e),
                              "status": e.get("status") if e else None})
        calls = []
        for anchor, name in sorted(self.calls.items(), key=lambda kv: self.names["ooui.inc"][kv[1]][1]):
            e = written.get(anchor)
            calls.append({"name": name, "documented": e is not None, "anchor": e["id"] if e else None,
                          "file": where(e), "since": e.get("since") if e else None,
                          "status": e.get("status") if e else None})
        for fname, data in (("functions.json", functions), ("registers.json", registers), ("ooui.json", calls)):
            path = os.path.join(self.docs, "index", fname)
            text = json.dumps(data, indent=1) + "\n"
            if write:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8") as f:
                    f.write(text)
                print(f"wrote {self.rel(path)}")
                continue
            if not os.path.exists(path):
                self.fail(f"docs/index/{fname}", "missing: make -C docs index")
                continue
            if self.read(path) != text:
                self.fail(f"docs/index/{fname}", "isn't what the entries generate: make -C docs index")
            for rec in json.loads(self.read(path)):
                a = rec.get("anchor")
                if not a:
                    continue
                where = os.path.join(self.docs, rec["file"]) if rec.get("file") else None
                if not where or not os.path.isfile(where):
                    self.fail(f"docs/index/{fname}", f"anchor {a}'s file {rec.get('file')} isn't there")
                elif a not in self.anchors(where, report=False):
                    self.fail(f"docs/index/{fname}", f"anchor {a} isn't in {rec.get('file')}")

    def report(self):
        c = self.counts
        print(f"check_docs: {c.get('functions', 0)} function numbers, {c.get('equates', 0)} I/O equates at "
              f"{c.get('addresses', 0)} addresses, {c.get('utilities', 0)} utilities, {c.get('builtins', 0)} built-ins, "
              f"{c.get('calls', 0)} OOUI calls, {c.get('names', 0)} include names; "
              f"{c.get('files', 0)} Markdown files, {c.get('entries', 0)} "
              f"entries, {c.get('unwritten', 0)} unwritten, {c.get('unnamed', 0)} names unwritten, {c.get('links', 0)} "
              f"links, {c.get('listings', 0)} "
              f"listings, {c.get('sections', 0)} Technical Reference sections")
        for f in self.failures:
            print(f"FAIL {f}")
        print("check_docs: " + (f"{len(self.failures)} failures" if self.failures else "OK"))
        return 1 if self.failures else 0


def sort_key(anchor):
    kind, _, rest = anchor.partition("-")
    return (kind, int(rest, 16) if kind == "reg" else int(rest) if rest.isdigit() else 0, rest)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                    help="the repository (default: this script's)")
    ap.add_argument("--coverage", action="store_true", help="list what is written and what isn't yet")
    ap.add_argument("--write-index", action="store_true", help="regenerate docs/index/*.json from the entries")
    ap.add_argument("--prune", action="store_true",
                    help="take the entries and names written now off docs/tools/unwritten.txt, then check")
    args = ap.parse_args()
    check = Check(os.path.abspath(args.root))
    check.prune = args.prune
    return check.run(coverage=args.coverage, write_index=args.write_index)


if __name__ == "__main__":
    sys.exit(main())

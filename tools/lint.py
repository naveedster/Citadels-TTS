#!/usr/bin/env python3
"""Static checks for the Citadels TTS Global.lua script.

Runnable with only Python 3 and (optionally) Lua 5.2:

    python3 tools/lint.py
    bash tools/lint.sh

Checks:
  * Parse .tts/bundled/Global.lua with luac5.2 -p. If luac5.2 / luac is not
    installed, a built-in Lua 5.2 parser is used instead (see parse_lua52).
  * Main-chunk local count: fail above 200, warn at 196 or more.
  * .tts/bundled/Global.lua and .tts/objects/Global.lua are identical.
  * Duplicate XML IDs across generated UI, including HUD x('name') prefixes.
  * Every onClick / onValueChanged handler names a global function.
  * No ScrollView or VerticalScrollView tags.
  * No reference to a local before that local is declared. A later `local`
    is invisible to earlier code, so the name resolves as a global and a
    callback can crash with "attempt to call a nil value".

Exit status is 0 on success (warnings allowed) and 1 on failure.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

KNOWN_PREFIXES = ("", "md_", "rb_", "rbmd_", "pl_", "plmd_")
DEFAULT_COLORS = (
    "White",
    "Brown",
    "Red",
    "Orange",
    "Yellow",
    "Green",
    "Teal",
    "Blue",
    "Purple",
    "Pink",
    "Grey",
    "Black",
)
LOCAL_LIMIT = 200
LOCAL_WARN = 196
SCROLL_TAGS = ("ScrollView", "VerticalScrollView")

LUA_KEYWORDS = {
    "and",
    "break",
    "do",
    "else",
    "elseif",
    "end",
    "false",
    "for",
    "function",
    "goto",
    "if",
    "in",
    "local",
    "nil",
    "not",
    "or",
    "repeat",
    "return",
    "then",
    "true",
    "until",
    "while",
}


class LintError(Exception):
    pass


# ---------------------------------------------------------------------------
# Lua 5.2 lexer
# ---------------------------------------------------------------------------


class Token:
    __slots__ = ("kind", "value", "line")

    def __init__(self, kind, value, line):
        self.kind = kind
        self.value = value
        self.line = line

    def __repr__(self):
        return f"Token({self.kind!r}, {self.value!r}, {self.line})"


class Lexer:
    def __init__(self, src):
        self.s = src
        self.n = len(src)
        self.i = 0
        self.line = 1

    def peek(self, k=0):
        j = self.i + k
        return self.s[j] if j < self.n else ""

    def adv(self):
        c = self.s[self.i]
        self.i += 1
        if c == "\n":
            self.line += 1
        return c

    def error(self, msg, line=None):
        raise SyntaxError(f"{msg} at line {self.line if line is None else line}")

    def skip_ws_and_comments(self):
        # Lua allows a shebang on the first line.
        if self.i == 0 and self.s.startswith("#"):
            while self.i < self.n and self.peek() != "\n":
                self.adv()
        while self.i < self.n:
            c = self.peek()
            if c in " \t\r\n":
                self.adv()
                continue
            if c == "-" and self.peek(1) == "-":
                self.adv()
                self.adv()
                if self.peek() == "[":
                    eqs = self._long_bracket_eqs()
                    if eqs is not None:
                        self._skip_long(eqs)
                        continue
                while self.i < self.n and self.peek() != "\n":
                    self.adv()
                continue
            break

    def _long_bracket_eqs(self):
        """If the cursor is at a long-bracket opener, return '=' count; else None.
        Does not consume on failure."""
        if self.peek() != "[":
            return None
        j = self.i + 1
        eqs = 0
        while j < self.n and self.s[j] == "=":
            eqs += 1
            j += 1
        if j < self.n and self.s[j] == "[":
            return eqs
        return None

    def _consume_long_opener(self, eqs):
        self.adv()  # [
        for _ in range(eqs):
            self.adv()
        self.adv()  # [
        # Lua skips a newline immediately after the opener.
        if self.peek() == "\n":
            self.adv()
        elif self.peek() == "\r":
            self.adv()
            if self.peek() == "\n":
                self.adv()

    def _skip_long(self, eqs):
        self._consume_long_opener(eqs)
        close = "]" + ("=" * eqs) + "]"
        while self.i < self.n:
            if self.s.startswith(close, self.i):
                for _ in close:
                    self.adv()
                return
            self.adv()
        self.error("unfinished long string/comment")

    def _read_long_string(self, eqs):
        start_line = self.line
        self._consume_long_opener(eqs)
        close = "]" + ("=" * eqs) + "]"
        buf = []
        while self.i < self.n:
            if self.s.startswith(close, self.i):
                for _ in close:
                    self.adv()
                return "".join(buf)
            buf.append(self.adv())
        self.error("unfinished long string", start_line)

    def _read_short_string(self):
        start_line = self.line
        quote = self.adv()
        buf = []
        while self.i < self.n:
            ch = self.adv()
            if ch == "\\":
                if self.i >= self.n:
                    self.error("unfinished string", start_line)
                esc = self.adv()
                if esc == "z":
                    while self.i < self.n and self.peek() in " \t\r\n":
                        self.adv()
                    continue
                if esc in "\n\r":
                    buf.append("\n")
                    if esc == "\r" and self.peek() == "\n":
                        self.adv()
                    continue
                buf.append(esc)
                continue
            if ch == quote:
                return "".join(buf)
            if ch == "\n":
                self.error("unfinished string", start_line)
            buf.append(ch)
        self.error("unfinished string", start_line)

    def _read_number(self):
        buf = []
        if self.peek() == "0" and self.peek(1) in "xX":
            buf.append(self.adv())
            buf.append(self.adv())
            while self.peek() and (self.peek().isdigit() or self.peek().lower() in "abcdef"):
                buf.append(self.adv())
            if self.peek() == ".":
                buf.append(self.adv())
                while self.peek() and (self.peek().isdigit() or self.peek().lower() in "abcdef"):
                    buf.append(self.adv())
            if self.peek() in ("p", "P"):
                buf.append(self.adv())
                if self.peek() in ("+", "-"):
                    buf.append(self.adv())
                while self.peek().isdigit():
                    buf.append(self.adv())
            return "".join(buf)
        while self.peek().isdigit():
            buf.append(self.adv())
        if self.peek() == "." and self.peek(1) != ".":
            buf.append(self.adv())
            while self.peek().isdigit():
                buf.append(self.adv())
        if self.peek() in ("e", "E"):
            buf.append(self.adv())
            if self.peek() in ("+", "-"):
                buf.append(self.adv())
            while self.peek().isdigit():
                buf.append(self.adv())
        return "".join(buf)

    def next(self):
        self.skip_ws_and_comments()
        if self.i >= self.n:
            return Token("eof", "", self.line)
        c = self.peek()
        line = self.line
        if c == "[":
            eqs = self._long_bracket_eqs()
            if eqs is not None:
                return Token("string", self._read_long_string(eqs), line)
        if c in "\"'":
            return Token("string", self._read_short_string(), line)
        if c.isdigit() or (c == "." and self.peek(1).isdigit()):
            return Token("number", self._read_number(), line)
        if c.isalpha() or c == "_":
            buf = []
            while self.peek() and (self.peek().isalnum() or self.peek() == "_"):
                buf.append(self.adv())
            word = "".join(buf)
            if word in LUA_KEYWORDS:
                return Token("kw", word, line)
            return Token("name", word, line)
        three = self.s[self.i : self.i + 3]
        two = self.s[self.i : self.i + 2]
        if three == "...":
            self.adv()
            self.adv()
            self.adv()
            return Token("op", "...", line)
        if two in ("==", "~=", "<=", ">=", "..", "::", "//", "<<", ">>"):
            self.adv()
            self.adv()
            return Token("op", two, line)
        self.adv()
        return Token("op", c, line)

    def tokens(self):
        out = []
        while True:
            tok = self.next()
            out.append(tok)
            if tok.kind == "eof":
                return out


def lex(src):
    return Lexer(src).tokens()


# ---------------------------------------------------------------------------
# Lua 5.2 parser (fallback when luac is unavailable)
# ---------------------------------------------------------------------------


class Parser:
    """Recursive-descent Lua 5.2 parser used only as a luac fallback.

    It accepts Lua 5.2 syntax, including goto/labels, and rejects Lua 5.3
    operators such as //, bitwise ops, and integer division.
    """

    def __init__(self, tokens):
        self.toks = tokens
        self.i = 0
        self.func_depth = 0
        self.main_locals = 0
        self.labels = []  # stack of dicts per function
        self.gotos = []

    def cur(self):
        return self.toks[self.i]

    def peek(self, k=1):
        j = self.i + k
        return self.toks[j] if j < len(self.toks) else self.toks[-1]

    def eat(self, kind=None, value=None):
        tok = self.cur()
        if kind is not None and tok.kind != kind:
            self.fail(f"expected {kind} {value or ''}".strip() + f", got {tok.kind} {tok.value!r}")
        if value is not None and tok.value != value:
            self.fail(f"expected {value!r}, got {tok.value!r}")
        self.i += 1
        return tok

    def accept(self, kind=None, value=None):
        tok = self.cur()
        if kind is not None and tok.kind != kind:
            return None
        if value is not None and tok.value != value:
            return None
        self.i += 1
        return tok

    def fail(self, msg):
        tok = self.cur()
        raise SyntaxError(f"{msg} at line {tok.line}")

    def add_local(self, n=1):
        if self.func_depth == 0:
            self.main_locals += n

    def parse(self):
        self.labels.append({})
        self.gotos.append([])
        self.block(stop=())
        if self.cur().kind != "eof":
            self.fail("unexpected input after chunk")
        self._finish_function_labels()
        return self.main_locals

    def _finish_function_labels(self):
        labels = self.labels.pop()
        gotos = self.gotos.pop()
        for name, line in gotos:
            if name not in labels:
                raise SyntaxError(f"no visible label '{name}' for goto at line {line}")

    def block(self, stop):
        while True:
            tok = self.cur()
            if tok.kind == "eof":
                if stop:
                    self.fail(f"expected {stop}, got end of file")
                return
            if tok.kind == "kw" and tok.value in stop:
                return
            if tok.kind == "op" and tok.value == ";":
                self.eat()
                continue
            if tok.kind == "kw" and tok.value == "return":
                self.retstat()
                self.accept("op", ";")
                return
            self.statement()

    def retstat(self):
        self.eat("kw", "return")
        tok = self.cur()
        if tok.kind == "eof" or (tok.kind == "kw" and tok.value in ("end", "else", "elseif", "until")):
            return
        if tok.kind == "op" and tok.value == ";":
            return
        self.explist()

    def statement(self):
        tok = self.cur()
        if tok.kind == "kw":
            if tok.value == "if":
                return self.ifstat()
            if tok.value == "while":
                return self.whilestat()
            if tok.value == "do":
                return self.dostat()
            if tok.value == "for":
                return self.forstat()
            if tok.value == "repeat":
                return self.repeatstat()
            if tok.value == "function":
                return self.funcstat()
            if tok.value == "local":
                return self.localstat()
            if tok.value == "break":
                self.eat()
                return
            if tok.value == "goto":
                self.eat()
                name = self.eat("name").value
                self.gotos[-1].append((name, tok.line))
                return
        if tok.kind == "op" and tok.value == ":" and self.peek().kind == "op" and self.peek().value == ":":
            # handled below as ::label::
            pass
        if tok.kind == "op" and tok.value == "::":
            self.eat()
            name = self.eat("name").value
            self.eat("op", "::")
            self.labels[-1][name] = tok.line
            return
        # assignment or call
        self.exprstat()

    def ifstat(self):
        self.eat("kw", "if")
        self.expr()
        self.eat("kw", "then")
        self.block(stop=("end", "else", "elseif"))
        while self.accept("kw", "elseif"):
            self.expr()
            self.eat("kw", "then")
            self.block(stop=("end", "else", "elseif"))
        if self.accept("kw", "else"):
            self.block(stop=("end",))
        self.eat("kw", "end")

    def whilestat(self):
        self.eat("kw", "while")
        self.expr()
        self.eat("kw", "do")
        self.block(stop=("end",))
        self.eat("kw", "end")

    def dostat(self):
        self.eat("kw", "do")
        self.block(stop=("end",))
        self.eat("kw", "end")

    def repeatstat(self):
        self.eat("kw", "repeat")
        self.block(stop=("until",))
        self.eat("kw", "until")
        self.expr()

    def forstat(self):
        self.eat("kw", "for")
        self.eat("name")
        self.add_local(1)
        if self.accept("op", "="):
            self.expr()
            self.eat("op", ",")
            self.expr()
            if self.accept("op", ","):
                self.expr()
        else:
            while self.accept("op", ","):
                self.eat("name")
                self.add_local(1)
            self.eat("kw", "in")
            self.explist()
        self.eat("kw", "do")
        self.block(stop=("end",))
        self.eat("kw", "end")

    def funcstat(self):
        self.eat("kw", "function")
        self.funcname()
        self.funcbody()

    def funcname(self):
        self.eat("name")
        while self.accept("op", "."):
            self.eat("name")
        if self.accept("op", ":"):
            self.eat("name")

    def localstat(self):
        self.eat("kw", "local")
        if self.accept("kw", "function"):
            self.eat("name")
            self.add_local(1)
            self.funcbody()
            return
        self.eat("name")
        self.add_local(1)
        while self.accept("op", ","):
            self.eat("name")
            self.add_local(1)
        if self.accept("op", "="):
            self.explist()

    def funcbody(self):
        self.eat("op", "(")
        self.func_depth += 1
        self.labels.append({})
        self.gotos.append([])
        if not (self.cur().kind == "op" and self.cur().value == ")"):
            self.parlist()
        self.eat("op", ")")
        self.block(stop=("end",))
        self.eat("kw", "end")
        self._finish_function_labels()
        self.func_depth -= 1

    def parlist(self):
        if self.accept("op", "..."):
            return
        self.eat("name")
        while self.accept("op", ","):
            if self.accept("op", "..."):
                return
            self.eat("name")

    def exprstat(self):
        self.suffixedexp()
        if self.cur().kind == "op" and self.cur().value in ("=", ","):
            while self.accept("op", ","):
                self.suffixedexp()
            self.eat("op", "=")
            self.explist()
            return
        # otherwise it must have been a function call; suffixedexp already parsed it

    def explist(self):
        self.expr()
        while self.accept("op", ","):
            self.expr()

    def expr(self):
        self.subexpr(0)

    def subexpr(self, limit):
        tok = self.cur()
        if (tok.kind == "op" and tok.value in ("-", "#", "~")) or (tok.kind == "kw" and tok.value == "not"):
            if tok.value == "~":
                self.fail("Lua 5.3 bitwise operator '~' is not valid in Lua 5.2 / MoonSharp")
            self.eat()
            self.subexpr(8)
        else:
            self.simpleexp()
        while True:
            op = self._binop()
            if op is None:
                break
            left, right = self._priority(op)
            if left <= limit:
                break
            self.eat()
            if op == "//":
                self.fail("Lua 5.3 operator '//' is not valid in Lua 5.2 / MoonSharp")
            self.subexpr(right)

    def _binop(self):
        tok = self.cur()
        if tok.kind == "kw" and tok.value in ("and", "or"):
            return tok.value
        if tok.kind == "op" and tok.value in (
            "+",
            "-",
            "*",
            "/",
            "//",
            "%",
            "^",
            "..",
            "==",
            "~=",
            "<=",
            ">=",
            "<",
            ">",
            "&",
            "|",
            "<<",
            ">>",
        ):
            return tok.value
        return None

    def _priority(self, op):
        table = {
            "or": (1, 1),
            "and": (2, 2),
            "<": (3, 3),
            ">": (3, 3),
            "<=": (3, 3),
            ">=": (3, 3),
            "~=": (3, 3),
            "==": (3, 3),
            "|": (4, 4),
            "~": (5, 5),
            "&": (6, 6),
            "<<": (7, 7),
            ">>": (7, 7),
            "..": (9, 8),  # right associative
            "+": (10, 10),
            "-": (10, 10),
            "*": (11, 11),
            "/": (11, 11),
            "//": (11, 11),
            "%": (11, 11),
            "^": (14, 13),  # right associative
        }
        if op in ("&", "|", "<<", ">>"):
            self.fail(f"Lua 5.3 bitwise operator {op!r} is not valid in Lua 5.2 / MoonSharp")
        return table[op]

    def simpleexp(self):
        tok = self.cur()
        if tok.kind in ("number", "string"):
            self.eat()
            return
        if tok.kind == "kw" and tok.value in ("nil", "true", "false"):
            self.eat()
            return
        if tok.kind == "op" and tok.value == "...":
            self.eat()
            return
        if tok.kind == "op" and tok.value == "{":
            self.tableconstructor()
            return
        if tok.kind == "kw" and tok.value == "function":
            self.eat()
            self.funcbody()
            return
        self.suffixedexp()

    def tableconstructor(self):
        self.eat("op", "{")
        while not (self.cur().kind == "op" and self.cur().value == "}"):
            self.field()
            if not self.accept("op", ",") and not self.accept("op", ";"):
                break
        self.eat("op", "}")

    def field(self):
        if self.accept("op", "["):
            self.expr()
            self.eat("op", "]")
            self.eat("op", "=")
            self.expr()
            return
        if self.cur().kind == "name" and self.peek().kind == "op" and self.peek().value == "=":
            self.eat("name")
            self.eat("op", "=")
            self.expr()
            return
        self.expr()

    def suffixedexp(self):
        self.primaryexp()
        while True:
            tok = self.cur()
            if tok.kind == "op" and tok.value == ".":
                self.eat()
                self.eat("name")
            elif tok.kind == "op" and tok.value == "[":
                self.eat()
                self.expr()
                self.eat("op", "]")
            elif tok.kind == "op" and tok.value == ":":
                self.eat()
                self.eat("name")
                self.funcargs()
            elif tok.kind == "op" and tok.value in ("(", "{") or tok.kind == "string":
                self.funcargs()
            else:
                break

    def primaryexp(self):
        if self.accept("op", "("):
            self.expr()
            self.eat("op", ")")
            return
        self.eat("name")

    def funcargs(self):
        tok = self.cur()
        if tok.kind == "string":
            self.eat()
            return
        if tok.kind == "op" and tok.value == "{":
            self.tableconstructor()
            return
        self.eat("op", "(")
        if not (self.cur().kind == "op" and self.cur().value == ")"):
            self.explist()
        self.eat("op", ")")


def parse_lua52(src):
    """Parse Lua 5.2 source. Returns main-chunk local count (luac-style)."""
    tokens = lex(src)
    parser = Parser(tokens)
    return parser.parse()


# ---------------------------------------------------------------------------
# luac helpers
# ---------------------------------------------------------------------------


def find_luac():
    """Return a Lua 5.2 compiler, preferring the versioned luac5.2 binary."""
    for name in ("luac5.2", "luac"):
        path = shutil.which(name)
        if not path:
            continue
        proc = subprocess.run([path, "-v"], capture_output=True, text=True)
        version = (proc.stdout or proc.stderr or "")
        if "Lua 5.2" in version:
            return path
    return None


def luac_parse(luac, path):
    proc = subprocess.run([luac, "-p", str(path)], capture_output=True, text=True)
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "parse failed").strip()
        raise LintError(err)
    return True


def luac_main_locals(luac, path):
    # -p avoids writing luac.out; -l still prints the listing.
    proc = subprocess.run([luac, "-p", "-l", str(path)], capture_output=True, text=True)
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "luac -l failed").strip()
        raise LintError(err)
    in_main = False
    for line in proc.stdout.splitlines():
        if line.startswith("main <"):
            in_main = True
            continue
        if in_main and "locals" in line:
            m = re.search(r"(\d+)\s+locals", line)
            if m:
                return int(m.group(1))
        if in_main and line.startswith("function <"):
            break
    raise LintError("could not read main-chunk local count from luac -l")


# ---------------------------------------------------------------------------
# XML / handler extraction
# ---------------------------------------------------------------------------


def strip_lua_comments(src):
    """Remove comments while keeping string contents and line structure."""
    lexer = Lexer(src)
    out = []
    i = 0
    n = len(src)
    # Re-scan using lexer internals so comments become spaces.
    # Simpler: walk with the same comment rules as Lexer.skip.
    line_keep = []
    while i < n:
        # strings
        if src[i] in "\"'":
            q = src[i]
            line_keep.append(src[i])
            i += 1
            while i < n:
                ch = src[i]
                line_keep.append(ch)
                i += 1
                if ch == "\\" and i < n:
                    line_keep.append(src[i])
                    i += 1
                    continue
                if ch == q:
                    break
            continue
        if src[i] == "[" and i + 1 < n and src[i + 1] in "[=":
            j = i + 1
            eqs = 0
            while j < n and src[j] == "=":
                eqs += 1
                j += 1
            if j < n and src[j] == "[":
                close = "]" + ("=" * eqs) + "]"
                end = src.find(close, j + 1)
                if end < 0:
                    line_keep.append(src[i:])
                    break
                line_keep.append(src[i : end + len(close)])
                i = end + len(close)
                continue
        if src.startswith("--", i):
            # long comment?
            if i + 2 < n and src[i + 2] == "[":
                j = i + 3
                eqs = 0
                while j < n and src[j] == "=":
                    eqs += 1
                    j += 1
                if j < n and src[j] == "[":
                    close = "]" + ("=" * eqs) + "]"
                    end = src.find(close, j + 1)
                    chunk = src[i:] if end < 0 else src[i : end + len(close)]
                    line_keep.append("".join("\n" if c == "\n" else " " for c in chunk))
                    if end < 0:
                        break
                    i = end + len(close)
                    continue
            while i < n and src[i] != "\n":
                line_keep.append(" ")
                i += 1
            continue
        line_keep.append(src[i])
        i += 1
    return "".join(line_keep)


FUNC_HEADER_RE = re.compile(
    r"(?:^|\n)[ \t]*(?:local[ \t]+)?function[ \t]+([A-Za-z_][\w\.:]*)[ \t]*\(",
)


def find_function_spans(src):
    """Return list of (name, start, end) covering function bodies, using tokens."""
    tokens = lex(src)
    spans = []
    i = 0
    n = len(tokens)
    while i < n:
        tok = tokens[i]
        if tok.kind == "kw" and tok.value == "function":
            # name if present
            name = None
            j = i + 1
            if j < n and tokens[j].kind == "name":
                parts = [tokens[j].value]
                j += 1
                while j + 1 < n and tokens[j].kind == "op" and tokens[j].value in ".:":
                    if tokens[j + 1].kind == "name":
                        parts.append(tokens[j + 1].value)
                        j += 2
                    else:
                        break
                name = ".".join(parts) if tokens[i + 1].kind == "name" else None
                # method colon is stored as Class.method via join? we used '.' always
                # reconstruct with original separators
                if i + 1 < n and tokens[i + 1].kind == "name":
                    raw = tokens[i + 1].value
                    k = i + 2
                    while k + 1 < n and tokens[k].kind == "op" and tokens[k].value in ".:":
                        raw += tokens[k].value + tokens[k + 1].value
                        k += 2
                    name = raw
            # find matching end
            depth = 0
            k = i
            start_line = tok.line
            while k < n:
                t = tokens[k]
                if t.kind == "kw" and t.value in ("function", "then", "do", "repeat"):
                    # 'then'/'do'/'repeat' also open blocks closed by end/until
                    depth += 1
                elif t.kind == "kw" and t.value == "end":
                    depth -= 1
                    if depth == 0:
                        spans.append((name, start_line, t.line, i, k))
                        break
                elif t.kind == "kw" and t.value == "until":
                    depth -= 1
                k += 1
        i += 1
    return spans, tokens


def line_offsets(src):
    offs = [0]
    for i, ch in enumerate(src):
        if ch == "\n":
            offs.append(i + 1)
    return offs


def slice_lines(src, start_line, end_line):
    lines = src.splitlines(True)
    return "".join(lines[start_line - 1 : end_line])


def parse_known_prefixes(src):
    prefixes = [""]
    m = re.search(r"HUD\.MIRROR_PREFIXES\s*=\s*\{([^}]*)\}", src)
    if m:
        for a, b in re.findall(r"'([^']*)'|\"([^\"]*)\"", m.group(1)):
            p = a or b
            if p not in prefixes:
                prefixes.append(p)
    for p in re.findall(r"prefix\s*=\s*'([^']*)'", src):
        if p not in prefixes:
            prefixes.append(p)
    # Always keep the documented defaults if the HUD builders exist.
    if "HUD.buildLayoutsXml" in src or "HUD.buildCardXml" in src:
        for p in KNOWN_PREFIXES:
            if p not in prefixes:
                prefixes.append(p)
    return prefixes


def parse_colors(src):
    m = re.search(r"HUD\.COLORS\s*=\s*\{([^}]*)\}", src)
    if not m:
        m = re.search(r"HUD_COLORS\s*=\s*\{([^}]*)\}", src)
    if not m:
        return list(DEFAULT_COLORS)
    colors = [a or b for a, b in re.findall(r"'([^']*)'|\"([^\"]*)\"", m.group(1))]
    return colors or list(DEFAULT_COLORS)


def parse_layout_invocations(src):
    """Map builder function name -> list of prefixes it is invoked with."""
    invocations = defaultdict(list)
    body = None
    m = re.search(r"function\s+HUD\.buildLayoutsXml\s*\([^)]*\)(.*?)(?:\nfunction\s|\n-- =)", src, re.S)
    if m:
        body = m.group(1)
    else:
        m = re.search(r"function\s+HUD\.buildLayoutsXml\s*\([^)]*\)(.*)$", src, re.S)
        if m:
            body = m.group(1)
    if not body:
        return invocations
    for name, prefix in re.findall(
        r"HUD\.(build\w+Xml)\s*\(\s*'([^']*)'",
        body,
    ):
        invocations["HUD." + name].append(prefix)
    for name, prefix in re.findall(
        r'HUD\.(build\w+Xml)\s*\(\s*"([^"]*)"',
        body,
    ):
        invocations["HUD." + name].append(prefix)
    return invocations


def helper_calls_in(body):
    """Return HUD helpers invoked from a function body, excluding the definition."""
    names = set()
    for m in re.finditer(r"HUD\.(xml\w+|ribbonGoldXml)\s*\(", body):
        # Skip the function header itself: "function HUD.xmlTools("
        start = m.start()
        prefix = body[max(0, start - 16) : start]
        if re.search(r"function\s+$", prefix):
            continue
        names.add("HUD." + m.group(1))
    return names


def expand_format_id(fmt):
    if fmt == "mBtn_%d_%d":
        return [f"mBtn_{r}_{c}" for r in range(1, 10) for c in range(1, 4)]
    if "%d" in fmt and fmt.count("%d") == 1 and "%s" not in fmt:
        # Generic 1..9 expansion for rank-like ids.
        return [fmt.replace("%d", str(i)) for i in range(1, 10)]
    return [fmt]


def extract_ids_from_chunk(chunk, prefix, colors):
    ids = []
    # Literal id="name". Require a real identifier so concatenated builders
    # such as  id="', x('btnStart'), '"  are not treated as a single id.
    for raw in re.findall(r'\bid="([A-Za-z_][\w]*)"', chunk):
        ids.append(raw)
    for raw in re.findall(r"\bid='([A-Za-z_][\w]*)'", chunk):
        ids.append(raw)
    for raw in re.findall(r'\bid="([^"]*%[^"]*)"', chunk):
        if raw != "%s":
            ids.extend(expand_format_id(raw))

    # Concatenated builder ids:  id="', x('name'), '"
    for m in re.finditer(r"""id=["']\s*'\s*,\s*x\(([^)]+)\)""", chunk):
        ids.extend(resolve_x_expr(m.group(1), prefix, colors, chunk, m.start()))

    # '<Text id="' .. x('name') .. c .. '"'
    for m in re.finditer(
        r"""id=["']\s*'\s*\.\.\s*x\(([^)]+)\)\s*\.\.\s*([A-Za-z_][\w]*)""",
        chunk,
    ):
        bases = resolve_x_expr(m.group(1), prefix, colors, chunk, m.start())
        suffix = m.group(2)
        if suffix in ("c", "color"):
            for b in bases:
                for col in colors:
                    ids.append(b + col)
        else:
            ids.extend(bases)

    # string.format('<... id="%s" ...>', x('name') ...)
    for m in re.finditer(
        r"""string\.format\(\s*(['"])(.*?)\1\s*,\s*x\(([^)]+)\)""",
        chunk,
        re.S,
    ):
        fmt = m.group(2)
        if 'id="%s"' in fmt or "id='%s'" in fmt:
            ids.extend(resolve_x_expr(m.group(3), prefix, colors, chunk, m.start()))

    return ids


def nearest_numeric_for(chunk, pos, var):
    last = None
    for m in re.finditer(rf"for\s+{re.escape(var)}\s*=\s*(\d+)\s*,\s*(\d+)", chunk):
        if m.start() < pos:
            last = m
        else:
            break
    if not last:
        return None
    return int(last.group(1)), int(last.group(2))


def resolve_x_expr(expr, prefix, colors, chunk, pos=0):
    expr = expr.strip()
    m = re.fullmatch(r"""['"]([^'"]+)['"]""", expr)
    if m:
        return [prefix + m.group(1)]
    m = re.fullmatch(r"""['"]([^'"]+)['"]\s*\.\.\s*([A-Za-z_][\w]*)""", expr)
    if m:
        base, var = m.group(1), m.group(2)
        loop = nearest_numeric_for(chunk, pos if pos else len(chunk), var)
        if loop:
            start, end = loop
            return [prefix + base + str(i) for i in range(start, end + 1)]
        n = 8 if base.startswith("btnPick") else 9
        return [prefix + base + str(i) for i in range(1, n + 1)]
    # Unresolved: keep a marker so the caller can expand prefixes later.
    return [prefix + "?" + expr]


def extract_handlers_from_chunk(chunk):
    handlers = []
    for name in re.findall(r'\bon(?:Click|ValueChanged)="([^"]+)"', chunk):
        if name == "%s":
            continue
        if name.endswith("%d") or "%d" in name:
            if name == "onTargetRank_%d":
                handlers.extend([f"onTargetRank_{i}" for i in range(1, 10)])
            elif name == "onBtnPick_%d":
                handlers.extend([f"onBtnPick_{i}" for i in range(1, 9)])
            else:
                handlers.extend([name.replace("%d", str(i)) for i in range(1, 10)])
        else:
            handlers.append(name)
    # xmlButton-style format handlers: onClick="%s" resolved at call sites separately
    return handlers


def extract_xml_model(src):
    clean = strip_lua_comments(src)
    prefixes = parse_known_prefixes(clean)
    colors = parse_colors(clean)
    invocations = parse_layout_invocations(clean)
    spans, _tokens = find_function_spans(clean)

    # Map function name -> body text (last definition wins)
    bodies = {}
    occupied = []
    for name, start_line, end_line, _ti, _tk in spans:
        if not name:
            continue
        bodies[name] = slice_lines(clean, start_line, end_line)
        occupied.append((start_line, end_line, name))

    ids = []
    handlers = []

    hud_funcs = set()
    if invocations:
        hud_funcs.update(invocations.keys())
        # helpers used by those builders, recursively
        changed = True
        while changed:
            changed = False
            for fn in list(hud_funcs):
                body = bodies.get(fn, "")
                for callee in helper_calls_in(body):
                    if callee not in hud_funcs:
                        hud_funcs.add(callee)
                        changed = True

    # Prefixes for each HUD function: builders use their invocation prefixes;
    # helpers inherit one copy of the caller's prefixes per call site.
    func_prefixes = defaultdict(list)
    for builder, prefs in invocations.items():
        func_prefixes[builder].extend(prefs)

    # Propagate prefixes from callers to helpers. Rebuild from the call graph
    # each pass so a helper cannot accumulate prefixes without bound.
    for _ in range(12):
        new_helper = defaultdict(list)
        for fn, prefs in list(func_prefixes.items()):
            body = bodies.get(fn, "")
            for callee in helper_calls_in(body):
                new_helper[callee].extend(prefs)
        changed = False
        for callee, prefs in new_helper.items():
            if callee in invocations:
                continue
            if func_prefixes.get(callee) != prefs:
                func_prefixes[callee] = prefs
                changed = True
        if not changed:
            break

    # If helpers were found but prefixes could not be resolved, expand known list.
    if hud_funcs and not invocations:
        for fn in hud_funcs:
            func_prefixes[fn] = list(prefixes)

    # Extract HUD ids/handlers with prefixes.
    hud_line_ranges = []
    for name, start_line, end_line, _ti, _tk in spans:
        if name in hud_funcs or (name and name.startswith("HUD.build")):
            hud_line_ranges.append((start_line, end_line))
            prefs = func_prefixes.get(name) or []
            if name in hud_funcs and not prefs:
                prefs = list(prefixes)
            body = bodies.get(name, "")
            # Builders/helpers that take prefix: apply each prefix.
            if prefs and (
                "x(" in body
                or "HUD.xid" in body
                or (name and name.startswith("HUD."))
            ):
                for pref in prefs:
                    ids.extend(extract_ids_from_chunk(body, pref, colors))
                    handlers.extend(extract_handlers_from_chunk(body))
            else:
                ids.extend(extract_ids_from_chunk(body, "", colors))
                handlers.extend(extract_handlers_from_chunk(body))

    # Extract the rest of the file, skipping HUD builder/helper bodies so
    # template IDs are not counted unprefixed.
    lines = clean.splitlines(True)
    skip = [False] * (len(lines) + 2)
    for start_line, end_line in hud_line_ranges:
        for ln in range(start_line, end_line + 1):
            if 1 <= ln <= len(lines):
                skip[ln] = True
    rest_parts = []
    for idx, line in enumerate(lines, 1):
        if not skip[idx]:
            rest_parts.append(line)
        else:
            rest_parts.append("\n" if line.endswith("\n") else "")
    rest = "".join(rest_parts)
    ids.extend(extract_ids_from_chunk(rest, "", colors))
    handlers.extend(extract_handlers_from_chunk(rest))

    # Manual-mode rank buttons are generated in a nested loop; the format
    # string names onManualBtn once, but each button is a handler reference.
    mbtn_ids = [i for i in ids if re.fullmatch(r"mBtn_\d+_\d+", i)]
    manual_refs = handlers.count("onManualBtn")
    if mbtn_ids and manual_refs == 1:
        handlers.extend(["onManualBtn"] * (len(mbtn_ids) - 1))

    # Resolve leftover xmlButton / onClick="%s" call sites in the whole file.
    for m in re.finditer(
        r"""HUD\.xmlButton\s*\((.*?)\)""",
        clean,
        re.S,
    ):
        args = m.group(1)
        # 6th argument is onClick
        parts = split_args(args)
        if len(parts) >= 6:
            handler = parts[5].strip().strip("'\"")
            if handler and handler != "onClick":
                handlers.append(handler)

    return ids, handlers, prefixes


def split_args(argstr):
    args = []
    buf = []
    depth = 0
    quote = None
    i = 0
    while i < len(argstr):
        ch = argstr[i]
        if quote:
            buf.append(ch)
            if ch == "\\" and i + 1 < len(argstr):
                buf.append(argstr[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in "\"'":
            quote = ch
            buf.append(ch)
        elif ch in "({[":
            depth += 1
            buf.append(ch)
        elif ch in ")}]":
            depth -= 1
            buf.append(ch)
        elif ch == "," and depth == 0:
            args.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
        i += 1
    if buf:
        args.append("".join(buf).strip())
    return args


def later_local_references(src):
    """Return references that compile before a later local declaration.

    Lua locals are visible only after their declaration. A function written
    earlier that names that local actually reads a global, which is nil unless
    something else defined it.
    """
    tokens = [tok for tok in lex(src) if tok.kind != "eof"]
    n = len(tokens)
    blocks = [{"parent": None, "kind": "chunk", "locals": [], "start": 0, "end": n}]

    def new_block(parent, kind):
        blocks.append({"parent": parent, "kind": kind, "locals": [], "start": None, "end": None})
        return len(blocks) - 1

    chunk = 0
    stack = [(chunk, None)]
    block_at = [chunk] * n
    decl_at = set()
    for_locals_at = {}

    def cur_block():
        return stack[-1][0]

    i = 0
    while i < n:
        tok = tokens[i]
        block_at[i] = cur_block()
        if tok.kind == "kw" and tok.value == "local":
            if (
                i + 2 < n
                and tokens[i + 1].kind == "kw"
                and tokens[i + 1].value == "function"
                and tokens[i + 2].kind == "name"
            ):
                blocks[cur_block()]["locals"].append((tokens[i + 2].value, i + 2, tokens[i + 2].line, True))
                decl_at.add(i + 2)
                i += 1
                continue
            j = i + 1
            while j < n and tokens[j].kind == "name":
                blocks[cur_block()]["locals"].append((tokens[j].value, j, tokens[j].line, False))
                decl_at.add(j)
                j += 1
                if j < n and tokens[j].kind == "op" and tokens[j].value == ",":
                    j += 1
                    continue
                break
            i += 1
            continue
        if tok.kind == "kw" and tok.value == "function":
            bid = new_block(cur_block(), "function")
            blocks[bid]["start"] = i
            stack.append((bid, "end"))
            j = i + 1
            while j < n and not (tokens[j].kind == "op" and tokens[j].value == "("):
                if tokens[j].kind == "name":
                    decl_at.add(j)
                j += 1
            if j < n:
                j += 1
                while j < n and not (tokens[j].kind == "op" and tokens[j].value == ")"):
                    if tokens[j].kind == "name":
                        blocks[bid]["locals"].append((tokens[j].value, j, tokens[j].line, False))
                        decl_at.add(j)
                    j += 1
            i += 1
            continue
        if tok.kind == "kw" and tok.value in ("then", "do"):
            bid = new_block(cur_block(), tok.value)
            blocks[bid]["start"] = i
            stack.append((bid, "end"))
            i += 1
            continue
        if tok.kind == "kw" and tok.value == "repeat":
            bid = new_block(cur_block(), "repeat")
            blocks[bid]["start"] = i
            stack.append((bid, "until"))
            i += 1
            continue
        if tok.kind == "kw" and tok.value in ("else", "elseif"):
            if len(stack) > 1 and stack[-1][1] == "end":
                bid = stack.pop()[0]
                blocks[bid]["end"] = i
            if tok.value == "else":
                bid = new_block(cur_block(), "else")
                blocks[bid]["start"] = i
                stack.append((bid, "end"))
            i += 1
            continue
        if tok.kind == "kw" and tok.value == "until":
            if len(stack) > 1 and stack[-1][1] == "until":
                bid = stack.pop()[0]
                blocks[bid]["end"] = i
            i += 1
            continue
        if tok.kind == "kw" and tok.value == "end":
            if len(stack) > 1 and stack[-1][1] == "end":
                bid = stack.pop()[0]
                blocks[bid]["end"] = i
            i += 1
            continue
        if tok.kind == "kw" and tok.value == "for":
            j = i + 1
            names = []
            while j < n and tokens[j].kind == "name":
                names.append((tokens[j].value, j, tokens[j].line))
                decl_at.add(j)
                j += 1
                if j < n and tokens[j].kind == "op" and tokens[j].value == ",":
                    j += 1
                    continue
                break
            for_locals_at[i] = names
            i += 1
            continue
        i += 1

    for idx, names in for_locals_at.items():
        for block in blocks:
            if block["kind"] == "do" and block["start"] is not None and block["start"] > idx:
                for name, j, line in names:
                    block["locals"].append((name, j, line, False))
                break

    decl_by_block = []
    for block in blocks:
        found = {}
        for name, j, line, is_fn in block["locals"]:
            found.setdefault(name, []).append((j, line, is_fn))
        decl_by_block.append(found)

    findings = []
    seen = set()
    for idx, tok in enumerate(tokens):
        if tok.kind != "name" or idx in decl_at:
            continue
        if idx > 0 and tokens[idx - 1].kind == "op" and tokens[idx - 1].value in (".", ":"):
            continue
        name = tok.value
        bid = block_at[idx]
        visible = False
        walk = bid
        while walk is not None:
            for j, _line, _is_fn in decl_by_block[walk].get(name, []):
                if j < idx:
                    visible = True
                    break
            if visible:
                break
            walk = blocks[walk]["parent"]
        if visible:
            continue
        later_line = None
        walk = bid
        while walk is not None:
            for j, line, _is_fn in decl_by_block[walk].get(name, []):
                if j > idx:
                    later_line = line
                    break
            if later_line is not None:
                break
            walk = blocks[walk]["parent"]
        if later_line is None:
            continue
        key = (tok.line, name, later_line)
        if key in seen:
            continue
        seen.add(key)
        findings.append(
            f"line {tok.line}: '{name}' is used before its local declaration on line {later_line}"
        )
    return findings


def global_functions(src):
    names = set()
    clean = strip_lua_comments(src)
    for m in re.finditer(
        r"(?:^|\n)[ \t]*function[ \t]+([A-Za-z_][\w]*)[ \t]*\(",
        clean,
    ):
        names.add(m.group(1))
    for m in re.finditer(
        r"(?:^|\n)[ \t]*([A-Za-z_][\w]*)[ \t]*=[ \t]*function[ \t]*\(",
        clean,
    ):
        names.add(m.group(1))
    return names


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def find_root(cli_root):
    if cli_root:
        return Path(cli_root).resolve()
    here = Path(__file__).resolve().parent
    if (here.parent / ".tts" / "bundled" / "Global.lua").exists():
        return here.parent
    cwd = Path.cwd()
    if (cwd / ".tts" / "bundled" / "Global.lua").exists():
        return cwd
    raise LintError("could not find .tts/bundled/Global.lua (run from the repo root)")


def main(argv=None):
    ap = argparse.ArgumentParser(description="Lint Citadels TTS Global.lua")
    ap.add_argument("--root", help="repository root (default: parent of tools/)")
    args = ap.parse_args(argv)

    failures = []
    warnings = []
    notes = []

    try:
        root = find_root(args.root)
    except LintError as e:
        print(f"FAIL: {e}")
        return 1

    bundled = root / ".tts" / "bundled" / "Global.lua"
    objects = root / ".tts" / "objects" / "Global.lua"
    if not bundled.is_file():
        print(f"FAIL: missing {bundled}")
        return 1

    src = bundled.read_text(encoding="utf-8", errors="replace")

    # 1. Identical copies
    if not objects.is_file():
        failures.append(f"missing {objects.relative_to(root)}")
        notes.append("copies: FAIL (objects copy missing)")
    elif bundled.read_bytes() != objects.read_bytes():
        failures.append(".tts/bundled/Global.lua and .tts/objects/Global.lua differ")
        notes.append("copies: FAIL (files differ)")
    else:
        notes.append("copies: identical")

    # 2. Parse
    luac = find_luac()
    parser_name = None
    main_locals = None
    try:
        if luac:
            luac_parse(luac, bundled)
            parser_name = f"{Path(luac).name} -p"
            try:
                main_locals = luac_main_locals(luac, bundled)
            except LintError as e:
                warnings.append(str(e))
        else:
            parser_name = "python fallback Lua 5.2 parser (luac5.2 not found)"
            main_locals = parse_lua52(src)
        notes.append(f"parse: pass ({parser_name})")
    except (LintError, SyntaxError) as e:
        failures.append(f"parse failed: {e}")
        notes.append(f"parse: FAIL ({e})")

    # 3. Locals
    if main_locals is None and not luac:
        try:
            main_locals = parse_lua52(src)
        except SyntaxError:
            main_locals = None
    if main_locals is None and luac:
        # parse may have failed; try counting anyway if parse succeeded above
        pass
    if main_locals is None:
        # Last resort: token-based count even if parse failed, so the summary
        # still reports a number when possible.
        try:
            main_locals = count_main_locals_tokens(src)
        except Exception:
            main_locals = None

    if main_locals is None:
        failures.append("could not count main-chunk locals")
        notes.append("locals: FAIL (count unavailable)")
    else:
        notes.append(f"locals: {main_locals} / {LOCAL_LIMIT}")
        if main_locals > LOCAL_LIMIT:
            failures.append(
                f"main-chunk locals {main_locals} exceed Lua 5.2 limit of {LOCAL_LIMIT}"
            )
        elif main_locals >= LOCAL_WARN:
            warnings.append(
                f"main-chunk locals {main_locals} are close to the {LOCAL_LIMIT} limit"
            )

    # 4. XML IDs
    try:
        ids, handlers, prefixes = extract_xml_model(src)
    except Exception as e:
        failures.append(f"XML extraction failed: {e}")
        ids, handlers, prefixes = [], [], list(KNOWN_PREFIXES)

    unresolved = [i for i in ids if "?" in i]
    if unresolved:
        warnings.append("unresolved XML id expressions: " + ", ".join(unresolved[:12]))
        ids = [i for i in ids if "?" not in i]

    id_counts = Counter(ids)
    dups = sorted((k, v) for k, v in id_counts.items() if v > 1)
    notes.append(f"XML ids: {len(ids)} refs, {len(id_counts)} unique")
    if dups:
        shown = ", ".join(f"{k} x{v}" for k, v in dups[:20])
        failures.append("duplicate XML ids: " + shown)

    # 5. Handlers
    gfuncs = global_functions(src)
    missing = []
    for h in sorted(set(handlers)):
        if h not in gfuncs:
            missing.append(h)
    notes.append(f"handlers: {len(handlers)} refs, {len(set(handlers))} unique")
    if missing:
        failures.append("missing global handlers: " + ", ".join(missing))
    elif handlers:
        notes.append("handlers: all names resolve to global functions")

    # 6. Scroll views
    scroll_hits = []
    for tag in SCROLL_TAGS:
        if re.search(rf"<\s*{tag}\b", src) or tag in src:
            # The owner's rule is no ScrollView anywhere, including comments
            # that would reintroduce the tag. Count real tag-like uses.
            if re.search(rf"{tag}", src):
                scroll_hits.append(tag)
    # Deduplicate while keeping order
    seen = []
    for tag in scroll_hits:
        if tag not in seen:
            seen.append(tag)
    if seen:
        failures.append("forbidden scrolling UI: " + ", ".join(seen))
        notes.append("scroll views: FAIL")
    else:
        notes.append("scroll views: none")

    # 7. Locals referenced before declaration
    try:
        early = later_local_references(src)
    except SyntaxError as e:
        early = []
        failures.append(f"local-order scan failed: {e}")
    if early:
        notes.append(f"local order: FAIL ({len(early)})")
        for item in early[:20]:
            failures.append(item)
        if len(early) > 20:
            failures.append(f"{len(early) - 20} more local-order errors")
    else:
        notes.append("local order: no use before declaration")

    # Summary
    print(f"Citadels TTS lint  ({root})")
    for line in notes:
        print(f"  {line}")
    for w in warnings:
        print(f"  WARNING: {w}")
    if failures:
        print("FAIL")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("PASS")
    return 0


def count_main_locals_tokens(src):
    """Count main-chunk locals the way luac -l reports sizelocvars."""
    tokens = lex(src)
    i = 0
    n = len(tokens)
    stack = []  # 'function' / 'block' / 'repeat'
    func_depth = 0
    main_locals = 0

    def tok(k=0):
        j = i + k
        return tokens[j] if j < n else Token("eof", "", 0)

    while i < n:
        t = tokens[i]
        if t.kind == "kw" and t.value == "function":
            stack.append("function")
            func_depth += 1
            i += 1
            continue
        if t.kind == "kw" and t.value == "elseif":
            if stack and stack[-1] == "block":
                stack.pop()
            i += 1
            continue
        if t.kind == "kw" and t.value in ("then", "do"):
            stack.append("block")
            i += 1
            continue
        if t.kind == "kw" and t.value == "repeat":
            stack.append("repeat")
            i += 1
            continue
        if t.kind == "kw" and t.value == "until":
            if stack and stack[-1] == "repeat":
                stack.pop()
            i += 1
            continue
        if t.kind == "kw" and t.value == "end":
            if stack:
                top = stack.pop()
                if top == "function":
                    func_depth -= 1
            i += 1
            continue
        if t.kind == "kw" and t.value == "local" and func_depth == 0:
            i += 1
            if i < n and tokens[i].kind == "kw" and tokens[i].value == "function":
                main_locals += 1
                continue
            while i < n and tokens[i].kind == "name":
                main_locals += 1
                i += 1
                if i < n and tokens[i].kind == "op" and tokens[i].value == ",":
                    i += 1
                    continue
                break
            continue
        if t.kind == "kw" and t.value == "for" and func_depth == 0:
            i += 1
            while i < n and tokens[i].kind == "name":
                main_locals += 1
                i += 1
                if i < n and tokens[i].kind == "op" and tokens[i].value == ",":
                    i += 1
                    continue
                break
            continue
        i += 1
    return main_locals


if __name__ == "__main__":
    sys.exit(main())

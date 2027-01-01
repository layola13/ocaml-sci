#!/usr/bin/env python3
"""sart round16 line6: rodata string intern (source-level).

Rattle emits every string-literal occurrence as its own rodata copy
(probed: 3 identical literals -> 3 copies in bin), but a `const`
referenced N times emits 1 copy. This patch rewrites the assembled
app text: repeated str/raw literals become `crate::__INTERN_n`
references to one const definition prepended at the crate root.

Kept literal (must stay a literal):
- first argument of format-family macros (format!/println!/panic!/
  eprintln!/print!/eprint!/write!/writeln!/assert!...), and the
  format argument of write!/writeln! (second position, simple buf);
- any literal inside concat!/include_str!/env!/option_env!/include!;
- `extern "C"` ABI strings, attribute strings (#[... = "..."]);
- byte literals b"..." (type &[u8; N], pool only ~1.4KB);
- values whose replaceable occurrences are < 2 (no net gain), or
  whose reclaim (replaceable-1)*len < MIN_RECLAIM bytes.

Pattern positions are safe: `crate::__INTERN_n` as a match pattern
was probed against rattle (also vec!/matches!/const/static init).
Substring/slice interning is NOT done: rattle rejects const slicing
(`&BIG[a..b]` in const), and runtime slice expressions would grow
.text per site and break pattern positions.

apply_intern(text, label) -> text, prints one stats line.
Idempotent guard: refuses text already containing __INTERN_.
"""
import collections
import re

MIN_RECLAIM = 8          # bytes; (replaceable-1) * len(value)
MIN_LEN = 2              # bytes
FORMAT_MACROS = ("format", "println", "eprintln", "print", "eprint",
                 "panic", "write", "writeln", "assert", "debug_assert",
                 "todo", "unimplemented", "unreachable", "format_args")
LITERAL_MACROS = ("concat", "include_str", "include_bytes", "env",
                  "option_env", "include", "cfg")

_SPECIAL = re.compile(r'//|/\*|"|br#|r#|b"|\'')
_STR = re.compile(r'"(?:\\.|[^"\\])*"', re.S)
_CHAR = re.compile(r"'(?:\\.|[^'\\])'", re.S)
_FMT_FIRST = re.compile(
    r"\b(?:" + "|".join(FORMAT_MACROS) + r")!\s*\(\s*$")
_WRITE_FMT = re.compile(r"\b(?:write|writeln)!\s*\([^,()]*,\s*$")
_LIT_MACRO = re.compile(
    r"\b(?:" + "|".join(LITERAL_MACROS) + r")!\s*\([^)]*$")
_EXTERN = re.compile(r"\bextern\s*$")
_ATTR = re.compile(r"#\[.*=\s*$", re.S)

ESC = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", "\\": "\\",
       '"': '"', "'": "'"}


def decode(raw):
    body = raw[1:-1]
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        e = body[i + 1]
        if e in ESC:
            out.append(ESC[e])
            i += 2
        elif e == "x":
            out.append(chr(int(body[i + 2:i + 4], 16)))
            i += 4
        elif e == "u":
            j = body.index("}", i)
            out.append(chr(int(body[i + 3:j].replace("_", ""), 16)))
            i = j + 1
        elif e == "\n":                      # line continuation
            i += 2
            while i < len(body) and body[i] in " \t\r\n":
                i += 1
        else:
            raise ValueError(f"bad escape \\{e} in {raw[:60]!r}")
    return "".join(out)


def encode(value):
    """Shortest safe spelling: raw string if it wins, else escaped."""
    hashes = 1
    while '"' + "#" * hashes in value:
        hashes += 1
    raw = "r" + "#" * hashes + '"' + value + '"' + "#" * hashes
    esc = []
    for c in value:
        if c == '"':
            esc.append('\\"')
        elif c == "\\":
            esc.append("\\\\")
        elif c == "\n":
            esc.append("\\n")
        elif c == "\t":
            esc.append("\\t")
        elif c == "\r":
            esc.append("\\r")
        elif c == "\0":
            esc.append("\\0")
        elif ord(c) < 0x20 or ord(c) == 0x7f:
            esc.append("\\u{%x}" % ord(c))
        else:
            esc.append(c)
    normal = '"' + "".join(esc) + '"'
    # raw keeps newlines: fine in a const, but prefer one-line normal
    # unless raw is much shorter (big templates).
    return raw if len(raw) + 64 < len(normal) else normal


def lex(text):
    """Yield (kind, start, end, value); kind in str/raw/byte/rawbyte.
    value is the decoded string for str/raw, None for byte kinds."""
    i, n = 0, len(text)
    while i < n:
        m = _SPECIAL.search(text, i)
        if not m:
            return
        s, tok = m.start(), m.group(0)
        if tok == "//":
            j = text.find("\n", s)
            i = n if j < 0 else j + 1
        elif tok == "/*":
            depth, i = 1, s + 2
            while i < n and depth:
                if text.startswith("/*", i):
                    depth, i = depth + 1, i + 2
                elif text.startswith("*/", i):
                    depth, i = depth - 1, i + 2
                else:
                    i += 1
        elif tok == "'":
            cm = _CHAR.match(text, s)
            i = cm.end() if cm else s + 1
        elif tok == '"' or tok == 'b"':
            q = s if tok == '"' else s + 1
            sm = _STR.match(text, q)
            assert sm, s
            kind = "str" if tok == '"' else "byte"
            yield kind, s, sm.end(), \
                decode(sm.group(0)) if kind == "str" else None
            i = sm.end()
        else:                                # r# / br# raw string?
            if s > 0 and (text[s - 1].isalnum() or text[s - 1] == "_"):
                i = s + 1
                continue
            j = s + len(tok)
            hashes = 1
            while j < n and text[j] == "#":
                hashes, j = hashes + 1, j + 1
            if j >= n or text[j] != '"':
                i = s + 1
                continue
            close = '"' + "#" * hashes
            k = text.find(close, j + 1)
            assert k >= 0, s
            kind = "rawbyte" if tok.startswith("b") else "raw"
            yield kind, s, k + len(close), \
                text[j + 1:k] if kind == "raw" else None
            i = k + len(close)


def _kept(text, start):
    """True if the literal at start must remain a literal."""
    prev = text[max(0, start - 200):start]
    return bool(_FMT_FIRST.search(prev) or _WRITE_FMT.search(prev)
                or _LIT_MACRO.search(prev) or _EXTERN.search(prev)
                or _ATTR.search(prev.rsplit("\n", 1)[-1]))


def apply_intern(text, label="app"):
    assert "__INTERN_" not in text, "already interned"
    lits = [(s, e, v) for kind, s, e, v in lex(text)
            if kind in ("str", "raw")]
    total = collections.Counter(v for _, _, v in lits)
    repl = collections.Counter(v for s, _, v in lits
                               if not _kept(text, s))
    chosen = {}
    for v, c in repl.items():
        lb = len(v.encode())
        if c >= 2 and lb >= MIN_LEN and (c - 1) * lb >= MIN_RECLAIM:
            chosen[v] = c
    # deterministic order: biggest reclaim first
    order = sorted(chosen, key=lambda v: (-(chosen[v] - 1)
                                          * len(v.encode()), v))
    names = {v: f"__INTERN_{i}" for i, v in enumerate(order)}
    out, last, replaced = [], 0, 0
    for s, e, v in lits:
        if v in names and not _kept(text, s):
            out.append(text[last:s])
            out.append("crate::" + names[v])
            last = e
            replaced += 1
    out.append(text[last:])
    defs = []
    for v in order:
        defs.append(f"pub const {names[v]}: &'static str = "
                    f"{encode(v)};")
    # pack short defs 4/line so the generated block stays compact
    lines, cur = [], ""
    for d in defs:
        if len(d) > 200:
            if cur:
                lines.append(cur)
                cur = ""
            lines.append(d)
        elif len(cur) + len(d) + 1 > 400:
            lines.append(cur)
            cur = d
        else:
            cur = cur + " " + d if cur else d
    if cur:
        lines.append(cur)
    header = ("// round16 line6 rodata intern: one copy per repeated\n"
              "// string literal (see intern_patch.py).\n"
              + "\n".join(lines) + "\n")
    reclaim = sum((chosen[v] - 1) * len(v.encode()) for v in order)
    kept = sum(1 for s, _, v in lits if v in names and _kept(text, s))
    print(f"intern[{label}]: literals={len(lits)} distinct={len(total)} "
          f"interned={len(order)} replaced={replaced} kept_literal={kept} "
          f"reclaim_upper={reclaim}B def_lines={len(lines)}")
    return header + "".join(out)

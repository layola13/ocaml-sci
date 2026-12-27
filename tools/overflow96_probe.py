#!/usr/bin/env python3
# overflow96 (99881): handwritten C int64/fptosi overflow probe.
# Universe (see PROBE-ruili-c-overflow96-int64-fptosi-20261227.md):
#  - handwritten core C embedded in lib/emit_c.ml as OCaml quoted
#    strings {| ... |} / {tag| ... |tag} (the core runtime pieces
#    emitted into generated C), line numbers mapped back to
#    lib/emit_c.ml;
#  - generated-path templates in lib/emit_c.ml matched by name
#    (Op_fptosi / Op_ashr / Op_shr / signed_div / signed_rem /
#    Op_sitofp / Op_fptrunc / sa_sext helper), listed separately.
# Excluded from the denominator: OCaml code, name lists, comments
# (stripped, line count preserved), string/char literals inside
# the C (blanked), emit "..." one-liners other than the named
# templates above, and test/ sources.  Variable types are tracked
# per chunk (a quoted block split at column-0 function headers)
# from declarations/parameters in the same chunk only; a name
# reused with another type in another chunk is tracked there.
# This is a pattern classification, not a semantic proof: lines
# whose operands are bounded by earlier checks in the same
# function still classify as bare unless the guard is on the same
# line (fptosi also looks back 8 lines for a range check on the
# same variable).  Manual triage of the bare/fptosi classes is
# recorded in the RESULT.
# Output: overflow96-points-20261227.jsonl (one row per candidate
# line: src line, class, excerpt) + summary JSON on stdout.
import collections
import json
import re
import sys

SRC = 'lib/emit_c.ml'
OUT = 'overflow96-points-20261227.jsonl'
TYPES = ['int64_t', 'uint64_t', 'int32_t', 'uint32_t', 'double',
         'size_t', 'long long', 'long']
OPEN_RE = re.compile(r'\{([a-zA-Z_][a-zA-Z0-9_]*)?\|')
HEADER_RE = re.compile(
    r'^(static|SA_CORE_LINK|SA_WEAK|void|int|uint|int64_t|'
    r'uint64_t|double|char|size_t|struct|typedef|long)\b')
CAST_RE = re.compile(
    r'\((int64_t|int32_t|int|long long|long|uint64_t|uint32_t|'
    r'size_t)\)\s*\(?\s*([A-Za-z_]\w*)')
BOUNDED_HINT = re.compile(
    r'\b(len|cap|off|count|cnt|size|n|i|idx|pos|avail|rem|width|'
    r'height|total|hdr|plen|clen|tlen|blen|dlen)\b')


def quoted_blocks(src):
    blocks, i = [], 0
    while True:
        m = OPEN_RE.search(src, i)
        if not m:
            return blocks
        tag = m.group(1) or ''
        close = '|' + tag + '}'
        j = src.find(close, m.end())
        if j < 0:
            return blocks
        start = src.count('\n', 0, m.end()) + 1
        blocks.append((start, src[m.end():j]))
        i = j + len(close)


def clean(block):
    block = re.sub(r'/\*.*?\*/',
                   lambda m: '\n' * m.group(0).count('\n'),
                   block, flags=re.S)
    block = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', block)
    block = re.sub(r"'(?:\\.|[^'\\\n])'", "' '", block)
    return block


def chunks(start, lines):
    out, cur, cur_start = [], [], start
    for off, line in enumerate(lines):
        if (HEADER_RE.match(line) and cur
                and any('{' in x for x in cur)):
            out.append((cur_start, cur))
            cur, cur_start = [], start + off
        cur.append(line)
    if cur:
        out.append((cur_start, cur))
    return out


def declared(text):
    decl = {}
    for ty in TYPES:
        for v in re.findall(r'\b' + ty + r'\s+(?!\*)([A-Za-z_]\w*)',
                            text):
            decl.setdefault(v, ty)
        for m in re.finditer(r'\b' + ty + r'\s+([^;()\n]*);', text):
            for part in m.group(1).split(','):
                mm = re.match(r'\s*(?!\*)([A-Za-z_]\w*)\s*(=|\[|$)',
                              part)
                if mm:
                    decl.setdefault(mm.group(1), ty)
    return decl


def classify(line, decl, prev_lines):
    s = line.strip()
    if not s:
        return None
    v64 = [v for v, t in decl.items() if t == 'int64_t']
    u64 = [v for v, t in decl.items() if t == 'uint64_t']
    dbl = [v for v, t in decl.items() if t == 'double']

    def alt(vs):
        return '(?:' + '|'.join(map(re.escape, vs)) + ')' if vs else None

    a64, au64 = alt(v64), alt(u64)
    # double -> integer casts
    for m in CAST_RE.finditer(s):
        ty, var = m.groups()
        if ty in ('int64_t', 'int32_t', 'int', 'long', 'long long') \
                and var in dbl:
            guard = re.search(
                r'\b' + var + r'\s*(>=|<=|>|<)\s*-?[\d.]+', s)
            if not guard:
                for p in prev_lines[-8:]:
                    if re.search(r'\b' + var +
                                 r'\s*(>=|<=|>|<)\s*-?[\d.]+', p) \
                            or re.search(r'9223372036854775808', p):
                        guard = True
                        break
            return 'fptosi-guarded' if guard else 'fptosi-unguarded'
    if re.search(r'\((int64_t|long)\)\s*sa_cx_fs_floor_d', s):
        return 'fptosi-unguarded'
    if dbl and re.search(r'\((long|int64_t)\)\(\(?(?:' +
                         '|'.join(map(re.escape, dbl)) + r')\b', s):
        return 'fptosi-unguarded'
    # shifts on signed 64
    if a64 and re.search(r'\b' + a64 + r'\s*>>', s):
        return 'impl-defined-rshift64'
    if a64 and re.search(r'\b' + a64 + r'\s*<<', s) \
            and not re.search(r'\(uint64_t\)\s*' + a64 + r'\s*<<',
                              s):
        return 'bare-lshift64'
    if a64 and re.search(r'\b' + a64 + r'\s*(>>=|<<=)', s):
        return 'impl-defined-rshift64' if '>>=' in s \
            else 'bare-lshift64'
    # compound assign / inc-dec on int64
    if a64 and re.search(r'\b' + a64 +
                         r'\s*(\+=|-=|\*=|/=|%=)', s):
        return 'bare-int64-compound'
    if a64 and re.search(r'(\+\+|--)\s*' + a64 + r'\b|\b' + a64 +
                         r'\s*(\+\+|--)', s):
        return 'bare-int64-incdec'
    # binary arithmetic adjacent to an int64 variable; pointer
    # arithmetic ((char *)p + off) is a different surface, excluded
    if a64 and not re.search(r'\(\s*(char|uint8_t|void)\s*\*\)', s):
        if re.search(r'\b' + a64 + r'\s*(\+|-|\*|/|%)(?![=<>])', s) \
                or re.search(r'(?<![\w\)\]])[+\-]\s*' + a64 + r'\b',
                             s) \
                or re.search(r'[\w\)\]]\s*[-+*/%]\s*\(?(int64_t\)\s*)?'
                             + a64 + r'\b', s):
            if re.search(r'INT64_(MIN|MAX)|sa_panic|&\s*63\b', s):
                return 'guarded-int64-arith'
            return 'bare-int64-arith-bounded-hint' \
                if BOUNDED_HINT.search(s) else 'bare-int64-arith'
    # unary negation of int64 (INT64_MIN case)
    if a64 and re.search(r'(=|return|\(|,)\s*-\s*' + a64 + r'\b', s):
        return 'bare-int64-neg'
    # out-of-range unsigned -> signed cast (implementation-defined)
    for m in CAST_RE.finditer(s):
        ty, var = m.groups()
        if ty == 'int64_t' and var in u64:
            return 'impl-defined-cast-u64-to-i64'
        if ty == 'int64_t' and var in v64:
            return 'cast-i64-to-i64'
    if au64 and re.search(r'\b' + au64 +
                          r'\s*(\+|-|\*|/|%|<<|>>|\+=|-=|\*=)', s):
        return 'uint64-slot-arith'
    if re.search(r'\bint64_t\b', s):
        return 'decl-or-mention-int64'
    return None


TEMPLATES = [
    ('gen-fptosi', re.compile(r'Op_fptosi ->')),
    ('gen-ashr', re.compile(r'Op_ashr ->')),
    ('gen-shr-signed', re.compile(r'Op_shr ->')),
    ('gen-signed-div', re.compile(r'let signed_div')),
    ('gen-signed-rem', re.compile(r'let signed_rem')),
    ('gen-sitofp', re.compile(r'Op_sitofp ->')),
    ('gen-fptrunc', re.compile(r'Op_fptrunc ->')),
    ('gen-sext-helper', re.compile(r'emit "static SA_UNUSED '
                                   r'uint64_t sa_sext')),
]


def main():
    src = open(SRC, encoding='utf-8').read()
    src_lines = src.splitlines()
    blocks = quoted_blocks(src)
    rows = []
    total_lines = nonempty = 0
    for start, block in blocks:
        lines = clean(block).splitlines()
        total_lines += len(lines)
        for cstart, clines in chunks(start, lines):
            decl = declared('\n'.join(clines))
            for off, line in enumerate(clines):
                if line.strip():
                    nonempty += 1
                cls = classify(line, decl, clines[:off])
                if cls:
                    rows.append(dict(
                        line=cstart + off, cls=cls, kind='handwritten',
                        excerpt=src_lines[cstart + off - 1].strip()
                        [:200]))
    for name, pat in TEMPLATES:
        for i, line in enumerate(src_lines, 1):
            if pat.search(line):
                rows.append(dict(line=i, cls=name, kind='template',
                                 excerpt=line.strip()[:200]))
    rows.sort(key=lambda r: (r['line'], r['cls']))
    with open(OUT, 'w', encoding='utf-8') as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False,
                               sort_keys=True) + '\n')
    counts = collections.Counter(r['cls'] for r in rows)
    summary = dict(
        quoted_blocks=len(blocks),
        quoted_c_lines=total_lines,
        quoted_c_nonempty_lines=nonempty,
        candidate_rows=len(rows),
        counts=dict(sorted(counts.items())),
        fptosi_unguarded=[r['line'] for r in rows
                          if r['cls'] == 'fptosi-unguarded'],
        fptosi_guarded=[r['line'] for r in rows
                        if r['cls'] == 'fptosi-guarded'],
        templates=[(r['cls'], r['line']) for r in rows
                   if r['kind'] == 'template'])
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    return 0


if __name__ == '__main__':
    sys.exit(main())

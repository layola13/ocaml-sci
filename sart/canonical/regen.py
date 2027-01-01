#!/usr/bin/env python3
"""sart round17 line5: regenerate multi-crate layout from round16
line1 latest split-frag full assembly (work/src* + patch chain,
via work/build.py assemble()).

Layout (round15 line5 template, 8 sart crates):
  sa_base   sa_types/util/trap/capability/syntax/release_prov
  sa_front  cap_contract/referee/flattener        (dep sa_base)
  sa_opt    dce/constprop_asm/inline_asm/dataflow/dataflow2
  sa_emit   emit_function/builtins/consts/sa_regalloc (dep sa_opt)
  sa_interp interp                                (dep sa_emit)
  obj_parse / obj_encode                          (as monolith)
  app       glue/cli/emit_c/emit_js top-level + emit_wasm/sla_front
Each mod body / top-level stream is split at item boundaries into
pNN.rt chunks (<=950 lines incl. header); crate roots declare the
mods/chunks and re-export. Mechanical transforms only:
  - crate::X paths rewired to the owning crate (same-crate kept)
  - BATCH_MODE definition moved app top-level -> sa_base::trap
    (trap already referenced crate::BATCH_MODE; app refs rewired)
  - mod-level `use` lines hoisted into every chunk header
  - non-pub items at chunk top level gain `pub` (sibling chunks
    see them via super::*); fn main renamed main_impl, app root
    provides fn main forwarding to it
  - impl blocks larger than a chunk split into several impl
    blocks for the same type at method boundaries
No semantic edits. Asserts every generated .rt <=1000 lines.
"""
import json
import pathlib
import re
import sys

B = pathlib.Path(__file__).parent
WORK = B.parent / "work"  # r19: assembled work
SRC = B / "layout" / "src"
LIMIT = 920          # chunk body lines; header adds a few
sys.path.insert(0, str(WORK))

# ---------------- lexer: brace depth at each line end ----------------
TOK = re.compile(r"""
    //[^\n]*                      # line comment
  | /\*.*?\*/                     # block comment
  | \br(?P<h>\#*)".*?"(?P=h)      # raw string
  | "(?:\\.|[^"\\])*"             # string
  | '(?:\\.|[^'\\])'              # char literal
  | [{}]
""", re.X | re.S)

def line_depths(text):
    """(lines, depth at end of each line, masked lines with
    strings/comments/chars blanked) -- termination checks must
    use masked lines so raw-string content cannot fake an item
    boundary."""
    def mask(m):
        t = m.group(0)
        if t in ("{", "}"):
            return t
        return "".join("\n" if c == "\n" else " " for c in t)
    masked = TOK.sub(mask, text)
    lines = text.splitlines(True)
    mlines = masked.splitlines(True)
    assert len(lines) == len(mlines)
    depth, end_depth = 0, []
    for ml in mlines:
        depth += ml.count("{") - ml.count("}")
        end_depth.append(depth)
    assert depth == 0, depth
    return lines, end_depth, mlines

def split_items(lines, end_depth, base, mlines=None,
                arm_mode=False):
    """Split lines (depths relative to whole text; base = depth of
    the enclosing scope) into top-level items. Comments/blank/
    attributes attach to the following item."""
    if mlines is None:
        mlines = lines
    items, cur, started = [], [], False
    cur_masked = []
    for l, d, ml in zip(lines, end_depth, mlines):
        cur.append(l)
        cur_masked.append(ml)
        s = ml.strip()
        if not started:
            if s == "" or s.startswith("//") or s.startswith("#["):
                continue
            started = True
        arm_end = False
        if arm_mode and d == base and (s.endswith("},")
                                       or s.endswith(",")):
            joined = "".join(cur_masked)
            bal = (joined.count("(") - joined.count(")")
                   + joined.count("[") - joined.count("]"))
            arm_end = bal == 0 and "=>" in joined
        if d == base and (s.endswith("}") or s.endswith(";")
                          or arm_end):
            items.append(cur)
            cur, cur_masked, started = [], [], False
    if cur:
        # trailing comments/blank only, or unterminated item
        if any(l.strip() and not l.strip().startswith("//")
               for l in cur):
            items.append(cur)
        elif items:
            items[-1].extend(cur)
    return items


def item_head(item):
    for l in item:
        s = l.strip()
        if s and not s.startswith("//") and not s.startswith("#["):
            return s
    return ""


PUB_RE = re.compile(r"^(\s*)(fn |struct |enum |const |static |type |trait |extern \"C\" fn |unsafe extern \"C\" fn )")


def pubify(item):
    head = item_head(item)
    if head.startswith('unsafe extern "C" {') or \
            head.startswith('extern "C" {'):
        return [re.sub(r"^(\s+)(fn |static )", r"\1pub \2", l)
                if re.match(r"^\s+(fn |static )", l) else l
                for l in item]
    out, done = [], False
    for l in item:
        if not done:
            m = PUB_RE.match(l)
            if m:
                l = m.group(1) + "pub " + l[m.end(1):]
                done = True
            elif l.strip() and not l.strip().startswith("//") \
                    and not l.strip().startswith("#["):
                done = True
        out.append(l)
    return out


def pubify_fields(item):
    """Add `pub` to struct fields (named + tuple) so sibling
    chunks can access them; field privacy is enforced."""
    text = "".join(item)
    if "struct " not in text:
        return item
    _l, _e, ml = line_depths(text)
    masked = "".join(ml)
    m = re.search(r"\bstruct\s+\w+\s*(<[^>]*>)?\s*([{(;])", masked)
    if not m:
        return item
    kind = m.group(2)
    inserts = []
    if kind == "{":
        depth, i = 1, m.end()
        expect_field = True
        while i < len(masked) and depth >= 1:
            c = masked[i]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    break
            elif depth == 1 and c == ",":
                expect_field = True
            elif depth == 1 and expect_field and \
                    (c.isalpha() or c == "_"):
                fm = re.match(r"(\w+)\s*:(?!:)", masked[i:])
                if fm and fm.group(1) != "pub":
                    inserts.append(i)
                expect_field = False
            i += 1
    elif kind == "(":
        depth, i = 1, m.end()
        expect_elem = True
        while i < len(masked) and depth >= 1:
            c = masked[i]
            if c in "(<[":
                depth += 1
            elif c in ")>]":
                depth -= 1
                if depth == 0:
                    break
            elif depth == 1 and c == ",":
                expect_elem = True
            elif depth == 1 and expect_elem and not c.isspace():
                if not masked.startswith("pub ", i):
                    inserts.append(i)
                expect_elem = False
            i += 1
    if not inserts:
        return item
    for pos in sorted(inserts, reverse=True):
        text = text[:pos] + "pub " + text[pos:]
    return text.splitlines(True)


def split_impl(item, base):
    """Split an oversized impl item into several impl items."""
    # header: lines up to and incl. first line ending with '{' at
    # depth base+1; footer: last nonblank line ('}')
    lines = item
    # recompute relative depths for this item alone
    text = "".join(lines)
    _, ed, _ml = line_depths(text)
    hdr_end = None
    for i, (l, d) in enumerate(zip(lines, ed)):
        if d == 1 and l.strip().endswith("{"):
            hdr_end = i
            break
    assert hdr_end is not None, item_head(item)
    foot = len(lines) - 1
    while foot > hdr_end and lines[foot].strip() == "":
        foot -= 1
    assert lines[foot].strip() == "}", (item_head(item), lines[foot])
    header, footer = lines[:hdr_end + 1], lines[foot:foot + 1]
    body = lines[hdr_end + 1:foot]
    body_ed = ed[hdr_end + 1:foot]
    # r22: trait impl methods must not gain pub (FxHasher)
    _trait = any(re.match(r"\s*impl\b.*\bfor\b", l)
                 for l in header)
    methods = [(m if _trait else pubify(m)) for m in
               split_items(body, body_ed, 1, _ml[hdr_end + 1:foot])]
    out, cur = [], []
    budget = LIMIT - len(header) - len(footer)
    for mth in methods:
        if len(mth) > budget:
            if cur:
                out.append(header + [l for x in cur for l in x]
                           + footer)
                cur = []
            out.extend(split_big_method(mth, header, footer))
            continue
        if cur and sum(len(x) for x in cur) + len(mth) > budget:
            out.append(header + [l for x in cur for l in x] + footer)
            cur = []
        cur.append(mth)
    if cur:
        out.append(header + [l for x in cur for l in x] + footer)
    return out


def pack(items, base):
    """Pack items into chunks of <=LIMIT lines; split big impls."""
    flat = []
    for it in items:
        if item_head(it).startswith("impl ") or \
                item_head(it).startswith("impl<"):
            flat.extend(split_impl(it, base))
        elif len(it) > LIMIT:
            if item_head(it).startswith("impl ") or \
                    item_head(it).startswith("impl<"):
                flat.extend(split_impl(it, base))
            elif STRFN_RE.match(item_head(it)):
                flat.extend(split_big_str_fn(it))
            elif FN_RE.match(item_head(it)):
                flat.extend(split_big_fn(it))
            else:
                raise SystemExit(f"item too big {len(it)}: "
                                 f"{item_head(it)[:120]}")
        else:
            flat.append(it)
    chunks, cur, n = [], [], 0
    for it in flat:
        if cur and n + len(it) > LIMIT:
            chunks.append(cur)
            cur, n = [], 0
        cur.append(it)
        n += len(it)
    if cur:
        chunks.append(cur)
    return chunks


def split_big_method(mth, impl_header, impl_footer):
    """Split an oversized dispatcher method whose body is
    [prelude lets] + one `match` into chained part methods:
    each part matches a subset of arms in original order and
    falls through via `_ => self.NAME_partK(...)`; the last
    part keeps the original wildcard arm. Sequential match
    semantics preserved exactly."""
    lines, ed, ml = line_depths("".join(mth))
    head_i = next(i for i, l in enumerate(lines)
                  if l.strip() and not l.strip().startswith("//")
                  and not l.strip().startswith("#["))
    sig_end = next(i for i in range(head_i, len(lines))
                   if ed[i] == 1 and ml[i].strip().endswith("{"))
    sig = "".join(lines[head_i:sig_end + 1])
    m = re.search(r"fn (\w+)\((.*)\)\s*(->.*)?\{\s*$", sig, re.S)
    assert m, sig
    name, params = m.group(1), m.group(2)
    # split params at top-level commas
    parts, depth, cur = [], 0, ""
    for c in params:
        if c in "<([":
            depth += 1
        elif c in ">) ]".replace(" ", ""):
            depth -= 1
        if c == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += c
    if cur.strip():
        parts.append(cur)
    args, has_self = [], False
    for part in parts:
        part = part.strip()
        if part in ("&mut self", "&self", "self", "mut self"):
            has_self = True
            continue
        aname = part.split(":")[0].strip().replace("mut ", "")
        assert re.fullmatch(r"\w+", aname), part
        args.append(aname)
    foot = len(lines) - 1
    while lines[foot].strip() == "":
        foot -= 1
    assert ml[foot].strip() == "}"
    body = lines[sig_end + 1:foot]
    stmts = split_items(body, ed[sig_end + 1:foot], 1,
                        ml[sig_end + 1:foot])
    match_i = next(i for i, st in enumerate(stmts)
                   if item_head(st).startswith("match "))
    assert match_i == len(stmts) - 1, [item_head(x) for x in stmts]
    prelude = stmts[:match_i]
    for st in prelude:
        t = "".join(st)
        assert "?" not in t and "return" not in t, t
    match = stmts[match_i]
    mlines, med, mml = line_depths("".join(match))
    mhead = next(i for i, l in enumerate(mlines)
                 if l.strip() and not l.strip().startswith("//"))
    assert mml[mhead].strip().endswith("{")
    mfoot = len(mlines) - 1
    while mlines[mfoot].strip() == "":
        mfoot -= 1
    assert mml[mfoot].strip() in ("}", "};")
    arms = split_items(mlines[mhead + 1:mfoot],
                       med[mhead + 1:mfoot], 1,
                       mml[mhead + 1:mfoot], arm_mode=True)
    assert item_head(arms[-1]).startswith("_ =>"), item_head(arms[-1])
    wildcard, arms = arms[-1], arms[:-1]
    indent = re.match(r"\s*", lines[head_i]).group(0)
    pre_lines = [l for st in prelude for l in st]
    overhead = (len(impl_header) + len(impl_footer) + (sig_end - head_i + 1)
                + len(pre_lines) + 3)
    groups, cur, n = [], [], 0
    for arm in arms:
        if len(arm) > 800:
            raise SystemExit(f"arm too big {len(arm)} in {name}: "
                             f"{item_head(arm)[:100]}")
        if cur and overhead + n + len(arm) > 900:
            groups.append(cur)
            cur, n = [], 0
        cur.append(arm)
        n += len(arm)
    if cur:
        groups.append(cur)
    out = []
    for gi, g in enumerate(groups):
        fname = name if gi == 0 else f"{name}_part{gi + 1}"
        sig_lines = [re.sub(r"\b(?:pub )?fn " + name + r"\b",
                            f"pub fn {fname}", l, count=1)
                     if i == head_i else l
                     for i, l in enumerate(lines[head_i:sig_end + 1],
                                           start=head_i)]
        if gi < len(groups) - 1:
            call = (f"self.{name}_part{gi + 2}({', '.join(args)})"
                    if has_self else
                    f"{name}_part{gi + 2}({', '.join(args)})")
            wild = [f"{indent}        _ => {call},\n"]
        else:
            wild = wildcard
        method = (sig_lines + pre_lines + [mlines[mhead]]
                  + [l for arm in g for l in arm] + wild
                  + [mlines[mfoot], f"{indent}}}\n"])
        out.append(impl_header + method + impl_footer)
    print(f"big method split: {name} -> {len(groups)} parts "
          f"({len(arms)} arms)")
    return out


FN_RE = re.compile(r"^(\s*)(pub )?fn (\w+)\(")


def _split_params(params):
    parts, depth, cur = [], 0, ""
    for c in params:
        if c in "<([":
            depth += 1
        elif c in ">) ]".replace(" ", ""):
            depth -= 1
        if c == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += c
    if cur.strip():
        parts.append(cur)
    return [x.strip() for x in parts if x.strip()]


def split_big_fn(item):
    """Split an oversized fn into chained parts with the same
    signature at top-level statement boundaries; annotated
    let-locals crossing a boundary become extra params of the
    later parts (asserted unmutated after the boundary).
    Early returns in earlier parts keep original semantics;
    the tail of each part returns/calls the next part."""
    lines, ed, ml = line_depths("".join(item))
    head_i = next(i for i, l in enumerate(lines)
                  if l.strip() and not l.strip().startswith("//")
                  and not l.strip().startswith("#["))
    sig_end = next(i for i in range(head_i, len(lines))
                   if ed[i] == 1 and ml[i].strip().endswith("{"))
    sig = "".join(lines[head_i:sig_end + 1])
    m = re.search(r"fn (\w+)\((.*)\)\s*(->\s*(.+?))?\{\s*$",
                  sig, re.S)
    assert m, sig
    name, params, ret = m.group(1), m.group(2), m.group(4)
    indent = re.match(r"\s*", lines[head_i]).group(0)
    base_params = _split_params(params)
    base_args = []
    for part in base_params:
        aname = part.split(":")[0].strip().replace("mut ", "")
        assert re.fullmatch(r"\w+", aname), part
        base_args.append(aname)
    foot = len(lines) - 1
    while lines[foot].strip() == "":
        foot -= 1
    assert ml[foot].strip() == "}"
    body = lines[sig_end + 1:foot]
    stmts = split_items(body, ed[sig_end + 1:foot], 1,
                        ml[sig_end + 1:foot])
    groups, cur, n = [], [], 0
    for st in stmts:
        if len(st) > 800:
            raise SystemExit(f"stmt too big {len(st)} in {name}: "
                             f"{item_head(st)[:100]}")
        if cur and n + len(st) > 800:
            groups.append(cur)
            cur, n = [], 0
        cur.append(st)
        n += len(st)
    if cur:
        groups.append(cur)
    # crossing annotated locals per boundary
    body_indent = indent + "    "
    for st in stmts:
        for l in st:
            if l.strip() and not l.strip().startswith("//"):
                body_indent = re.match(r"\s*", l).group(0)
                break
        else:
            continue
        break
    let_re = re.compile(r"(?m)^" + re.escape(body_indent) +
                        r"let (?:mut )?(\w+): ([^=]+?) =")
    crossings = []          # per part index>0: [(var, type)]
    defined = []
    for gi, g in enumerate(groups):
        if gi > 0:
            rest = "".join(l for gg in groups[gi:]
                           for st in gg for l in st)
            cross = []
            for var, ty in defined:
                if var.startswith("_"):
                    continue
                if re.search(r"\b" + var + r"\b", rest):
                    assert not re.search(
                        r"\b" + var + r"\s*(\+|-)?=[^=]", rest), \
                        (name, var)
                    cross.append((var, ty.strip()))
            crossings.append(cross)
        gtext = "".join(l for st in g for l in st)
        for lm in let_re.finditer(gtext):
            if lm.group(1) not in [v for v, _ in defined]:
                defined.append((lm.group(1), lm.group(2)))
    out = []
    for gi, g in enumerate(groups):
        fname = name if gi == 0 else f"{name}_part{gi + 1}"
        extra = crossings[gi - 1] if gi > 0 else []
        all_params = base_params + [f"{v}: {t}" for v, t in extra]
        ret_s = f" -> {ret.strip()}" if ret else ""
        sig_line = (f"{indent}pub fn {fname}"
                    f"({', '.join(all_params)}){ret_s} {{\n")
        tail = []
        if gi < len(groups) - 1:
            nxt = crossings[gi]
            call_args = base_args + [v for v, _ in nxt]
            call = f"{name}_part{gi + 2}({', '.join(call_args)})"
            tail = [f"{indent}    return {call};\n" if ret
                    else f"{indent}    {call};\n"]
        pre = item[:head_i] if gi == 0 else []
        out.append(pre + [sig_line]
                   + [l for st in g for l in st] + tail
                   + [f"{indent}}}\n"])
    print(f"big fn split: {name} -> {len(groups)} parts "
          f"crossings={crossings}")
    return out


STRFN_RE = re.compile(r"^(\s*)(pub )?fn (\w+)\(\) -> String \{$")


def split_big_str_fn(item):
    """`fn NAME() -> String { String::from(r#"..."#) }` oversized:
    raw string split into NAME_1.. const pieces at line
    boundaries, fn rejoins with format!("{}\n{}...", ...) --
    exact original bytes."""
    head_i = next(i for i, l in enumerate(item)
                  if l.strip() and not l.strip().startswith("//")
                  and not l.strip().startswith("#["))
    m = STRFN_RE.match(item[head_i].rstrip("\n"))
    assert m, item[head_i]
    indent, name = m.group(1), m.group(3)
    open_i = head_i + 1
    om = re.search(r"(String::from|[\w:]*expand_t)\(r(#*)\"", item[open_i])
    assert om, item[open_i]
    callee, hashes = om.group(1), om.group(2)  # r23 dedent
    cands = [i for i in range(len(item))
             if item[i].rstrip().endswith('"' + hashes + ")")]
    assert cands, name
    end_i = cands[-1]
    first = item[open_i][om.end():].rstrip("\n")
    last = item[end_i].rstrip()[:-(len(hashes) + 2)]
    content = [first] + [l.rstrip("\n") for l in
                         item[open_i + 1:end_i]] + [last]
    pieces, cur = [], []
    for l in content:
        if cur and len(cur) >= 800:
            pieces.append(cur)
            cur = []
        cur.append(l)
    if cur:
        pieces.append(cur)
    upper = name.upper()
    out = []
    for k, piece in enumerate(pieces, 1):
        it = [f"{indent}pub const {upper}_{k}: &str = "
              f"r{hashes}\"{piece[0]}\n"]
        it += [l + "\n" for l in piece[1:-1]]
        if len(piece) > 1:
            it.append(f"{piece[-1]}\"{hashes};\n")
        else:
            it[-1] = it[-1].rstrip("\n") + f"\"{hashes};\n"
        out.append(it)
    fmt = "\\n".join(["{}"] * len(pieces))
    args = ", ".join(f"{upper}_{k}"
                     for k in range(1, len(pieces) + 1))
    join = f"format!(\"{fmt}\", {args})"
    if callee != "String::from": join = f"{callee}(&{join})"
    out.append(item[:head_i] + [
        f"{indent}pub fn {name}() -> String {{\n",
        f"{indent}    {join}\n",
        f"{indent}}}\n"])
    print(f"big str fn split: {name} -> {len(pieces)} pieces")
    return out


CONST_RE = re.compile(
    r"^(\s*)(pub )?const (\w+): &str = r(#*)\"")


def split_big_consts(items):
    """Oversized `const NAME: &str = r#"..."#;` items split into
    NAME_1..NAME_k at line boundaries. If every usage is
    `e(x, NAME);`, usages become k e() calls (e appends the
    newline that separated the pieces, byte-identical). Else
    NAME becomes a LazyLock<String> joining the pieces with
    "\n" (exact original bytes, shard/count semantics kept)
    and usages become &*NAME."""
    splits = {}
    out = []
    for it in items:
        head_i = next((i for i, l in enumerate(it)
                       if l.strip() and not l.strip().startswith("//")
                       and not l.strip().startswith("#[")), None)
        if head_i is not None and not CONST_RE.match(it[head_i]):
            head_i = None
        if len(it) <= LIMIT or head_i is None:
            out.append(it)
            continue
        m = CONST_RE.match(it[head_i])
        indent, name, hashes = m.group(1), m.group(3), m.group(4)
        cands = [i for i in range(len(it))
                 if it[i].rstrip().endswith('"' + hashes + ";")]
        assert cands, (name, it[-3:])
        end_i = cands[-1]
        first = it[head_i][m.end():].rstrip("\n")
        last = it[end_i].rstrip()
        last = last[:-(len(hashes) + 2)]
        content = [first] + [l.rstrip("\n") for l in
                             it[head_i + 1:end_i]] + [last]
        pieces, cur = [], []
        for l in content:
            if cur and len(cur) >= 800:
                pieces.append(cur)
                cur = []
            cur.append(l)
        if cur:
            pieces.append(cur)
        splits[name] = (len(pieces), indent)
        pre = it[:head_i]
        for k, piece in enumerate(pieces, 1):
            item = pre + [f"{indent}pub const {name}_{k}: &str = "
                          f"r{hashes}\"{piece[0]}\n"]
            item += [l + "\n" for l in piece[1:-1]]
            if len(piece) > 1:
                item.append(f"{piece[-1]}\"{hashes};\n")
            else:
                item[-1] = item[-1].rstrip("\n") + f"\"{hashes};\n"
            out.append(item)
            pre = []
    if not splits:
        return out
    # decide mode per name from usages in the whole stream
    modes = {}
    for name in splits:
        modes[name] = "e"
        for it in out:
            for l in it:
                if not re.search(r"\b" + name + r"\b", l):
                    continue
                if f"const {name}_" in l or \
                        l.strip().startswith("//"):
                    continue
                if not re.match(r"^\s*e(_t)?\([^,]+,\s*" + name +
                                r"\);", l):
                    modes[name] = "lazy"
    # lazy definitions appended after pieces
    extra = []
    for name, (k, indent) in splits.items():
        if modes[name] == "lazy":
            fmt = "\\n".join(["{}"] * k)
            args = ", ".join(f"{name}_{j}" for j in range(1, k + 1))
            extra.append([
                f"{indent}pub static {name}: "
                f"std::sync::LazyLock<String> =\n",
                f"{indent}    std::sync::LazyLock::new(|| "
                f"format!(\"{fmt}\", {args}));\n"])
    out.extend(extra)
    rewritten = []
    for it in out:
        new = []
        for l in it:
            done = False
            for name, (k, _ind) in splits.items():
                if modes[name] == "e":
                    mm = re.match(r"^(\s*)(e_t|e)\(([^,]+),\s*" + name + r"\);(.*)$", l.rstrip("\n"))
                    if mm:
                        for j in range(1, k + 1):
                            tail = mm.group(4) if j == k else ""
                            new.append(f"{mm.group(1)}{mm.group(2)}({mm.group(3)}, {name}_{j});{tail}\n")
                        done = True
                        break
                else:
                    if re.search(r"\b" + name + r"\b", l) and \
                            f"const {name}_" not in l and \
                            f"static {name}:" not in l and \
                            not l.strip().startswith("//"):
                        l = re.sub(r"\b" + name + r"\b",
                                   "&*" + name, l)
            if not done:
                new.append(l)
        rewritten.append(new)
    print("big const splits:",
          {n: (k, modes[n]) for n, (k, _) in splits.items()})
    return rewritten


# ---------------- rewiring ----------------
OWNER = {}
for crate, mods in [
        ("sa_base", "sa_types util trap capability syntax release_prov"),
        ("sa_front", "cap_contract referee flattener"),
        ("sa_opt", "dce constprop_asm inline_asm dataflow dataflow2"),
        ("sa_emit", "emit_function builtins sa_regalloc"),
        ("sa_interp", "interp")]:
    for m in mods.split():
        OWNER[m] = crate


def rewire(text, crate):
    """crate::mod -> owner::mod when mod lives in another crate;
    same-crate crate::mod kept. crate::BATCH_MODE -> trap's."""
    def sub(m):
        mod = m.group(1)
        if mod.startswith("__INTERN_"):
            return m.group(0) if crate == "sa_base" else f"sa_base::{mod}"
        if mod == "BATCH_MODE":
            return "BATCH_MODE" if crate == "sa_base" \
                else "sa_base::trap::BATCH_MODE"
        owner = OWNER.get(mod)
        if owner is None or owner == crate:
            return m.group(0)
        return f"{owner}::{mod}"
    def sub_brace(m):
        mods = [x.strip() for x in m.group(1).split(",")]
        owners = {OWNER.get(x) for x in mods}
        if len(owners) == 1:
            owner = owners.pop()
            if owner is None or owner == crate:
                return m.group(0)
            return f"{owner}::{{{', '.join(mods)}}}"
        return "; ".join(
            f"use {OWNER[x]}::{x}" if OWNER.get(x) and
            OWNER[x] != crate else f"use crate::{x}"
            for x in mods)
    text = re.sub(r"crate::\{([^}]+)\}", sub_brace, text)
    text = re.sub(r"crate::(\w+)", sub, text)
    def sub_use(m):
        owner = OWNER.get(m.group(2))
        if owner is None or owner == crate:
            return m.group(0)
        return f"{m.group(1)}use {owner}::{m.group(2)}::"
    return re.sub(r"(?m)^(\s*)use (\w+)::", sub_use, text)


def extract_uses(items):
    """Pull depth-base `use ...;` items out; return (uses, rest)."""
    uses, rest = [], []
    for it in items:
        if item_head(it).startswith("use "):
            uses.append("".join(
                l for l in it
                if l.strip() and not l.strip().startswith("//")
            ).strip())
        else:
            rest.append(it)
    return uses, rest


def write_chunks(dirpath, chunks, header_lines, label):
    dirpath.mkdir(parents=True, exist_ok=True)
    names = []
    for i, ch in enumerate(chunks, 1):
        name = f"p{i:02d}"
        names.append(name)
        body = "".join(l for it in ch for l in it)
        text = (f"// sart round17 line5 regen: {label} piece "
                f"{i}/{len(chunks)}\n"
                + "".join(h + "\n" for h in header_lines)
                + body)
        if not text.endswith("\n"):
            text += "\n"
        assert text.count("\n") <= 1000, (label, i, text.count("\n"))
        (dirpath / f"{name}.rt").write_text(text)
    return names


def mod_decl(name, chunk_names, indent=""):
    out = [f"{indent}pub mod {name} {{"]
    out += [f"{indent}    pub mod {c};" for c in chunk_names]
    out += [f"{indent}    pub use {c}::*;" for c in chunk_names]
    out.append(f"{indent}}}")
    return out


def main():
    import build as monolith
    app = monolith.assemble()
    objs = dict(monolith._OBJS)
    print(f"app.rt {app.count(chr(10))} lines; objs "
          f"{ {k: v.count(chr(10)) for k, v in objs.items()} }")
    lines, ed, ml = line_depths(app)

    # segment: mods and top-level streams, in order
    segments = []          # (kind, name, start, end) 0-based incl
    i = 0
    top_start = None
    while i < len(lines):
        m = re.match(r"pub mod (\w+) \{", lines[i])
        if m and (i == 0 or ed[i - 1] == 0):
            if top_start is not None and i > top_start:
                segments.append(("top", None, top_start, i - 1))
            j = i
            while ed[j] != 0:
                j += 1
            segments.append(("mod", m.group(1), i, j))
            i = j + 1
            top_start = i
        else:
            if top_start is None:
                top_start = i
            i += 1
    if top_start is not None and top_start < len(lines):
        segments.append(("top", None, top_start, len(lines) - 1))
    for kind, name, a, b in segments:
        print(kind, name, a + 1, b + 1, b - a + 1)

    # group segments into crates
    CRATE_MODS = {
        "sa_base": ["sa_types", "util", "trap", "capability",
                    "syntax", "release_prov"],
        "sa_front": ["cap_contract", "referee", "flattener"],
        "sa_opt": ["dce", "constprop_asm", "inline_asm",
                   "dataflow", "dataflow2"],
        "sa_emit": ["emit_function", "builtins", "sa_regalloc"],
        "sa_interp": ["interp"],
        "app": ["emit_wasm", "sla_front"],
    }
    mod_seg = {name: (a, b) for kind, name, a, b in segments
               if kind == "mod"}
    # top streams: consts (tail+modes) -> sa_emit::consts;
    # everything else -> app top-level. Identify const streams as
    # those before interp that are not the prelude.
    const_tops, app_tops = [], []
    for kind, name, a, b in segments:
        if kind != "top":
            continue
        text = "".join(lines[a:b + 1])
        if "pub const TAIL_ASM" in text or \
                "pub const ALLOC_OUTLINE_ASM" in text:
            const_tops.append((a, b))
        elif all(not l.strip() or l.strip().startswith("//")
                 for l in text.splitlines()):
            continue          # prelude / inter-mod comments only
        else:
            app_tops.append((a, b))
    print("const_tops", const_tops, "app_tops", app_tops)

    if SRC.exists():
        import shutil
        shutil.rmtree(SRC)
    manifest = {}

    def do_mod(crate, modname):
        a, b = mod_seg[modname]
        body_lines = lines[a + 1:b]           # inside pub mod { }
        body_ed = ed[a + 1:b]
        items = split_items(body_lines, body_ed, 1, ml[a + 1:b])
        uses, items = extract_uses(items)
        uses = [rewire(u, crate) for u in uses]
        if modname == "trap":
            items.append(["\n",
                          "// moved from app top-level (round17 "
                          "line5 regen):\n",
                          "pub static BATCH_MODE: "
                          "std::sync::Mutex<bool> =\n",
                          "    std::sync::Mutex::new(false);\n"])
        items = [pubify_fields(pubify(it)) for it in items]
        # rewire each item text
        items = [[rewire(l, crate) for l in it] for it in items]
        items = split_big_consts(items)
        chunks = pack(items, 1)
        header = ["use super::*;"] + sorted(set(uses))
        names = write_chunks(SRC / crate / modname, chunks, header,
                             f"{crate}::{modname}")
        manifest[f"{crate}::{modname}"] = len(names)
        return names

    intern_items = []
    def do_stream(crate, label, spans, dirpath, extra_header=()):
        items = []
        for a, b in spans:
            items.extend(split_items(lines[a:b + 1], ed[a:b + 1], 0,
                                     ml[a:b + 1]))
        uses, items = extract_uses(items)
        uses = [rewire(u, crate) for u in uses]
        out = []
        for it in items:
            head = item_head(it)
            if "static BATCH_MODE" in head:
                continue      # moved to sa_base::trap
            if crate == "app" and "const __INTERN_" in head:
                intern_items.append(pubify(it))  # -> sa_base::intern
                continue
            it = pubify_fields(pubify(it))
            it = [rewire(l, crate) for l in it]
            # app top-level BATCH_MODE refs -> trap's
            if crate == "app":
                it = [re.sub(r"(?<![\w:])BATCH_MODE\b",
                             "sa_base::trap::BATCH_MODE", l)
                      for l in it]
                it = [l.replace("pub fn main()",
                                "pub fn main_impl()") for l in it]
            out.append(it)
        out = split_big_consts(out)
        chunks = pack(out, 0)
        header = ["use super::*;"] + sorted(set(uses)) \
            + list(extra_header)
        names = write_chunks(dirpath, chunks, header, label)
        manifest[label] = len(names)
        return names

    roots = {}
    for crate, mods in CRATE_MODS.items():
        decls = []
        for modname in mods:
            names = do_mod(crate, modname)
            decls += mod_decl(modname, names)
        roots[crate] = decls

    # sa_emit consts stream as a mod
    names = do_stream("sa_emit", "sa_emit::consts", const_tops,
                      SRC / "sa_emit" / "consts")
    roots["sa_emit"] += mod_decl("consts", names)
    roots["sa_emit"].append("pub use consts::*;")

    # app top-level stream as glue mod
    names = do_stream("app", "app::glue", app_tops,
                      SRC / "app" / "glue", extra_header=[
                          "use sa_base::{capability, release_prov,",
                          "              sa_types, syntax, trap, util};",
                          "use sa_front::{cap_contract, flattener,",
                          "               referee};",
                          "use sa_opt::{constprop_asm, dataflow,",
                          "             dataflow2, dce, inline_asm};",
                          "use sa_emit::{builtins, emit_function,",
                          "              sa_regalloc, ALLOC_OUTLINE_ASM,",
                          "              BUILTIN_EXTERNS_RAW,",
                          "              CLEAR_OUTLINE_ASM,",
                          "              RUNTIME_ALIAS_ASM, TAIL_ASM,",
                          "              USAGE_TEXT, VERSION_STRING};",
                          "use sa_interp::interp;",
                          "use crate::{emit_wasm, sla_front};",
                      ])
    roots["app"] += mod_decl("glue", names)
    roots["app"].append("pub use glue::*;")

    assert intern_items, "no intern consts found"
    chunks = pack(split_big_consts(intern_items), 0)
    names = write_chunks(SRC / "sa_base" / "intern", chunks,
                         ["use super::*;"], "sa_base::intern")
    manifest["sa_base::intern"] = len(names)
    roots["sa_base"] += mod_decl("intern", names)
    roots["sa_base"].append("pub use intern::*;")

    # obj crates: whole-file streams
    for crate, fname in [("obj_parse", "obj_parse.rt"),
                         ("obj_encode", "obj_encode.rt")]:
        text = objs[fname]
        olines, oed, oml = line_depths(text)
        items = split_items(olines, oed, 0, oml)
        uses, items = extract_uses(items)
        items = [pubify_fields(pubify(it)) for it in items]
        items = split_big_consts(items)
        chunks = pack(items, 0)
        header = ["use super::*;"] + sorted(set(uses))
        names = write_chunks(SRC / crate / "body", chunks, header,
                             crate)
        manifest[crate] = len(names)
        roots[crate] = mod_decl("body", names) + ["pub use body::*;"]

    # crate roots
    root_extra = {
        "sa_base": [],
        "sa_front": [],
        "sa_opt": [],
        "sa_emit": [],
        "sa_interp": [],
        "obj_parse": [],
        "obj_encode": [],
        "app": [
            "pub use sa_base::{capability, release_prov, sa_types,",
            "                   syntax, trap, util};",
            "pub use sa_front::{cap_contract, flattener, referee};",
            "pub use sa_opt::{constprop_asm, dataflow, dataflow2,",
            "                 dce, inline_asm};",
            "pub use sa_emit::{builtins, emit_function, sa_regalloc,",
            "                  ALLOC_OUTLINE_ASM, BUILTIN_EXTERNS_RAW,",
            "                  CLEAR_OUTLINE_ASM, RUNTIME_ALIAS_ASM,",
            "                  TAIL_ASM, USAGE_TEXT, VERSION_STRING};",
            "pub use sa_interp::interp;",
            "fn main() -> u8 { glue::main_impl() }",
        ],
    }
    for crate, decls in roots.items():
        text = (f"// sart round17 line5 regen: crate {crate} "
                f"(multi-crate split of round16 line1 app.rt)\n"
                + "\n".join(root_extra[crate] + decls) + "\n")
        assert text.count("\n") <= 1000, (crate, text.count("\n"))
        (SRC / crate).mkdir(parents=True, exist_ok=True)
        (SRC / crate / f"{crate}.rt").write_text(text)

    # census
    files = sorted(SRC.rglob("*.rt"))
    per = {}
    for f in files:
        crate = f.relative_to(SRC).parts[0]
        n = f.read_text().count("\n")
        per.setdefault(crate, []).append(n)
    summary = {
        "rt_total": len(files),
        "max_lines": max(max(v) for v in per.values()),
        "per_crate": {k: {"files": len(v), "max_lines": max(v),
                          "lines": sum(v)}
                      for k, v in sorted(per.items())},
        "chunks": manifest,
    }
    (B / "logs").mkdir(exist_ok=True)
    (B / "logs" / "layout.json").write_text(
        json.dumps(summary, indent=1) + "\n")
    print(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()

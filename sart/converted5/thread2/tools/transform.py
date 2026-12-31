#!/usr/bin/env python3
"""Line transformer: emit_builtins batch 5 -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml emit_builtins
9641..145492. Batch1 9641..15467, batch2 15468..36154,
batch3 36155..56198. Batch4 (round5 thread1, parallel) starts
56199, ~20k to a statement boundary: either ..73965 (before the
toml gate 73966..79496) or extended through it to ..79496.
Batch5 (this thread) = 79497..97615 (18,119 lines): first line
after both candidate batch4 ends (no overlap either way; if
batch4 ends 73965, toml gate 73966..79496 is a coordination gap
for assembly), stopping at the statement boundary before the
tls mega-gate 97616..105327 (+20k would land inside it; its
dtls branch at 97994 calls emit_dtls_server_asm 6968..9639,
which belongs to that next batch).
Remaining after batch5: 97616..145492 (47,877 lines).

Extends round4 batch3 transformer patterns:
  P1 e/l {|..|} -> e(buf, T5_nnnn); verbatim const, sha manifest
     (suffixes ; / end; / none; if-then-begin-e-{| form)
  P2 e/l ".."; (also several on one line)
  P3 e (Printf.sprintf "fmt" arg) / f "fmt" arg -> format!
     arg exprs: ident, int, arithmetic, concat ^, if-then-else,
     inline (match mode with ..)
  P4 if COND then begin / end; / else -> { } else {
     COND: declared/defined/called, exists_undef raw,
     exists_names predicate raw, !gate_x -> env.gate_x (deref),
     dynamic, not, ident = int/"str", bool idents
     also: if COND then e ..; / if COND then e .. else e ..; /
     (if COND then stmt); / (if COND then (stmts) else ()); /
     if COND then begin .. end else begin
  P5 e (concat ^ chain) -> e(buf, &format!(..)); let lp = concat
  P6 List.iter (fun PAT -> BODY end) TABLE; and off-iter form
     (fun off -> stmts) [ints]; TABLE tuples of
     str/int/bool/`Variant, plain strings, plain ints
  P7 (match X with | pat -> body | _ -> ()) -> match X { .. }
     pat int/"str"/`Variant/_; arm same-line stmt/template
  P8 comments (* *) -> // lines; blank lines
  P9 for j = A to B do .. done; -> while loop
  P10 let x = if COND then N else N in; let x = match X with
     arms -> if-expr in (multi-line, incl. nested if chains)
  Manual: emit_sigpipe_disposition def is prelude (9828..9841,
     outside interval); its 3 calls map to the prelude fn.
Unhandled lines abort (manual queue must be empty). Every source
line in the interval is accounted in stats.

Outputs: src/batch5.rt, src/app.rt (prelude+batch5+probe),
src/manifest.json (template sha + stats).
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 79497, 97615

templates, const_decls = [], []
stats = {"template_span_lines": 0, "code_transformed": 0, "comment": 0,
         "blank": 0, "manual_pattern": 0, "condition_lines": 0,
         "generator_lines": 0}
CUR = [stats]
unhandled = []
iter_counter = [0]
for_stack = []

def sha(s): return hashlib.sha256(s.encode()).hexdigest()
def st(k, n=1): CUR[0][k] += n

def raw_at(start_line):
    i = start_line - 1
    assert "{|" in lines[i], (start_line, lines[i])
    buf = lines[i].split("{|", 1)[1]
    if "|}" in buf:
        content, suffix = buf.split("|}", 1)
        return content, start_line, suffix.strip()
    parts = [buf]; i += 1
    while "|}" not in lines[i]:
        parts.append(lines[i]); i += 1
    content_end, suffix = lines[i].split("|}", 1)
    parts.append(content_end)
    return "\n".join(parts), i + 1, suffix.strip()

def template_end(start_line):
    return raw_at(start_line)[1]

def add_template(content, a, b):
    name = f"T5_{len(templates)+1:04d}"
    templates.append({"name": name, "src": f"emit_asm.ml:{a}..{b}",
                      "span_lines": b - a + 1,
                      "bytes": len(content.encode()),
                      "sha256": sha(content)})
    hashes = "#"
    while f'"{hashes}' in content:
        hashes += "#"
        if len(hashes) > 8:
            raise AssertionError(f"template delimiter {a}")
    const_decls.append(f'    pub const {name}: &str = r{hashes}"{content}"{hashes};')
    return name

def cond_transform(cond, lineno):
    cond = re.sub(
        r'exists_names\s*\(fun n -> \(declared n \|\| called n\) && not \(defined n\)\)\s*\{\|(.*?)\|\}',
        lambda m: f'exists_declared_or_called_undef(env, {json.dumps(m.group(1))})',
        cond, flags=re.S)
    cond = re.sub(r'\b(exists_declared|exists_undef)\s*\{\|(.*?)\|\}',
                  lambda m: f'{m.group(1)}(env, {json.dumps(m.group(2))})',
                  cond, flags=re.S)
    cond = re.sub(r'\(\*.*?\*\)', '', cond, flags=re.S)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'\b(declared|defined|called)\s+(nm|n|name)\b',
                  r'\1(env, \2)', cond)
    cond = re.sub(r'!(gate_[a-z_0-9]+)', r'env.\1', cond)  # OCaml deref
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    # ident = literal comparisons (not ==, >=, <=, !=)
    cond = re.sub(r'(?<![<>=!])=(?!=)', '==', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "',
                r'defined "', r'\bfun\b', r'List\.', r'!gate_'):
        if re.search(bad, cond):
            unhandled.append((lineno, f"cond leftover {bad!r}: {cond[:200]}"))
    return cond

def concat_transform(expr):
    parts = [p.strip() for p in split_top(expr, "^")]
    fmt, args = "", []
    for p in parts:
        if p.startswith('"'):
            lit = json.loads(p)
            fmt += lit.replace("{", "{{").replace("}", "}}")
        elif re.fullmatch(r'\w+', p):
            fmt += "{}"
            args.append("&lp" if p == "lp" else p)
        else:
            unhandled.append((0, f"concat part {p!r} in {expr!r}"))
            fmt += "{}"; args.append(p)
    if args:
        return f'format!({json.dumps(fmt)}, {", ".join(args)})'
    return json.dumps(fmt)

def split_top(s, sep):
    """Split on sep at paren depth 0, outside strings."""
    out, cur, i, depth = [], "", 0, 0
    while i < len(s):
        c = s[i]
        if c == '"':
            j = i + 1
            while j < len(s):
                if s[j] == "\\": j += 2; continue
                if s[j] == '"': break
                j += 1
            cur += s[i:j + 1]; i = j + 1; continue
        if c in "([": depth += 1
        if c in ")]": depth -= 1
        if depth == 0 and s.startswith(sep, i):
            out.append(cur); cur = ""; i += len(sep); continue
        cur += c; i += 1
    out.append(cur)
    return out

def find_top(s, needle):
    """Index of needle at paren depth 0 outside strings, or -1."""
    depth = 0; i = 0
    while i < len(s):
        c = s[i]
        if c == '"':
            i += 1
            while i < len(s) and s[i] != '"':
                if s[i] == "\\": i += 1
                i += 1
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif depth == 0 and s.startswith(needle, i):
            return i
        i += 1
    return -1

def expr_transform(expr, lineno):
    """Int/string expression -> rattle expr."""
    e = expr.strip()
    # strip redundant outer parens
    while e.startswith("(") and match_paren(e) == len(e) - 1:
        e = e[1:-1].strip()
    m = re.fullmatch(r'match (\w+) with (.+)', e, re.S)
    if m:
        arms = []
        for arm in split_top(m.group(2), "|"):
            arm = arm.strip()
            if not arm: continue
            pat, _, val = arm.partition("->")
            arms.append(f"{pat_transform(pat.strip())} => {expr_transform(val, lineno)}")
        return f"(match {m.group(1)} {{ {', '.join(arms)} }})"
    if e.startswith("if "):
        ti = find_top(e, " then ")
        if ti > 0:
            cond = e[3:ti]
            rest = e[ti + 6:]
            # find matching else: nested unparenthesized ifs consume
            depth = 0; pending = 0; i = 0; ei = -1
            while i < len(rest):
                c = rest[i]
                if c == '"':
                    i += 1
                    while i < len(rest) and rest[i] != '"':
                        if rest[i] == "\\": i += 1
                        i += 1
                elif c == "(":
                    depth += 1
                elif c == ")":
                    depth -= 1
                elif depth == 0 and rest.startswith("if ", i) and \
                        (i == 0 or rest[i - 1] == " "):
                    pending += 1; i += 3; continue
                elif depth == 0 and rest.startswith(" else ", i):
                    if pending == 0:
                        ei = i; break
                    pending -= 1; i += 6; continue
                i += 1
            if ei > 0:
                return (f"(if {cond_transform(cond, lineno)} "
                        f"{{ {expr_transform(rest[:ei], lineno)} }} "
                        f"else {{ {expr_transform(rest[ei + 6:], lineno)} }})")
    if "^" in e and split_top(e, "^") != [e]:
        return concat_transform(e)
    if re.fullmatch(r'-?\d+', e) or re.fullmatch(r'\w+', e):
        return e
    if e.startswith('"'):
        return e
    if re.fullmatch(r'[\w\s\+\-\*\(\)]+', e):
        return e
    unhandled.append((lineno, f"expr: {expr[:160]}"))
    return e

def match_paren(s):
    depth = 0; i = 0
    while i < len(s):
        c = s[i]
        if c == '"':
            i += 1
            while i < len(s) and s[i] != '"':
                if s[i] == "\\": i += 1
                i += 1
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0: return i
        i += 1
    return -1

def pat_transform(pat):
    if pat == "_": return "_"
    if re.fullmatch(r'-?\d+', pat): return pat
    if pat.startswith('"'): return pat
    if pat.startswith("`"): return json.dumps(pat[1:])  # variant -> str tag
    unhandled.append((0, f"pat {pat!r}"))
    return pat

def sprintf_transform(fmt, argstr, lineno):
    body = fmt[1:-1]
    if "{" in body or "}" in body:
        unhandled.append((lineno, f"sprintf braces {fmt}"))
    verbs = re.findall(r'%[%ds]', fmt)
    if any(v not in ("%%", "%d", "%s") for v in verbs) or \
       re.search(r'%(?![%ds])', fmt):
        unhandled.append((lineno, f"sprintf fmt {fmt}"))
    fmt2 = fmt.replace("%%", "\x00").replace("%d", "{}") \
              .replace("%s", "{}").replace("\x00", "%%")
    if not verbs or verbs == ["%%"] or not argstr.strip():
        return f"e(buf, {fmt2});"
    return f"e(buf, &format!({fmt2}, {expr_transform(argstr, lineno)}));"

def e_stmt_transform(stmt, lineno):
    """One e/l/f statement (no trailing ;) -> rattle stmt or None."""
    stmt = stmt.strip()
    m = re.fullmatch(r'[el] ("(?:\\.|[^"\\])*")', stmt)
    if m:
        return f"e(buf, {m.group(1)});"
    m = re.fullmatch(r'e \(Printf\.sprintf ("(?:\\.|[^"\\])*") (.+)\)', stmt, re.S)
    if m:
        return sprintf_transform(m.group(1), m.group(2), lineno)
    m = re.fullmatch(r'[ef] \(?Printf\.sprintf ("(?:\\.|[^"\\])*")\)?', stmt)
    if m:
        return sprintf_transform(m.group(1), "", lineno)
    m = re.fullmatch(r'f ("(?:\\.|[^"\\])*")\s*(.*)', stmt, re.S)
    if m and not m.group(2):
        return sprintf_transform(m.group(1), "", lineno)
    if m:
        return sprintf_transform(m.group(1), m.group(2), lineno)
    m = re.fullmatch(r'e \((.+)\)', stmt, re.S)
    if m:
        inner = m.group(1)
        if inner.startswith("if "):
            # e (if cond then "a" else "b")
            mm = re.match(r'if (.+?) then ("(?:\\.|[^"\\])*") else ("(?:\\.|[^"\\])*")$', inner)
            if mm:
                return (f"e(buf, if {cond_transform(mm.group(1), lineno)} "
                        f"{{ {mm.group(2)} }} else {{ {mm.group(3)} }});")
        if "^" in inner:
            return f"e(buf, &{concat_transform(inner)});"
    m = re.fullmatch(r'emit_sigpipe_disposition (\d+)', stmt)
    if m:
        return f"emit_sigpipe_disposition(buf, {m.group(1)});"
    if stmt == "emit_dtls_server_asm e":
        return "emit_dtls_server_asm(buf);"
    return None

def split_stmts(text):
    out, cur, i = [], "", 0
    while i < len(text):
        c = text[i]
        if c == '"':
            j = i + 1
            while j < len(text):
                if text[j] == "\\": j += 2; continue
                if text[j] == '"': break
                j += 1
            cur += text[i:j + 1]; i = j + 1; continue
        if c == ";":
            out.append(cur); cur = ""; i += 1; continue
        cur += c; i += 1
    if cur.strip():
        out.append(cur)
    return out

def emit_e_stmts(text, lineno, out, indent):
    done = []
    for s in split_stmts(text):
        r = e_stmt_transform(s, lineno)
        if r is None:
            return False
        done.append(r)
    for r in done:
        out.append(f"{indent}{r}")
    return True

def transform_range(a, b, out):
    i = a
    while i <= b:
        raw_line = lines[i - 1]
        t = raw_line.strip()
        indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
        if not t:
            out.append(""); st("blank"); i += 1; continue
        if t.startswith("(*"):
            depth = 0; j = i
            while j <= b:
                s = lines[j - 1]
                depth += s.count("(*") - s.count("*)")
                text = s.strip().replace("(*", "").replace("*)", "").strip()
                out.append(f"{indent}// {text}".rstrip())
                st("comment")
                j += 1
                if depth <= 0:
                    break
            i = j; continue
        if t == "List.iter" or t.startswith("List.iter (fun "):
            i = transform_list_iter(i, b, out, indent)
            continue
        m = re.fullmatch(r'for (\w+) = (.+) to (.+) do', t)
        if m:
            for_stack.append(m.group(1))
            out.append(f"{indent}{{ let mut {m.group(1)}: i64 = {expr_transform(m.group(2), i)};")
            out.append(f"{indent}  while {m.group(1)} <= {expr_transform(m.group(3), i)} {{")
            st("code_transformed"); i += 1; continue
        if t == "done;":
            out.append(f"{indent}    {for_stack.pop()} += 1; }} }}")
            st("code_transformed"); i += 1; continue
        if t.startswith("(match ") or t.startswith("match "):
            i = transform_match(i, b, out, indent)
            continue
        if t.startswith("if ") or t.startswith("(if "):
            i = transform_if(i, b, out, indent)
            continue
        if t == "else begin":
            out.append(f"{indent}}} else {{")
            st("code_transformed"); i += 1; continue
        if t == "end else begin":
            out.append(f"{indent}}} else {{")
            st("code_transformed"); i += 1; continue
        if t in ("end;", "end", "end);"):
            out.append(f"{indent}}}")
            st("code_transformed"); i += 1; continue
        if t == "begin":
            out.append(f"{indent}{{")
            st("code_transformed"); i += 1; continue
        # e/l {|...|} template (possibly with suffix)
        if t.startswith("e {|") or t.startswith("l {|"):
            content, eend, suffix = raw_at(i)
            name = add_template(content, i, eend)
            out.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
            st("template_span_lines", eend - i + 1)
            if suffix in ("", ";"):
                pass
            elif suffix == "end;":
                out.append(f"{indent}}}")
            else:
                unhandled.append((i, f"raw suffix {suffix!r}"))
            i = eend + 1; continue
        # let x = match X with ... in (multi-line)
        m = re.fullmatch(r'let (\w+) =', t)
        if m and i < b and lines[i].strip().startswith("match "):
            i = transform_let_match(i, b, out, indent, m.group(1))
            continue
        # let x = expr in (concat / if-then-else / arith / consts)
        m = re.fullmatch(r'let (.+) in', t)
        if m:
            if emit_let(m.group(1), i, out, indent):
                st("code_transformed"); i += 1; continue
        if t in ("()", "();"):
            st("code_transformed"); i += 1; continue
        # e/l/f statements, possibly several on one line
        if emit_e_stmts(t, i, out, indent):
            st("code_transformed"); i += 1; continue
        unhandled.append((i, t[:200]))
        i += 1

def emit_let(body, lineno, out, indent):
    """let <body> in : single or and-chain bindings."""
    parts = split_top(body, " and ")
    rendered = []
    for p in parts:
        m = re.fullmatch(r'(\w+) = (.+)', p.strip(), re.S)
        if not m:
            return False
        name, expr = m.group(1), m.group(2).strip()
        if "^" in expr and split_top(expr, "^") != [expr]:
            rendered.append(f"{indent}let {name} = {concat_transform(expr)};")
        else:
            rendered.append(f"{indent}let {name}: i64 = {expr_transform(expr, lineno)};")
    out.extend(rendered)
    return True

def transform_let_match(i, b, out, indent, name):
    """let name = \\n match X with \\n | pat -> expr ... \\n in"""
    mline = lines[i].strip()  # match X with
    m = re.fullmatch(r'match (\w+) with', mline)
    if not m:
        unhandled.append((i, f"let-match header {mline}"))
        return i + 1
    arms = []
    j = i + 2
    while j <= b and lines[j - 1].strip() != "in":
        # one arm may span lines until next | or in
        arm_lines = [lines[j - 1].strip()]
        j += 1
        while j <= b and not lines[j - 1].strip().startswith("|") \
                and lines[j - 1].strip() != "in":
            arm_lines.append(lines[j - 1].strip())
            j += 1
        arm = " ".join(arm_lines)
        mm = re.match(r'\| (.+?) -> (.+)$', arm, re.S)
        if not mm:
            unhandled.append((i, f"let-match arm {arm[:160]}"))
        else:
            arms.append(f"{indent}    {pat_transform(mm.group(1).strip())} => "
                        f"{expr_transform(mm.group(2), i)},")
    out.append(f"{indent}let {name}: i64 = match {m.group(1)} {{")
    out.extend(arms)
    out.append(f"{indent}}};")
    st("code_transformed", j - i + 1)  # let line .. in line
    return j + 1

def transform_match(i, b, out, indent):
    """(match X with | pat -> body ... | _ -> ()) [;]"""
    first = lines[i - 1].strip()
    m = re.fullmatch(r'\(?match (\w+) with', first)
    if not m:
        unhandled.append((i, f"match header {first}"))
        return i + 1
    out.append(f"{indent}match {m.group(1)} {{")
    st("code_transformed")
    j = i + 1
    arm_open = False
    seen_wildcard = False
    need_wildcard = False  # variant pats -> &str tags need _ arm
    while j <= b:
        raw = lines[j - 1]
        t = raw.strip()
        ind = raw[:len(raw) - len(raw.lstrip())]
        if not t:
            out.append(""); st("blank"); j += 1; continue
        if t.startswith("(*"):
            # comment inside match: reuse range transform for 1..n lines
            k = j
            depth = 0
            while k <= b:
                depth += lines[k - 1].count("(*") - lines[k - 1].count("*)")
                k += 1
                if depth <= 0: break
            transform_range(j, k - 1, out)
            j = k; continue
        am = re.match(r'\| (.+?) ->(.*)$', t)
        if am and len(ind) <= len(indent) + 3:
            pat, rest = am.group(1).strip(), am.group(2).strip()
            if pat == "_": seen_wildcard = True
            if pat.startswith("`") or pat.startswith('"'):
                need_wildcard = True
            if arm_open:
                out.append(f"{indent}}}")
            if rest in ("())", "());"):
                out.append(f"{indent}{pat_transform(pat)} => {{}}")
                if need_wildcard and not seen_wildcard:
                    out.append(f"{indent}_ => {{}}")
                out.append(f"{indent}}}")
                st("code_transformed")
                return j + 1
            # strip trailing comment on arm line
            cm = re.search(r'\(\*(.*?)\*\)\s*$', rest)
            comment = ""
            if cm:
                comment = f" //{cm.group(1).rstrip()}"
                rest = rest[:cm.start()].strip()
            out.append(f"{indent}{pat_transform(pat)} => {{{comment}")
            arm_open = True
            st("code_transformed")
            if rest:
                # same-line arm body: e stmt or e {| template
                if rest.startswith("e {|"):
                    content, eend, suffix = raw_at(j)
                    name = add_template(content, j, eend)
                    out.append(f"{indent}    e(buf, {name}); // src {j}..{eend}")
                    st("template_span_lines", eend - j + 1)
                    if suffix not in ("", ";"):
                        unhandled.append((j, f"arm raw suffix {suffix!r}"))
                    j = eend + 1
                    continue
                if not emit_e_stmts(rest.rstrip(";"), j, out, indent + "    "):
                    unhandled.append((j, f"arm body {rest[:160]}"))
            j += 1
            continue
        # arm body line(s): transform one statement unit at a time.
        # A body line ending in `");`/`")` whose next line dedents
        # below arm indent closes the match (extra paren).
        nxt = j + 1
        # skip template span for lookahead
        if "{|" in raw and "exists_" not in raw:
            nxt = template_end(j) + 1
        next_ind = None
        k = nxt
        while k <= b and not lines[k - 1].strip():
            k += 1
        if k <= b:
            nl = lines[k - 1]
            next_ind = len(nl) - len(nl.lstrip())
        closes = False
        body_end = j
        if "{|" in raw and "exists_" not in raw:
            body_end = template_end(j)
            suffix = raw_at(j)[2]
            if suffix in (");", ")"):
                closes = True
        elif (t.endswith('");') or t.endswith('")')) and \
                next_ind is not None and next_ind < len(indent) + 1:
            closes = True
        if closes:
            # transform body unit with the match-closing paren removed
            saved = lines[body_end - 1]
            lines[body_end - 1] = re.sub(r'\)(;\s*)$', r'\1', saved) \
                if saved.rstrip().endswith(");") else \
                re.sub(r'\)\s*$', '', saved)
            transform_range(j, body_end, out)
            lines[body_end - 1] = saved
            if arm_open:
                out.append(f"{indent}}}")
            if need_wildcard and not seen_wildcard:
                out.append(f"{indent}_ => {{}}")
            out.append(f"{indent}}}")
            return body_end + 1
        # ordinary body unit: find its extent (template / List.iter /
        # if-begin block / single line) by transforming line-by-line
        # until next arm or dedent; simplest: transform single unit
        # via extent scan.
        unit_end = stmt_extent(j, b)
        transform_range(j, unit_end, out)
        j = unit_end + 1
    unhandled.append((i, "unterminated match"))
    return j

def stmt_extent(j, b):
    """End line of the statement unit starting at j (for match arms)."""
    t = lines[j - 1].strip()
    if "{|" in lines[j - 1] and "exists_" not in lines[j - 1] \
            and "tuple_raw" not in lines[j - 1]:
        return template_end(j)
    if t == "List.iter" or t.startswith("List.iter (fun "):
        return list_iter_extent(j, b)[1]
    if t.startswith("(match ") or t.startswith("match "):
        # scan arms
        k = j + 1
        while k <= b:
            tt = lines[k - 1].strip()
            if "{|" in lines[k - 1] and "exists_" not in lines[k - 1]:
                k = template_end(k) + 1; continue
            if re.match(r'\| .+? -> \(\)\);?$', tt):
                return k
            k += 1
        return b
    if t.startswith("if ") or t.startswith("(if "):
        # if .. then begin .. end[;] / then stmt [else stmt]
        k = j
        joined = t
        while "then begin" not in joined and k < b and \
                not re.search(r'\bthen\b', joined):
            k += 1; joined += " " + lines[k - 1].strip()
        if "then begin" in joined or joined.rstrip().endswith("then begin"):
            depth = 1; k += 1
            while k <= b:
                tt = lines[k - 1].strip()
                if "{|" in lines[k - 1] and "exists_" not in lines[k - 1]:
                    k = template_end(k) + 1; continue
                if tt.endswith("then begin") or tt == "begin" or \
                        tt == "else begin" or tt == "end else begin":
                    if tt != "end else begin" and tt != "else begin":
                        depth += 1
                elif tt in ("end;", "end", "end)"):
                    depth -= 1
                    if depth == 0:
                        return k
                k += 1
            return b
        # then stmt; possibly else on next line
        if k < b and lines[k].strip().startswith("else "):
            return k + 1
        return k
    if t.startswith("for "):
        k = j + 1
        while k <= b and lines[k - 1].strip() != "done;":
            k += 1
        return k
    return j

def transform_if(i, b, out, indent):
    first = lines[i - 1].strip()
    # (if COND then (stmts) else ());  multi-line parenthesized
    if first.startswith("(if ") and first.endswith("then"):
        cond = first[4:-4].strip()
        out.append(f"{indent}if {cond_transform(cond, i)} {{")
        st("code_transformed")
        j = i + 1
        # body lines until `else ())` / `else ());`
        body_end = j
        while body_end <= b and lines[body_end - 1].strip() \
                not in ("else ())", "else ());"):
            body_end += 1
        if body_end > b:
            unhandled.append((i, "unterminated (if then ("))
            return body_end
        saved_first, saved_last = lines[j - 1], lines[body_end - 2]
        if saved_first.strip().startswith("("):
            lines[j - 1] = saved_first.replace("(", "", 1)
        if saved_last.rstrip().endswith(")"):
            lines[body_end - 2] = saved_last.rstrip()[:-1] + ";"
        transform_range(j, body_end - 1, out)
        lines[j - 1], lines[body_end - 2] = saved_first, saved_last
        out.append(f"{indent}}}")
        st("code_transformed")
        return body_end + 1
        unhandled.append((i, "unterminated (if then ("))
        return j
    # (if COND then stmt);  / (if COND then begin .. end);
    if first.startswith("(if "):
        if first.endswith("then begin"):
            first = first[1:].strip()  # closing `end);` in range loop
        elif first.endswith(");") and match_paren(first) == len(first) - 2:
            first = first[1:-2].strip()
            # fall through to plain-if handling below
        else:
            unhandled.append((i, f"(if shape: {first[:180]}"))
            return i + 1
    m = re.fullmatch(r'if (.+) then begin', first)
    if m:
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        st("code_transformed")
        return i + 1
    # one-line: if COND then begin e ".."; .. end;
    m = re.match(r'if (.+) then begin (.+) end;$', first)
    if m and "{|" not in first:
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        if not emit_e_stmts(m.group(2), i, out, indent + "    "):
            unhandled.append((i, f"one-line if body {m.group(2)[:120]}"))
        out.append(f"{indent}}}")
        st("code_transformed")
        return i + 1
    # if COND then begin e {|...|} [end;]
    m = re.match(r'if (.+) then begin e \{\|', first)
    if m:
        content, eend, suffix = raw_at(i)
        name = add_template(content, i, eend)
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        out.append(f"{indent}    e(buf, {name}); // src {i}..{eend}")
        st("template_span_lines", eend - i + 1)
        if suffix == "end;":
            out.append(f"{indent}}}")
        elif suffix in ("", ";"):
            pass
        else:
            unhandled.append((i, f"if-raw suffix {suffix!r}"))
        return eend + 1
    # if COND then STMT;  (single line, optional else same/next line)
    m = re.match(r'if (.+?) then (e .+|emit_\w+ \w+)$', first)
    if m and "begin" not in first:
        cond, rest = m.group(1), m.group(2)
        # else on same line: e ".." else e "..";
        em = re.match(r'(e "(?:\\.|[^"\\])*") else (e .+);$', rest)
        if em:
            r1 = e_stmt_transform(em.group(1), i)
            r2 = e_stmt_transform(em.group(2).rstrip(";"), i)
            out.append(f"{indent}if {cond_transform(cond, i)} {{ {r1} }} else {{ {r2} }}")
            st("code_transformed")
            return i + 1
        if i < b and lines[i].strip().startswith("else "):
            r1 = e_stmt_transform(rest.rstrip(";"), i)
            else_stmt = lines[i].strip()[5:].rstrip(";")
            r2 = e_stmt_transform(else_stmt, i + 1)
            if r1 and r2:
                out.append(f"{indent}if {cond_transform(cond, i)} {{ {r1} }} else {{ {r2} }}")
                st("code_transformed", 2)
                return i + 2
        r = e_stmt_transform(rest.rstrip(";"), i)
        if r:
            out.append(f"{indent}if {cond_transform(cond, i)} {{ {r} }}")
            st("code_transformed")
            return i + 1
        unhandled.append((i, f"if-then stmt {first[:180]}"))
        return i + 1
    # general: collect condition until `then begin` or `then <stmt>`
    j = i; parts = []
    while True:
        parts.append(lines[j - 1].strip())
        joined = "\n".join(parts)
        if re.search(r'\bthen begin\s*$', joined):
            break
        if re.search(r'\bthen emit_dtls_server_asm e\s*$', joined):
            break
        j += 1
        if j > b:
            unhandled.append((i, "unterminated if")); break
    joined = "\n".join(parts)
    m = re.match(r'if (.*)\s+then begin\s*$', joined, re.S)
    if m:
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        st("condition_lines", j - i + 1)
        return j + 1
    m = re.match(r'if (.*)\s+then emit_dtls_server_asm e\s*$', joined, re.S)
    if m:
        # leave brace open: following `else begin` emits `} else {`
        assert lines[j].strip() == "else begin", lines[j]
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{ emit_dtls_server_asm(buf);")
        st("condition_lines", j - i + 1)
        return j + 1
    unhandled.append((i, f"if shape: {joined[:200]}"))
    return j + 1

def list_iter_extent(i, b):
    """Return (body_a, table_end, pat, header_lines, table_start)."""
    first = lines[i - 1].strip()
    if first.startswith("List.iter (fun "):
        # one-line header+body: List.iter (fun off -> e (...))
        m = re.fullmatch(r'List\.iter \(fun (\w+) -> (.+)\)', first)
        return ("oneline", i, m.group(1), m.group(2)) if m else None
    header = lines[i].strip()
    m = re.fullmatch(r'\(fun (.+) ->', header)
    if not m:
        return None
    pat = m.group(1).strip()
    body_a = i + 2
    # find matching end) / closing `)` of fun: scan with nesting
    depth = 1; j = body_a
    while j <= b:
        raw = lines[j - 1]; t = raw.strip()
        if "{|" in raw and "exists_" not in raw and "tuple_raw" not in raw:
            j = template_end(j) + 1; continue
        if t == "List.iter" or t.startswith("List.iter (fun "):
            # nested iter: skip its whole extent
            ext = list_iter_extent(j, b)
            if ext:
                j = ext[1] + 1; continue
        if t == "end)":
            return (body_a, j, pat, None)
        if t.endswith(")"):
            # off-iter body last stmt: e (...))  -- only when body
            # is not an if-begin (checked: first body line)
            if not lines[body_a - 1].strip().startswith("if "):
                return (body_a, j, pat, None)
        j += 1
    return None

def parse_table(tstart, b):
    """Parse List.iter table starting at tstart; return (rows, tend).
    Row = list of (kind, value): kind in str/int/bool/var."""
    if "(tuple_raw_" in lines[tstart - 1]:
        # suffix letters give field kinds (src 6922..6958):
        # s=str, i=int, except siis field3 is bool (b="1")
        m = re.search(r'\(tuple_raw_([si]+)', lines[tstart - 1])
        kinds = m.group(1)
        content, tend, suffix = raw_at(tstart)
        rows = []
        for row in content.split("\n"):
            f = row.split()
            if f:
                r = []
                for idx, (kind, v) in enumerate(zip(kinds, f)):
                    if kinds == "siis" and idx == 2:
                        r.append(("bool", v == "1"))
                    elif kind == "s":
                        r.append(("str", v))
                    else:
                        r.append(("int", int(v)))
                rows.append(r)
        return rows, tend
    tend = tstart
    while not lines[tend - 1].strip().endswith("];"):
        tend += 1
    text = "\n".join(lines[tstart - 1:tend])
    # strip outer [ ];
    inner = text.strip()
    assert inner.startswith("["), inner[:80]
    inner = inner[1:]
    assert inner.rstrip().endswith("];")
    inner = inner.rstrip()[:-2]
    rows = []
    for item in split_top(inner, ";"):
        item = item.strip()
        if not item:
            continue
        if item.startswith("(") and match_paren(item) == len(item) - 1:
            fields = [f.strip() for f in split_top(item[1:-1], ",")]
        else:
            fields = [item]
        row = []
        for f in fields:
            if f.startswith('"'):
                row.append(("str", json.loads(f)))
            elif f in ("true", "false"):
                row.append(("bool", f == "true"))
            elif f.startswith("`"):
                row.append(("var", f[1:]))
            elif re.fullmatch(r'-?\d+', f):
                row.append(("int", int(f)))
            else:
                unhandled.append((tstart, f"table field {f!r}"))
                row.append(("str", f))
        rows.append(row)
    return rows, tend

def transform_list_iter(i, b, out, indent):
    iter_counter[0] += 1
    k = iter_counter[0]
    ext = list_iter_extent(i, b)
    if not ext:
        unhandled.append((i, "list_iter extent"))
        return i + 1
    if ext[0] == "oneline":
        _, _, pat, body_stmt = ext
        body_a = body_b = i
        tstart = i + 1
        oneline_body = body_stmt
    else:
        body_a, body_b, pat, _ = ext
        tstart = body_b + 1
        oneline_body = None
    rows, tend = parse_table(tstart, b)
    arity = len(rows[0]) if rows else 0
    if any(len(r) != arity for r in rows):
        unhandled.append((i, "list_iter table arity mismatch"))
    kinds = [rows[0][c][0] for c in range(arity)] if rows else []
    ty_of = {"str": "&str", "int": "i64", "bool": "bool", "var": "&str"}
    def lit(kind, v):
        if kind == "str" or kind == "var": return json.dumps(v)
        if kind == "bool": return "true" if v else "false"
        return str(v)
    if arity == 1:
        ty = ty_of[kinds[0]]
        items = ", ".join(lit(*r[0]) for r in rows)
    else:
        ty = "(" + ", ".join(ty_of[x] for x in kinds) + ")"
        items = ", ".join("(" + ", ".join(lit(*f) for f in r) + ")" for r in rows)
    out.append(f"{indent}{{ // List.iter src {i}..{tend}")
    out.append(f"{indent}    let items_{k}: &[{ty}] = &[{items}];")
    out.append(f"{indent}    let mut idx_{k}: usize = 0;")
    out.append(f"{indent}    while idx_{k} < items_{k}.len() {{")
    out.append(f"{indent}        let {pat} = items_{k}[idx_{k}];")
    if oneline_body is not None:
        if not emit_e_stmts(oneline_body, i, out, indent + "        "):
            unhandled.append((i, f"oneline iter body {oneline_body[:120]}"))
        st("generator_lines", 1 + (tend - tstart + 1))
    else:
        # body: if-begin form ends with `end)` (close brace needed)
        # or plain stmts ending with extra `)` on last line.
        if lines[body_b - 1].strip() == "end)":
            transform_range(body_a, body_b - 1, out)
            out.append(f"{indent}        }}")  # close if-begin
            st("generator_lines", (body_a - i) + 1 + (tend - tstart + 1))
        else:
            saved = lines[body_b - 1]
            lines[body_b - 1] = re.sub(r'\)\s*$', ';', saved) \
                if not saved.rstrip().endswith(";") else saved
            # e (...)) -> e (...);  (strip one closing paren)
            if saved.rstrip().endswith("))"):
                lines[body_b - 1] = saved.rstrip()[:-1] + ";"
            transform_range(body_a, body_b, out)
            lines[body_b - 1] = saved
            st("generator_lines", (body_a - i) + (tend - tstart + 1))
    out.append(f"{indent}        idx_{k} += 1;")
    out.append(f"{indent}    }}")
    out.append(f"{indent}}}")
    return tend + 1

out = []
transform_range(START, END, out)

if unhandled:
    print("UNHANDLED (manual queue):")
    for n, s in unhandled:
        print(f"  {n}: {s}")
    sys.exit(1)

for label, a, bb, s in (("batch5", START, END, stats),):
    total = bb - a + 1
    accounted = sum(s.values())
    print(f"{label} range {a}..{bb} lines={total} accounted={accounted} stats={s}")
    assert accounted == total, (label, accounted, total)
print(f"templates={len(templates)} template_bytes="
      f"{sum(t['bytes'] for t in templates)} list_iters={iter_counter[0]}")

batch = []
batch.append("    // ---- batch5 templates (verbatim, sha in src/manifest.json) ----")
batch.extend(const_decls)
batch.append(f"    // ---- emit_builtins batch5 body src {START}..{END} ----")
batch.append("    pub fn emit_batch5(buf: &mut String, env: &Env) {")
batch.extend(out)
batch.append("    }")
batch_text = "\n".join(batch) + "\n"
(B / "src/batch5.rt").write_text(batch_text, encoding="utf-8")

probe, calls_main = [], []
for idx, path in enumerate(sorted((B / "scenarios").glob("*.txt"))):
    name = path.stem
    link = mode = "static"; xmm = "0"; sigs = []; calls = []
    for line in path.read_text().splitlines():
        p = line.split()
        if not p or p[0] == "#":
            continue
        if p[0] == "link": link = p[1]
        elif p[0] == "mode": mode = p[1]
        elif p[0] == "env": xmm = p[2]
        elif p[0] == "sig": sigs.append(p[1:])
        elif p[0] == "call": calls.append(p[1])
    runtime = mode == "runtime"
    sig_lits = ", ".join(
        'builtins::Sig { name: "%s", has_body: %s, nparams: %s, void: %s, '
        'fallible: %s }' % (s[0], "false" if s[1] in ("extern", "export_decl")
                            else "true", s[2],
                            "true" if s[3] == "void" else "false",
                            "true" if s[4] == "1" else "false")
        for s in sigs)
    probe.append(f"static SIGS_{idx}: &[builtins::Sig] = &[{sig_lits}];")
    probe.append(f"static CALLED_{idx}: &[&str] = "
                 f"&[{', '.join(chr(34) + c + chr(34) for c in calls)}];")
    calls_main.append(
        f'    {{ let env = builtins::make_env(SIGS_{idx}, CALLED_{idx}, '
        f'{"true" if link == "dynamic" else "false"}, '
        f'{"true" if runtime else "false"}, '
        f'{"true" if xmm == "1" else "false"}); '
        f'let mut buf = String::from(""); '
        f'builtins::emit_batch5(&mut buf, &env); '
        f'println!(\"@@SCENARIO {name} {{}}\", buf.len()); '
        f'print!(\"{{}}\", buf); println!(\"\\n@@END {name}\"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@BATCH5@@" in prelude
app = prelude.replace(
    "    //@@BATCH5@@ (tools/transform.py inserts templates + emit_batch5 here)",
    batch_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + \
       "\n\nfn main() -> u8 {\n" + "\n".join(calls_main) + "\n    42\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:{START}..{END}",
            "coordination": "batch1 9641..15467; batch2 15468..36154; "
                            "batch3 36155..56198; batch4 (parallel) "
                            "56199..73965|79496; batch5 starts 79497, "
                            "no overlap either way; if batch4 ends "
                            "73965, toml gate 73966..79496 is a gap",
            "remaining_after": f"emit_asm.ml:{END+1}..145492 "
                               f"({145492-END} lines)",
            "stats": stats,
            "list_iters": iter_counter[0],
            "templates": templates}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch5.rt lines={batch_text.count(chr(10))} "
      f"app.rt lines={app.count(chr(10))} scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

#!/usr/bin/env python3
"""Line transformer: emit_builtins batch 4 -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml emit_builtins
9641..145492. Batch1 9641..15467, batch2 15468..36154,
batch3 36155..56198. Batch4 (this thread, round5 1/8) =
56199..79496 (23,298 lines): +20k lands inside the sa_toml gate
(73966..79496, one exists_undef + one 5,520-line template), so the
batch extends to that gate's end, the first statement boundary
at/after +20k. Remaining after batch4: 79497..145492 (65,996).

Extends the round3 batch1 transformer patterns:
  P1 e {|..|} -> e(buf, T3_nnnn); verbatim const, sha manifest
     (also `if COND then begin e {|..|}` and raw suffix `end;`)
  P2 e ".."; (also several e ".."; on one line, one-line if-blocks)
  P3 e (Printf.sprintf "fmt" arg) -> format! (args: ident, &lp,
     (16 + a1), concat paren, if-then-else int)
  P4 if COND then begin / end; / else -> { } else {
     COND: declared/defined/called "X"|nm, exists_declared/undef
     raw lists, exists_names (fun n -> (declared n || called n) &&
     not (defined n)) raw, List.exists (fun n -> declared n &&
     not (defined n)) [..], !gate_x -> env.gate_x (OCaml deref!),
     thr_mode/dynamic -> env.*, not -> !
  P5 e (concat ^ chain) -> e(buf, &format!(..)); let lp = concat
  P6 List.iter (fun PAT -> if declared nm .. body end) TABLE;
     TABLE = [ "nm"; .. ] | [ ("nm", i); .. ] |
     (tuple_raw_si|siii {|nm i..|}) -> static table + while loop
  P7 (match kind with | N -> .. | _ -> ()) -> match kind { N => {} }
  P8 comments (* *) -> // lines
  Manual pattern: emit_ascii def 48097..48112 (prelude fn, counted);
     its calls let _lN = emit_ascii "lab" "s" in are pattern P9.
Unhandled lines abort (manual queue must be empty). Every source
line in the interval is accounted in stats.

Outputs: src/batch4.rt, src/app.rt (prelude+batch4+scenario probe),
src/manifest.json (template sha + stats).
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 56199, 79496

templates, const_decls = [], []
stats = {"template_span_lines": 0, "code_transformed": 0, "comment": 0,
         "blank": 0, "manual_pattern": 0, "condition_lines": 0,
         "generator_lines": 0}
unhandled = []
iter_counter = [0]

def sha(s): return hashlib.sha256(s.encode()).hexdigest()

def raw_at(start_line):
    """Content + end line + suffix of {|...|} whose {| is on start_line
    (first {| on that line)."""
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

def add_template(content, a, b):
    name = f"T4_{len(templates)+1:04d}"
    templates.append({"name": name, "src": f"emit_asm.ml:{a}..{b}",
                      "span_lines": b - a + 1,
                      "bytes": len(content.encode()),
                      "sha256": sha(content)})
    # pick a raw-string delimiter the content cannot close
    hashes = "#"
    while f'"{hashes}' in content:
        hashes += "#"
        if len(hashes) > 8:
            raise AssertionError(f"template delimiter {a}")
    const_decls.append(f'    pub const {name}: &str = r{hashes}"{content}"{hashes};')
    return name

def cond_transform(cond, lineno):
    # exists_names with the fs predicate (src 44178)
    cond = re.sub(
        r'exists_names\s*\(fun n -> \(declared n \|\| called n\) && not \(defined n\)\)\s*\{\|(.*?)\|\}',
        lambda m: f'exists_declared_or_called_undef(env, {json.dumps(m.group(1))})',
        cond, flags=re.S)
    cond = re.sub(r'\b(exists_declared|exists_undef)\s*\{\|(.*?)\|\}',
                  lambda m: f'{m.group(1)}(env, {json.dumps(m.group(2))})',
                  cond, flags=re.S)
    # List.exists (fun n -> declared n && not (defined n)) [ "a"; .. ]
    def list_exists_repl(m):
        names = re.findall(r'"([^"]*)"', m.group(1))
        return "(" + " || ".join(
            f'(declared(env, "{n}") && !defined(env, "{n}"))'
            for n in names) + ")"
    cond = re.sub(
        r'List\.exists\s*\(fun n -> declared n && not \(defined n\)\)\s*\[(.*?)\]',
        list_exists_repl, cond, flags=re.S)
    cond = re.sub(r'\(\*.*?\*\)', '', cond, flags=re.S)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'\b(declared|defined|called)\s+(nm|n|name)\b',
                  r'\1(env, \2)', cond)
    cond = re.sub(r'!(gate_[a-z_0-9]+)', r'env.\1', cond)  # OCaml deref
    cond = cond.replace("mode = Runtime", "env.runtime_mode")
    cond = cond.replace("Sa_regalloc.xmm15_zero", "env.xmm15_zero")
    cond = re.sub(r'\bhas_main\b', 'env.has_main', cond)
    cond = re.sub(r'\bthr_mode\b', 'env.thr_mode', cond)
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "',
                r'defined "', r'\bfun\b', r'List\.', r'!gate_'):
        if re.search(bad, cond):
            unhandled.append((lineno, f"cond leftover {bad!r}: {cond[:200]}"))
    return cond

def concat_transform(expr):
    """OCaml string concat chain of literals/idents -> format! call
    (without leading &). expr without outer parens."""
    parts = [p.strip() for p in expr.split("^")]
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

def arg_transform(arg, lineno):
    arg = arg.strip()
    if arg == "lp":
        return "&lp"
    if re.fullmatch(r'_?\w+', arg):
        return arg
    m = re.fullmatch(r'\(\s*(\d+)\s*\+\s*(\w+)\s*\)', arg)
    if m:
        return f"({m.group(1)} + {m.group(2)})"
    if arg.startswith('(') and arg.endswith(')') and '^' in arg:
        return concat_transform(arg[1:-1])
    m = re.fullmatch(r'\(if (.+) then (\d+) else (\d+)\)', arg)
    if m:
        cond = re.sub(r'\bnm = ', 'nm == ', m.group(1))
        return f"(if {cond} {{ {m.group(2)} }} else {{ {m.group(3)} }})"
    unhandled.append((lineno, f"sprintf arg: {arg}"))
    return arg

def e_stmt_transform(stmt, lineno):
    """One e-statement (no trailing ;) -> rattle statement or None."""
    stmt = stmt.strip()
    m = re.fullmatch(r'e ("(?:\\.|[^"\\])*")', stmt)
    if m:
        return f"e(buf, {m.group(1)});"
    m = re.fullmatch(r'e \(Printf\.sprintf ("(?:\\.|[^"\\])*") (.+)\)', stmt)
    if m:
        fmt, arg = m.group(1), m.group(2)
        body = fmt[1:-1]
        if "{" in body or "}" in body:
            unhandled.append((lineno, f"sprintf braces {fmt}"))
        verbs = re.findall(r'%[%ds]', fmt)
        if any(v not in ("%%", "%d", "%s") for v in verbs) or \
           re.search(r'%(?![%ds])', fmt):
            unhandled.append((lineno, f"sprintf fmt {fmt}"))
        fmt2 = fmt.replace("%%", "\x00").replace("%d", "{}") \
                  .replace("%s", "{}").replace("\x00", "%%")
        return f"e(buf, &format!({fmt2}, {arg_transform(arg, lineno)}));"
    m = re.fullmatch(r'e \((.+)\)', stmt)
    if m and "^" in m.group(1):
        return f"e(buf, &{concat_transform(m.group(1))});"
    return None

def split_stmts(text):
    """Split on ; outside string literals."""
    out, cur, i = [], "", 0
    while i < len(text):
        c = text[i]
        if c == '"':
            j = i + 1
            while j < len(text):
                if text[j] == "\\":
                    j += 2; continue
                if text[j] == '"':
                    break
                j += 1
            cur += text[i:j + 1]; i = j + 1; continue
        if c == ";":
            out.append(cur); cur = ""; i += 1; continue
        cur += c; i += 1
    if cur.strip():
        out.append(cur)
    return out

def transform_range(a, b, out):
    """Transform source lines a..b, appending rattle lines to out."""
    i = a
    match_open = False  # inside (match kind with ..), arm brace open
    while i <= b:
        raw_line = lines[i - 1]
        t = raw_line.strip()
        indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
        if not t:
            out.append(""); stats["blank"] += 1; i += 1; continue
        # emit_ascii definition: manual pattern in prelude
        if i == 48097:
            out.append(f"{indent}// emit_ascii def 48097..48112: prelude manual pattern")
            stats["manual_pattern"] += 48112 - 48097 + 1
            i = 48113; continue
        m = re.fullmatch(r'let (_l\d+) = emit_ascii ("(?:\\.|[^"\\])*") ("(?:\\.|[^"\\])*") in', t)
        if m:
            out.append(f"{indent}let {m.group(1)} = emit_ascii(buf, {m.group(2)}, {m.group(3)});")
            stats["code_transformed"] += 1; i += 1; continue
        if t.startswith("(*"):
            depth = 0; j = i
            while j <= b:
                s = lines[j - 1]
                depth += s.count("(*") - s.count("*)")
                text = s.strip().replace("(*", "").replace("*)", "").strip()
                out.append(f"{indent}// {text}".rstrip())
                stats["comment"] += 1
                j += 1
                if depth <= 0:
                    break
            i = j; continue
        # List.iter generator
        if t == "List.iter":
            i = transform_list_iter(i, b, out, indent)
            continue
        # match kind arms
        if t == "(match kind with":
            out.append(f"{indent}match kind {{")
            match_open = False
            stats["code_transformed"] += 1; i += 1; continue
        m = re.match(r'\| (\d+) ->', t)
        if m:
            if match_open:
                out.append(f"{indent}}}")
            comment = ""
            cm = re.search(r'\(\*(.*?)\*\)', t)
            if cm:
                comment = f" //{cm.group(1).rstrip()}"
            out.append(f"{indent}{m.group(1)} => {{{comment}")
            match_open = True
            stats["code_transformed"] += 1; i += 1; continue
        if t == "| _ -> ())":
            if match_open:
                out.append(f"{indent}}}")
            out.append(f"{indent}_ => {{}}")
            out.append(f"{indent}}}")
            match_open = False
            stats["code_transformed"] += 1; i += 1; continue
        # if statements
        if t.startswith("if "):
            i = transform_if(i, b, out, indent)
            continue
        if t == "end else begin":
            out.append(f"{indent}}} else {{")
            stats["code_transformed"] += 1; i += 1; continue
        if t in ("end;", "end"):
            out.append(f"{indent}}}")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "begin":
            out.append(f"{indent}{{")
            stats["code_transformed"] += 1; i += 1; continue
        # e {|...|} template (possibly with suffix end;)
        if t.startswith("e {|"):
            content, eend, suffix = raw_at(i)
            name = add_template(content, i, eend)
            out.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
            stats["template_span_lines"] += eend - i + 1
            if suffix in ("", ";"):
                pass
            elif suffix == "end;":
                out.append(f"{indent}}}")
                stats["code_transformed"] += 0  # suffix shares the raw-end line
            else:
                unhandled.append((i, f"raw suffix {suffix!r}"))
            i = eend + 1; continue
        # let lp = concat in
        m = re.fullmatch(r'let (\w+) = (.+) in', t)
        if m and "^" in m.group(2):
            out.append(f"{indent}let {m.group(1)} = {concat_transform(m.group(2))};")
            stats["code_transformed"] += 1; i += 1; continue
        # e statements, possibly several on one line
        stmts = split_stmts(t)
        done = []
        for s in stmts:
            r = e_stmt_transform(s, i)
            if r is None:
                done = None; break
            done.append(r)
        if done:
            for r in done:
                out.append(f"{indent}{r}")
            stats["code_transformed"] += 1; i += 1; continue
        unhandled.append((i, t[:200]))
        i += 1

def transform_if(i, b, out, indent):
    """Handle an if starting at line i; return next line index."""
    first = lines[i - 1].strip()
    # one-line: if COND then begin e ".."; .. end;
    m = re.match(r'if (.+) then begin (.+) end;$', first)
    if m and "{|" not in first:
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        for s in split_stmts(m.group(2)):
            r = e_stmt_transform(s, i)
            if r is None:
                unhandled.append((i, f"one-line stmt {s[:120]}"))
            else:
                out.append(f"{indent}    {r}")
        out.append(f"{indent}}}")
        stats["code_transformed"] += 1
        return i + 1
    # if COND then begin e {|...|} [end;]
    m = re.match(r'if (.+) then begin e \{\|', first)
    if m:
        content, eend, suffix = raw_at(i)
        name = add_template(content, i, eend)
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        out.append(f"{indent}    e(buf, {name}); // src {i}..{eend}")
        stats["template_span_lines"] += eend - i + 1
        stats["condition_lines"] += 0  # cond shares template first line
        if suffix == "end;":
            out.append(f"{indent}}}")
        elif suffix in ("", ";"):
            pass  # block continues; matching end; handled later
        else:
            unhandled.append((i, f"if-raw suffix {suffix!r}"))
        return eend + 1
    # if COND then e ".." / else e "..";
    m = re.match(r'if (.+) then (e ".+")$', first)
    if m and i < b and lines[i].strip().startswith("else "):
        r1 = e_stmt_transform(m.group(2), i)
        else_stmt = lines[i].strip()[5:].rstrip(";")
        r2 = e_stmt_transform(else_stmt, i + 1)
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{ {r1} }} "
                   f"else {{ {r2} }}")
        stats["code_transformed"] += 2
        return i + 2
    # if COND then e {|...|}; (no begin; hmac/bytes-grow sub-gates)
    m = re.match(r'if (.+) then e \{\|', first)
    if m:
        content, eend, suffix = raw_at(i)
        name = add_template(content, i, eend)
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        out.append(f"{indent}    e(buf, {name}); // src {i}..{eend}")
        out.append(f"{indent}}}")
        stats["template_span_lines"] += eend - i + 1
        if suffix not in ("", ";"):
            unhandled.append((i, f"if-then-e-raw suffix {suffix!r}"))
        return eend + 1
    # general: collect condition until `then begin`
    j = i; parts = []
    while True:
        parts.append(lines[j - 1].strip())
        joined = "\n".join(parts)
        if re.search(r'\bthen begin\s*$', joined):
            break
        j += 1
        if j > b:
            unhandled.append((i, "unterminated if")); break
    joined = "\n".join(parts)
    m = re.match(r'if (.*)\s+then begin\s*$', joined, re.S)
    if not m:
        unhandled.append((i, f"if shape: {joined[:200]}"))
        return j + 1
    out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
    stats["condition_lines"] += j - i + 1
    return j + 1

def transform_list_iter(i, b, out, indent):
    """List.iter (fun PAT -> BODY end) TABLE; starting at line i."""
    iter_counter[0] += 1
    k = iter_counter[0]
    header = lines[i].strip()  # (fun PAT ->
    m = re.fullmatch(r'\(fun (.+) ->', header)
    if not m:
        unhandled.append((i, f"list_iter header {header}"))
        return i + 1
    pat = m.group(1).strip()
    # body: lines i+2 .. end) line (exclusive); body is if..then begin..
    j = i + 2
    while j <= b and lines[j - 1].strip() != "end)":
        j += 1
    if j > b:
        unhandled.append((i, "list_iter end) not found"))
        return i + 1
    body_a, body_b = i + 2, j - 1
    # table: lines j+1 .. until ]; or |});
    tstart = j + 1
    if "(tuple_raw_" in lines[tstart - 1]:
        content, tend, suffix = raw_at(tstart)
        rows = []
        for row in content.split("\n"):
            fields = row.split()
            if fields:
                rows.append((fields[0], [int(x) for x in fields[1:]]))
        table_end = tend
        if suffix != ");":
            unhandled.append((tstart, f"tuple_raw suffix {suffix!r}"))
    else:
        tend = tstart
        while not lines[tend - 1].strip().endswith("];"):
            tend += 1
        text = "\n".join(lines[tstart - 1:tend])
        rows = []
        # tuples ("nm", i|true|false, ..) or plain "nm"
        for tm in re.finditer(
                r'\(\s*"([^"]*)"((?:\s*,\s*(?:-?\d+|true|false))+)\s*\)',
                text):
            fields = [x.strip() for x in tm.group(2).split(',') if x.strip()]
            rows.append((tm.group(1),
                         [x if x in ("true", "false") else int(x)
                          for x in fields]))
        if not rows:
            rows = [(n, []) for n in re.findall(r'"([^"]*)"', text)]
        table_end = tend
    arity = len(rows[0][1]) if rows else 0
    if any(len(r[1]) != arity for r in rows):
        unhandled.append((i, "list_iter table arity mismatch"))
    def field_ty(v):
        return "bool" if isinstance(v, str) else "i64"
    if rows and any(field_ty(r[1][k]) != field_ty(rows[0][1][k])
                    for r in rows for k in range(arity)):
        unhandled.append((i, "list_iter table field type mismatch"))
    ty = "&str" if arity == 0 else "(&str" + "".join(
        ", " + field_ty(rows[0][1][k]) for k in range(arity)) + ")"
    def row_lit(r):
        if arity == 0:
            return json.dumps(r[0])
        return "(" + json.dumps(r[0]) + "".join(f", {v}" for v in r[1]) + ")"
    items = ", ".join(row_lit(r) for r in rows)
    out.append(f"{indent}{{ // List.iter src {i}..{table_end}")
    out.append(f"{indent}    let items_{k}: &[{ty}] = &[{items}];")
    out.append(f"{indent}    let mut idx_{k}: usize = 0;")
    out.append(f"{indent}    while idx_{k} < items_{k}.len() {{")
    out.append(f"{indent}        let {pat} = items_{k}[idx_{k}];")
    body_out = []
    transform_range(body_a, body_b, body_out)
    out.extend(body_out)
    out.append(f"{indent}        }}")  # close if declared..then begin
    out.append(f"{indent}        idx_{k} += 1;")
    out.append(f"{indent}    }}")
    out.append(f"{indent}}}")
    # accounting: header lines + end) + table lines are generator;
    # body lines accounted by recursive transform_range.
    stats["generator_lines"] += (body_a - i) + 1 + (table_end - tstart + 1)
    return table_end + 1

out = []
transform_range(START, END, out)

if unhandled:
    print("UNHANDLED (manual queue):")
    for n, s in unhandled:
        print(f"  {n}: {s}")
    sys.exit(1)

total = END - START + 1
accounted = sum(stats.values())
print(f"range {START}..{END} lines={total} accounted={accounted} stats={stats}")
assert accounted == total, (accounted, total)
print(f"templates={len(templates)} template_bytes="
      f"{sum(t['bytes'] for t in templates)} list_iters={iter_counter[0]}")

batch = []
batch.append("    // ---- batch4 templates (verbatim, sha in src/manifest.json) ----")
batch.extend(const_decls)
batch.append(f"    // ---- emit_builtins batch4 body src {START}..{END} ----")
batch.append("    pub fn emit_batch4(buf: &mut String, env: &Env) {")
batch.extend(out)
batch.append("    }")
batch_text = "\n".join(batch) + "\n"
(B / "src/batch4.rt").write_text(batch_text, encoding="utf-8")

# ---- probe main from scenarios ----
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
        f'builtins::emit_batch4(&mut buf, &env); '
        f'println!("@@SCENARIO {name} {{}}", buf.len()); '
        f'print!("{{}}", buf); println!("\\n@@END {name}"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@BATCH4@@" in prelude
app = prelude.replace(
    "    //@@BATCH4@@ (tools/transform.py inserts templates + emit_batch4 here)",
    batch_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + \
       "\n\nfn main() -> u8 {\n" + "\n".join(calls_main) + "\n    42\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:{START}..{END}",
            "coordination": "batch1 9641..15467; batch2 15468..36154; "
                            "batch3 36155..56198; batch4 starts 56199, "
                            "extends past +20k to sa_toml gate end 79496",
            "remaining_after": f"emit_asm.ml:{END+1}..145492 "
                               f"({145492-END} lines)",
            "stats": stats, "list_iters": iter_counter[0],
            "templates": templates}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch4.rt lines={batch_text.count(chr(10))} "
      f"app.rt lines={app.count(chr(10))} scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

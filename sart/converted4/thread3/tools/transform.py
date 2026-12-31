#!/usr/bin/env python3
"""Line transformer: emit_builtins batches 1+2 -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml emit_builtins 9641..145492.
Batch 1 = 9842..15467 (round3 thread4, patterns P1-P7 + manual
prologue in src/prelude.rt). Batch 2 = 15468..36154 (20,687 lines,
json_writer gate .. ws_client gate close; the ~20k chunk extended to
the next statement boundary). Cumulative translated body
9842..36154; remaining 36155..145492.

Batch-2 pattern extensions over round3:
  Q1 prefix gates: `!gate_X` (OCaml ref deref) -> env.gate_X;
     gate computation added to prelude make_env (any-gates +
     undef-gates, src 9667..9795 boolean-identical).
  Q2 cond: mode <> Runtime -> !env.runtime_mode;
     declared/defined/called <ident> -> f(env, ident);
     exists_undef unix_names (let-bound raw list) -> env form.
  Q3 if-then single stmt: `then e ".."` / `then` + stmt line /
     `then e {|..|};` template stmt, each with optional
     `else e "..";` / `else` + stmt / `else begin e..; e.. end;`.
  Q4 one-line `if COND then begin e ".."; ... end;`.
  Q5 e (a ^ nm ^ b) string concat -> format! with {} holes.
  Q6 local helper defs hoisted to module fns (buf/env explicit):
     errno_write(reg), simple(name,num,sign_extend),
     install(name,mode), thr_stub(name,retval); call sites rewired.
  Q7 List.iter (fun v -> body) [list]; -> while loop over slice
     (ioctl req ints, npm nm strings); body transformed recursively.
  Q8 let unix_names = {|..|} in -> let unix_names = "..";
Unhandled lines abort the transform (manual queue must be empty).

Outputs: src/batch12.rt (all templates + unicode + helpers +
emit_batch1 + emit_batch2), src/batch2.rt (batch-2 templates +
emit_batch2 fragment), src/app.rt (prelude+batch12+probe main
embedding scenarios/*.txt, calls emit_batch1 then emit_batch2),
src/manifest.json (template sha, batch-tagged).
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
UNI = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/unicode_data.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, SPLIT, END = 9842, 15468, 36154

templates = []
const_decls = []
stats = {"template_span_lines": 0, "code_transformed": 0, "comment": 0,
         "blank": 0, "manual_pattern": 0, "condition_raw_lines": 0,
         "helper_hoisted": 0}
unhandled = []
helpers = []

def sha(s): return hashlib.sha256(s.encode()).hexdigest()
def batch_of(lineno): return 1 if lineno < SPLIT else 2

def raw_at(start_line):
    i = start_line - 1
    assert "{|" in lines[i], (start_line, lines[i])
    buf = lines[i].split("{|", 1)[1]
    if "|}" in buf:
        return buf.split("|}", 1)[0], start_line
    parts = [buf]; i += 1
    while "|}" not in lines[i]:
        parts.append(lines[i]); i += 1
    parts.append(lines[i].split("|}", 1)[0])
    return "\n".join(parts), i + 1

def add_template(content, a, b):
    name = f"T{len(templates)+1:04d}"
    templates.append({"name": name, "batch": batch_of(a),
                      "src": f"emit_asm.ml:{a}..{b}",
                      "span_lines": b - a + 1,
                      "bytes": len(content.encode()),
                      "sha256": sha(content)})
    if '"#' in content or content.endswith('"'):
        decl = f'    pub const {name}: &str = r##"{content}"##;'
    else:
        decl = f'    pub const {name}: &str = r#"{content}"#;'
    const_decls.append((batch_of(a), decl))
    return name

def cond_transform(cond, lineno):
    def exists_repl(m):
        return f'{m.group(1)}(env, {json.dumps(m.group(2))})'
    cond = re.sub(r'\b(exists_declared|exists_undef)\s*\{\|(.*?)\|\}',
                  exists_repl, cond, flags=re.S)
    cond = re.sub(r'\b(exists_declared|exists_undef)\s+(\w+)',
                  r'\1(env, \2)', cond)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'\b(declared|defined|called)\s+(\w+)\b',
                  r'\1(env, \2)', cond)
    cond = cond.replace("mode <> Runtime", "!env.runtime_mode")
    cond = cond.replace("mode = Runtime", "env.runtime_mode")
    cond = cond.replace("Sa_regalloc.xmm15_zero", "env.xmm15_zero")
    cond = re.sub(r'!(gate_\w+)', r'env.\1', cond)
    cond = re.sub(r'\bhas_main\b', 'env.has_main', cond)
    cond = re.sub(r'\bthr_mode\b', 'env.thr_mode', cond)
    cond = re.sub(r'\bdemo_form\b', 'env.mmap_demo', cond)
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "',
                r'defined "', r'\bmode\b', r'(?<!env\.)\bgate_\w+'):
        if re.search(bad, cond):
            unhandled.append((lineno, f"cond leftover {bad!r}: {cond}"))
    return cond

def arg_transform(arg):
    arg = arg.strip()
    m = re.fullmatch(r'\(String\.length (\w+)\)', arg)
    if m: return f"{m.group(1)}.len()"
    m = re.fullmatch(r'\(escape_ascii (\w+)\)', arg)
    if m: return f"escape_ascii({m.group(1)})"
    if arg == "main_label": return "env.main_label"
    m = re.fullmatch(r'\((\w+) - 1\)', arg)
    if m: return f"({m.group(1)} - 1)"
    if re.fullmatch(r'\w+', arg): return arg
    unhandled.append((0, f"sprintf arg: {arg}"))
    return arg

def sprintf_stmt(fmt, arg, lineno):
    verbs = re.findall(r'%[%ds]', fmt)
    if any(v not in ("%%", "%d", "%s") for v in verbs) or \
       re.search(r'%(?![%ds])', fmt):
        unhandled.append((lineno, f"sprintf fmt {fmt}"))
    if "{" in fmt[1:-1] or "}" in fmt[1:-1]:
        unhandled.append((lineno, f"sprintf braces {fmt}"))
    fmt2 = fmt.replace("%%", "\x00").replace("%d", "{}").replace("%s", "{}") \
              .replace("\x00", "%%")
    return f"e(buf, &format!({fmt2}, {arg_transform(arg)}));"

def concat_stmt(inner, lineno):
    parts = [p.strip() for p in inner.split("^")]
    fmt_parts, args = [], []
    for p in parts:
        if re.fullmatch(r'"(?:\\.|[^"\\])*"', p):
            body = p[1:-1].replace("{", "{{").replace("}", "}}")
            fmt_parts.append(body)
        elif re.fullmatch(r'\w+', p):
            fmt_parts.append("{}"); args.append(p)
        else:
            unhandled.append((lineno, f"concat part {p}"))
            return "e(buf, \"\");"
    fmt = '"' + "".join(fmt_parts) + '"'
    if args:
        return f"e(buf, &format!({fmt}, {', '.join(args)}));"
    return f"e(buf, {fmt});"

def stmt_transform(t, lineno):
    t = t.strip().rstrip(";").strip()
    m = re.fullmatch(r'e ("(?:\\.|[^"\\])*")', t)
    if m: return f"e(buf, {m.group(1)});"
    m = re.fullmatch(r'e \(Printf\.sprintf ("(?:\\.|[^"\\])*") (.+)\)', t)
    if m: return sprintf_stmt(m.group(1), m.group(2), lineno)
    m = re.fullmatch(r'e \((.+)\)', t)
    if m and "^" in m.group(1):
        return concat_stmt(m.group(1), lineno)
    m = re.fullmatch(r'emit_error ("(?:\\.|[^"\\])*")', t)
    if m: return f"panic!({m.group(1)});"
    return None

uni_text = UNI.read_text(encoding="utf-8")
uni_consts, uni_manifest = [], []
UNI_MAP = {"uni_ccc_entries": "UNI_CCC_ENTRIES",
           "uni_canon_entries": "UNI_CANON_ENTRIES",
           "uni_canon_pool": "UNI_CANON_POOL",
           "uni_compat_entries": "UNI_COMPAT_ENTRIES",
           "uni_compat_pool": "UNI_COMPAT_POOL",
           "uni_compose_entries": "UNI_COMPOSE_ENTRIES"}
for arr, const in UNI_MAP.items():
    m = re.search(rf'let {arr} : int array =\s*\[\|(.*?)\|\]', uni_text, re.S)
    assert m, arr
    ints = re.findall(r'-?\d+', m.group(1))
    joined = " ".join(ints)
    uni_consts.append(f'    pub const {const}: &str = "{joined}";')
    uni_manifest.append({"name": const, "src": f"unicode_data.ml:{arr}",
                         "ints": len(ints), "sha256": sha(joined)})

def static_match_repl():
    content, eend = raw_at(10819)
    tname = add_template(content, 10819, eend)
    return [
        "        if env.main_present && env.main_void && !env.main_fallible {",
        '            e(buf, "    xor edi, edi");',
        "        } else if env.main_present && env.main_fallible {",
        f"            e(buf, {tname});",
        '            e(buf, "    mov edi, eax");',
        "        } else {",
        '            e(buf, "    mov edi, eax");',
        "        }",
    ]

SPECIAL = {
    10768: (10771, ["        // main_sig/main_label captured in env (manual pattern)"]),
    10773: (10781, [
        "        if env.main_present && env.main_void && !env.main_fallible {",
        '            e(buf, "    xor eax, eax");',
        "        } else if env.main_present && env.main_fallible {",
        '            e(buf, "    test eax, eax");',
        '            e(buf, "    jnz .Lsa_dyn_exit");',
        '            e(buf, "    mov eax, edx");',
        '            e(buf, ".Lsa_dyn_exit:");',
        "        }",
    ]),
    10807: (10810, ["        // main_sig/main_label captured in env (manual pattern)"]),
    10812: (10824, None),
    11443: (11445, ["        // demo_form = env.mmap_demo (manual pattern)"]),
    12592: (12607, ["        // emit_table def: prelude manual pattern"]),
}
COUNT_LETS = {12039: ("ccc_count", "UNI_CCC_ENTRIES", 2),
              12040: ("canon_count", "UNI_CANON_ENTRIES", 3),
              12041: ("compat_count", "UNI_COMPAT_ENTRIES", 3),
              12042: ("compose_count", "UNI_COMPOSE_ENTRIES", 3)}
MATH_DEFS = {11632: ("math1", 11643), 11712: ("math_hyp", 11731)}
HELPER_SIG = {
    "errno_write": "reg: &str",
    "simple": "name: &str, num: i64, sign_extend: &[&str]",
    "install": "name: &str, mode: i64",
    "thr_stub": "name: &str, retval: i64",
}

def process(start, end, out):
    """Transform source lines start..end appending rattle to out.
    Every line counted exactly once in stats."""
    i = start
    while i <= end:
        raw_line = lines[i - 1]
        t = raw_line.strip()
        indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
        if i in SPECIAL:
            a, (b, repl) = i, SPECIAL[i]
            if repl is None: repl = static_match_repl()
            out.extend(repl)
            stats["manual_pattern"] += b - a + 1
            i = b + 1
            continue
        if i in COUNT_LETS:
            var, const, div = COUNT_LETS[i]
            out.append(f"{indent}let {var} = uni_count({const}) / {div};")
            stats["manual_pattern"] += 1
            i += 1
            continue
        if i in MATH_DEFS:
            name, hend = MATH_DEFS[i]
            param = "body" if name == "math1" else "combine"
            helpers.append(f"    pub fn {name}(buf: &mut String, env: &Env, "
                           f"name: &str, {param}: &[&str]) {{")
            process(i + 1, hend - 1, helpers)
            helpers.append("    }")
            out.append(f"{indent}// {name} hoisted above")
            stats["helper_hoisted"] += 2
            i = hend + 1
            continue
        m = re.fullmatch(r'let (\w+)((?: \w+)*) =', t)
        if m and m.group(1) in HELPER_SIG:
            name = m.group(1)
            j = i + 1
            while lines[j - 1].strip() != "in":
                j += 1
            helpers.append(f"    pub fn {name}(buf: &mut String, env: &Env, "
                           f"{HELPER_SIG[name]}) {{")
            process(i + 1, j - 1, helpers)
            helpers.append("    }")
            out.append(f"{indent}// {name} hoisted above (src {i}..{j})")
            stats["helper_hoisted"] += 2
            i = j + 1
            continue
        if t == "let unix_names =":
            content, eend = raw_at(i + 1)
            assert lines[eend].strip() == "in", eend
            out.append(f"{indent}let unix_names = {json.dumps(content)};")
            stats["manual_pattern"] += (eend + 1) - i + 1
            i = eend + 2
            continue
        if not t:
            out.append("")
            stats["blank"] += 1
            i += 1
            continue
        if t.startswith("(*"):
            depth = 0; j = i
            while j <= end:
                s = lines[j - 1]
                depth += s.count("(*") - s.count("*)")
                text = s.strip().replace("(*", "").replace("*)", "").strip()
                out.append(f"{indent}// {text}".rstrip())
                stats["comment"] += 1
                j += 1
                if depth <= 0:
                    break
            i = j
            continue
        if t.startswith("e {|"):
            content, eend = raw_at(i)
            name = add_template(content, i, eend)
            out.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
            stats["template_span_lines"] += eend - i + 1
            i = eend + 1
            continue
        if t.startswith("if "):
            i = do_if(i, end, out, indent)
            continue
        if t == "end else begin":
            out.append(f"{indent}}} else {{")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "end" and i < end and lines[i].strip() == "else begin":
            out.append(f"{indent}}} else {{")
            stats["code_transformed"] += 2; i += 2; continue
        if t in ("end;", "end"):
            out.append(f"{indent}}}")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "begin":
            out.append(f"{indent}{{")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "List.iter":
            i = do_list_iter(i, end, out, indent)
            continue
        m = re.fullmatch(r'List\.iter e (\w+);', t)
        if m:
            v = m.group(1)
            out.append(f"{indent}{{ let mut k: usize = 0; while k < {v}.len() "
                       f"{{ e(buf, {v}[k]); k += 1; }} }}")
            stats["code_transformed"] += 1; i += 1; continue
        m = re.fullmatch(r'errno_write ("(?:\\.|[^"\\])*");', t)
        if m:
            out.append(f"{indent}errno_write(buf, env, {m.group(1)});")
            stats["code_transformed"] += 1; i += 1; continue
        m = re.fullmatch(r'simple ("[^"]*") (\d+) \[(.*)\];', t)
        if m:
            strs = re.findall(r'"(?:\\.|[^"\\])*"', m.group(3))
            out.append(f'{indent}simple(buf, env, {m.group(1)}, {m.group(2)}, '
                       f'&[{", ".join(strs)}]);')
            stats["code_transformed"] += 1; i += 1; continue
        m = re.fullmatch(r'install ("[^"]*") (\d+);?', t)
        if m:
            out.append(f"{indent}install(buf, env, {m.group(1)}, {m.group(2)});")
            stats["code_transformed"] += 1; i += 1; continue
        m = re.fullmatch(r'thr_stub ("[^"]*") \((-?\d+)\);', t) or \
            re.fullmatch(r'thr_stub ("[^"]*") (-?\d+);', t)
        if m:
            out.append(f"{indent}thr_stub(buf, env, {m.group(1)}, {m.group(2)});")
            stats["code_transformed"] += 1; i += 1; continue
        m = re.match(r'(math1|math_hyp) "([^"]*)"\s*$', t)
        if m:
            j = i + 1; strs = []
            while True:
                strs += re.findall(r'"(?:\\.|[^"\\])*"', lines[j - 1])
                done = "];" in lines[j - 1]
                j += 1
                if done: break
            out.append(f'{indent}{m.group(1)}(buf, env, "{m.group(2)}", '
                       f'&[{", ".join(strs)}]);')
            stats["code_transformed"] += j - i; i = j; continue
        m = re.fullmatch(r'math_hyp "([^"]*)" \[ ("(?:\\.|[^"\\])*"(?:; "(?:\\.|[^"\\])*")*) \];', t)
        if m:
            strs = re.findall(r'"(?:\\.|[^"\\])*"', m.group(2))
            out.append(f'{indent}math_hyp(buf, env, "{m.group(1)}", '
                       f'&[{", ".join(strs)}]);')
            stats["code_transformed"] += 1; i += 1; continue
        m = re.fullmatch(r'emit_table "([^"]*)" Unicode_data\.(\w+);?', t)
        if m:
            out.append(f'{indent}emit_table(buf, "{m.group(1)}", {UNI_MAP[m.group(2)]});')
            stats["code_transformed"] += 1; i += 1; continue
        st = stmt_transform(t, i)
        if st is not None:
            out.append(f"{indent}{st}")
            stats["code_transformed"] += 1; i += 1; continue
        if i == 9881:
            s = lines[9881].strip()
            out.append(f"{indent}let msg = {s};")
            stats["manual_pattern"] += 3; i = 9884; continue
        unhandled.append((i, t[:160]))
        i += 1

def do_if(i, end, out, indent):
    j = i; parts = []
    while True:
        parts.append(lines[j - 1].strip())
        joined = "\n".join(parts)
        if re.search(r'\bthen\b', joined):
            break
        j += 1
        if j > end:
            unhandled.append((i, "unterminated if")); return j
    joined = "\n".join(parts)
    m = re.match(r'if (.*)\s+then\b(.*)$', joined, re.S)
    if not m:
        unhandled.append((i, f"if shape: {joined[:160]}")); return j + 1
    cond = cond_transform(m.group(1), i)
    rest = m.group(2).strip()
    stats["condition_raw_lines"] += (j - i)
    stats["code_transformed"] += 1
    if rest == "begin":
        out.append(f"{indent}if {cond} {{")
        return j + 1
    if rest.startswith("begin ") and rest.endswith("end;"):
        inner = rest[len("begin "):-len("end;")].strip()
        stmts = [stmt_transform(s, i) for s in inner.split("; ")]
        if any(s is None for s in stmts):
            unhandled.append((i, f"one-line begin: {inner[:160]}"))
        out.append(f"{indent}if {cond} {{ {' '.join(s or '' for s in stmts)} }}")
        return j + 1
    if rest == "":
        stmt, k = take_stmt(j + 1, end)
    elif rest.startswith("e {|"):
        content, eend = raw_at(j)
        name = add_template(content, j, eend)
        stats["template_span_lines"] += eend - j
        stmt = f"e(buf, {name});"
        k = eend + 1
    else:
        stmt = stmt_transform(rest, i)
        if stmt is None:
            unhandled.append((i, f"then stmt: {rest[:160]}"))
            stmt = ""
        k = j + 1
    if k <= end and lines[k - 1].strip().startswith("else"):
        et = lines[k - 1].strip()
        stats["code_transformed"] += 1
        if et == "else":
            estmt, k2 = take_stmt(k + 1, end)
            out.append(f"{indent}if {cond} {{ {stmt} }} else {{ {estmt} }}")
            return k2
        if et.startswith("else begin ") and et.endswith("end;"):
            inner = et[len("else begin "):-len("end;")].strip()
            stmts = [stmt_transform(s, k) for s in inner.split("; ")]
            if any(s is None for s in stmts):
                unhandled.append((k, f"else begin: {inner[:160]}"))
            out.append(f"{indent}if {cond} {{ {stmt} }} else "
                       f"{{ {' '.join(s or '' for s in stmts)} }}")
            return k + 1
        estmt = stmt_transform(et[len("else "):], k)
        if estmt is None:
            unhandled.append((k, f"else stmt: {et[:160]}"))
            estmt = ""
        out.append(f"{indent}if {cond} {{ {stmt} }} else {{ {estmt} }}")
        return k + 1
    out.append(f"{indent}if {cond} {{ {stmt} }}")
    return k

def take_stmt(k, end):
    t = lines[k - 1].strip()
    if t.startswith("e {|"):
        content, eend = raw_at(k)
        name = add_template(content, k, eend)
        stats["template_span_lines"] += eend - k + 1
        return f"e(buf, {name});", eend + 1
    st = stmt_transform(t, k)
    if st is None:
        unhandled.append((k, f"take_stmt: {t[:160]}"))
        st = ""
    stats["code_transformed"] += 1
    return st, k + 1

def do_list_iter(i, end, out, indent):
    m = re.fullmatch(r'\(fun (\w+) ->', lines[i].strip())
    if not m:
        unhandled.append((i, f"List.iter shape: {lines[i].strip()[:120]}"))
        return i + 1
    var = m.group(1)
    j = i + 2
    while True:
        t = lines[j - 1].strip()
        if t == "end)" or (t.endswith(")") and stmt_transform(t[:-1], j)):
            break
        j += 1
        if j > end:
            unhandled.append((i, "List.iter unterminated")); return j
    k = j + 1; list_text = ""
    while True:
        list_text += lines[k - 1].strip() + " "
        if lines[k - 1].strip().endswith("];"):
            break
        k += 1
    strs = re.findall(r'"(?:\\.|[^"\\])*"', list_text)
    ints = re.findall(r'0x[0-9A-Fa-f]+|\d+', list_text)
    if strs and not ints:
        items, ty = ", ".join(strs), "&str"
    elif ints and not strs:
        items, ty = ", ".join(ints), "i64"
    else:
        unhandled.append((i, f"List.iter list: {list_text[:120]}"))
        items, ty = "", "&str"
    out.append(f"{indent}{{ let items: &[{ty}] = &[{items}]; "
               f"let mut kk: usize = 0; while kk < items.len() "
               f"{{ let {var} = items[kk];")
    if lines[j - 1].strip() == "end)":
        # `end)` = body if-begin's `end` fused with closure paren
        process(i + 2, j - 1, out)
        out.append(f"{indent}    }}")
        stats["code_transformed"] += 1
    else:
        process(i + 2, j - 1, out)
        st = stmt_transform(lines[j - 1].strip()[:-1], j)
        out.append(f"{indent}    {st}")
        stats["code_transformed"] += 1
    out.append(f"{indent}    kk += 1; }} }}")
    stats["code_transformed"] += 2 + (k - j)
    return k + 1

out1, out2 = [], []
process(START, SPLIT - 1, out1)
process(SPLIT, END, out2)

if unhandled:
    print("UNHANDLED (manual queue):")
    for n, s in unhandled:
        print(f"  {n}: {s}")
    sys.exit(1)

total = END - START + 1
accounted = sum(stats.values())
print(f"range {START}..{END} lines={total} accounted={accounted} stats={stats}")
assert accounted == total, (accounted, total)
b1 = [t for t in templates if t["batch"] == 1]
b2 = [t for t in templates if t["batch"] == 2]
print(f"templates={len(templates)} (batch1 {len(b1)}, batch2 {len(b2)}) "
      f"template_bytes={sum(t['bytes'] for t in templates)} "
      f"batch2_bytes={sum(t['bytes'] for t in b2)}")

batch12 = []
batch12.append("    // ---- batch1+2 templates (verbatim, sha in src/manifest.json) ----")
batch12.extend(d for _, d in const_decls)
batch12.append("    // ---- unicode tables (ints from unicode_data.ml) ----")
batch12.extend(uni_consts)
batch12.append("    // ---- hoisted local helpers (math1/math_hyp/errno_write/simple/install/thr_stub) ----")
batch12.extend(helpers)
batch12.append("    // ---- emit_builtins batch1 body src 9842..15467 ----")
batch12.append("    pub fn emit_batch1(buf: &mut String, env: &Env) {")
batch12.extend(out1)
batch12.append("    }")
batch12.append("    // ---- emit_builtins batch2 body src 15468..36154 ----")
batch12.append("    pub fn emit_batch2(buf: &mut String, env: &Env) {")
batch12.extend(out2)
batch12.append("    }")
batch12_text = "\n".join(batch12) + "\n"
(B / "src/batch12.rt").write_text(batch12_text, encoding="utf-8")

batch2 = []
batch2.append("// emit_builtins batch2 fragment: src 15468..36154 "
              "(templates + emit_batch2; env/helpers from prelude+batch1)")
batch2.extend(d for bt, d in const_decls if bt == 2)
batch2.append("    pub fn emit_batch2(buf: &mut String, env: &Env) {")
batch2.extend(out2)
batch2.append("    }")
batch2_text = "\n".join(batch2) + "\n"
(B / "src/batch2.rt").write_text(batch2_text, encoding="utf-8")

scen_dir = B / "scenarios"
probe = []
calls_main = []
for idx, path in enumerate(sorted(scen_dir.glob("*.txt"))):
    name = path.stem
    link = mode = "static"; xmm = "0"; sigs = []; calls = []
    for line in path.read_text().splitlines():
        p = line.split()
        if not p or p[0] == "#": continue
        if p[0] == "link": link = p[1]
        elif p[0] == "mode": mode = p[1]
        elif p[0] == "env": xmm = p[2]
        elif p[0] == "sig": sigs.append(p[1:])
        elif p[0] == "call": calls.append(p[1])
    runtime = mode == "runtime"
    main_label = "sa_f_main"
    for fid, s in enumerate(sigs, 1):
        if s[0] == "main" and (s[1] not in ("extern", "export_decl") or runtime):
            if s[1] == "test":
                main_label = f"_sa_test_{fid}"
            break
    sig_lits = ", ".join(
        'builtins::Sig { name: "%s", has_body: %s, nparams: %s, void: %s, '
        'fallible: %s }' % (s[0], "false" if s[1] in ("extern", "export_decl")
                            else "true", s[2],
                            "true" if s[3] == "void" else "false",
                            "true" if s[4] == "1" else "false")
        for s in sigs)
    probe.append(f"static SIGS_{idx}: &[builtins::Sig] = &[{sig_lits}];")
    probe.append(f"static CALLED_{idx}: &[&str] = &[{', '.join(chr(34)+c+chr(34) for c in calls)}];")
    calls_main.append(
        f'    {{ let env = builtins::make_env(SIGS_{idx}, CALLED_{idx}, '
        f'{"true" if link == "dynamic" else "false"}, '
        f'{"true" if runtime else "false"}, '
        f'{"true" if xmm == "1" else "false"}, "{main_label}"); '
        f'let mut buf = String::from(""); '
        f'builtins::emit_batch1(&mut buf, &env); '
        f'builtins::emit_batch2(&mut buf, &env); '
        f'if buf.len() == 0 {{ fails += 1; }} '
        f'println!("@@SCENARIO {name} {{}}", buf.len()); '
        f'print!("{{}}", buf); println!("\\n@@END {name}"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@BATCH1@@" in prelude
app = prelude.replace(
    "    //@@BATCH1@@ (tools/transform.py inserts templates + emit_batch1 here)",
    batch12_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + "\n\nfn main() -> u8 {\n    let mut fails: i64 = 0;\n" \
       + "\n".join(calls_main) + \
       "\n    if fails == 0 { 42 } else { 1 }\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:9641..{END}",
            "prologue_manual": "9641..9841 (src/prelude.rt)",
            "batch1": "9842..15467", "batch2": f"{SPLIT}..{END}",
            "remaining": f"{END+1}..145492",
            "stats": stats, "templates": templates, "unicode": uni_manifest}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch12.rt lines={batch12_text.count(chr(10))} "
      f"batch2.rt lines={batch2_text.count(chr(10))} "
      f"app.rt lines={app.count(chr(10))} scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

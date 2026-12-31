#!/usr/bin/env python3
"""Line transformer: emit_builtins first 5k block -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml emit_builtins 9641..145492.
Batch 1 = 9641..15467 (5,827 lines): the first 5,000-line chunk
(9641..14640) ends inside the sa_json raw template / gate, so the
batch is extended to the next statement boundary (json gate close
15467). Prologue 9641..9841 is the manual-pattern env (src/prelude.rt);
body 9842..15467 is transformed line by line here:

  P1 e {|...|}        -> e(buf, Tnnnn);   (verbatim const, sha manifest)
  P2 e "..."          -> e(buf, "...");
  P3 e (Printf.sprintf "fmt" arg) -> e(buf, &format!("fmt{}", arg'));
  P4 if COND then begin / end; / end else begin -> if COND' { / } / } else {
     COND': declared/defined/called "X" -> f(env, "X"),
     exists_declared/undef {|names|} -> f(env, "names"),
     not -> !, dynamic/has_main/thr_mode/mode=Runtime/xmm15 -> env.*
  P5 e (name ^ ":")   -> e(buf, &format!("{}:", name));
  P6 math1/math_hyp local defs hoisted to fns (buf/env explicit),
     calls with string lists -> math1(buf, env, "n", &[...]);
  P7 comments (* *)   -> // lines
  Manual patterns (counted, byte-checked by oracle diff):
     main_sig/main_label match (10768..10781, 10807..10824),
     demo_form match (11443..11445), emit_table def (12592..12607,
     prelude), unicode count lets (12039..12042), msg let (9881..9883).
Unhandled lines abort the transform (manual queue must be empty).

Outputs: src/batch1.rt (fragment), src/app.rt (prelude+batch1+probe
main embedding scenarios/*.txt), src/manifest.json (template sha).
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
UNI = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/unicode_data.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 9842, 15467

templates = []   # dicts for manifest
const_decls = []
stats = {"template_span_lines": 0, "code_transformed": 0, "comment": 0,
         "blank": 0, "manual_pattern": 0, "condition_raw_lines": 0,
         "helper_hoisted": 0}
unhandled = []

def sha(s): return hashlib.sha256(s.encode()).hexdigest()

def raw_at(start_line):
    """Content + end line of {|...|} whose {| is on start_line."""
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
    templates.append({"name": name, "src": f"emit_asm.ml:{a}..{b}",
                      "span_lines": b - a + 1, "bytes": len(content.encode()),
                      "sha256": sha(content)})
    if '"#' in content or content.endswith('"'):
        decl = f'    pub const {name}: &str = r##"{content}"##;'
    else:
        decl = f'    pub const {name}: &str = r#"{content}"#;'
    const_decls.append(decl)
    return name

def cond_transform(cond, lineno):
    # exists_* raw name lists first (may contain newlines)
    def exists_repl(m):
        return f'{m.group(1)}(env, {json.dumps(m.group(2))})'
    cond = re.sub(r'\b(exists_declared|exists_undef)\s*\{\|(.*?)\|\}',
                  exists_repl, cond, flags=re.S)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'\b(declared|defined|called)\s+(name)\b', r'\1(env, \2)', cond)
    cond = cond.replace("mode = Runtime", "env.runtime_mode")
    cond = cond.replace("Sa_regalloc.xmm15_zero", "env.xmm15_zero")
    cond = re.sub(r'\bhas_main\b', 'env.has_main', cond)
    cond = re.sub(r'\bthr_mode\b', 'env.thr_mode', cond)
    cond = re.sub(r'\bdemo_form\b', 'env.mmap_demo', cond)
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "', r'defined "'):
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

# ---- unicode tables (mechanical int extraction) ----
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

# ---- special manual-pattern blocks: (start,end) -> replacement lines
def static_match_repl():
    content, eend = raw_at(10819)
    tname = add_template(content, 10819, eend)
    # span lines already counted under manual_pattern for 10812..10824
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
    10812: (10824, None),  # static_match_repl, template registered in order
    11443: (11445, ["        // demo_form = env.mmap_demo (manual pattern)"]),
    12592: (12607, ["        // emit_table def: prelude manual pattern"]),
}
COUNT_LETS = {12039: ("ccc_count", "UNI_CCC_ENTRIES", 2),
              12040: ("canon_count", "UNI_CANON_ENTRIES", 3),
              12041: ("compat_count", "UNI_COMPAT_ENTRIES", 3),
              12042: ("compose_count", "UNI_COMPOSE_ENTRIES", 3)}
HELPER_DEFS = {11632: ("math1", 11643), 11712: ("math_hyp", 11731)}

out = []          # emit_batch1 body lines
helpers = []      # hoisted math1/math_hyp fns
cur = out
i = START
while i <= END:
    raw_line = lines[i - 1]
    t = raw_line.strip()
    indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
    if i in SPECIAL:
        a, (b, repl) = i, SPECIAL[i]
        if repl is None: repl = static_match_repl()
        cur.extend(repl)
        stats["manual_pattern"] += b - a + 1
        i = b + 1
        continue
    if i in COUNT_LETS:
        var, const, div = COUNT_LETS[i]
        cur.append(f"{indent}let {var} = uni_count({const}) / {div};")
        stats["manual_pattern"] += 1
        i += 1
        continue
    if i in HELPER_DEFS:
        name, hend = HELPER_DEFS[i]
        param = "body" if name == "math1" else "combine"
        helpers.append(f"    pub fn {name}(buf: &mut String, env: &Env, "
                       f"name: &str, {param}: &[&str]) {{")
        cur = helpers
        stats["helper_hoisted"] += 1
        i += 1
        continue
    if i in (11643, 11731):  # helper def closing `in`
        helpers.append("    }")
        cur = out
        cur.append(f"{indent}// { 'math1' if i == 11643 else 'math_hyp' } hoisted above")
        stats["helper_hoisted"] += 1
        i += 1
        continue
    if not t:
        cur.append("")
        stats["blank"] += 1
        i += 1
        continue
    if t.startswith("(*"):
        # comment block, possibly multi-line, nesting counted
        depth = 0; j = i
        while j <= END:
            s = lines[j - 1]
            depth += s.count("(*") - s.count("*)")
            text = s.strip().replace("(*", "").replace("*)", "").strip()
            cur.append(f"{indent}// {text}".rstrip())
            stats["comment"] += 1
            j += 1
            if depth <= 0:
                break
        i = j
        continue
    if t.startswith("e {|"):
        content, eend = raw_at(i)
        name = add_template(content, i, eend)
        cur.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
        stats["template_span_lines"] += eend - i + 1
        i = eend + 1
        continue
    if t.startswith("if "):
        # collect condition until then begin / then e / then emit_error
        j = i; parts = []
        while True:
            parts.append(lines[j - 1].strip())
            joined = "\n".join(parts)
            if "then begin" in joined or re.search(r'\bthen (e |emit_error )', joined):
                break
            j += 1
            if j > END:
                unhandled.append((i, "unterminated if")); break
        joined = "\n".join(parts)
        stats["condition_raw_lines"] += (j - i)
        stats["code_transformed"] += 1
        m = re.match(r'if (.*)\s+then\s+begin\s*$', joined, re.S)
        if m:
            cur.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
        else:
            m = re.match(r'if (.*) then (e ".*"|emit_error ".*");?$', joined, re.S)
            if not m:
                unhandled.append((i, f"if shape: {joined[:160]}"))
            else:
                cond = cond_transform(m.group(1), i)
                stmt = m.group(2)
                if stmt.startswith("emit_error"):
                    msg = re.search(r'"(.*)"', stmt).group(1)
                    cur.append(f'{indent}if {cond} {{ panic!("{msg}"); }}')
                else:
                    s = re.search(r'e (".*")', stmt).group(1)
                    cur.append(f"{indent}if {cond} {{ e(buf, {s}); }}")
        i = j + 1
        continue
    if t == "end else begin":
        cur.append(f"{indent}}} else {{")
        stats["code_transformed"] += 1; i += 1; continue
    if t == "end" and i < END and lines[i].strip() == "else begin":
        cur.append(f"{indent}}} else {{")
        stats["code_transformed"] += 2; i += 2; continue
    if t in ("end;", "end"):
        cur.append(f"{indent}}}")
        stats["code_transformed"] += 1; i += 1; continue
    if t == "begin":
        cur.append(f"{indent}{{")
        stats["code_transformed"] += 1; i += 1; continue
    m = re.fullmatch(r'e ("(?:\\.|[^"\\])*");?', t)
    if m:
        cur.append(f"{indent}e(buf, {m.group(1)});")
        stats["code_transformed"] += 1; i += 1; continue
    m = re.fullmatch(r'e \(Printf\.sprintf ("(?:\\.|[^"\\])*") (.+)\);?', t)
    if m:
        fmt, arg = m.group(1), m.group(2)
        verbs = re.findall(r'%[%ds]', fmt)
        if any(v not in ("%%", "%d", "%s") for v in verbs) or \
           re.search(r'%(?![%ds])', fmt):
            unhandled.append((i, f"sprintf fmt {fmt}"))
        fmt2 = fmt.replace("%%", "\x00").replace("%d", "{}").replace("%s", "{}") \
                  .replace("\x00", "%%").replace("{", "{{", 0)
        # literal braces in fmt would need escaping; assert none besides {}
        body = fmt[1:-1]
        if "{" in body or "}" in body:
            unhandled.append((i, f"sprintf braces {fmt}"))
        cur.append(f"{indent}e(buf, &format!({fmt2}, {arg_transform(arg)}));")
        stats["code_transformed"] += 1; i += 1; continue
    if t == 'e (name ^ ":");':
        cur.append(f'{indent}e(buf, &format!("{{}}:", name));')
        stats["code_transformed"] += 1; i += 1; continue
    m = re.match(r'(math1|math_hyp) "([^"]*)"\s*$', t)
    if m:
        j = i + 1; strs = []
        while True:
            strs += re.findall(r'"(?:\\.|[^"\\])*"', lines[j - 1])
            done = "];" in lines[j - 1]
            j += 1
            if done: break
        cur.append(f'{indent}{m.group(1)}(buf, env, "{m.group(2)}", '
                   f'&[{", ".join(strs)}]);')
        stats["code_transformed"] += j - i; i = j; continue
    m = re.fullmatch(r'math_hyp "([^"]*)" \[ ("(?:\\.|[^"\\])*"(?:; "(?:\\.|[^"\\])*")*) \];', t)
    if m:
        strs = re.findall(r'"(?:\\.|[^"\\])*"', m.group(2))
        cur.append(f'{indent}math_hyp(buf, env, "{m.group(1)}", '
                   f'&[{", ".join(strs)}]);')
        stats["code_transformed"] += 1; i += 1; continue
    m = re.fullmatch(r'emit_table "([^"]*)" Unicode_data\.(\w+);?', t)
    if m:
        cur.append(f'{indent}emit_table(buf, "{m.group(1)}", {UNI_MAP[m.group(2)]});')
        stats["code_transformed"] += 1; i += 1; continue
    m = re.fullmatch(r'List\.iter e (\w+);', t)
    if m:
        v = m.group(1)
        cur.append(f"{indent}{{ let mut k: usize = 0; while k < {v}.len() "
                   f"{{ e(buf, {v}[k]); k += 1; }} }}")
        stats["code_transformed"] += 1; i += 1; continue
    if i == 9881:  # let msg = "..." in (9881..9883)
        s = lines[9881].strip()  # line 9882 string literal
        cur.append(f"{indent}let msg = {s};")
        stats["manual_pattern"] += 3; i = 9884; continue
    unhandled.append((i, t[:160]))
    i += 1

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
      f"{sum(t['bytes'] for t in templates)}")

batch1 = []
batch1.append("    // ---- batch1 templates (verbatim, sha in src/manifest.json) ----")
batch1.extend(const_decls)
batch1.append("    // ---- unicode tables (ints from unicode_data.ml) ----")
batch1.extend(uni_consts)
batch1.append("    // ---- hoisted local helpers math1/math_hyp ----")
batch1.extend(helpers)
batch1.append("    // ---- emit_builtins batch1 body src 9842..15467 ----")
batch1.append("    pub fn emit_batch1(buf: &mut String, env: &Env) {")
batch1.extend(out)
batch1.append("    }")
batch1_text = "\n".join(batch1) + "\n"
(B / "src/batch1.rt").write_text(batch1_text, encoding="utf-8")

# ---- probe main from scenarios ----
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
        f'if buf.len() == 0 {{ fails += 1; }} '
        f'println!("@@SCENARIO {name} {{}}", buf.len()); '
        f'print!("{{}}", buf); println!("\\n@@END {name}"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@BATCH1@@" in prelude
app = prelude.replace(
    "    //@@BATCH1@@ (tools/transform.py inserts templates + emit_batch1 here)",
    batch1_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + "\n\nfn main() -> u8 {\n    let mut fails: i64 = 0;\n" \
       + "\n".join(calls_main) + \
       "\n    if fails == 0 { 42 } else { 1 }\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:9641..{END}",
            "prologue_manual": "9641..9841 (src/prelude.rt)",
            "stats": stats, "templates": templates, "unicode": uni_manifest}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch1.rt lines={batch1_text.count(chr(10))} app.rt lines={app.count(chr(10))} "
      f"scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

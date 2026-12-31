#!/usr/bin/env python3
"""Line transformer: emit_builtins batch 7 (收尾) -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml emit_builtins
9641..145492. Landed: batch1 9641..15467, batch2 15468..36154,
batch3 36155..56198, batch4 56199..79496, batch5 79497..97615,
batch6 105328..125548 (gap 97616..105327 tls mega gate, other
thread). Batch7 (this thread) = 125549..145492 (19,944 lines),
the tail: 125549..135358 inside the src 97616 enclosing gate
(exists_undef 261 || !gate_http_server_v2 || exists_undef 3 ||
!gate_http_server_v2; closed src 135358), then top-level
135359..145492 dispatch/bcrypt/keyring/fs/pg/mysql/tui/stub and
return !tui_needed. emit_batch7 returns tui_needed (bool).

Patterns: e {|..|} templates (suffix ;/end;/end/none), e "..",
if gates (declared/defined/exists_undef raw lists multi-line,
!gate_* deref, dynamic, not) with then begin / then e {|..|},
comments, blanks, ECDSA fe_*/q* helper calls. Manual patterns
(prelude / round4 thread8 reuse): fe helper defs 127474..127506,
q helper defs 127916..127937, Dyn_loader/Dlcodec dispatch
135359..135410 -> emit_dyn_dispatch, tui+stub+return
145454..145492 -> emit_tui_asm + emit_stub_loop + tui_needed.
External bodies inserted verbatim from round4 thread8
src/generated.rt (sha asserted in manifest). Unhandled lines
abort (manual queue must be empty); every source line accounted.

Outputs: src/batch7.rt, src/app.rt (prelude+external+batch7+
scenario probe), src/manifest.json.
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
HOME = pathlib.Path.home()
SRC = HOME / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
EXT = HOME / "workspace/bear-ocaml/sart-round4-20261231/thread8/src/generated.rt"
lines = SRC.read_text(encoding="utf-8").split("\n")
START, END = 125549, 145492

templates, const_decls = [], []
stats = {"template_span_lines": 0, "code_transformed": 0, "comment": 0,
         "blank": 0, "manual_pattern": 0, "condition_lines": 0}
unhandled = []

def sha(s): return hashlib.sha256(s.encode()).hexdigest()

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

def add_template(content, a, b):
    name = f"T7_{len(templates)+1:04d}"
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
    cond = re.sub(r'\bexists_undef\s*\{\|(.*?)\|\}',
                  lambda m: f'exists_undef(env, {json.dumps(m.group(1))})',
                  cond, flags=re.S)
    cond = re.sub(r'\bexists_undef\s+Dlcodec_asm\.names\b',
                  'exists_undef(env, DLCODEC_NAMES)', cond)
    cond = re.sub(r'\(\*.*?\*\)', '', cond, flags=re.S)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'!(gate_[a-z_0-9]+)', r'env.\1', cond)  # OCaml deref
    cond = re.sub(r'\bmode\s*<>\s*Runtime\b', '!env.runtime_mode', cond)
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "',
                r'defined "', r'\bfun\b', r'List\.', r'!gate_',
                r'Dlcodec', r'\bmode\b'):
        if re.search(bad, cond):
            unhandled.append((lineno, f"cond leftover {bad!r}: {cond[:200]}"))
    return cond

ARG = r'(\(sl \d+\)|\(qsl \d+\)|"(?:[^"]*)")'
def arg_transform(a):
    m = re.fullmatch(r'\((sl|qsl) (\d+)\)', a)
    if m:
        return f"&{m.group(1)}({m.group(2)})"
    return a  # string literal

def helper_call(t, lineno):
    m = re.fullmatch(r'(fe_mul|fe_add|fe_sub|fe_mul_n|fe_sub_n|fe_pow|'
                     r'fe_pow_n|qmul|qadd|qsub) (\d+) ' + ARG + ' ' + ARG + ';', t)
    if m:
        return (f"{m.group(1)}(buf, {m.group(2)}, "
                f"{arg_transform(m.group(3))}, {arg_transform(m.group(4))});")
    m = re.fullmatch(r'(fe_call|qcall) ("(?:[^"]*)") (\d+) ' + ARG + ' ' + ARG + ';', t)
    if m:
        return (f"{m.group(1)}(buf, {m.group(2)}, {m.group(3)}, "
                f"{arg_transform(m.group(4))}, {arg_transform(m.group(5))});")
    m = re.fullmatch(r'(copy_bytes|qcopy) (\d+) ' + ARG + r' (\d+);', t)
    if m:
        return f"{m.group(1)}(buf, {m.group(2)}, {arg_transform(m.group(3))}, {m.group(4)});"
    m = re.fullmatch(r'(zero_bytes|qzero) (\d+) (\d+);', t)
    if m:
        return f"{m.group(1)}(buf, {m.group(2)}, {m.group(3)});"
    m = re.fullmatch(r'(is_zero|qiszero) (\d+);', t)
    if m:
        return f"{m.group(1)}(buf, {m.group(2)});"
    return None

MANUAL = [
    (127474, 127506, ["// fe_* helper defs 127474..127506: prelude manual pattern"]),
    (127916, 127937, ["// q* helper defs 127916..127937: prelude manual pattern"]),
    (135359, 135410, ["// Dyn_loader/Dlcodec dispatch 135359..135410: round4 thread8",
                      "emit_dyn_dispatch(buf, env);"]),
    (145454, 145492, ["// Tui call + stub loop + return 145454..145492: round4 thread8/prelude",
                      "emit_tui_asm(buf, env);",
                      "emit_stub_loop(buf, env);",
                      "tui_needed(env)"]),
]

def transform_range(a, b, out):
    i = a
    while i <= b:
        raw_line = lines[i - 1]
        t = raw_line.strip()
        indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
        if not t:
            out.append(""); stats["blank"] += 1; i += 1; continue
        hit = [m for m in MANUAL if m[0] == i]
        if hit:
            _, mend, emit = hit[0]
            for e_line in emit:
                out.append(f"{indent}{e_line}")
            stats["manual_pattern"] += mend - i + 1
            i = mend + 1; continue
        if i == 135358:
            assert t == "end;", t
            out.append(f"{indent}}} // src 135358: close 97616 enclosing gate")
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
        if t.startswith("if "):
            i = transform_if(i, b, out, indent)
            continue
        if t in ("end;", "end"):
            out.append(f"{indent}}}")
            stats["code_transformed"] += 1; i += 1; continue
        if t.startswith("e {|"):
            content, eend, suffix = raw_at(i)
            name = add_template(content, i, eend)
            out.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
            stats["template_span_lines"] += eend - i + 1
            if suffix in ("", ";"):
                pass
            elif suffix in ("end;", "end"):
                out.append(f"{indent}}}")
            else:
                unhandled.append((i, f"raw suffix {suffix!r}"))
            i = eend + 1; continue
        m = re.fullmatch(r'e ("(?:\\.|[^"\\])*");', t)
        if m:
            out.append(f"{indent}e(buf, {m.group(1)});")
            stats["code_transformed"] += 1; i += 1; continue
        r = helper_call(t, i)
        if r:
            out.append(f"{indent}{r}")
            stats["code_transformed"] += 1; i += 1; continue
        unhandled.append((i, t[:200]))
        i += 1

def transform_if(i, b, out, indent):
    # if COND then e {|...|} [;]  (single template arm)
    first = lines[i - 1].strip()
    m = re.match(r'if (.+) then e \{\|', first)
    if m:
        content, eend, suffix = raw_at(i)
        name = add_template(content, i, eend)
        out.append(f"{indent}if {cond_transform(m.group(1), i)} "
                   f"{{ e(buf, {name}); }} // src {i}..{eend}")
        stats["template_span_lines"] += eend - i + 1
        if suffix not in ("", ";"):
            unhandled.append((i, f"if-e-raw suffix {suffix!r}"))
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
      f"{sum(t['bytes'] for t in templates)}")

# ---- enclosing gate (src 97616..97735) name lists ----
enc_text = "\n".join(lines[97616 - 1:97735])
enc_lists = re.findall(r"exists_undef \{\|(.*?)\|\}", enc_text, re.S)
assert len(enc_lists) == 2, len(enc_lists)
assert enc_text.count("!gate_http_server_v2") == 2
enclosing_manifest = [{"names": len(x.split()), "sha256": sha(x)}
                      for x in enc_lists]
print(f"enclosing lists: {[len(x.split()) for x in enc_lists]} names")

ext_text = EXT.read_text(encoding="utf-8")
ext_manifest = {"path": "sart-round4-20261231/thread8/src/generated.rt",
                "lines": ext_text.count("\n"),
                "sha256": hashlib.sha256(ext_text.encode()).hexdigest()}
print(f"external {ext_manifest}")

batch = []
batch.append("    // ---- batch7 templates (verbatim, sha in src/manifest.json) ----")
batch.extend(const_decls)
for k, x in enumerate(enc_lists):
    batch.append(f"    pub const ENCLOSING_UNDEF_{k+1}: &str = "
                 f"{json.dumps(x)}; // src 97616 gate list {k+1}")
batch.append(f"    // ---- emit_builtins batch7 body src {START}..{END} ----")
batch.append("    pub fn emit_batch7(buf: &mut String, env: &Env) -> bool {")
batch.append("        // src 97616 enclosing gate (125549..135358 inside it):")
batch.append("        if exists_undef(env, ENCLOSING_UNDEF_1)")
batch.append("            || env.gate_http_server_v2")
batch.append("            || exists_undef(env, ENCLOSING_UNDEF_2)")
batch.append("            || env.gate_http_server_v2 {")
batch.extend(out)
batch.append("    }")
batch_text = "\n".join(batch) + "\n"
(B / "src/batch7.rt").write_text(batch_text, encoding="utf-8")

# ---- probe main from scenarios ----
KIND = {"normal": 0, "extern": 1, "export_decl": 2, "test": 3,
        "exported": 4, "ffi": 5, "gpu": 6}
probe, calls_main = [], []
for idx, path in enumerate(sorted((B / "scenarios").glob("*.txt"))):
    name = path.stem
    link = mode = "static"; sigs = []; calls = []
    for line in path.read_text().splitlines():
        p = line.split()
        if not p or p[0] == "#":
            continue
        if p[0] == "link": link = p[1]
        elif p[0] == "mode": mode = p[1]
        elif p[0] == "env": pass
        elif p[0] == "sig": sigs.append(p[1:])
        elif p[0] == "call": calls.append(p[1])
    sig_lits = ", ".join(
        'builtins::Sig { name: %s, kind: %d, fid: %d }'
        % (json.dumps(s[0]), KIND[s[1]], k + 1)
        for k, s in enumerate(sigs))
    probe.append(f"static SIGS_{idx}: &[builtins::Sig] = &[{sig_lits}];")
    probe.append(f"static CALLED_{idx}: &[&str] = "
                 f"&[{', '.join(json.dumps(c) for c in calls)}];")
    calls_main.append(
        f'    {{ let env = builtins::make_env(SIGS_{idx}, CALLED_{idx}, '
        f'{"true" if link == "dynamic" else "false"}, '
        f'{"true" if mode == "runtime" else "false"}); '
        f'let mut buf = String::from(""); '
        f'let tui = builtins::emit_batch7(&mut buf, &env); '
        f'println!("@@SCENARIO {name} {{}} {{}}", buf.len(), '
        f'if tui {{ 1 }} else {{ 0 }}); '
        f'print!("{{}}", buf); println!("\\n@@END {name}"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@EXTERNAL@@" in prelude and "//@@BATCH7@@" in prelude
app = prelude.replace(
    "    //@@EXTERNAL@@ (round4 thread8 generated.rt verbatim)",
    ext_text.rstrip("\n"))
app = app.replace(
    "    //@@BATCH7@@ (tools/transform.py inserts templates + emit_batch7)",
    batch_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + \
       "\n\nfn main() -> u8 {\n" + "\n".join(calls_main) + "\n    42\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:{START}..{END}",
            "coordination": "batch1 9641..15467; batch2 15468..36154; "
                            "batch3 36155..56198; batch4 56199..79496; "
                            "batch5 79497..97615; batch6 105328..125548; "
                            "gap 97616..105327 (tls mega gate) other "
                            "thread; batch7 125549..145492 tail, "
                            "emit_builtins complete except gap",
            "enclosing_gate_97616": enclosing_manifest,
            "external_reuse": ext_manifest,
            "manual_patterns": [f"emit_asm.ml:{a}..{b}" for a, b, _ in MANUAL],
            "stats": stats, "templates": templates}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch7.rt lines={batch_text.count(chr(10))} "
      f"app.rt lines={app.count(chr(10))} scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

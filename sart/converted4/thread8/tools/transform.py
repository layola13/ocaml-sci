#!/usr/bin/env python3
"""Line transformer: emit_builtins tail subset -> rattle.

Converted subset (source read-only sart-wt/lib):
  dispatch gates emit_asm.ml 135359..135410 (Dyn_loader x4 +
    Dlcodec x2, exists_undef name lists verbatim)
  Tui call + stub loop 145454..145492 (manual pattern in prelude,
    tui_needed capture 9689..9692, sanitize/fn_label 76..149,
    builtin_externs_raw 6289..6795 as generated const)
  external bodies whole: dyn_loader_asm.ml (dl_streq/keyring/
    quic_machine/quic_dynamic/ts_dynamic + raw tables),
    tui_asm.ml (helpers/sec_*/constants/emit), dlcodec_asm.ml
    (names/static/dynamic), quic_h3_asm.ml (emit).
Patterns:
  T1 raw template list element / e {|..|} -> e(buf, Tnnnn) verbatim
     const (sha manifest)
  T2 string list element / e "..." -> e(buf, "...") decoded
  T3 sym/fn/node_stack_call N -> hoisted helper call (prelude)
  T4 List.iter e / ins / [ ]; structure -> dropped
  Manual patterns (counted, byte-checked by oracle diff):
     sym/fn/node_stack_call/esc defs, quic/ts table generators,
     ts name-generator blocks (data tuples parsed, calls emitted),
     tui emit gate order (sec calls parsed), dispatch conditions
     (name lists verbatim), stub loop + env helpers (prelude).
Unhandled lines abort (manual queue must be empty).
Outputs src/generated.rt, src/app.rt (prelude+generated+probe main
embedding scenarios/*.txt), src/manifest.json.
"""
import collections, hashlib, json, pathlib, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from ocaml_scan import scan

B = pathlib.Path(__file__).resolve().parent.parent
LIB = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib"

templates, const_decls, data_consts = [], [], []
stats = collections.Counter()
job_stats = {}
unhandled = []
manual_ranges = []

def sha(s): return hashlib.sha256(s.encode()).hexdigest()

def const_decl(name, content):
    if '"##' in content:
        raise SystemExit(f"const {name} contains quote-hash-hash")
    if '"#' in content or content.endswith('"'):
        return f'    pub const {name}: &str = r##"{content}"##;'
    return f'    pub const {name}: &str = r#"{content}"#;'

def add_template(content, src):
    name = f"T{len(templates)+1:04d}"
    templates.append({"name": name, "src": src,
                      "bytes": len(content.encode()), "sha256": sha(content)})
    const_decls.append(const_decl(name, content))
    return name

def add_data_const(name, content, src):
    data_consts.append({"name": name, "src": src,
                        "bytes": len(content.encode()), "sha256": sha(content)})
    const_decls.append(const_decl(name, content))

def ocaml_decode(lit):
    """Decode an OCaml string literal (with quotes) to its value."""
    assert lit.startswith('"') and lit.endswith('"'), lit
    body, out, i = lit[1:-1], [], 0
    while i < len(body):
        c = body[i]
        if c != "\\":
            out.append(c); i += 1; continue
        n = body[i + 1]
        if n == "\n":  # line continuation: skip following whitespace
            i += 2
            while i < len(body) and body[i] in " \t":
                i += 1
        elif n == "n": out.append("\n"); i += 2
        elif n == "t": out.append("\t"); i += 2
        elif n == "r": out.append("\r"); i += 2
        elif n == "b": out.append("\b"); i += 2
        elif n == "\\": out.append("\\"); i += 2
        elif n == '"': out.append('"'); i += 2
        elif n == "'": out.append("'"); i += 2
        elif n == "x":
            out.append(chr(int(body[i + 2:i + 4], 16))); i += 4
        elif n.isdigit():
            out.append(chr(int(body[i + 1:i + 4], 10))); i += 4
        else:
            raise SystemExit(f"bad escape \\{n} in {lit!r}")
    return "".join(out)

def rattle_str(s):
    assert all(32 <= ord(c) <= 126 for c in s), repr(s)
    return json.dumps(s)

STR_LIT = re.compile(r'"(?:\\.|[^"\\])*"', re.S)
RAW_PH = re.compile(r"\x00(\d+)\x00")

def walk(fname, lines, raws, lo, hi, manual=None, indent="        "):
    """Transform body lines lo..hi to rattle statements."""
    manual = manual or {}
    out, st = [], collections.Counter()
    ln = lo
    while ln <= hi:
        if ln in manual:
            end, emitter = manual[ln]
            manual_ranges.append(f"{fname}:{ln}..{end}")
            st["manual_pattern"] += end - ln + 1
            if emitter:
                out.extend(emitter(indent))
            ln = end + 1
            continue
        line = lines[ln - 1]
        code, t = line["code"], line["code"].strip()
        phs = RAW_PH.findall(code)
        if phs:
            residual = RAW_PH.sub("", code).strip()
            if not re.fullmatch(r"(e|ins|List\.iter e)?\s*[\[\];]*", residual):
                unhandled.append((fname, ln, f"raw residual {residual!r}"))
            for rid in phs:
                r = raws[int(rid)]
                name = add_template(r["content"], f"{fname}:{r['start']}..{r['end']}")
                out.append(f"{indent}e(buf, {name});")
            st["template_span"] += 1
            ln += 1; continue
        if line["raws"]:  # interior/end line of a raw span
            if t and not re.fullmatch(r"[\[\];]+", t):
                unhandled.append((fname, ln, f"raw end residual {t!r}"))
            st["template_span"] += 1
            ln += 1; continue
        if not t:
            st["comment" if line["comment"] else "blank"] += 1
            ln += 1; continue
        m = re.fullmatch(r"(sym|fn|node_stack_call) (\d+);", t)
        if m:
            fn = {"sym": "quic_sym", "fn": "ts_fn",
                  "node_stack_call": "ts_node_stack_call"}[m.group(1)]
            out.append(f"{indent}{fn}(buf, {m.group(2)});")
            st["code_transformed"] += 1; ln += 1; continue
        m = re.fullmatch(r"e (\".*\");", t)
        if m:
            out.append(f"{indent}e(buf, {rattle_str(ocaml_decode(m.group(1)))});")
            st["code_transformed"] += 1; ln += 1; continue
        if t in ("emit_quic_machine e;", "Quic_h3_asm.emit e;"):
            fn = "emit_quic_machine" if t.startswith("emit_quic") else "emit_quic_h3"
            out.append(f"{indent}{fn}(buf);")
            st["code_transformed"] += 1; ln += 1; continue
        lits = STR_LIT.findall(code)
        if lits:
            residual = STR_LIT.sub("", code).strip()
            if re.fullmatch(r"(ins)?\s*[\[\];\s]*", residual):
                for lit in lits:
                    out.append(f"{indent}e(buf, {rattle_str(ocaml_decode(lit))});")
                st["code_transformed"] += 1; ln += 1; continue
        if re.fullmatch(r"(List\.iter e|ins|in|ignore fn;|let lines =|"
                        r"List\.iter e lines|let ins = List\.iter e in|"
                        r"let \w+ =|[\[\];]+)", t):
            st["structural"] += 1; ln += 1; continue
        unhandled.append((fname, ln, t[:160]))
        ln += 1
    total = hi - lo + 1
    if sum(st.values()) != total:
        print("UNHANDLED so far:", unhandled[-20:])
    assert sum(st.values()) == total, (fname, lo, hi, st, total)
    job_stats[f"{fname}:{lo}..{hi}"] = dict(st)
    stats.update(st)
    return out

def load(fname):
    return scan((LIB / fname).read_text(encoding="utf-8"))

gen = []
def fn_block(sig, body):
    gen.append(f"    pub fn {sig} {{")
    gen.extend(body)
    gen.append("    }")
    gen.append("")

# ---------- data consts ----------
emit_lines, emit_raws = load("emit_asm.ml")
builtin_raw = [r for r in emit_raws if r["start"] == 6290]
assert len(builtin_raw) == 1 and builtin_raw[0]["end"] == 6795
add_data_const("BUILTIN_EXTERNS_RAW", builtin_raw[0]["content"],
               "emit_asm.ml:6290..6795")
dyn_lines, dyn_raws = load("dyn_loader_asm.ml")
for start, name in [(529, "QUIC_LIBS_RAW"), (3696, "TS_SYMBOLS_RAW")]:
    r = [x for x in dyn_raws if x["start"] == start]
    assert len(r) == 1, (start, r)
    add_data_const(name, r[0]["content"], f"dyn_loader_asm.ml:{r[0]['start']}..{r[0]['end']}")
dl_lines, dl_raws = load("dlcodec_asm.ml")
names_lit = STR_LIT.search("\n".join(dl_lines[i]["code"] for i in range(23, 26)))
dlcodec_names = ocaml_decode(names_lit.group(0))
add_data_const("DLCODEC_NAMES", dlcodec_names, "dlcodec_asm.ml:24..26")

# ---------- external bodies (templates collected first pass order:
# consts are emitted before fns below by assembling at the end) ----
body_blocks = []
def body_fn(sig, fname, lines, raws, lo, hi, manual=None):
    body = walk(fname, lines, raws, lo, hi, manual)
    blk = [f"    pub fn {sig} {{"] + body + ["    }", ""]
    body_blocks.extend(blk)

body_fn("emit_dl_streq(buf: &mut String)", "dyn_loader_asm.ml",
        dyn_lines, dyn_raws, 13, 29)
body_fn("emit_keyring_dynamic(buf: &mut String)", "dyn_loader_asm.ml",
        dyn_lines, dyn_raws, 32, 506)
body_fn("emit_quic_machine(buf: &mut String)", "dyn_loader_asm.ml",
        dyn_lines, dyn_raws, 575, 3296, manual={575: (579, None)})
body_fn("emit_quic_dynamic(buf: &mut String)", "dyn_loader_asm.ml",
        dyn_lines, dyn_raws, 3299, 3681,
        manual={3299: (3299, None),
                3656: (3681, lambda ind: [f"{ind}emit_quic_tables(buf);"])})
# ts generator data tuples parsed from source
def ts_calls(lo, hi, fn, pat, fmt):
    def emit(ind):
        text = "\n".join(dyn_lines[i - 1]["code"] for i in range(lo, hi + 1))
        rows = re.findall(pat, text)
        assert rows, (lo, hi)
        return [ind + fmt(r) for r in rows]
    return emit
body_fn("emit_ts_dynamic(buf: &mut String)", "dyn_loader_asm.ml",
        dyn_lines, dyn_raws, 3701, 5743,
        manual={
            3701: (3705, None),
            4579: (4591, None),
            4790: (4829, ts_calls(4825, 4829, "ts_gen_count",
                r'\("(\w+)", (\d+), (true|false)\)',
                lambda r: f'ts_gen_count(buf, "{r[0]}", {r[1]}, {r[2]});')),
            4831: (4880, ts_calls(4878, 4880, "ts_gen_range",
                r'\("(\w+)", (\d+), (\d+), (true|false)\)',
                lambda r: f'ts_gen_range(buf, "{r[0]}", {r[1]}, {r[2]}, {r[3]});')),
            5314: (5344, ts_calls(5343, 5344, "ts_gen_query",
                r'\("(\w+)", (\d+)\)',
                lambda r: f'ts_gen_query(buf, "{r[0]}", {r[1]});')),
            5734: (5743, lambda ind: [f"{ind}emit_ts_tables(buf);"]),
        })
h3_lines, h3_raws = load("quic_h3_asm.ml")
body_fn("emit_quic_h3(buf: &mut String)", "quic_h3_asm.ml",
        h3_lines, h3_raws, 17, 1668, manual={17: (21, None)})
body_fn("emit_dlcodec_static(buf: &mut String)", "dlcodec_asm.ml",
        dl_lines, dl_raws, 29, 76)
body_fn("emit_dlcodec_dynamic(buf: &mut String)", "dlcodec_asm.ml",
        dl_lines, dl_raws, 79, 751)

# tui lists + emit gate order parsed from sec calls
tui_lines, tui_raws = load("tui_asm.ml")
defs = [i + 1 for i in range(len(tui_lines))
        if re.match(r"let \w+ =", tui_lines[i]["code"])]
sec_fns = {}
for d in defs:
    name = re.match(r"let (\w+) =", tui_lines[d - 1]["code"]).group(1)
    if name in ("tui_externs", "emit_tui_asm"):
        continue
    nxt = min([x for x in defs if x > d] + [2208])
    end = nxt - 2  # blank line before next def
    fn = "emit_tui_" + name
    sec_fns[name] = fn
    body_fn(f"{fn}(buf: &mut String)", "tui_asm.ml",
            tui_lines, tui_raws, d, end)
tui_externs = STR_LIT.findall(tui_lines[6]["code"] + tui_lines[7]["code"]
                             if len(tui_lines) > 7 else tui_lines[6]["code"])
sec_calls = []
for ln in range(2218, 2234):
    m = re.fullmatch(r'sec "(\w+)" (\w+);', tui_lines[ln - 1]["code"].strip())
    assert m, (ln, tui_lines[ln - 1]["code"])
    sec_calls.append((m.group(1), m.group(2)))
tui_body = ["        let mut core_declared: bool = false;"]
for lit in tui_externs:
    nm = ocaml_decode(lit)
    if nm != "sa_std_tui_supported":
        tui_body.append(f'        if declared(env, "{nm}") {{ core_declared = true; }}')
tui_body.append("        if core_declared { emit_tui_helpers(buf); }")
for nm, sec in sec_calls:
    tui_body.append(f'        if declared(env, "{nm}") && !defined(env, "{nm}") '
                    f'{{ {sec_fns[sec]}(buf); }}')
tui_body.append("        if core_declared { emit_tui_constants(buf); }")
body_blocks.extend(["    pub fn emit_tui_asm(buf: &mut String, env: &Env) {"]
                   + tui_body + ["    }", ""])
manual_ranges.append("tui_asm.ml:2208..2234")
job_stats["tui_asm.ml:2208..2234"] = {"manual_pattern": 27}
stats["manual_pattern"] += 27

# ---------- dispatch 135359..135410 parsed ----------
dispatch_expect = [
    ("dynamic", "emit_dl_streq"), ("dynamic", "emit_keyring_dynamic"),
    ("dynamic", "emit_quic_dynamic"), ("dynamic", "emit_ts_dynamic"),
    ("dynamic", "emit_dlcodec_dynamic"), ("not_dynamic", "emit_dlcodec_static"),
]
dispatch_body, di = [], 0
ln = 135359
while ln <= 135410:
    code = emit_lines[ln - 1]["code"]
    phs = RAW_PH.findall(code)
    if phs:
        assert len(phs) == 1
        names = emit_raws[int(phs[0])]["content"]
        cond, fn = dispatch_expect[di]; di += 1
        gate = "env.dynamic" if cond == "dynamic" else "!env.dynamic"
        dispatch_body.append(
            f"        if {gate} && exists_undef(env, {json.dumps(names)}) "
            f"{{ {fn}(buf); }}")
        ln = emit_raws[int(phs[0])]["end"] + 1
        continue
    if "Dlcodec_asm.names" in code:
        cond, fn = dispatch_expect[di]; di += 1
        gate = "env.dynamic" if cond == "dynamic" else "!env.dynamic"
        dispatch_body.append(
            f"        if {gate} && exists_undef(env, DLCODEC_NAMES) {{ {fn}(buf); }}")
    ln += 1
assert di == 6, di
body_blocks.extend(["    pub fn emit_dyn_dispatch(buf: &mut String, env: &Env) {"]
                   + dispatch_body + ["    }", ""])
manual_ranges.append("emit_asm.ml:135359..135410")
job_stats["emit_asm.ml:135359..135410"] = {"manual_pattern": 52}
stats["manual_pattern"] += 52

# tail subset assembly: dispatch (135359) ... tui+stub (145454..)
# in real emit_builtins the bcrypt..mysql templates sit between;
# subset concatenation is for byte-gating the converted parts.
body_blocks.extend([
    "    pub fn emit_tail_subset(buf: &mut String, env: &Env) -> bool {",
    "        emit_dyn_dispatch(buf, env);",
    "        emit_tui_asm(buf, env);",
    "        emit_stub_loop(buf, env);",
    "        tui_needed(env)",
    "    }", ""])

if unhandled:
    print("UNHANDLED (manual queue):")
    for f, n, s in unhandled:
        print(f"  {f}:{n}: {s}")
    sys.exit(1)

gen_text = "\n".join(
    ["    // ---- data consts (verbatim, sha in src/manifest.json) ----"]
    + const_decls[:len(data_consts)]
    + ["    // ---- templates (verbatim, sha in src/manifest.json) ----"]
    + const_decls[len(data_consts):]
    + ["    // ---- external emit bodies + dispatch (transformed) ----"]
    + body_blocks) + "\n"
(B / "src/generated.rt").write_text(gen_text, encoding="utf-8")

# ---- probe main from scenarios ----
KIND = {"normal": 0, "extern": 1, "export_decl": 2, "test": 3,
        "exported": 4, "ffi": 5, "gpu": 6}
probe, calls_main = [], []
for idx, path in enumerate(sorted((B / "scenarios").glob("*.txt"))):
    name = path.stem
    link = mode = "static"; sigs = []
    for line in path.read_text().splitlines():
        p = line.split()
        if not p or p[0] == "#": continue
        if p[0] == "link": link = p[1]
        elif p[0] == "mode": mode = p[1]
        elif p[0] == "sig": sigs.append(p[1:])
    sig_lits = ", ".join(
        'tail::Sig { name: "%s", kind: %d, fid: %d }' % (s[0], KIND[s[1]], i + 1)
        for i, s in enumerate(sigs))
    probe.append(f"static SIGS_{idx}: &[tail::Sig] = &[{sig_lits}];")
    calls_main.append(
        f'    {{ let env = tail::Env {{ sigs: SIGS_{idx}, '
        f'dynamic: {"true" if link == "dynamic" else "false"}, '
        f'runtime_mode: {"true" if mode == "runtime" else "false"} }}; '
        f'let mut buf = String::from(""); '
        f'let tui = tail::emit_tail_subset(&mut buf, &env); '
        f'println!("@@SCENARIO {name} {{}} {{}}", buf.len(), '
        f'if tui {{ 1 }} else {{ 0 }}); '
        f'print!("{{}}", buf); println!("\\n@@END {name}"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@GENERATED@@" in prelude
app = prelude.replace("    //@@GENERATED@@", gen_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + "\n\nfn main() -> u8 {\n" \
       + "\n".join(calls_main) + "\n    42\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"subset": "dispatch 135359..135410 + tui/stub 145454..145492 "
                      "+ dyn_loader/tui/dlcodec/quic_h3 bodies",
            "stats": dict(stats), "jobs": job_stats,
            "manual_ranges": manual_ranges,
            "templates": templates, "data_consts": data_consts}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"templates={len(templates)} template_bytes="
      f"{sum(t['bytes'] for t in templates)} data_consts={len(data_consts)}")
print(f"stats={dict(stats)} accounted={sum(stats.values())}")
print(f"generated.rt lines={gen_text.count(chr(10))} app.rt lines={app.count(chr(10))} "
      f"scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

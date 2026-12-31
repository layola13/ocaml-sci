#!/usr/bin/env python3
"""Line transformer: emit_builtins mega-gate gap -> rattle.

Source (read-only): sart-wt/lib/emit_asm.ml. Round5 landed
batch4 56199..79496, batch5 79497..97615, batch6 105328..125548,
leaving the coordination gap 97616..105327 (7,712 lines; round5
RESULT.md wrote 8,712, an arithmetic slip). This thread fills it:
outer tls mega gate 97616..97735 (exists_undef 261 names ||
!gate_http_server_v2 || exists_undef 3 names ||
!gate_http_server_v2; block continues past 105327 into batch6),
probe/JSON buffer family, dtls sub-gate 97992 calling
emit_dtls_server_asm, inner tls client/server gate
98115..105327 (TLS 1.3 client, ChaCha20-Poly1305 generators
cc_qr/cc_segment/cc_affine + coef table + for loops, shaped-cert
declared sub-gates, HRR retry). The interval is not inside
the gate_http_mega block (28786..30988; oracle START marker
fires with no sigs, correcting batch6's claim -- its mega
guard is redundant since outer triggers all carry mega
prefixes). emit_mega_gap closes the outer block locally at
the segment end.

emit_dtls_server_asm (src 6968..9640, 2,673 lines) is the helper
the dtls gate calls; no earlier batch converted it, so it is
transformed here as well (l/f/e template+string lines, let
offset constants) -- otherwise dtls-undef scenarios could not
byte-match the oracle.

Patterns: P1 e/l {|..|} templates -> TG_/TD_ consts (sha in
manifest), P2 e/l ".." , P3 f "..%d.." arg / e (Printf.sprintf
..) -> format!, P4 if COND then begin / end; / else begin with
exists_undef raw lists, !gate deref, not dynamic, declared,
P5 for i = A to B do..done; -> while, P6 local let generators
cc_qr/cc_segment/cc_affine -> top-level fns taking buf,
P7 coef array let, P8 comments/blank. Unhandled lines abort
(manual queue must be empty); every source line in both ranges
is accounted in stats.

Outputs: src/batch_gap.rt, src/app.rt (prelude+batch+scenario
probe), src/manifest.json (template sha + stats).
"""
import hashlib, json, pathlib, re, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
GAP = (97616, 105327)
HELPER = (6968, 9640)

templates, const_decls = [], []
counters = {"TG": 0, "TD": 0}
def new_stats():
    return {"template_span_lines": 0, "code_transformed": 0,
            "comment": 0, "blank": 0, "manual_pattern": 0,
            "condition_lines": 0, "generator_lines": 0}
stats_gap, stats_helper = new_stats(), new_stats()
unhandled = []
helper_fns = []   # cc_qr / cc_segment / cc_affine, in source order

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

def add_template(content, a, b, prefix):
    counters[prefix] += 1
    name = f"{prefix}_{counters[prefix]:04d}"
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
    cond = re.sub(r'\b(exists_declared|exists_undef)\s*\{\|(.*?)\|\}',
                  lambda m: f'{m.group(1)}(env, {json.dumps(m.group(2))})',
                  cond, flags=re.S)
    cond = re.sub(r'\(\*.*?\*\)', '', cond, flags=re.S)
    cond = re.sub(r'\b(declared|defined|called)\s+"([^"]*)"',
                  r'\1(env, "\2")', cond)
    cond = re.sub(r'!(gate_[a-z_0-9]+)', r'env.\1', cond)  # OCaml deref
    cond = re.sub(r'(?<!env\.)\bdynamic\b', 'env.dynamic', cond)
    cond = re.sub(r'\bnot\s+', '!', cond)
    cond = " ".join(cond.split())
    for bad in (r"\bthen\b", r"\bbegin\b", r"\{\|", r'declared "',
                r'defined "', r'\bfun\b', r'List\.', r'!gate_'):
        if re.search(bad, cond):
            unhandled.append((lineno, f"cond leftover {bad!r}: {cond[:200]}"))
    return cond

def arg_transform(arg, lineno):
    arg = arg.strip()
    if re.fullmatch(r'_?\w+', arg):
        return arg
    m = re.fullmatch(r'\(\s*(.+?)\s*\)', arg)
    if m:
        inner = m.group(1)
        m2 = re.fullmatch(r'(\d+)\s*([+*])\s*(\w+)', inner)
        if m2:
            return f"({m2.group(1)} {m2.group(2)} {m2.group(3)})"
        m2 = re.fullmatch(r'(\w+)\s*([+*])\s*(\d+)', inner)
        if m2:
            return f"({m2.group(1)} {m2.group(2)} {m2.group(3)})"
        m2 = re.fullmatch(r'(\d+)\s*\*\s*\(\s*(\w+)\s*\+\s*(\d+)\s*\)', inner)
        if m2:
            return f"({m2.group(1)} * ({m2.group(2)} + {m2.group(3)}))"
        m2 = re.fullmatch(r'(\d+)\s*\+\s*(\d+)\s*\*\s*(\w+)', inner)
        if m2:
            return f"({m2.group(1)} + {m2.group(2)} * {m2.group(3)})"
        m2 = re.fullmatch(r'st\s+(\w+)', inner)
        if m2:
            return f"st({m2.group(1)})"
    m = re.fullmatch(r'coef\.\((\w+)\)\.\((\w+)\)', arg)
    if m:
        return f"coef[{m.group(1)} as usize][{m.group(2)} as usize]"
    unhandled.append((lineno, f"sprintf arg: {arg}"))
    return arg

def fmt_transform(fmt, arg, lineno):
    body = fmt[1:-1]
    if "{" in body or "}" in body:
        unhandled.append((lineno, f"sprintf braces {fmt}"))
    verbs = re.findall(r'%[%ds]', fmt)
    if any(v not in ("%%", "%d", "%s") for v in verbs) or \
       re.search(r'%(?![%ds])', fmt):
        unhandled.append((lineno, f"sprintf fmt {fmt}"))
    fmt2 = fmt.replace("%%", "\x00").replace("%d", "{}") \
              .replace("%s", "{}").replace("\x00", "%%")
    if arg is None:
        if verbs:
            unhandled.append((lineno, f"fmt verbs without arg {fmt}"))
        return f"e(buf, {fmt});"
    return f"e(buf, &format!({fmt2}, {arg_transform(arg, lineno)}));"

def stmt_transform(stmt, lineno):
    """One e/l/f/cc-call statement (no trailing ;) -> rattle or None."""
    stmt = stmt.strip()
    m = re.fullmatch(r'[el] ("(?:\\.|[^"\\])*")', stmt)
    if m:
        return f"e(buf, {m.group(1)});"
    m = re.fullmatch(r'f ("(?:\\.|[^"\\])*")\s*(.*)', stmt)
    if m:
        return fmt_transform(m.group(1), m.group(2) or None, lineno)
    m = re.fullmatch(r'e \(Printf\.sprintf ("(?:\\.|[^"\\])*") (.+)\)', stmt)
    if m:
        return fmt_transform(m.group(1), m.group(2), lineno)
    m = re.fullmatch(r'cc_qr (\d+) (\d+) (\d+) (\d+)', stmt)
    if m:
        return f"cc_qr(buf, {m.group(1)}, {m.group(2)}, {m.group(3)}, {m.group(4)});"
    m = re.fullmatch(r'cc_segment ("(?:\\.|[^"\\])*") ("(?:\\.|[^"\\])*") '
                     r'("(?:\\.|[^"\\])*")', stmt)
    if m:
        return f"cc_segment(buf, {m.group(1)}, {m.group(2)}, {m.group(3)});"
    m = re.fullmatch(r'cc_affine ("(?:\\.|[^"\\])*") ("(?:\\.|[^"\\])*") '
                     r'(?:\(Some ("(?:\\.|[^"\\])*")\)|None)', stmt)
    if m:
        y = f"Some({m.group(3)})" if m.group(3) else "None"
        return f"cc_affine(buf, {m.group(1)}, {m.group(2)}, {y});"
    return None

def split_stmts(text):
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

# Local generator lets in the gap: header line -> (fn signature,
# body range, extra closers after body). Body lines are transformed
# into the fn; header/st/in lines count as generator lines.
GENERATORS = {
    99254: ("pub fn cc_qr(buf: &mut String, a: i64, b: i64, c: i64, d: i64)",
            99256, 99283, 0,
            ["        fn st(i: i64) -> String {",
             '            format!("[rsp+{}]", 4 * i)',
             "        } // src 99255 let st"]),
    99612: ("pub fn cc_segment(buf: &mut String, suffix: &str, "
            "ptr_slot: &str, len_slot: &str)",
            99613, 99640, 0, []),
    100993: ("pub fn cc_affine(buf: &mut String, jac: &str, "
             "x_out: &str, y_out: Option<&str>)",
             100994, 101023, 2, []),  # close Some arm + match
}

def transform_range(a, b, out, stats, prefix):
    i = a
    while i <= b:
        raw_line = lines[i - 1]
        t = raw_line.strip()
        indent = raw_line[:len(raw_line) - len(raw_line.lstrip())]
        if not t:
            out.append(""); stats["blank"] += 1; i += 1; continue
        if i in GENERATORS:
            sig, ba, bb, closers, pre = GENERATORS[i]
            fn = [f"    // src {i} local let generator -> top-level fn",
                  f"    {sig} {{"]
            fn.extend(pre)
            transform_range(ba, bb, fn, stats, prefix)
            fn.extend(["        }"] * closers)
            fn.append("    }")
            helper_fns.append("\n".join(fn))
            out.append(f"{indent}// {sig.split('(')[0].split()[-1]} "
                       f"defined above (src {i}..{bb + 1})")
            # header + pre-body let lines + closing `in` line
            stats["generator_lines"] += (ba - i) + 1
            i = bb + 2  # skip `in`
            continue
        if i == 99406:  # let coef = [| [|..|]; .. |] in
            rows = []
            for j in range(99407, 99412):
                rows.append([int(x) for x in
                             re.findall(r'-?\d+', lines[j - 1])])
            assert all(len(r) == 5 for r in rows), rows
            lit = ", ".join("[" + ", ".join(str(x) for x in r) + "]"
                            for r in rows)
            out.append(f"{indent}let coef: [[i64; 5]; 5] = [{lit}];"
                       f" // src 99406..99412")
            stats["generator_lines"] += 7
            i = 99413; continue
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
            i = transform_if(i, b, out, stats, prefix, indent)
            continue
        m = re.fullmatch(r'for (\w+) = (\d+) to (\d+) do', t)
        if m:
            var, lo, hi = m.group(1), m.group(2), m.group(3)
            end = find_for_end(i, b)
            out.append(f"{indent}{{ // for {var} = {lo} to {hi} src {i}..{end}")
            out.append(f"{indent}    let mut {var}: i64 = {lo};")
            out.append(f"{indent}    while {var} <= {hi} {{")
            transform_range(i + 1, end - 1, out, stats, prefix)
            out.append(f"{indent}        {var} += 1;")
            out.append(f"{indent}    }}")
            out.append(f"{indent}}}")
            stats["generator_lines"] += 2  # for header + done;
            i = end + 1; continue
        if t == "match y_out with":
            out.append(f"{indent}match y_out {{")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "| None -> ()":
            out.append(f"{indent}    None => {{}}")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "| Some y ->":
            out.append(f"{indent}    Some(y) => {{")
            stats["code_transformed"] += 1; i += 1; continue
        if t in ("end;", "end"):
            out.append(f"{indent}}}")
            stats["code_transformed"] += 1; i += 1; continue
        if t == "else begin":
            out.append(f"{indent}}} else {{")
            stats["code_transformed"] += 1; i += 1; continue
        if re.match(r'[el] \{\|', t):
            content, eend, suffix = raw_at(i)
            name = add_template(content, i, eend, prefix)
            out.append(f"{indent}e(buf, {name}); // src {i}..{eend}")
            stats["template_span_lines"] += eend - i + 1
            if suffix in ("", ";"):
                pass
            elif suffix == "end;":
                out.append(f"{indent}}}")
            else:
                unhandled.append((i, f"raw suffix {suffix!r}"))
            i = eend + 1; continue
        if t in ("let l s = e s in",
                 "let f fmt = Printf.ksprintf e fmt in"):
            out.append(f"{indent}// {t} (l/f mapped to e/format! below)")
            stats["code_transformed"] += 1; i += 1; continue
        # helper let offset constants: let a = EXPR and b = EXPR in
        m = re.fullmatch(r'let (.+) in', t)
        if m and re.fullmatch(r'[\w ]+ = [\w +]+( and [\w ]+ = [\w +]+)*',
                              m.group(1)):
            for part in m.group(1).split(" and "):
                nm, expr = [x.strip() for x in part.split("=", 1)]
                out.append(f"{indent}let {nm}: i64 = {expr};")
            stats["code_transformed"] += 1; i += 1; continue
        stmts = split_stmts(t)
        done = []
        for s in stmts:
            r = stmt_transform(s, i)
            if r is None:
                done = None; break
            done.append(r)
        if done:
            for r in done:
                out.append(f"{indent}{r}")
            stats["code_transformed"] += 1; i += 1; continue
        unhandled.append((i, t[:200]))
        i += 1

def find_for_end(i, b):
    depth, j = 0, i
    while j <= b:
        t = lines[j - 1].strip()
        if re.match(r'[el] \{\|', t):
            _, eend, _ = raw_at(j)
            j = eend + 1; continue
        if re.fullmatch(r'for \w+ = \d+ to \d+ do', t):
            depth += 1
        elif t == "done;":
            depth -= 1
            if depth == 0:
                return j
        j += 1
    unhandled.append((i, "for without done;"))
    return b

def transform_if(i, b, out, stats, prefix, indent):
    first = lines[i - 1].strip()
    # if COND then <stmt> / else begin   (src 99460 shape)
    m = re.match(r'if (.+) then$', first)
    if m and i + 2 <= b and lines[i + 1].strip() == "else begin":
        r = stmt_transform(lines[i].strip().rstrip(";"), i + 1)
        if r is None:
            unhandled.append((i + 1, lines[i].strip()[:160]))
            r = "// unhandled"
        out.append(f"{indent}if {cond_transform(m.group(1), i)} {{ {r} }} else {{")
        stats["condition_lines"] += 3
        return i + 3
    # general: collect condition until `then begin` or the dtls
    # `then emit_dtls_server_asm e` + `else begin` shape
    j = i; parts = []
    while True:
        parts.append(lines[j - 1].strip())
        joined = "\n".join(parts)
        if re.search(r'\bthen begin\s*$', joined):
            m = re.match(r'if (.*)\s+then begin\s*$', joined, re.S)
            out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
            stats["condition_lines"] += j - i + 1
            return j + 1
        if re.search(r'\bthen emit_dtls_server_asm e\s*$', joined):
            assert lines[j].strip() == "else begin", (j, lines[j])
            m = re.match(r'if (.*)\s+then emit_dtls_server_asm e\s*$',
                         joined, re.S)
            out.append(f"{indent}if {cond_transform(m.group(1), i)} {{")
            out.append(f"{indent}    emit_dtls_server_asm(buf);"
                       f" // src {j}")
            out.append(f"{indent}}} else {{")
            stats["condition_lines"] += (j - i + 1) + 1  # + else begin
            return j + 2
        j += 1
        if j > b:
            unhandled.append((i, "unterminated if"))
            return j

gap_out = []
transform_range(GAP[0], GAP[1], gap_out, stats_gap, "TG")
helper_out = []
# helper header line 6968 accounted as generator; body 6969..9640
stats_helper["generator_lines"] += 1
transform_range(HELPER[0] + 1, HELPER[1], helper_out, stats_helper, "TD")

if unhandled:
    print("UNHANDLED (manual queue):")
    for n, s in unhandled:
        print(f"  {n}: {s}")
    sys.exit(1)

for label, (a, b), stats in (("gap", GAP, stats_gap),
                             ("helper", HELPER, stats_helper)):
    total = b - a + 1
    accounted = sum(stats.values())
    print(f"{label} {a}..{b} lines={total} accounted={accounted} "
          f"stats={stats}")
    assert accounted == total, (label, accounted, total)
print(f"templates={len(templates)} "
      f"(TG={counters['TG']} TD={counters['TD']}) template_bytes="
      f"{sum(t['bytes'] for t in templates)}")

# gate name lists (manifest record)
gap_text = "\n".join(lines[GAP[0] - 1:GAP[1]])
gate_lists = re.findall(r"exists_undef \{\|(.*?)\|\}", gap_text, re.S)
assert len(gate_lists) == 4, len(gate_lists)  # outer x2, dtls, inner
gate_manifest = [{"names": len(x.split()), "sha256": sha(x)}
                 for x in gate_lists]
print(f"gate lists: {[len(x.split()) for x in gate_lists]} names")

batch = []
batch.append("    // ---- gap+dtls templates (verbatim, sha in src/manifest.json) ----")
batch.extend(const_decls)
batch.append(f"    // ---- emit_dtls_server_asm src {HELPER[0]}..{HELPER[1]} ----")
batch.append("    pub fn emit_dtls_server_asm(buf: &mut String) {")
batch.extend(helper_out)
batch.append("    }")
batch.append("    // ---- ChaCha generator lets (src 99254/99612/100993) ----")
batch.extend(helper_fns)
batch.append(f"    // ---- emit_builtins mega-gate gap src {GAP[0]}..{GAP[1]} ----")
batch.append("    pub fn emit_mega_gap(buf: &mut String, env: &Env) {")
batch.extend(gap_out)
batch.append("        } // close src 97616 outer block locally "
             "(in source it continues into batch6 105328..)")
batch.append("    }")
batch_text = "\n".join(batch) + "\n"
(B / "src/batch_gap.rt").write_text(batch_text, encoding="utf-8")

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
        f'builtins::emit_mega_gap(&mut buf, &env); '
        f'println!(\"@@SCENARIO {name} {{}}\", buf.len()); '
        f'print!(\"{{}}\", buf); println!(\"\\n@@END {name}\"); }}')

prelude = (B / "src/prelude.rt").read_text(encoding="utf-8")
assert "//@@GAP@@" in prelude
app = prelude.replace(
    "    //@@GAP@@ (tools/transform.py inserts templates + emit_mega_gap here)",
    batch_text.rstrip("\n"))
app += "\n" + "\n".join(probe) + \
       "\n\nfn main() -> u8 {\n" + "\n".join(calls_main) + "\n    42\n}\n"
(B / "src/app.rt").write_text(app, encoding="utf-8")

manifest = {"range": f"emit_asm.ml:{GAP[0]}..{GAP[1]}",
            "helper_range": f"emit_asm.ml:{HELPER[0]}..{HELPER[1]} "
                            "(emit_dtls_server_asm)",
            "coordination": "batch4 56199..79496; batch5 "
                            "79497..97615; gap 97616..105327 "
                            "(7,712 lines); batch6 105328..125548; "
                            "with gap filled, 9641..125548 is "
                            "continuous; remaining 125549..145492 "
                            "(19,944 lines)",
            "gate_lists_outer_outer_dtls_inner": gate_manifest,
            "stats_gap": stats_gap, "stats_helper": stats_helper,
            "templates": templates}
(B / "src/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print(f"batch_gap.rt lines={batch_text.count(chr(10))} "
      f"app.rt lines={app.count(chr(10))} scenarios={len(calls_main)}")
print("transform OK, manual queue empty")

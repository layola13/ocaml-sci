#!/usr/bin/env python3
"""Extract verbatim asm raw-template blocks from emit_builtins (read-only
sart-wt/lib/emit_asm.ml) and assemble src/app.rt from src/core.rt.
OCaml {|...|} content is byte-identical asm text; rattle r#"..."# carries
it unchanged (asserted: no '"#' sequence inside any extracted block).
e adds one trailing newline in both languages, so emitted bytes match.
"""
import pathlib, hashlib
ROOT = pathlib.Path(__file__).parent.parent
SRC = pathlib.Path.home()/"workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")

def raw_at(start_line):
    """Content of the {|...|} literal whose {| is on start_line (1-based)."""
    i = start_line - 1
    assert "{|" in lines[i], (start_line, lines[i])
    buf = lines[i].split("{|", 1)[1]
    if "|}" in buf:
        return buf.split("|}", 1)[0], start_line
    parts = [buf]
    i += 1
    while "|}" not in lines[i]:
        parts.append(lines[i]); i += 1
    parts.append(lines[i].split("|}", 1)[0])
    return "\n".join(parts), i + 1

# (const name, start line of {|, expected first content prefix)
BLOCKS = [
    ("SIGPIPE_TAIL",   9831,  "    mov qword ptr [rsp+8], 0"),
    ("HEAP_ALLOC",     9984,  ".Lsa_heap_alloc:"),
    ("WIDE_MEMCPY",    11109, ".Lwide_memcpy:"),
    ("MATH_EXP_CORE",  11688, ".Lsa_math_exp_core:"),
    ("MATH_HYP_HEAD",  11715, "    sub rsp, 24"),
    ("MATH_HYP_TAIL",  11725, "    mov rax, 0x3fe0000000000000"),
    ("MATH_TANH",      11736, "sa_math_tanh:"),
    ("MATH_EXPM1_HEAD",11766, "sa_math_expm1:"),
    ("HMAC_SHA1_STUB", 67198, "sa_hmac_sha1:"),
    ("HMAC_SHA256_STUB",67201,"sa_hmac_sha256:"),
    ("HMAC_SHA512_STUB",67204,"sa_hmac_sha512:"),
    ("HMAC_CORE",      67206, ".Lhw_hmac:"),
]
decls, report = [], []
for name, start, prefix in BLOCKS:
    content, end = raw_at(start)
    assert content.startswith(prefix), (name, content[:60])
    assert '"#' not in content, name
    decls.append(f'    pub const {name}: &str = r#"{content}"#;')
    report.append((name, start, end, end-start+1, len(content),
                   hashlib.sha256(content.encode()).hexdigest()[:12]))
core = (ROOT/"src/core.rt").read_text(encoding="utf-8")
assert "/*@@TEMPLATES@@*/" in core
app = core.replace("/*@@TEMPLATES@@*/", "\n".join(decls))
(ROOT/"src/app.rt").write_text(app, encoding="utf-8")
tot_src = sum(r[3] for r in report)
print(f"app.rt lines={app.count(chr(10))+1} bytes={len(app.encode())}")
for r in report:
    print(f"{r[0]:18s} src {r[1]}..{r[2]} span={r[3]} content_bytes={r[4]} sha256[:12]={r[5]}")
print(f"extracted template span total={tot_src} source lines")

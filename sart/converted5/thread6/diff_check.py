#!/usr/bin/env python3
"""sart round5 thread6 differential vs OCaml original (sart-wt
read-only; built in /tmp).

Caliber: SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no (those passes
not converted yet). Relax ON both sides (round5 grafted relax_text;
no SA_NO_REL8). Everything else shipping defaults.

Per sample (hello, fib, args8, alloc):
 1. whole .s sizes, common prefix/suffix, middle (remaining) sizes
    and first-diff context -- the byte-approach quantification.
 2. builtins segment (sa_text_begin..first user fn): sart prefix?
 3. per-function chunk byte comparison.
 4. run sart .s / OCaml .s / sart --emit-obj .o: stdout+rc equal.
 5. obj_encode: OCaml encode_string(sart .s) vs sart .o identical
    (relax on); also OCaml encode_string(OCaml .s) size for scale.
"""
import hashlib, os, pathlib, shutil, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
# Reuse round4 oracle build when present: verified lib/+bin/
# byte-identical to sart-wt (diff -rq empty); fresh dune build of
# the copy failed in lib/sci.a archiving on this machine.
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")
if not (TMP / "_build/default/bin/main.exe").exists():
    TMP = pathlib.Path("/tmp/sart-r5t6-ocaml")
ENV = dict(os.environ, SA_NO_INLINE="1", SA_NO_CONSTPROP="1",
           SA_DCE="no")
ENV.pop("SA_NO_REL8", None)

def run(cmd, env=None, cwd=None):
    return subprocess.run(cmd, capture_output=True, text=True,
                          env=env, cwd=cwd)

def build_ocaml():
    exe = TMP / "_build/default/bin/main.exe"
    if exe.exists():
        return exe
    if TMP.exists():
        shutil.rmtree(TMP)
    TMP.mkdir(parents=True)
    for d in ["lib", "bin"]:
        shutil.copytree(WT / d, TMP / d)
    shutil.copy(WT / "dune-project", TMP / "dune-project")
    p = run(["dune", "build", "bin/main.exe"], cwd=TMP)
    (B / "logs/ocaml_build.log").write_text(p.stdout + p.stderr)
    assert p.returncode == 0, (p.stdout + p.stderr)[-4000:]
    return exe

def fn_chunk(asm, label):
    lines = asm.splitlines(keepends=True)
    start = None
    for i, l in enumerate(lines):
        if l.rstrip("\n") == label + ":":
            start = i
            while start > 0 and lines[start - 1].startswith(
                    ("    .globl ", "    .weak ", "    .type ")):
                start -= 1
            break
    if start is None:
        return None
    for j in range(start, len(lines)):
        if lines[j].rstrip("\n") == "    ret":
            return "".join(lines[start:j + 1])
    return None

_enc_bin = None
def ocaml_encode(spath):
    global _enc_bin
    if _enc_bin is None:
        d = TMP / "enc"
        d.mkdir(exist_ok=True)
        for f in ["obj_parse.ml", "obj_encode.ml"]:
            shutil.copy(WT / "lib" / f, d / f)
        (d / "main.ml").write_text(
            "let () =\n"
            "  let ic = open_in_bin Sys.argv.(1) in\n"
            "  let s = really_input_string ic (in_channel_length ic) in\n"
            "  close_in ic;\n"
            "  match Obj_encode.encode_string s with\n"
            "  | Ok bytes -> output_string stdout bytes\n"
            "  | Error e -> prerr_endline e; exit 1\n")
        p = run(["ocamlopt", "-o", "enc", "obj_parse.ml",
                 "obj_encode.ml", "main.ml"], cwd=d)
        assert p.returncode == 0, p.stderr[-3000:]
        _enc_bin = d / "enc"
    p = subprocess.run([str(_enc_bin), str(spath)],
                       capture_output=True, env=ENV)
    assert p.returncode == 0, p.stderr[:500]
    return p.stdout

def main():
    ocaml_sa = build_ocaml()
    print(f"ocaml sa: {ocaml_sa}")
    (B / "diff").mkdir(exist_ok=True)
    fails = 0
    for sample, fns in [("hello", ["sa_f_main"]),
                        ("fib", ["sa_f_fib", "sa_f_main"]),
                        ("args8", ["sa_f_sum8", "sa_f_main"]),
                        ("alloc", ["sa_f_main"])]:
        src = B / f"samples/{sample}.sa"
        p = run([str(B / "bin/sa"), "build-asm", str(src),
                 "-o", str(B / f"diff/{sample}.sart.s"),
                 "--emit-obj", str(B / f"diff/{sample}.sart_enc.o")],
                env=ENV)
        assert p.returncode == 0, p.stderr
        p = run([str(ocaml_sa), "build-asm", str(src),
                 "-o", str(B / f"diff/{sample}.ocaml.s")], env=ENV)
        assert p.returncode == 0, p.stderr
        sart_s = (B / f"diff/{sample}.sart.s").read_text()
        ocaml_s = (B / f"diff/{sample}.ocaml.s").read_text()
        n = min(len(sart_s), len(ocaml_s))
        pre = next((i for i in range(n) if sart_s[i] != ocaml_s[i]), n)
        suf = 0
        while (suf < n - pre
               and sart_s[len(sart_s) - 1 - suf]
               == ocaml_s[len(ocaml_s) - 1 - suf]):
            suf += 1
        print(f"[{sample}] .s sart={len(sart_s)}B ocaml={len(ocaml_s)}B "
              f"delta={len(ocaml_s)-len(sart_s)}B common_prefix={pre}B "
              f"common_suffix={suf}B "
              f"mid_sart={len(sart_s)-pre-suf}B "
              f"mid_ocaml={len(ocaml_s)-pre-suf}B")
        print(f"  sart@diff: {sart_s[pre:pre+100]!r}")
        print(f"  ocaml@diff: {ocaml_s[pre:pre+100]!r}")
        def builtins_seg(asm):
            i = asm.index("sa_text_begin:\n") + len("sa_text_begin:\n")
            j = asm.index("    .globl sa_f_")
            return asm[i:j]
        bs, bo = builtins_seg(sart_s), builtins_seg(ocaml_s)
        print(f"  builtins: sart={len(bs)}B ocaml={len(bo)}B "
              f"sart_is_prefix={bo.startswith(bs)} "
              f"builtins_remaining={len(bo)-len(bs)}B")
        for fn in fns:
            a, b = fn_chunk(sart_s, fn), fn_chunk(ocaml_s, fn)
            same = a == b
            print(f"  fn {fn}: sart={len(a) if a else 0}B "
                  f"ocaml={len(b) if b else 0}B identical={same}")
            if not same:
                fails += 1
                (B / f"diff/{sample}.{fn}.sart.txt").write_text(a or "")
                (B / f"diff/{sample}.{fn}.ocaml.txt").write_text(b or "")
        results = {}
        for tag, spath in [("sart", B / f"diff/{sample}.sart.s"),
                           ("ocaml", B / f"diff/{sample}.ocaml.s")]:
            o, exe = B / f"diff/{sample}.{tag}.o", B / f"diff/{sample}.{tag}"
            assert run(["as", "-o", str(o), str(spath)]).returncode == 0
            assert run(["ld", "-o", str(exe), str(o)]).returncode == 0
            r = run([str(exe)])
            results[tag] = (r.returncode, r.stdout)
        exe = B / f"diff/{sample}.sart_enc"
        assert run(["ld", "-o", str(exe),
                    str(B / f"diff/{sample}.sart_enc.o")]).returncode == 0
        r = run([str(exe)])
        results["sart_enc"] = (r.returncode, r.stdout)
        print(f"  run: {results}")
        if len(set(results.values())) != 1:
            fails += 1
        enc = ocaml_encode(B / f"diff/{sample}.sart.s")
        sart_o = (B / f"diff/{sample}.sart_enc.o").read_bytes()
        same = enc == sart_o
        enc_ocaml = ocaml_encode(B / f"diff/{sample}.ocaml.s")
        print(f"  obj_encode(relax on): sart={len(sart_o)}B "
              f"ocaml_on_sart_s={len(enc)}B "
              f"sha_sart={hashlib.sha256(sart_o).hexdigest()[:12]} "
              f"sha_ocaml={hashlib.sha256(enc).hexdigest()[:12]} "
              f"identical={same} ocaml_on_ocaml_s={len(enc_ocaml)}B")
        if not same:
            fails += 1
    print(f"diff fails={fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())

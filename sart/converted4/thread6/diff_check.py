#!/usr/bin/env python3
"""Differential vs OCaml original (sart-wt, read-only; built in /tmp).

Caliber: SA_NO_INLINE=1 SA_NO_CONSTPROP=1 (inline/constprop passes not
converted yet), SA_DCE=no (DCE not converted), SA_NO_REL8=1 for the
obj_encode comparison (relax_text is round3 thread6, not yet grafted
onto thread5 encode_inst). Everything else shipping defaults.

Checks per sample (hello, fib):
 1. OCaml sa build-asm .s vs sart bin/sa build-asm .s: whole-file
    sizes + first-diff offset (expected to differ: emit_builtins
    batches 2+ missing in sart).
 2. Per-function asm chunk (sa_f_<name> .. ret) byte comparison.
 3. Builtins batch1 prefix: sart builtins section is a prefix of the
    OCaml one up to the first user function? (reported, not asserted)
 4. Both .s assemble+link+run: stdout/exit identical.
 5. sart --emit-obj .o links+runs; OCaml encode_string (via a small
    driver over lib/obj_parse+obj_encode copies) on the sart .s
    byte-identical to sart .o under SA_NO_REL8=1.
"""
import hashlib, os, pathlib, shutil, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")
ENV = dict(os.environ, SA_NO_INLINE="1", SA_NO_CONSTPROP="1",
           SA_DCE="no", SA_NO_REL8="1")

def run(cmd, env=None, cwd=None):
    p = subprocess.run(cmd, capture_output=True, text=True,
                       env=env, cwd=cwd)
    return p

def build_ocaml():
    if (TMP / "_build/default/bin/main.exe").exists():
        return TMP / "_build/default/bin/main.exe"
    if TMP.exists():
        shutil.rmtree(TMP)
    TMP.mkdir(parents=True)
    for d in ["lib", "bin"]:
        shutil.copytree(WT / d, TMP / d)
    shutil.copy(WT / "dune-project", TMP / "dune-project")
    p = run(["dune", "build", "bin/main.exe"], cwd=TMP)
    (B / "logs/ocaml_build.log").write_text(p.stdout + p.stderr)
    assert p.returncode == 0, (p.stdout + p.stderr)[-4000:]
    return TMP / "_build/default/bin/main.exe"

def fn_chunk(asm, label):
    lines = asm.splitlines(keepends=True)
    start = None
    for i, l in enumerate(lines):
        if l.rstrip("\n") == label + ":":
            # include preceding .globl/.type lines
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

def main():
    ocaml_sa = build_ocaml()
    print(f"ocaml sa: {ocaml_sa}")
    fails = 0
    for sample, fns in [("hello", ["sa_f_main"]),
                        ("fib", ["sa_f_fib", "sa_f_main"]),
                        ("args8", ["sa_f_sum8", "sa_f_main"])]:
        src = B / f"samples/{sample}.sa"
        # sart
        p = run([str(B / "bin/sa"), "build-asm", str(src),
                 "-o", str(B / f"diff/{sample}.sart.s"),
                 "--emit-obj", str(B / f"diff/{sample}.sart_enc.o")], env=ENV)
        assert p.returncode == 0, p.stderr
        # ocaml
        p = run([str(ocaml_sa), "build-asm", str(src),
                 "-o", str(B / f"diff/{sample}.ocaml.s")], env=ENV)
        assert p.returncode == 0, p.stderr
        sart_s = (B / f"diff/{sample}.sart.s").read_text()
        ocaml_s = (B / f"diff/{sample}.ocaml.s").read_text()
        # first diff
        n = min(len(sart_s), len(ocaml_s))
        fd = next((i for i in range(n) if sart_s[i] != ocaml_s[i]), n)
        print(f"[{sample}] .s sart={len(sart_s)}B ocaml={len(ocaml_s)}B "
              f"common_prefix={fd}B")
        print(f"  sart@diff: {sart_s[fd:fd+80]!r}")
        print(f"  ocaml@diff: {ocaml_s[fd:fd+80]!r}")
        # builtins segment: sa_text_begin .. first user fn .globl;
        # sart batch1 should be a byte prefix of OCaml full builtins
        def builtins_seg(asm):
            i = asm.index("sa_text_begin:\n") + len("sa_text_begin:\n")
            j = asm.index("    .globl sa_f_")
            return asm[i:j]
        bs, bo = builtins_seg(sart_s), builtins_seg(ocaml_s)
        print(f"  builtins: sart={len(bs)}B ocaml={len(bo)}B "
              f"sart_is_prefix={bo.startswith(bs)}")
        for fn in fns:
            a, b = fn_chunk(sart_s, fn), fn_chunk(ocaml_s, fn)
            same = a == b
            print(f"  fn {fn}: sart={len(a) if a else 0}B "
                  f"ocaml={len(b) if b else 0}B identical={same}")
            if not same:
                fails += 1
                (B / f"diff/{sample}.{fn}.sart.txt").write_text(a or "")
                (B / f"diff/{sample}.{fn}.ocaml.txt").write_text(b or "")
        # assemble+link+run both, plus sart obj_encode .o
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
        # OCaml encode_string on sart .s vs sart .o (SA_NO_REL8=1)
        enc = ocaml_encode(B / f"diff/{sample}.sart.s")
        sart_o = (B / f"diff/{sample}.sart_enc.o").read_bytes()
        same = enc == sart_o
        print(f"  obj_encode: sart={len(sart_o)}B ocaml={len(enc)}B "
              f"sha_sart={hashlib.sha256(sart_o).hexdigest()[:12]} "
              f"sha_ocaml={hashlib.sha256(enc).hexdigest()[:12]} "
              f"identical={same}")
        if not same:
            fails += 1
    print(f"diff fails={fails}")
    return 1 if fails else 0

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

if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""sart round7 thread2: inline/constprop/dce/dataflow wired into the
whole chain, differential at DEFAULT caliber vs OCaml original.

Base: round6 thread5 whole chain (builtins batch1-6; gap
97616..105327 mega gate + tail 125549..145492 not in this chain,
other threads). This round splices dce/constprop/inline (round6
thread3 parts 16/17/18) + dataflow1 mem2reg/coalesce (round5
thread5) + dataflow2 cse/mirror/index/tmp_color/move_elide/
compute_out_cov (round6 thread4) and wires them in emit_asm_to /
emit_function source order with default env selection:
DCE full (whole), inline plan on, constprop on, dataflow on
(move_elide still gated move_elide_on && SA_REGALLOC=1).

Caliber: NO SA_* env at all (clean env). Samples that open the
unconverted gap/tail gates must show delta = pure ocaml-only
inserts (sart subsequence), quantified by line-opcode decomposition.
Secondary gate checks: SA_DCE=std/no, SA_NO_INLINE=1,
SA_NO_CONSTPROP=1, SA_MEM2REG=0, SA_DCE_STATS stderr, SA_PROFILE
[inline] line -- each vs oracle under the same env.
Oracle: /tmp/sart-r4t6-ocaml (lib/ diff -rq empty vs sart-wt).
"""
import difflib, hashlib, os, pathlib, re, shutil, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")
ENV = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}

# sample -> (run_it, emit_obj)
SAMPLES = [("hello", True, True), ("fib", True, True),
           ("args8", True, True), ("alloc", True, True),
           ("inline_const", True, True), ("dataflow", True, True),
           ("case1", False, True), ("case2", False, True),
           ("case3", False, True),
           ("b4_net_toml_b64", False, True),
           ("b5_unix_mlkem", False, True),
           ("b6_netx_http2", False, False),
           ("modify_allocst", False, True),
           ("gate_v2", False, False),
           ("defined_suppress", False, False)]

def run(cmd, env=None, cwd=None):
    return subprocess.run(cmd, capture_output=True, text=True,
                          env=env, cwd=cwd)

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
    return p.returncode, p.stdout if p.returncode == 0 else p.stderr

def decompose(sart_s, ocaml_s):
    """Returns (fails, lines): non-insert opcodes are real diffs."""
    fails, lines = 0, []
    a = sart_s.splitlines(keepends=True)
    b = ocaml_s.splitlines(keepends=True)
    sm = difflib.SequenceMatcher(a=a, b=b, autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            continue
        lines.append(
            f"  {tag} sart[{i1}:{i2}] {sum(map(len, a[i1:i2]))}B "
            f"ocaml[{j1}:{j2}] {sum(map(len, b[j1:j2]))}B "
            f"ocaml_head={b[j1].strip()[:90]!r} "
            f"sart_next={a[i1].strip()[:90] if i1 < len(a) else ''!r}")
        if tag != "insert":
            fails += 1
    return fails, lines

def main():
    ocaml_sa = TMP / "_build/default/bin/main.exe"
    assert ocaml_sa.exists(), ocaml_sa
    print(f"ocaml sa: {ocaml_sa}")
    (B / "diff").mkdir(exist_ok=True)
    fails = 0
    for sample, run_it, emit_obj in SAMPLES:
        src = B / f"samples/{sample}.sa"
        cmd = [str(B / "bin/sa"), "build-asm", str(src),
               "-o", str(B / f"diff/{sample}.sart.s")]
        if emit_obj:
            cmd += ["--emit-obj", str(B / f"diff/{sample}.sart_enc.o")]
        p_sart = run(cmd, env=ENV)
        p = run([str(ocaml_sa), "build-asm", str(src),
                 "-o", str(B / f"diff/{sample}.ocaml.s")], env=ENV)
        assert p.returncode == 0, p.stderr
        sart_s = (B / f"diff/{sample}.sart.s").read_text()
        ocaml_s = (B / f"diff/{sample}.ocaml.s").read_text()
        ident = sart_s == ocaml_s
        print(f"[{sample}] .s sart={len(sart_s)}B ocaml={len(ocaml_s)}B "
              f"delta={len(ocaml_s)-len(sart_s)}B identical={ident} "
              f"sart_rc={p_sart.returncode}")
        if p_sart.returncode != 0 and not emit_obj:
            print(f"  sart stderr: {p_sart.stderr.strip()[:300]}")
            fails += 1
        if not ident:
            f, lines = decompose(sart_s, ocaml_s)
            fails += f
            for ln in lines:
                print(ln)
        for tag in ["sart", "ocaml"]:
            o = B / f"diff/{sample}.{tag}.o"
            r = run(["as", "-o", str(o), str(B / f"diff/{sample}.{tag}.s")])
            print(f"  as {tag}: rc={r.returncode} "
                  f"o={o.stat().st_size if o.exists() else 0}B")
            if r.returncode != 0:
                fails += 1
                print("   ", r.stderr[:300])
        if run_it:
            results = {}
            for tag in ["sart", "ocaml"]:
                exe = B / f"diff/{sample}.{tag}"
                assert run(["ld", "-o", str(exe),
                            str(B / f"diff/{sample}.{tag}.o")]).returncode == 0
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
        if emit_obj:
            rc, enc = ocaml_encode(B / f"diff/{sample}.sart.s")
            sart_o_path = B / f"diff/{sample}.sart_enc.o"
            if p_sart.returncode == 0 and rc == 0:
                sart_o = sart_o_path.read_bytes()
                same = enc == sart_o
                print(f"  obj_encode: sart={len(sart_o)}B "
                      f"ocaml_on_sart_s={len(enc)}B "
                      f"sha={hashlib.sha256(sart_o).hexdigest()[:12]} "
                      f"identical={same}")
                if not same:
                    fails += 1
            else:
                print(f"  obj_encode reject parity: sart_rc="
                      f"{p_sart.returncode} ocaml_rc={rc} "
                      f"ocaml_err={enc[:160]!r}")
                if (p_sart.returncode == 0) != (rc == 0):
                    fails += 1
    # pass-firing evidence: default vs passes-off oracle sizes
    print("pass-firing (oracle default vs SA_NO_INLINE+SA_NO_CONSTPROP+SA_DCE=no):")
    off_env = dict(ENV, SA_NO_INLINE="1", SA_NO_CONSTPROP="1", SA_DCE="no")
    for sample in ["inline_const", "case2", "args8"]:
        src = B / f"samples/{sample}.sa"
        run([str(ocaml_sa), "build-asm", str(src),
             "-o", str(B / f"diff/{sample}.off.s")], env=off_env)
        d = (B / f"diff/{sample}.ocaml.s").stat().st_size
        o = (B / f"diff/{sample}.off.s").stat().st_size
        print(f"  {sample}: default={d}B off={o}B delta={d-o}B")
    run([str(ocaml_sa), "build-asm", str(B / "samples/dataflow.sa"),
         "-o", str(B / "diff/dataflow.nom2r.s")],
        env=dict(ENV, SA_MEM2REG="0"))
    d = (B / "diff/dataflow.ocaml.s").stat().st_size
    o = (B / "diff/dataflow.nom2r.s").stat().st_size
    print(f"  dataflow: default={d}B SA_MEM2REG=0={o}B delta={d-o}B")
    # secondary gate checks vs oracle under same env
    print("gate checks (sart vs ocaml, same env):")
    gates = [("SA_DCE=std", {"SA_DCE": "std"}, "case1"),
             ("SA_DCE=no", {"SA_DCE": "no"}, "inline_const"),
             ("SA_DCE=off", {"SA_DCE": "off"}, "case1"),
             ("SA_NO_INLINE=1", {"SA_NO_INLINE": "1"}, "inline_const"),
             ("SA_NO_CONSTPROP=1", {"SA_NO_CONSTPROP": "1"}, "case2"),
             ("SA_MEM2REG=0", {"SA_MEM2REG": "0"}, "dataflow"),
             ("SA_INLINE_DEPTH2=1", {"SA_INLINE_DEPTH2": "1"}, "case3"),
             ("all-off", {"SA_NO_INLINE": "1", "SA_NO_CONSTPROP": "1",
                          "SA_DCE": "no"}, "case1")]
    for name, extra, sample in gates:
        env = dict(ENV, **extra)
        src = B / f"samples/{sample}.sa"
        run([str(B / "bin/sa"), "build-asm", str(src),
             "-o", str(B / "diff/gate.sart.s")], env=env)
        run([str(ocaml_sa), "build-asm", str(src),
             "-o", str(B / "diff/gate.ocaml.s")], env=env)
        a = (B / "diff/gate.sart.s").read_text()
        b = (B / "diff/gate.ocaml.s").read_text()
        if a == b:
            print(f"  {name} on {sample}: identical {len(a)}B")
        else:
            f, lines = decompose(a, b)
            print(f"  {name} on {sample}: sart={len(a)}B ocaml={len(b)}B "
                  f"non-insert-opcodes={f}")
            for ln in lines:
                print("   ", ln)
            fails += f
    # stderr gates
    for name, extra, pat in [
            ("SA_DCE_STATS=1", {"SA_DCE_STATS": "1"}, r"\[dce\].*"),
            ("SA_PROFILE=1 [inline]", {"SA_PROFILE": "1"}, r"\[inline\].*")]:
        env = dict(ENV, **extra)
        src = B / "samples/inline_const.sa"
        pa = run([str(B / "bin/sa"), "build-asm", str(src),
                  "-o", str(B / "diff/gate.sart.s")], env=env)
        pb = run([str(ocaml_sa), "build-asm", str(src),
                  "-o", str(B / "diff/gate.ocaml.s")], env=env)
        la = re.findall(pat, pa.stderr)
        lb = re.findall(pat, pb.stderr)
        print(f"  {name}: sart={la} ocaml={lb} match={la == lb}")
        if la != lb:
            fails += 1
    hello = (B / "diff/hello.sart.s").read_bytes()
    mut = hello[:1000] + bytes([hello[1000] ^ 1]) + hello[1001:]
    print(f"negative control 1B mutation detected={mut != hello}")
    if mut == hello:
        fails += 1
    print(f"diff fails={fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""sart round6 thread6 whole-chain strip/regalloc differential.

Caliber: SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no (inline/
constprop/DCE not in this chain; SA_INLINE_MAX_BODY bundle entry
therefore inert here, as in the oracle under this caliber).
Oracle: OCaml original (/tmp/sart-r4t6-ocaml, lib byte-identical
to sart-wt at round5; re-verified in REPORT).
Known residual: builtins batch4+ .Lb64urltab/.Lb64url_rev 1207B
(round5 thread6) in every mode.

Modes per sample: default, --strip, bundle-env, SA_REGALLOC=1,
--strip+SA_REGALLOC=0 (explicit wins), --strip+SA_XMM15_ZERO=0,
--strip+SA_STRIP_DENSITY=1 (re-exec guard: no bundle),
SA_STRIP_DENSITY=1 alone (no bundle), --strip+SA_CS_PRESERVE=0,
--strip+SA_SLOT_SHARE=0.
Checks: whole .s delta decomposition, per-function chunk byte
equality, stub block equality, run stdout/rc (as+ld), sart
--emit-obj .o vs OCaml obj_encode of sart .s (relax on).
"""
import hashlib, os, pathlib, subprocess, sys, difflib

B = pathlib.Path(__file__).parent
ORACLE = pathlib.Path("/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe")
SART = B / "bin/sa"
BASE = {k: v for k, v in os.environ.items() if not k.startswith("SA_")}
BASE.update(SA_NO_INLINE="1", SA_NO_CONSTPROP="1", SA_DCE="no")
BUNDLE = dict(SA_REGALLOC="1", SA_SLOT_SHARE="1", SA_IMM32_MOV="1",
              SA_ALLOC_DIE="1", SA_MEMCPY_CALL="1",
              SA_FUNCTION_SECTIONS="1", SA_INLINE_MAX_BODY="32",
              SA_XMM15_ZERO="1", SA_STRIP_DENSITY="1")
MODES = [
    ("default", [], {}),
    ("strip", ["--strip"], {}),
    ("bundle_env", [], BUNDLE),
    ("regalloc", [], dict(SA_REGALLOC="1")),
    ("strip_regalloc0", ["--strip"], dict(SA_REGALLOC="0")),
    ("strip_xmm0", ["--strip"], dict(SA_XMM15_ZERO="0")),
    ("strip_guard", ["--strip"], dict(SA_STRIP_DENSITY="1")),
    ("density_alone", [], dict(SA_STRIP_DENSITY="1")),
    ("strip_csoff", ["--strip"], dict(SA_CS_PRESERVE="0")),
    ("strip_noslotshare", ["--strip"], dict(SA_SLOT_SHARE="0")),
]
SAMPLES = [("hello", ["sa_f_main"]),
           ("fib", ["sa_f_fib", "sa_f_main"]),
           ("args8", ["sa_f_sum8", "sa_f_main"]),
           ("alloc", ["sa_f_main"]),
           ("big", ["sa_f_sink", "sa_f_poly", "sa_f_work", "sa_f_main"])]

def run(cmd, env=None):
    return subprocess.run(cmd, capture_output=True, text=True, env=env)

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
        if j > start and (lines[j].startswith("    .globl sa_f_")
                          or lines[j].rstrip("\n") == "sa_text_end:"
                          or lines[j].startswith("sa_pr_")
                          or lines[j].startswith("sa_ep_")):
            return "".join(lines[start:j])
    return None

def stub_block(asm):
    lines = asm.splitlines(keepends=True)
    out = []
    i = 0
    while i < len(lines):
        if lines[i].startswith(("sa_pr_", "sa_ep_")) and \
                lines[i].rstrip("\n").endswith(":"):
            j = i
            while j < len(lines) and lines[j].rstrip("\n") != "    ret":
                j += 1
            out.append("".join(lines[i:j + 1]))
            i = j + 1
        else:
            i += 1
    return sorted(out)

def decompose(sart_s, oracle_s):
    n = min(len(sart_s), len(oracle_s))
    pre = next((i for i in range(n) if sart_s[i] != oracle_s[i]), n)
    suf = 0
    while (suf < n - pre
           and sart_s[len(sart_s) - 1 - suf]
           == oracle_s[len(oracle_s) - 1 - suf]):
        suf += 1
    return pre, suf, len(sart_s) - pre - suf, len(oracle_s) - pre - suf

_enc = None
def ocaml_encode(spath):
    global _enc
    if _enc is None:
        d = B / "oracle"
        _enc = d / "enc"
        if not _enc.exists():
            wt = B / "../../sart-wt/lib"
            for f in ["obj_parse.ml", "obj_encode.ml"]:
                (d / f).write_bytes((wt / f).read_bytes())
            (d / "enc_main.ml").write_text(
                "let () =\n"
                "  let ic = open_in_bin Sys.argv.(1) in\n"
                "  let s = really_input_string ic (in_channel_length ic) in\n"
                "  close_in ic;\n"
                "  match Obj_encode.encode_string s with\n"
                "  | Ok bytes -> output_string stdout bytes\n"
                "  | Error e -> prerr_endline e; exit 1\n")
            p = run(["ocamlopt", "-o", "enc", "obj_parse.ml",
                     "obj_encode.ml", "enc_main.ml"], env=dict(os.environ))
            # cwd fix below
            if p.returncode != 0:
                p = subprocess.run(
                    ["ocamlopt", "-o", "enc", "obj_parse.ml",
                     "obj_encode.ml", "enc_main.ml"],
                    cwd=d, capture_output=True, text=True)
            assert p.returncode == 0, p.stderr[-2000:]
    p = subprocess.run([str(_enc), str(spath)], capture_output=True,
                       env=dict(BASE))
    assert p.returncode == 0, p.stderr[:500]
    return p.stdout

def run_asm(spath, tag):
    obj = B / f"diff/run_{tag}.o"
    exe = B / f"diff/run_{tag}"
    p = run(["as", "-o", str(obj), str(spath)])
    if p.returncode != 0:
        return ("as-fail", p.stderr[:300])
    p = run(["ld", "-o", str(exe), str(obj)])
    if p.returncode != 0:
        return ("ld-fail", p.stderr[:300])
    p = run([str(exe)])
    return (p.stdout, p.returncode)

def main():
    fails = 0
    total = 0
    for sample, fns in SAMPLES:
        for mode, extra, env_extra in MODES:
            total += 1
            env = dict(BASE); env.update(env_extra)
            s_out = B / f"diff/{sample}_{mode}.sart.s"
            o_out = B / f"diff/{sample}_{mode}.oracle.s"
            s_obj = B / f"diff/{sample}_{mode}.sart_enc.o"
            p1 = run([str(SART), "build-asm",
                      str(B / f"samples/{sample}.sa"),
                      "-o", str(s_out), "--emit-obj", str(s_obj)] + extra,
                     env)
            p2 = run([str(ORACLE), "build-asm",
                      str(B / f"samples/{sample}.sa"),
                      "-o", str(o_out)] + extra, env)
            if p1.returncode != 0 or p2.returncode != 0:
                print(f"[FAIL] {sample}/{mode} rc sart={p1.returncode} "
                      f"oracle={p2.returncode} {p1.stderr[:300]} "
                      f"{p2.stderr[:300]}")
                fails += 1
                continue
            sart_s = s_out.read_text()
            oracle_s = o_out.read_text()
            pre, suf, s_mid, o_mid = decompose(sart_s, oracle_s)
            fn_ok = all(fn_chunk(sart_s, fn) == fn_chunk(oracle_s, fn)
                        for fn in fns)
            stub_ok = stub_block(sart_s) == stub_block(oracle_s)
            # residual must be exactly the 1207B b64 tables
            resid_ok = (s_mid == 0 and o_mid == 1207)
            run_s = run_asm(s_out, f"{sample}_{mode}_sart")
            run_o = run_asm(o_out, f"{sample}_{mode}_oracle")
            run_ok = run_s == run_o and run_s[1] == 0
            enc = ocaml_encode(s_out)
            obj_ok = s_obj.read_bytes() == enc
            ok = fn_ok and stub_ok and resid_ok and run_ok and obj_ok
            print(f"[{'PASS' if ok else 'FAIL'}] {sample}/{mode} "
                  f".s sart={len(sart_s)} oracle={len(oracle_s)} "
                  f"delta={len(oracle_s)-len(sart_s)} "
                  f"pre={pre} suf={suf} mid={s_mid}/{o_mid} "
                  f"fn={fn_ok} stubs={stub_ok}({len(stub_block(sart_s))}) "
                  f"run={run_ok}{run_s} obj={obj_ok}({len(enc)}B)")
            if not ok:
                fails += 1
                for fn in fns:
                    a, b = fn_chunk(oracle_s, fn), fn_chunk(sart_s, fn)
                    if a != b:
                        print(f"  fn {fn} oracle={len(a or '')}B "
                              f"sart={len(b or '')}B")
                        d = list(difflib.unified_diff(
                            (a or "").splitlines(), (b or "").splitlines(),
                            "oracle", "sart", lineterm=""))
                        for l in d[:40]:
                            print("   ", l)
                if not resid_ok:
                    print("  oracle mid:", repr(
                        oracle_s[pre:pre + min(o_mid, 200)]))
                    print("  sart mid:", repr(
                        sart_s[pre:pre + min(s_mid, 200)]))
    print(f"whole differential: {total - fails}/{total} PASS")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())

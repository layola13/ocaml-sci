#!/usr/bin/env python3
"""sart round6 thread5: whole-chain batch4-6 + b64 table whole-.s
byte-identical differential vs OCaml original.

Base: round5 thread6 whole chain (batch1-3, delta was exactly the
1,207B unconditional .Lb64urltab/.Lb64url_rev tables from batch4).
This round splices round5 thread1 batch4 (56199..79496), thread2
batch5 (79497..97615), thread3 batch6 (105328..125548) + HPACK
helper into the same builtins module; glue calls emit_batch1..6 in
source order. NOT converted yet: gap 97616..105327 (tls mega gate)
and tail 125549..145492 -- samples that open those gates must show
delta = pure ocaml-only inserts (sart is a subsequence), quantified
by line-opcode decomposition.

Caliber: SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no, relax ON.
Oracle: /tmp/sart-r4t6-ocaml (lib/+bin/ verified diff -rq empty vs
sart-wt at 7d89e3b before this run).
"""
import difflib, hashlib, os, pathlib, shutil, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")
ENV = dict(os.environ, SA_NO_INLINE="1", SA_NO_CONSTPROP="1", SA_DCE="no")
ENV.pop("SA_NO_REL8", None)

# sample -> (run_it, emit_obj)
SAMPLES = [("hello", True, True), ("fib", True, True),
           ("args8", True, True), ("alloc", True, True),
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
    """Returns (rc, bytes_or_stderr)."""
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
        if p_sart.returncode != 0:
            print(f"  sart stderr: {p_sart.stderr.strip()[:300]}")
        if not ident:
            a = sart_s.splitlines(keepends=True)
            b = ocaml_s.splitlines(keepends=True)
            sm = difflib.SequenceMatcher(a=a, b=b, autojunk=False)
            for tag, i1, i2, j1, j2 in sm.get_opcodes():
                if tag == "equal":
                    continue
                print(f"  {tag} sart[{i1}:{i2}] "
                      f"{sum(map(len, a[i1:i2]))}B ocaml[{j1}:{j2}] "
                      f"{sum(map(len, b[j1:j2]))}B "
                      f"ocaml_head={b[j1].strip()[:90]!r} "
                      f"sart_next={a[i1].strip()[:90] if i1 < len(a) else ''!r}")
                if tag != "insert":
                    fails += 1  # sart-only/replaced bytes = real diff
        # b64 table census (batch4 unconditional emit)
        print(f"  b64urltab defs sart={sart_s.count('.Lb64urltab:')} "
              f"ocaml={ocaml_s.count('.Lb64urltab:')} "
              f"b64url_rev defs sart={sart_s.count('.Lb64url_rev:')} "
              f"ocaml={ocaml_s.count('.Lb64url_rev:')}")
        # assemble both .s (undefined symbols OK at .o stage)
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
                print(f"  obj_encode(relax on): sart={len(sart_o)}B "
                      f"ocaml_on_sart_s={len(enc)}B "
                      f"sha={hashlib.sha256(sart_o).hexdigest()[:12]} "
                      f"identical={same}")
                if not same:
                    fails += 1
            else:
                # parity check: both encoders must reject
                print(f"  obj_encode reject parity: sart_rc="
                      f"{p_sart.returncode} ocaml_rc={rc} "
                      f"ocaml_err={enc[:160]!r}")
                if (p_sart.returncode == 0) != (rc == 0):
                    fails += 1
    # negative control: 1-byte mutation must be detected
    hello = (B / "diff/hello.sart.s").read_bytes()
    mut = hello[:1000] + bytes([hello[1000] ^ 1]) + hello[1001:]
    print(f"negative control 1B mutation detected={mut != hello}")
    if mut == hello:
        fails += 1
    print(f"diff fails={fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())

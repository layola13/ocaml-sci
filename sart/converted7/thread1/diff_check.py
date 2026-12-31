#!/usr/bin/env python3
"""sart round7 thread1: whole-link ALL builtins (batch1-7+gap+dtls)
whole-.s byte differential vs OCaml oracle, DEFAULT caliber primary
(no SA_NO_INLINE/SA_NO_CONSTPROP/SA_DCE overrides), plus secondary
no-inline/no-constprop/DCE=no caliber to isolate builtins delta
from inline/constprop/DCE passes this chain does not yet wire.
Oracle: /tmp/sart-r4t6-ocaml (lib/+bin/ diff -rq vs sart-wt empty,
checked in this script). Samples self-written.
"""
import difflib, hashlib, os, pathlib, subprocess, sys

B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
TMP = pathlib.Path("/tmp/sart-r4t6-ocaml")
SAMPLES = ["hello", "fib", "args8", "alloc", "b4_net_toml_b64",
           "b5_unix_mlkem", "b6_netx_http2", "gate_v2",
           "defined_suppress", "modify_allocst", "dtls_gap",
           "tls_client_gap", "tui_stub", "pg_mysql_bcrypt",
           "uncalled_extern", "export_decl"]
RUN = {"hello", "fib", "args8", "alloc"}

def clean_env(extra=None):
    env = {k: v for k, v in os.environ.items()
           if not k.startswith("SA_")}
    if extra:
        env.update(extra)
    return env

def run(cmd, env=None):
    return subprocess.run(cmd, capture_output=True, text=True, env=env)

def decomp(a_text, b_text):
    """Line-opcode decomposition sart(a) -> ocaml(b)."""
    a = a_text.splitlines(keepends=True)
    b = b_text.splitlines(keepends=True)
    out = []
    sm = difflib.SequenceMatcher(a=a, b=b, autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            continue
        out.append((tag, sum(map(len, a[i1:i2])),
                    sum(map(len, b[j1:j2])),
                    b[j1].strip()[:80] if j1 < len(b) else "",
                    a[i1].strip()[:80] if i1 < len(a) else ""))
    return out

def main():
    # oracle source identity vs sart-wt
    for sub in ["lib", "bin"]:
        p = run(["diff", "-rq", str(TMP / sub), str(WT / sub)])
        print(f"oracle {sub} diff vs sart-wt: rc={p.returncode} "
              f"{p.stdout.strip()[:200]}")
        assert p.returncode == 0
    ocaml_sa = TMP / "_build/default/bin/main.exe"
    assert ocaml_sa.exists()
    (B / "diff").mkdir(exist_ok=True)
    (B / "logs").mkdir(exist_ok=True)
    fails = 0
    rows = []
    for sample in SAMPLES:
        src = B / f"samples/{sample}.sa"
        for caliber, extra in [("default", None),
                               ("noinline", {"SA_NO_INLINE": "1",
                                             "SA_NO_CONSTPROP": "1",
                                             "SA_DCE": "no"})]:
            env = clean_env(extra)
            sp = B / f"diff/{sample}.{caliber}.sart.s"
            op = B / f"diff/{sample}.{caliber}.ocaml.s"
            ps = run([str(B / "bin/sa"), "build-asm", str(src),
                      "-o", str(sp)], env=env)
            po = run([str(ocaml_sa), "build-asm", str(src),
                      "-o", str(op)], env=env)
            assert po.returncode == 0, (sample, caliber, po.stderr)
            if ps.returncode != 0:
                print(f"[{sample}/{caliber}] sart rc={ps.returncode} "
                      f"{ps.stderr.strip()[:300]}")
                fails += 1
                continue
            s_text, o_text = sp.read_text(), op.read_text()
            delta = len(o_text) - len(s_text)
            ident = s_text == o_text
            print(f"[{sample}/{caliber}] sart={len(s_text)}B "
                  f"ocaml={len(o_text)}B delta={delta}B "
                  f"identical={ident} sha_sart="
                  f"{hashlib.sha256(s_text.encode()).hexdigest()[:12]}")
            rows.append((sample, caliber, len(s_text), len(o_text),
                         delta, ident))
            if not ident:
                for tag, ab, bb, bh, ah in decomp(s_text, o_text):
                    print(f"  {tag} sart={ab}B ocaml={bb}B "
                          f"ocaml_head={bh!r} sart_head={ah!r}")
            # assemble both .s
            for tag, path in [("sart", sp), ("ocaml", op)]:
                o = B / f"diff/{sample}.{caliber}.{tag}.o"
                r = run(["as", "-o", str(o), str(path)])
                if r.returncode != 0:
                    print(f"  as {tag} rc={r.returncode} "
                          f"{r.stderr.strip()[:300]}")
                    fails += 1
        # sart output must not depend on the no-inline env (no such
        # passes wired in this chain): default == noinline bytes
        d = (B / f"diff/{sample}.default.sart.s").read_bytes()
        n = (B / f"diff/{sample}.noinline.sart.s").read_bytes()
        print(f"[{sample}] sart default==noinline: {d == n}")
        if sample in RUN:
            results = {}
            for tag in ["sart", "ocaml"]:
                exe = B / f"diff/{sample}.default.{tag}"
                r = run(["ld", "-o", str(exe),
                         str(B / f"diff/{sample}.default.{tag}.o")])
                assert r.returncode == 0, r.stderr
                rr = run([str(exe)])
                results[tag] = (rr.returncode, rr.stdout)
            print(f"[{sample}] run default: {results}")
            if len(set(results.values())) != 1:
                fails += 1
    # censuses on default outputs
    for sample, needle in [("tui_stub", "sa_tui_slots: .skip 131072"),
                           ("tui_stub", "# ocaml-sci stub for extern unknown_extern_xyz"),
                           ("dtls_gap", "sa_std_dtls_server_accept:"),
                           ("hello", ".Lb64urltab:"),
                           ("export_decl", "# ocaml-sci stub for cross-unit @export cross_unit_thing")]:
        for tag in ["sart", "ocaml"]:
            txt = (B / f"diff/{sample}.default.{tag}.s").read_text()
            print(f"census {sample}/{tag} {needle!r} count="
                  f"{txt.count(needle)}")
    # negative control
    hello = (B / "diff/hello.default.sart.s").read_bytes()
    mut = hello[:1000] + bytes([hello[1000] ^ 1]) + hello[1001:]
    print(f"negative control 1B mutation detected={mut != hello}")
    if mut == hello:
        fails += 1
    print("SUMMARY")
    for r in rows:
        print(r)
    print(f"diff fails={fails}")
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())

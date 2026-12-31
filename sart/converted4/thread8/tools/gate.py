#!/usr/bin/env python3
"""Gates: (1) template/data const sha vs source + generated consts,
(2) rattle probe exit 42, (3) exact byte equality vs OCaml oracle
per scenario incl. tui_needed flag. Negative control included."""
import hashlib, json, pathlib, re, subprocess, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from ocaml_scan import scan

B = pathlib.Path(__file__).resolve().parent.parent
LIB = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib"
def sha(b): return hashlib.sha256(b).hexdigest()

manifest = json.loads((B / "src/manifest.json").read_text())
gen = (B / "src/generated.rt").read_text(encoding="utf-8")
consts = {}
for m in re.finditer(r'pub const (\w+): &str = r(#*)"(.*?)"\2;', gen, re.S):
    consts[m.group(1)] = m.group(3)

# source raw lookup by (file,start)
raw_by = {}
for f in ["emit_asm.ml", "dyn_loader_asm.ml", "tui_asm.ml",
          "dlcodec_asm.ml", "quic_h3_asm.ml"]:
    _, raws = scan((LIB / f).read_text(encoding="utf-8"))
    for r in raws:
        raw_by[(f, r["start"])] = r

fails = 0
for t in manifest["templates"] + manifest["data_consts"]:
    if t["name"] == "DLCODEC_NAMES":
        ok = consts.get(t["name"]) == \
            "sa_dlcodec_open sa_dlcodec_feed sa_dlcodec_finish " \
            "sa_dlcodec_error sa_dlcodec_close"
        print(f"data DLCODEC_NAMES decoded-value {'OK' if ok else 'FAIL'}")
        fails += 0 if ok else 1
        continue
    f, rng = t["src"].split(":")
    a, b = map(int, rng.split(".."))
    r = raw_by.get((f, a))
    ok_src = r is not None and r["end"] == b \
        and sha(r["content"].encode()) == t["sha256"] \
        and len(r["content"].encode()) == t["bytes"]
    ok_gen = consts.get(t["name"]) == (r["content"] if r else None)
    if not (ok_src and ok_gen):
        fails += 1
        print(f"CONST FAIL {t['name']} {t['src']} src_ok={ok_src} gen_ok={ok_gen}")
ntot = len(manifest["templates"]) + len(manifest["data_consts"])
print(f"gate1 const sha: {ntot-fails}/{ntot} ok")
assert fails == 0

p = subprocess.run([str(B / "bin/app")], capture_output=True)
print(f"gate2 rattle probe exit={p.returncode} stdout_bytes={len(p.stdout)}")
assert p.returncode == 42, p.stderr[:500]
out, scenarios, pos = p.stdout, {}, 0
while True:
    m = re.search(rb'@@SCENARIO (\S+) (\d+) ([01])\n', out[pos:])
    if not m: break
    name, n, tui = m.group(1).decode(), int(m.group(2)), m.group(3) == b"1"
    start = pos + m.end()
    scenarios[name] = (out[start:start + n], tui)
    endmark = f"\n@@END {name}\n".encode()
    assert out[start + n:start + n + len(endmark)] == endmark, name
    pos = start + n + len(endmark)
paths = sorted((B / "scenarios").glob("*.txt"))
assert len(scenarios) == len(paths), (sorted(scenarios), len(paths))

def first_diff(a, b):
    for i in range(min(len(a), len(b))):
        if a[i] != b[i]: return i
    return min(len(a), len(b)) if len(a) != len(b) else -1

results = []
for path in paths:
    name = path.stem
    o = subprocess.run([str(B / "bin/oracle"), str(path)], capture_output=True)
    assert o.returncode == 0, o.stderr[:500]
    mine, my_tui = scenarios[name]
    m = re.search(rb"tui_needed=(true|false) bytes=(\d+)", o.stderr)
    oracle_tui = m.group(1) == b"true"
    d = first_diff(mine, o.stdout)
    ok = d == -1 and my_tui == oracle_tui
    results.append(ok)
    print(f"{name}: rattle={len(mine)}B oracle={len(o.stdout)}B "
          f"tui={my_tui}/{oracle_tui} "
          f"byte_diff={'OK' if d == -1 else f'DIFF@{d}'} "
          f"sha={sha(mine)[:16]}")
    if d != -1:
        print("  mine  :", mine[max(0, d-60):d+60])
        print("  oracle:", o.stdout[max(0, d-60):d+60])
assert all(results), "byte diff failed"

name, (mine, _) = next((k, v) for k, v in scenarios.items() if len(v[0]) > 10)
mut = bytearray(mine); mut[len(mut)//2] ^= 1
assert first_diff(bytes(mut), mine) == len(mut)//2
print("negative control: 1-byte mutation caught OK")
print("ALL GATES PASS")

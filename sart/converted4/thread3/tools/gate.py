#!/usr/bin/env python3
"""Gates for batch1+2: (1) template sha manifest vs source + generated
consts, (2) rattle probe exit 42, (3) byte diff: rattle batch1+2 output
must equal the OCaml-oracle emit_builtins output prefix of the same
length, per scenario. Also a negative control: a 1-byte mutation of
the rattle output must be caught by the same comparison."""
import hashlib, json, os, pathlib, re, subprocess, sys

B = pathlib.Path(__file__).resolve().parent.parent
SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
lines = SRC.read_text(encoding="utf-8").split("\n")
def sha(b): return hashlib.sha256(b).hexdigest()

def raw_at(start_line):
    i = start_line - 1
    buf = lines[i].split("{|", 1)[1]
    if "|}" in buf:
        return buf.split("|}", 1)[0], start_line
    parts = [buf]; i += 1
    while "|}" not in lines[i]:
        parts.append(lines[i]); i += 1
    parts.append(lines[i].split("|}", 1)[0])
    return "\n".join(parts), i + 1

# ---- gate 1: template sha ----
manifest = json.loads((B / "src/manifest.json").read_text())
batch1 = (B / "src/batch12.rt").read_text(encoding="utf-8")
consts = {}
for m in re.finditer(r'pub const (T\d+): &str = r(#*)"(.*?)"\2;', batch1, re.S):
    consts[m.group(1)] = m.group(3)
fails = 0
for t in manifest["templates"]:
    a, b = map(int, re.search(r':(\d+)\.\.(\d+)', t["src"]).groups())
    content, eend = raw_at(a)
    ok_src = (eend == b and sha(content.encode()) == t["sha256"]
              and len(content.encode()) == t["bytes"])
    ok_gen = consts.get(t["name"]) == content
    if not (ok_src and ok_gen):
        fails += 1
        print(f"TEMPLATE FAIL {t['name']} {t['src']} src_ok={ok_src} gen_ok={ok_gen}")
print(f"gate1 template sha: {len(manifest['templates'])-fails}/"
      f"{len(manifest['templates'])} ok")
assert fails == 0 and len(consts) == len(manifest["templates"])

# ---- gate 2+3: probe + byte diff ----
p = subprocess.run([str(B / "bin/app")], capture_output=True)
print(f"gate2 rattle probe exit={p.returncode} stdout_bytes={len(p.stdout)}")
assert p.returncode == 42, p.stderr[:500]
out = p.stdout
scenarios = {}
pos = 0
while True:
    m = re.search(rb'@@SCENARIO (\S+) (\d+)\n', out[pos:])
    if not m: break
    name, n = m.group(1).decode(), int(m.group(2))
    start = pos + m.end()
    scenarios[name] = out[start:start + n]
    endmark = f"\n@@END {name}\n".encode()
    assert out[start + n:start + n + len(endmark)] == endmark, name
    pos = start + n + len(endmark)
print(f"scenarios parsed: {sorted(scenarios)}")
assert len(scenarios) == len(list((B / "scenarios").glob("*.txt")))

def first_diff(a, b):
    for i in range(min(len(a), len(b))):
        if a[i] != b[i]:
            return i
    return min(len(a), len(b)) if len(a) != len(b) else -1

results = []
for path in sorted((B / "scenarios").glob("*.txt")):
    name = path.stem
    xmm = "0"
    for line in path.read_text().splitlines():
        q = line.split()
        if q[:2] == ["env", "xmm15"]: xmm = q[2]
    env = dict(os.environ, SA_XMM15_ZERO=xmm)
    o = subprocess.run([str(B / "bin/oracle"), str(path)],
                       capture_output=True, env=env)
    assert o.returncode == 0, o.stderr[:500]
    oracle, mine = o.stdout, scenarios[name]
    d = first_diff(mine, oracle[:len(mine)])
    ok = d == -1 and len(mine) <= len(oracle)
    results.append((name, len(mine), len(oracle), ok, d,
                    sha(mine)[:16], sha(oracle)[:16],
                    o.stderr.decode().strip()))
    print(f"{name}: batch12={len(mine)}B oracle={len(oracle)}B "
          f"prefix_byte_diff={'OK' if ok else f'DIFF@{d}'} "
          f"sha_batch12={sha(mine)[:16]} sha_oracle={sha(oracle)[:16]} "
          f"({o.stderr.decode().strip()})")
    if not ok:
        i = d
        print("  mine  :", mine[max(0,i-60):i+60])
        print("  oracle:", oracle[max(0,i-60):i+60])
assert all(r[3] for r in results), "byte diff failed"

# negative control: mutate one byte, comparison must catch it
name, mine = next(iter(scenarios.items()))
mut = bytearray(mine); mut[len(mut)//2] ^= 1
assert first_diff(bytes(mut), mine) == len(mut)//2
print("negative control: 1-byte mutation caught OK")
print("ALL GATES PASS")

#!/usr/bin/env python3
"""Gates for the mega-gate gap (97616..105327 + dtls helper
6968..9640):
(1) template sha manifest vs source + generated consts, plus
    every template actually emitted in some scenario;
(2) rattle probe exit 42;
(3) byte diff: rattle emit_mega_gap output must equal the oracle
    segment bytes between @@GAP_START@@/@@GAP_END@@ markers
    (oracle = round3 verbatim emit_builtins + 2 marker emits).
    START sits just before the outer gate (unconditional at
    that point: it fires even with no sigs, proving the interval
    is not inside the gate_http_mega block 28786..30988); END
    sits inside the outer block just after 105327. So: START
    only = outer gate off, segment empty; both = segment
    between them. END-only is impossible.
    Negative control: 1-byte mutation must be caught.
"""
import hashlib, json, os, pathlib, re, subprocess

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

manifest = json.loads((B / "src/manifest.json").read_text())
batch = (B / "src/batch_gap.rt").read_text(encoding="utf-8")
consts = {}
for m in re.finditer(r'pub const (T[GD]_\d+): &str = r(#*)"(.*?)"\2;',
                     batch, re.S):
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
for key, total in (("stats_gap", 105327 - 97616 + 1),
                   ("stats_helper", 9640 - 6968 + 1)):
    accounted = sum(manifest[key].values())
    print(f"gate1 {key} accounted {accounted}/{total}")
    assert accounted == total

p = subprocess.run([str(B / "bin/app")], capture_output=True)
print(f"gate2 rattle probe exit={p.returncode} stdout_bytes={len(p.stdout)}")
assert p.returncode == 42, p.stderr[:500]
out = p.stdout
scenarios, pos = {}, 0
while True:
    m = re.search(rb'@@SCENARIO (\S+) (\d+)\n', out[pos:])
    if not m:
        break
    name, n = m.group(1).decode(), int(m.group(2))
    start = pos + m.end()
    scenarios[name] = out[start:start + n]
    endmark = f"\n@@END {name}\n".encode()
    assert out[start + n:start + n + len(endmark)] == endmark, name
    pos = start + n + len(endmark)
print(f"scenarios parsed: {sorted(scenarios)}")
covered = 0
for t in manifest["templates"]:
    a, b = map(int, re.search(r':(\d+)\.\.(\d+)', t["src"]).groups())
    content, _ = raw_at(a)
    if any(content.encode() + b"\n" in v for v in scenarios.values()):
        covered += 1
    else:
        print(f"TEMPLATE NEVER EMITTED {t['name']} {t['src']}")
print(f"gate1b template emission coverage: {covered}/"
      f"{len(manifest['templates'])}")
assert covered == len(manifest["templates"])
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
        if q[:2] == ["env", "xmm15"]:
            xmm = q[2]
    env = dict(os.environ, SA_XMM15_ZERO=xmm)
    o = subprocess.run([str(B / "bin/oracle_seg"), str(path)],
                       capture_output=True, env=env)
    assert o.returncode == 0, o.stderr[:500]
    sm = b"@@GAP_START@@\n"
    em = b"@@GAP_END@@\n"
    ns, ne = o.stdout.count(sm), o.stdout.count(em)
    if ns == 0 and ne == 0:
        seg, shape = b"", "no-markers"
    elif ns == 1 and ne == 0:
        seg, shape = b"", "outer-off"
    else:
        assert ns == 1 and ne == 1, (name, ns, ne)
        seg = o.stdout.split(sm, 1)[1].split(em, 1)[0]
        shape = "segment"
    mine = scenarios[name]
    d = first_diff(mine, seg)
    ok = d == -1
    results.append((name, len(mine), len(seg), ok))
    print(f"{name}: gap={len(mine)}B oracle_seg={len(seg)}B "
          f"oracle_full={len(o.stdout)}B shape={shape} "
          f"byte_diff={'OK' if ok else f'DIFF@{d}'} "
          f"sha={sha(mine)[:16]} ({o.stderr.decode().strip()})")
    if not ok:
        i = d
        print("  mine  :", mine[max(0, i - 60):i + 60])
        print("  oracle:", seg[max(0, i - 60):i + 60])
assert all(r[3] for r in results), "byte diff failed"

name, mine = next((k, v) for k, v in scenarios.items() if len(v) > 100)
mut = bytearray(mine); mut[len(mut) // 2] ^= 1
assert first_diff(bytes(mut), mine) == len(mut) // 2
print("negative control: 1-byte mutation caught OK")
print("ALL GATES PASS")

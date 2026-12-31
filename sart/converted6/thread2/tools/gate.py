#!/usr/bin/env python3
"""Gates for batch7 (125549..145492):
(1) template sha manifest vs source + generated consts, plus
    every template actually emitted in some scenario;
(2) rattle probe exit 42;
(3) byte diff: rattle emit_batch7 output must equal oracle
    segment = (START..MID if START present else empty) +
    (MID..END); START sits inside the src 97616 enclosing gate,
    MID/END at top level. tui_needed return must match oracle
    stderr. Negative control: 1-byte mutation must be caught.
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
batch = (B / "src/batch7.rt").read_text(encoding="utf-8")
consts = {}
for m in re.finditer(r'pub const (T7_\d+): &str = r(#*)"(.*?)"\2;', batch, re.S):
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

# external reuse sha pin
ext = (pathlib.Path.home() /
       "workspace/bear-ocaml/sart-round4-20261231/thread8/src/generated.rt")
ext_sha = sha(ext.read_bytes())
assert ext_sha == manifest["external_reuse"]["sha256"], ext_sha
app = (B / "src/app.rt").read_text(encoding="utf-8")
assert ext.read_text(encoding="utf-8").rstrip("\n") in app
print(f"gate1c external reuse sha ok {ext_sha[:16]}")

p = subprocess.run([str(B / "bin/app")], capture_output=True)
print(f"gate2 rattle probe exit={p.returncode} stdout_bytes={len(p.stdout)}")
assert p.returncode == 42, p.stderr[:500]
out = p.stdout
scenarios, pos = {}, 0
while True:
    m = re.search(rb'@@SCENARIO (\S+) (\d+) (\d+)\n', out[pos:])
    if not m:
        break
    name, n, tui = m.group(1).decode(), int(m.group(2)), int(m.group(3))
    start = pos + m.end()
    scenarios[name] = (out[start:start + n], tui)
    endmark = f"\n@@END {name}\n".encode()
    assert out[start + n:start + n + len(endmark)] == endmark, name
    pos = start + n + len(endmark)
print(f"scenarios parsed: {sorted(scenarios)}")
covered = 0
for t in manifest["templates"]:
    a, b = map(int, re.search(r':(\d+)\.\.(\d+)', t["src"]).groups())
    content, _ = raw_at(a)
    if any(content.encode() + b"\n" in v[0] for v in scenarios.values()):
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
    env = dict(os.environ, SA_XMM15_ZERO="0")
    o = subprocess.run([str(B / "bin/oracle_seg"), str(path)],
                       capture_output=True, env=env)
    assert o.returncode == 0, o.stderr[:500]
    sm, mm, em = b"@@BATCH7_START@@\n", b"@@BATCH7_MID@@\n", b"@@BATCH7_END@@\n"
    assert o.stdout.count(mm) == 1 and o.stdout.count(em) == 1, name
    assert o.stdout.count(sm) in (0, 1), name
    tail = o.stdout.split(mm, 1)[1].split(em, 1)[0]
    if o.stdout.count(sm) == 1:
        gated = o.stdout.split(sm, 1)[1].split(mm, 1)[0]
    else:
        gated = b""  # enclosing gate off
    seg = gated + tail
    mine, tui = scenarios[name]
    m_tui = re.search(rb"tui_needed=(true|false)", o.stderr)
    oracle_tui = 1 if m_tui.group(1) == b"true" else 0
    d = first_diff(mine, seg)
    ok = d == -1 and tui == oracle_tui
    results.append((name, len(mine), len(seg), ok))
    print(f"{name}: batch7={len(mine)}B oracle_seg={len(seg)}B "
          f"(gated={len(gated)}B tail={len(tail)}B) "
          f"oracle_full={len(o.stdout)}B tui={tui}/{oracle_tui} "
          f"byte_diff={'OK' if d == -1 else f'DIFF@{d}'} "
          f"sha={sha(mine)[:16]}")
    if d != -1:
        print("  mine  :", mine[max(0, d - 60):d + 60])
        print("  oracle:", seg[max(0, d - 60):d + 60])
assert all(r[3] for r in results), "byte diff / tui failed"

name, (mine, _) = next((k, v) for k, v in scenarios.items() if len(v[0]) > 100)
mut = bytearray(mine); mut[len(mut) // 2] ^= 1
assert first_diff(bytes(mut), mine) == len(mut) // 2
print("negative control: 1-byte mutation caught OK")
print("ALL GATES PASS")

#!/bin/bash
# Cell8 regression gates on the no-diagnostic build.
# Writes one log per gate in this directory; prints GATE lines.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
MAIN=$SCI/_build/default/bin/main.exe
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99

echo "GATE test_sci start $(date +%T)"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL8/gate_test_sci.log" 2>&1
echo "GATE test_sci rc=$? $(tail -n 3 "$CELL8/gate_test_sci.log" | tr '\n' ' ')"

echo "GATE acceptance start $(date +%T)"
cp "$ROOT/cell8-run/slanginx-ours-cell8" "$ROOT/slanginx/slanginx"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/gate_acceptance.log" 2>&1
echo "GATE acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/gate_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/gate_acceptance.log")"

echo "GATE gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/gate_gtdiff_server.log" 2>&1 & echo $! > /tmp/cell8_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/gate_gtdiff.log" 2>&1
echo "GATE gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/gate_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/gate_gtdiff.log")"
kill "$(cat /tmp/cell8_gtdiff.pid)" 2>/dev/null; sleep 1

echo "GATE cell6ws start $(date +%T)"
for v in b c; do
  $MAIN build-asm "test/nginx-cell6/wsv2$v.sa" -o "/tmp/wsv2$v.s" > "$CELL8/gate_ws6_build_$v.log" 2>&1 \
    && as -o "/tmp/wsv2$v.o" "/tmp/wsv2$v.s" && ld -o "/tmp/wsv2$v" "/tmp/wsv2$v.o" \
    || echo "GATE cell6ws build $v FAILED"
  setsid nohup "/tmp/wsv2$v" > "$CELL8/gate_ws6_server_$v.log" 2>&1 & echo $! > "/tmp/wsv2$v.pid"
  sleep 1
  timeout 120 python3 "test/nginx-cell6/probe_wsv2$v.py" > "$CELL8/gate_ws6_probe_$v.log" 2>&1
  echo "GATE cell6ws $v rc=$?"
  kill "$(cat /tmp/wsv2$v.pid)" 2>/dev/null; sleep 1
done

echo "GATE cell7ws start $(date +%T)"
python3 - > "$CELL8/gate_ws7.log" 2>&1 << 'PYEOF'
import os, re, subprocess, sys
SCI = os.path.expanduser("~/workspace/ocaml-nginx/ocaml-sci")
MAIN = f"{SCI}/_build/default/bin/main.exe"
env = dict(os.environ); env["SA_STD_PATH"] = os.path.expanduser("~/workspace/ocaml-nginx/sci-ref")
# baseline blocks from cell7 ours_final.log
base = {}
cur = None
for line in open(f"{SCI}/test/nginx-cell7/ours_final.log"):
    m = re.match(r"== (\S+) rc=", line)
    if m:
        cur = m.group(1); base[cur] = [line.rstrip("\n")]
    elif cur:
        base[cur].append(line.rstrip("\n"))
def sa_for(scen):
    return f"{SCI}/test/nginx-cell7/wsc7{scen}.sa"
match = diff = fail = 0
for scen in sorted(base):
    sa = sa_for(scen)
    if not os.path.exists(sa):
        print(f"WS7 {scen} NO-SA"); fail += 1; continue
    sfile = f"/tmp/wsc7_{scen}.s"; ofile = f"/tmp/wsc7_{scen}.o"; bfile = f"/tmp/wsc7_{scen}"
    r = subprocess.run([MAIN, "build-asm", sa, "-o", sfile], env=env, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"WS7 {scen} BUILD-FAIL {r.stderr[:120]}"); fail += 1; continue
    subprocess.run(["as", "-o", ofile, sfile], check=True)
    subprocess.run(["ld", "-o", bfile, ofile], check=True)
    r = subprocess.run(["python3", f"{SCI}/test/nginx-cell7/probe_wsc7.py", bfile, scen],
                       capture_output=True, text=True, timeout=60, cwd=f"{SCI}/test/nginx-cell7")
    got = [l for l in r.stdout.splitlines()]
    want = base[scen]
    if got == want:
        match += 1; print(f"WS7 {scen} MATCH")
    else:
        diff += 1; print(f"WS7 {scen} DIFF")
        for g, w in zip(got, want):
            if g != w: print(f"  got {g}\n  want {w}")
        if len(got) != len(want): print(f"  lines got={len(got)} want={len(want)}")
print(f"WS7 SUMMARY match={match} diff={diff} fail={fail} total={len(base)}")
PYEOF
echo "GATE cell7ws rc=$? $(grep 'WS7 SUMMARY' "$CELL8/gate_ws7.log")"
echo "GATES DONE $(date +%T)"

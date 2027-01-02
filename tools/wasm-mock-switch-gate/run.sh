#!/bin/sh
# Rerunnable mock-switch gate: build guest.sa with the sart bin,
# run gate.mjs (mock full chain + failure-loud cases, no real
# network, no key). Failure is loud and leaves a trace: the full
# log is kept at $GATE_LOG (default ./mock-switch-gate.log) and
# its tail is printed; exit code is nonzero.
# Env: SA_BIN (default sart/canonical/bin/sa-cold),
#      SA_PATH (sa_std corpus root, passed through),
#      ADAPTER_MJS (optional komodo adapter module path),
#      GATE_LOG, GATE_WORK (default mktemp dir).
set -u
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
SA_BIN=${SA_BIN:-$ROOT/sart/canonical/bin/sa-cold}
LOG=${GATE_LOG:-$PWD/mock-switch-gate.log}
WORK=${GATE_WORK:-$(mktemp -d)}
mkdir -p "$WORK" "$(dirname "$LOG")"
: > "$LOG"
run() {
  echo "+ $*" >> "$LOG"
  "$@" >> "$LOG" 2>&1
  rc=$?
  if [ $rc -ne 0 ]; then
    echo "MOCK_SWITCH_GATE FAIL rc=$rc log=$LOG" >&2
    tail -30 "$LOG" >&2
    exit $rc
  fi
}
if [ ! -x "$SA_BIN" ]; then
  echo "MOCK_SWITCH_GATE FAIL SA_BIN not executable: $SA_BIN (build sart first or set SA_BIN)" | tee -a "$LOG" >&2
  exit 2
fi
run "$SA_BIN" build-wasm guest.sa -o "$WORK/guest.wasm"
GATE_WORK="$WORK" run node gate.mjs
cat "$LOG"
echo "MOCK_SWITCH_GATE PASS log=$LOG"

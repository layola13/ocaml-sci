#!/bin/sh
# Regression test (muse 84480): batch build-asm cache key must carry
# every env switch that can change emitted bytes.  In particular the
# --strip density bundle is injected via env by re-exec with the flag
# removed, so density and default tiers must not share a cache entry,
# while repeating the same switch set must hit.
# Usage: tools/test_cache_key_envswitch.sh [path-to-sa-binary]
set -eu
SA=${1:-./_build/default/bin/main.exe}
case "$SA" in /*) ;; *) SA=$(pwd)/$SA ;; esac
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/units" "$WORK/cache" "$WORK/out"
cat > "$WORK/units/unit_a.sa" <<'EOF'
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const MSG = utf8:"hello A\n"
@main() -> i32:
L_ENTRY:
    call @sa_print_bytes(&MSG, 8)
    return 0
EOF

run() { # run <label> <expected_hits> <cmd...>
  label=$1; want=$2; shift 2
  out=$("$@" 2>&1)
  hits=$(printf '%s\n' "$out" | sed -n 's/.*cache_hits=\([0-9]*\).*/\1/p')
  if [ "$hits" != "$want" ]; then
    echo "FAIL $label: cache_hits=$hits want $want" >&2
    printf '%s\n' "$out" >&2
    exit 1
  fi
  echo "ok $label cache_hits=$hits"
}

cd "$WORK"
run cold-default 0 "$SA" build-asm --timing --cache-dir cache \
  --out-dir out units/unit_a.sa
run repeat-default 1 "$SA" build-asm --timing --cache-dir cache \
  --out-dir out units/unit_a.sa
# Density bundle via --strip (re-exec injects env, drops the flag):
# must miss against the default entry, then hit against itself.
run strip-density 0 "$SA" build-asm --strip --timing --cache-dir cache \
  --out-dir out units/unit_a.sa
run strip-density-repeat 1 "$SA" build-asm --strip --timing \
  --cache-dir cache --out-dir out units/unit_a.sa
run default-after-strip 1 "$SA" build-asm --timing --cache-dir cache \
  --out-dir out units/unit_a.sa
# Individual emit switches must each rekey.
run regalloc 0 env SA_REGALLOC=1 "$SA" build-asm --timing \
  --cache-dir cache --out-dir out units/unit_a.sa
run regalloc-repeat 1 env SA_REGALLOC=1 "$SA" build-asm --timing \
  --cache-dir cache --out-dir out units/unit_a.sa
run slot-share 0 env SA_SLOT_SHARE=1 "$SA" build-asm --timing \
  --cache-dir cache --out-dir out units/unit_a.sa
run imm32-mov 0 env SA_IMM32_MOV=1 "$SA" build-asm --timing \
  --cache-dir cache --out-dir out units/unit_a.sa
entries=$(ls cache | wc -l)
[ "$entries" -eq 5 ] || { echo "FAIL entries=$entries want 5" >&2; exit 1; }
echo "PASS test_cache_key_envswitch"

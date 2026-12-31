#!/bin/sh
# Negative probes: conversion must fail loudly with file:line.
# (Separate from run_probes.sh so reject*.rs are not compiled.)
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$here/../../.." && pwd)
RUST2RATTLE=${RUST2RATTLE:-$repo/_build/default/lib/rust2rattle/rust2rattle.exe}
work=${PROBE_WORK:-$(mktemp -d)}
mkdir -p "$work"
pass=0; fail=0
for rs in "$here"/reject*.rs; do
    [ -e "$rs" ] || continue
    name=$(basename "$rs" .rs)
    echo "== $name"
    if "$RUST2RATTLE" "$rs" -o "$work/$name.rt" >"$work/$name.log" 2>&1; then
        echo "FAIL $name: conversion succeeded, expected loud error"
        fail=$((fail + 1))
    elif grep -q "$name.rs:[0-9]" "$work/$name.log"; then
        echo "PASS $name (loud error with file:line)"
        grep -m1 "rust2rattle:" "$work/$name.log"
        pass=$((pass + 1))
    else
        echo "FAIL $name: error without file:line"
        cat "$work/$name.log"
        fail=$((fail + 1))
    fi
done
# Convert-only visibility check: pub(super)/pub(in ...) at crate
# root is invalid Rust/Rattle, so it cannot be a compiled probe;
# conversion must still re-emit the exact visibility text.
cat > "$work/vis_super.rs" <<'EOF'
pub(super) fn a() -> i32 { 1 }
pub(in crate::inner) fn b() -> i32 { 2 }
pub(crate) struct S { pub(super) x: i32 }
fn main() { println!("{}", a()); }
EOF
echo "== vis_super (convert-only)"
if "$RUST2RATTLE" "$work/vis_super.rs" -o "$work/vis_super.rt" >"$work/vis_super.log" 2>&1 \
   && grep -q "pub(super) fn a" "$work/vis_super.rt" \
   && grep -q "pub(in crate::inner) fn b" "$work/vis_super.rt" \
   && grep -q "pub(crate) struct S" "$work/vis_super.rt" \
   && grep -q "pub(super) x: i32" "$work/vis_super.rt"; then
    echo "PASS vis_super (exact visibility re-emitted)"
    pass=$((pass + 1))
else
    echo "FAIL vis_super"
    cat "$work/vis_super.log" "$work/vis_super.rt" 2>/dev/null
    fail=$((fail + 1))
fi
echo "reject probes: $pass passed, $fail failed"
[ "$fail" -eq 0 ]

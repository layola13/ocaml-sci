#!/bin/bash
# Cell3 referee probes: aliasdrop/vecgrow must check OK and exit
# 7/9; aliasuse must be rejected (UseAfterMove). Run from repo
# root with SA_STD_PATH pointing at a sci tree.
set -u
MAIN=${MAIN:-./_build/default/bin/main.exe}
fail=0
for p in aliasdrop:7 vecgrow:9; do
  name=${p%%:*}; want=${p##*:}
  $MAIN check test/nginx-cell3/$name.sa >/dev/null || { echo "FAIL $name check"; fail=1; continue; }
  $MAIN build-asm test/nginx-cell3/$name.sa -o /tmp/$name.s && as -o /tmp/$name.o /tmp/$name.s && ld -o /tmp/$name /tmp/$name.o || { echo "FAIL $name build"; fail=1; continue; }
  /tmp/$name; rc=$?
  [ "$rc" = "$want" ] && echo "PASS $name exit=$rc" || { echo "FAIL $name exit=$rc want=$want"; fail=1; }
done
if $MAIN check test/nginx-cell3/aliasuse.sa >/dev/null 2>&1; then
  echo "FAIL aliasuse accepted"; fail=1
else
  echo "PASS aliasuse rejected"
fi
exit $fail

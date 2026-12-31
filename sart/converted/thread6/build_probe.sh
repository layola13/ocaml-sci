#!/bin/sh
# rattle + .rti reuse, pattern from rt-refactor-pilot-20261231/bench.py rt_cmd(reuse)
set -e
cd "$(dirname "$0")"
R="$HOME/workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle"
P="../../rt-refactor-pilot-20261231/pre"
"$R" build core=$P/core.rti os=$P/os.rti,core access=$P/access.rti,core,os \
  global=$P/global.rti,core heap=$P/heap.rti,core,access,os \
  alloc=$P/alloc.rti,core,global \
  std=$P/std.rti,core,access,alloc,global,heap,os \
  app=probe.rt,core,std --crate-name app --output bin/probe --unproved \
  --library-crates core,alloc,os,access,heap,global,std
rc=0; ./bin/probe || rc=$?; echo "probe exit=$rc (42 = all 16 checks pass)"; [ $rc -eq 42 ]

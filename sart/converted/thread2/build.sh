#!/bin/bash
# reuse recipe from rt-refactor-pilot-20261231/bench.py rt_cmd(mode=reuse)
set -u
SRC=${1:-main.rt}; OUT=${2:-app}
PRE=$HOME/workspace/bear-ocaml/rt-refactor-pilot-20261231/pre
R=$HOME/workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle
"$R" build \
  core=$PRE/core.rti \
  os=$PRE/os.rti,core \
  access=$PRE/access.rti,core,os \
  global=$PRE/global.rti,core \
  heap=$PRE/heap.rti,core,access,os \
  alloc=$PRE/alloc.rti,core,global \
  std=$PRE/std.rti,core,access,alloc,global,heap,os \
  app=$SRC,core,std \
  --crate-name app --output "$OUT" --unproved \
  --library-crates core,alloc,os,access,heap,global,std

#!/bin/sh
# Build/link the rattle-sla compiler binary (batch 14).
# rattle + precompiled std .rti, --unproved, no proofs, no rustc.
# Env: RATTLE (rattle binary), STD (prebuilt stdlib dir with
# core/os/global/access/alloc/heap/std .rti+.rtc+.rtg+.rts).
set -u
RATTLE=${RATTLE:-$HOME/workspace/goals/goal/hidden_files/slabob-exp/rattle-oracle/rattle}
STD=${STD:-$HOME/workspace/goals/goal/hidden_files/rattle-prebuilt-std-20261231/stdlib-prebuilt}
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$RATTLE" build --crate-name rattle_sla --output "$DIR/rattle_sla_rt" --unproved \
  --library-crates core,os,global,access,alloc,heap,std \
  core=$STD/core.rti \
  os=$STD/os.rti,core \
  global=$STD/global.rti,core \
  access=$STD/access.rti,core,os \
  alloc=$STD/alloc.rti,core,global \
  heap=$STD/heap.rti,core,access,os \
  std=$STD/std.rti,core,access,alloc,global,heap,os \
  rattle_sla=$DIR/src/main.rt,core,std

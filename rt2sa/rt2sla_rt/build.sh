#!/bin/sh
# Build rt2sla_rt (Rattle port of rt2sla) + assemble_rt (file-mod
# assembler, shard1) + sa_utf8 (SA >=0x80 byte-escape, shard2 SAUTF8)
# with the prebuilt std, no proofs. Sources beside main.rt.
# Shape follows bob/ococrt: every crate entry lists its full transitive deps.
set -eu
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RATTLE="${RATTLE:-$HOME/workspace/local-tools/rattle-3237c1496/rattle}"
P="${P:-$HOME/workspace/local-tools/rattle-stdlib-prebuilt}"
build_one() {
  "$RATTLE" build --crate-name "$1" --output "$DIR/$1" --unproved \
    --library-crates core,os,global,access,alloc,heap,std \
    core="$P/core.rti" \
    os="$P/os.rti,core" \
    global="$P/global.rti,core" \
    access="$P/access.rti,core,os" \
    alloc="$P/alloc.rti,core,global" \
    heap="$P/heap.rti,core,access,os" \
    std="$P/std.rti,core,access,alloc,global,heap,os" \
    "$1=$DIR/$2,core,os,global,access,alloc,heap,std"
}
build_one rt2sla_rt main.rt
build_one assemble_rt assemble.rt
build_one sa_utf8 sa_utf8.rt

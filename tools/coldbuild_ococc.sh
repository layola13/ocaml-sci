#!/bin/sh
# Whole-program cold build of the ococ SLA corpus: one
# in-process pass per crate entry unit (274 crates, entry
# from each crate.toml; data fragments and split sub-units
# enter through their entry's @import closure, never as
# standalone units), SLA -> SA -> object asm -> direct .o,
# no SA/.s text on disk, definition cache off (--cold).
# Native only; never --run-file.
#
# Usage: tools/coldbuild_ococc.sh <ococ-sla-dir> <out-dir> [jobs] [sa-exe]
#   <ococ-sla-dir>  directory holding crates/*/crate.toml
#   <out-dir>       flat .o output directory (created if absent;
#                   must be empty or absent for a cold number)
#   [jobs]          fork-pool width (default 4)
#   [sa-exe]        sa binary (default ./_build/default/bin/main.exe)
#
# Units are fed largest-entry-first (LPT scheduling: the
# biggest unit starts at t=0 instead of tailing the batch).
# The summary line on stderr ([build-sla] files=...
# total=...s) is the cold number; SA_TIMING=1 adds per-unit
# stage timing.
set -eu

corpus=${1:?usage: coldbuild_ococc.sh <ococ-sla-dir> <out-dir> [jobs] [sa-exe]}
out_dir=${2:?usage: coldbuild_ococc.sh <ococ-sla-dir> <out-dir> [jobs] [sa-exe]}
jobs=${3:-4}
sa_exe=${4:-./_build/default/bin/main.exe}

if [ ! -x "$sa_exe" ]; then
  echo "error: sa executable not found/executable: $sa_exe (dune build bin/main.exe first)" >&2
  exit 2
fi
if [ -d "$out_dir" ] && [ -n "$(ls -A "$out_dir")" ]; then
  echo "error: out-dir $out_dir is not empty; a cold number needs a fresh directory" >&2
  exit 2
fi

list=$(mktemp)
raw=$(mktemp)
trap 'rm -f "$list" "$raw"' EXIT
# Entry unit per crate: entry = "src/<module>.sla" in
# crate.toml; crates without an entry line (cargo-style
# [package] form) use the conventional src/<crate>.sla.
for toml in "$corpus"/crates/*/crate.toml; do
  dir=$(dirname "$toml")
  entry=$(sed -n 's/^entry[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$toml" | head -n 1)
  if [ -z "$entry" ]; then
    entry="src/$(basename "$dir").sla"
  fi
  path="$dir/$entry"
  if [ ! -f "$path" ]; then
    echo "error: entry unit not found: $path (from $toml)" >&2
    exit 2
  fi
  size=$(stat -c %s "$path")
  echo "$size $path" >> "$raw"
done
sort -rn "$raw" | cut -d' ' -f2- > "$list"

units=$(wc -l < "$list")
echo "coldbuild: crates=$units units=$units jobs=$jobs out=$out_dir" >&2

timing=""
if [ "${SA_TIMING:-}" = "1" ]; then timing="--timing"; fi

# shellcheck disable=SC2046
exec "$sa_exe" $timing build-sla --cold --object --emit-obj \
  --jobs "$jobs" --out-dir "$out_dir" $(cat "$list")

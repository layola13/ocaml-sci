# Cell5 fmt-layout consumer audit (static, 2026-12-17 22:1x round)

Build still deferred: own-VM MemAvailable 226MB (gate precedent:
deferred 257MB, ran ~1.4G). Static audit only; no measured readings.

## Question (static-review point 3)
Cell5 moved fmt strings from bump allocation to .Lsa_alloc. Does every
consumer of a fmt descriptor agree on the layout?

## Layout comparison (handle-relative)
- Old .Lsa_fmt_finish (pre-176fe80): bump wrote [rax]=len, [rax+8]=len,
  [rax+16]=len, bytes at rax+24, returned rax+8. Handle H=rax+8:
  [H]=len, [H+8]=len, bytes H+16.
- New .Lsa_fmt_finish (emit_asm.ml:11419): .Lsa_alloc(len+16),
  [rax]=len, [rax+8]=cap=len, bytes rax+16, returns rax.
  Handle H=rax: [H]=len, [H+8]=cap, bytes H+16.
- Handle-relative layout is identical; the old +8 shift was internal
  to the allocator. No consumer offset changes.

## Consumers checked
- sa_fmt_buffer_data: lea rax,[rdi+16] — agrees.
- sa_fmt_buffer_len: mov rax,[rdi] — agrees.
- sa_fmt_buffer_free: call .Lsa_free — new handles carry the
  [size][magic] free-list header at H-16/H-8, so free now recycles
  (old bump handles failed the magic check and leaked arena).
- .Lsa_str_alloc (emit_asm.ml:33817): same descriptor shape
  ([rax]=len, [rax+8]=len, bytes +16) via .Lsa_alloc — agrees.
- sa_fmt_*_into variants: write into caller buffer, out-len via r8;
  they never build descriptors — unaffected.
- sa_fmt_buffer_write_to (emit_asm.ml:62974): reads [rdi+8] as the
  byte count and [rdi+16] as data. Correct today only because every
  descriptor producer sets cap==len (fmt_finish and str_alloc both
  store len in both slots). This cap-as-len read predates cell5 (old
  layout stored len at H+8 too) and is not a cell5 regression, but a
  future growable fmt buffer with cap>len would over-write through
  write_to. Probe to add when build runs: fmt write_to byte count
  vs GT on a formatted string.

## Double-free (static-review point 4)
.Lsa_free (emit_asm.ml:4652): magic check at [rdi-8], then under
.Lsa_heap_lock re-checks magic and zeroes [r12-8] before bucketing
by size [rdi-16]. A second free of the same handle fails the magic
check and no-ops. Free overwrites [H] (len slot) with the bucket
next pointer; the handle is dead after free, so no live reader sees
it. Double-free risk closed statically; runtime probe still listed
in the build-round plan.

## Verdict
Static-review points 3 and 4 closed at source level. Remaining
cell5 pricing points 1, 2, 5 (carry-claim race, pollwait EINTR,
pool depth) still need the runtime probes after the memory gate
clears: dune build -j1, test_sci, slanginx rebuild,
probe_multislot + probe_cell5_counter, GT arm on 25027,
cell4/cell6 regressions.

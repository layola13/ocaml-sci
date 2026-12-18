# WASM unit 34 — size, fifth round (Muse DM 62159)

Base `6a20776e` (unit33), census 1942/1942 all pass,
test_wasm 68/68. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Size口径: examples 20 + corpus
every-8th sample 243 (same as wasm_bench/wasm_size_audit).
Contract items (export/import name shortening, memory64)
untouched, still awaiting a ruling.

## 34a quantification — remote `33ba08c0`, DM 62177

`tools/wasm_size_audit.py` extended: f32/f64/i32 const
counts, extend/wrap pairs, const-const-binop and
const-unary fold candidates, br-0/return tail adjacency,
empty block/if, else-end.

Baseline (unit33 already shrank some): corpus sample
total 125040B, median 490B, p90 838B, max 2594B, gzip
median 368B; examples total 30192B, median 1223B.
Composition: code 75.4%, export 5.6%, import 4.8%, data
3.4%, type 3.0%, global 2.5%.

Headroom found:
- return immediately before the function end: 477 sites
  corpus (delete 1B each).
- br 0 immediately before an end: 252 sites, but most
  target a loop (the structured-loop back edge) and must
  stay; only block/if targets are fallthrough.
- heap magic 416 sites at sleb 5B; a sleb-2B tag saves
  3B per alloc/release site (~1248B).
- const;const;binop 28 sites. f64.const 1 site,
  extend/wrap pairs 0, empty constructs 0, else-end 0:
  all negligible.

## 34b peephole tails + const fold — remote `d8afce93`, DM 62189

`peephole_once` gains a construct stack (innermost
enclosing block/loop/if per instruction) and three
rewrites: return before the final end deletes (falling
off the end returns the same stack values); br 0 before
the end of its block/if deletes (loop back edges stay);
const;const;binop/cmp folds to one const (no div/rem --
trap semantics; shifts mask like the hardware; i32
operands masked for unsigned/rotate ops, signed compares
on the sign-extended values).

Corpus sample 125040 -> 124464B (-576: return 477,
br-0 4 sites x2B, const fold ~91), median 490 -> 487B,
max 2594 -> 2551B; examples 30192 -> 30136B (-56).
Audit pat_return_end / pat_const_const_binop reach 0;
pat_br0_end 248 remaining are loop back edges.
test_wasm 69/69 (+1 const-fold byte-equal pin; seven
exact-length pins -1/-2B; the bitcast-forwarding pin now
matches the folded i32.const 1 form).

## 34c short-sleb heap magic — remote `17f7e648`, DM 62190

`heap_magic` 0x5a17f00d (sleb 5B) -> -8191 (sleb 2B):
-3B at every alloc/release site. Corpus sample
124464 -> 123216B (-1248 = 416 x 3 exact), median
487 -> 483B, p90 838 -> 826B, gzip median 367 -> 360B;
examples 30136 -> 29974B (-162 = 54 x 3).

Disclosure: tag distinctiveness drops. A stale/interior
release whose header word happens to hold exactly -8191
and whose size word also passes validation would slip
through -- the same residual risk class as any fixed
tag. -8191 (0xffff...e001) was chosen over a small
positive for its rarer data pattern; freeing overwrites
the tag with the free-list link (0 or a heap pointer,
never -8191), so double-release is still always caught.

Unit total: corpus sample 125040 -> 123216B (-1824B,
-1.5%), median 490 -> 483B, p90 838 -> 826B, max
2594 -> 2539B, gzip median 368 -> 360B; examples
30192 -> 29974B (-218B, -0.7%).

## Verification

dune build -j2 rc0, test_wasm 69/69, examples
hello/fib/vtable/loop_mem/host_text/release_provenance
node rc=0. Census rerun: 1942/1942 all pass (3m42s),
no regression.

Remaining size headroom is still contract-bound:
export/import name shortening (~3200B on the sample),
memory64 to drop 4099 i32.wrap_i64 sites, and the i64
value model itself (local.get 11264 + i64.const 6040
are the top opcodes). Encoding-level patterns the audit
tracks are at zero except loop back-edge br-0 (248,
structural) and wrap;extend (6).

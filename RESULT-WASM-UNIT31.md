# WASM unit 31 — size, fourth round (Muse DM 61957)

Base `0f4668eb` (unit30), census 1942/1942 all pass,
test_wasm 63/63. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0 (dune had vanished again; apt
--fix-broken restored it). Size口径: examples 20 + corpus
every-8th sample 243 (same as wasm_bench/wasm_size_audit).

## 31a quantification — remote `983b3ccc`, DM 61983

`tools/wasm_size_audit.py` extended: dead bytes/instrs after
unconditional terminators, identity const-op, pure-producer
drop, duplicate defined bodies (wrapper saving estimate),
data suffix-overlap estimate, wrap/extend totals.

Baseline (unit29/30 already shrank some): corpus sample
total 128820B, median 509B, p90 856B, max 2680B, gzip
median 377B; examples total 30411B, median 1227B.
Composition: code 76.1%, export 5.4%, import 4.7%, data
3.3%, type 2.9%, global 2.5%.

Headroom found:
- dead code after terminators 1113B in 234/243 modules
  (median 4B): mostly the default return-value tail after
  explicit returns (an f64 getter carried a dead 9B
  f64.const 0).
- identity const-op 69 sites (~207B: x+0 and kin),
  extend_i32_u;i64.eqz 97 sites (fold to i32.eqz, -97B).
- duplicate bodies 1 extra (~3B), data suffix overlap 1B,
  pure-drop 2 sites: all negligible.
- i32.wrap_i64 4236 sites needs memory64 (host-contract
  change); export/import name shortening still awaits a
  ruling. Neither done.

## 31b dead-code elimination — remote `67bb60d5`, DM 61993

`peephole_body` filters the decoded instruction stream
before local classification: instructions after an
unconditional terminator (br/br_table/return/unreachable)
up to the else/end closing the construct at the
terminator's depth drop out, nested constructs whole; the
closing else/end stays. Locals referenced only from dead
code then drop out of the declaration too.

Corpus sample 128820 -> 127705B (-1115 = 1113 dead + 2
locals decl), median 509 -> 503B, max 2680 -> 2672B, gzip
median 377 -> 375B; examples 30411 -> 30259B (-152).
Audit dead_bytes reaches 0. test_wasm 64/64 (+1 pin: f64
getter carries no dead f64.const 0; seven exact-length
pins -2..6B, magic counts unchanged).

## 31c identity folds + peephole fixpoint — remote `50f11ac4`, DM 62000

New peephole rewrites: i64/i32 identity const-op pairs
delete whole (x+0 x-0 x|0 x^0 x<<0 x>>0 x*1 x&-1);
extend_i32_{s,u};i64.eqz -> i32.eqz; pure producer
(const/local.get/global.get);drop deletes both. The pass
now iterates to a fixpoint (max 4 rounds) because one
rewrite exposes the next adjacency (identity deletion
joining extend;eqz, set-only local becoming drop after a
pure get) — worth a further 11B corpus / 4B examples.

Corpus sample 127705 -> 127392B (-313), p90 856 -> 855B,
max 2672 -> 2624B, median 503B unchanged; examples
30259 -> 30221B (-38). Audit pat_identity /
pat_extend_eqz / pat_pure_drop / dead_bytes all 0.
test_wasm 65/65 (+1 pin: x+0 byte-equal to x).

Unit total: corpus sample 128820 -> 127392B (-1428B,
-1.1%), median 509 -> 503B, max 2680 -> 2624B, gzip
median 377 -> 375B; examples 30411 -> 30221B (-190B,
-0.6%).

## Verification

dune build -j2 rc0, test_wasm 65/65, examples
hello/fib/vtable/loop_mem/host_text/release_provenance
node rc=0. Census rerun: 1942/1942 all pass
(build_fail/oracle_fail/mismatch/host_missing/wasm_trap
all 0, 3m37s), no regression.

Remaining size headroom is contract-bound: export/import
name shortening (~3200B on the sample, awaiting ruling),
memory64 to drop 4236 i32.wrap_i64 sites, and the i64
value model itself (local.get 11675 + i64.const 6571 are
the top opcodes). Encoding-level patterns the audit
tracks are now all at zero.

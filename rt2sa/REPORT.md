# rt2sa step0+1 report (2027-01-01)

Chain: .rt -> OCaml rt2sla -> .sla (@rattle_compat;) -> OCaml SLA frontend xiaomao-sla 37e8404 -> SA -> sart cc0653a -> as/ld. No proof, no Python.
Usage: ~/workspace/projects/rt2sa/rt2sa.sh input.rt [output]
hello2 (Vec+println): chain 33,192B output 42; rattle direct 119,704B output 42.

## Shards (8 parallel)
1 Vec/array: 5/8 pass. Gaps: slice.contains missing (STD), let &Vec->&[T] coercion (TYPE). vec!/sort/slices ok.
2 String/format: 1/5 full +1 SA-only. Gaps: split/contains missing (STD x2), &String param (TYPE), {:04} placeholder (MACRO). Frontend direct bin misprints format i64 var; SA/sart correct.
3 HashMap/BTree/HashSet: supported shape passes (unannotated, get().copied().unwrap_or). Gaps STD7/TYPE7: keys only str/i32, BTreeMap str only, no index, annotated let fails, match get fails.
4 Option/Result/?/enum: 8/8 pass. Only turbofish constructor syntax gap.
5 closures/iterators: 12/16 pass. Gaps: filter() eager returns Vec so filter().map() chain breaks (STD, root), flat_map missing, enumerate pair TYPE, find OTHER.
6 traits/generics/derive: 2/4 pass (bob verbatim trait+generic impl, derive). Failures only missing cross-file trait impls.
7 macros/modules: MACRO 0 gaps (macro_rules/vec!/println! ok). MODULE-IMPORT 8: inline mod use does not bind fn/type (trait use ok, file mod ok, qualified path ok). STD1 Arc Mutex lock.
8 contracts/bob gauge: unstarred contracts frontend skips with warning; starred requires*/ensures* (81% in bob heap) must strip - translator R3 now covers, verified rc42. Real gauge.rt parses fully, fails only cross-module imports (MODULE-IMPORT 1).

## Gap priority for translator/frontend next round
P0 MODULE-IMPORT: inline-mod use fn/type binding + multi-file crate assembly (gauge/bob blocker).
P0 STD chains: filter eager, String split/contains, slice.contains, HashMap key/annotation/match shapes.
P1 TYPE coercions: &Vec->&[T] let, &String params.
P1 syntax: turbofish constructor, format {:04}/{:.2}.
Note: trust SA/sart chain only; frontend direct bin has fmt i64 bug (2 shards reproduced).

## OCaml vs Rattle translator
OCaml now: rt2sla.ml ~60 lines, same ecosystem as frontend, rules iterate fast.
Rattle version: same line logic in .rt, compiled by rattle+prebuilt std direct (full std, no SLA gaps); cost ~half day once rules stable, value is self-hosting story, no functional gain now.
Recommendation: OCaml until rule table stabilizes (after P0 round), then port verbatim.

## Rattle translator port (2027-01-01, 8 shards)
rt2sla_rt/main.rt 431 lines, build.sh rattle+prebuilt std --unproved, build 0.26s, bin 175,792B.
Default mode byte-identical to OCaml: compare.sh 94/94 MATCH (sla+stderr+rc); core shard 348/348 + 16 boundary fixtures.
rt2sa.sh switched to Rattle translator (OCaml kept rt2sa_ocaml.sh.bak); hello2 chain 33,192B output 42, plain and RT2SLA_P0=1.
--p0 implemented: collection annotated let deannot (HashMap/BTreeMap/BTreeSet/HashSet ::new() shape, shard6 verified) with loud count; p0test chain 37,384B output 42.
P0 probes (work/rt_shard3..6): module import only flatten+mangle complete (R5 spec in shard3 REPORT, not yet implemented; cfg-false use segfault hazard must reject); filter/map eager insert .into_iter() before adapter (receiver-type risk, Option.filter must not); String contains/split via helper injection; HashMap value i32 only, panic semantics unrecoverable.
Contract boundaries (rt_shard7): frontend skips plain requires/ensures, R3 needed for starred/decreases/invariant; multi-line/string-interior mis-strip hazards recorded, default unchanged for byte parity.

## P0 implementation (2027-01-01, 8 shards + integration)
--p0 now: R5 flatten+mangle (shard1 inventory 1679 lines + pass2: in-place
mod-shell deletion, item rename __rt2sa_<len><seg>..., use validation/deletion,
glob/brace/alias/sibling/nested/super/self/crate/qualified/bare/variant-pattern/
macro-invocation reference rewrite, cfg-on-use three-value evaluation,
P0-REJECT file:line exit1 no output) -> R6 filter/map into_iter insert
(shard4 fragment, receiver-origin discrimination, Option untouched,
ambiguous/unsupported counted + p0-WARN) -> R7 helper injection
(String contains/contains_char/split_char/split_str/split_whitespace,
per-elem slice/array contains; Vec/set native counted; unknown receiver,
split-chain, splitn/rsplit, slice-of-String reject loud).
Translator main.rt 3879 lines, build 0.54s, bin 295,416B. No Python, no proof,
sla-frontend untouched. Default mode unchanged.
Gates (serial,亲跑): shard7 reject 11/11; compare 94/94 MATCH; hello2 42
both modes 33,192B; shard2 R5 cases 10/10 rc42 via translator;
acceptance accept.rt chain 140,136B rc0 stdout sha256 07c6d8f2...b881
byte-identical to rattle-direct oracle (139,704B);
bob at true module assembled inline -> chain rc42 38,248B
(hand-flattened probe was 38,264B).
Counts accept: flattened_mods=3 hoisted=9 deleted_uses=3 rewritten_refs=25
filter_into_iter=2 r7_rewrites=12.
Remaining: gauge closure = whole bob crate (31 files/38,332 lines, shard3;
external pool/kernel crates, root-macro crate:: exemption, frontend gaps
beyond R5-R7) — not run (memory ~0.3GiB avail at gate time);
file mods reject loud until assembly is in rt2sa.sh itself;
filter ambiguous (let-bound iterator), flat_map/for_each/enumerate-after-filter,
HashMap shapes, &String params, turbofish/format {:04} still open.

## Full-push integration (2027-01-01, 8 shards, integrator)
Chain under RT2SLA_P0=1 now: assemble_rt (shard1 file-mod assembly,
rt2sla_rt/assemble.rt) -> translator --p0 -> frontend -> SAUTF8
(shard2 .sa >=0x80 byte-escape, rt2sla_rt/sa_utf8.rt, renamed to
avoid shard7's R8) -> sart. Default mode untouched (no assembly, no
escape). build.sh builds all three Rattle binaries serially.
Translator main.rt 3,879 -> 10,048 lines, bin 497,648B, build ~0.8s
for all three. --p0 pipeline order: B4 ensures-';' (line loop) ->
R5 flatten+mangle (B6 method/binding-name mangle fix inside) ->
p0x (B5 Display drop+count, macro transcriber $(...)? -> $(...)*
for ?-bound drivers, B2 nested-fn hoist to before enclosing item)
-> HM HashMap/BTree shapes (shard5 fragment_hm.rt, before
de-annotation; R7 exempts registry set receivers) -> de-annotation
fallback -> turbofish/format (shard6 fragment.rt, helpers
tail-injected) -> R8 &String/&Vec + flat_map/for_each/enumerate
(shard7 r8_fragment.rt) -> R6 filter/map into_iter -> R7
contains/split (decl types also collected from pre-R8 source: R8
de-annotation otherwise hides slice types, accept.rt regression
caught and fixed). No name collisions among the three fragments.
Counts line extended with b6/ensures/display/macro_qrep/nested/hm_*/
turbo/fmt/r8_* fields; display/r8/hm ambiguity p0-WARN loud.
Frontend gaps recorded, not patched (xiaomao仓 untouched): B1 macro
transcriber typed param `$y: Type`, B3 const-mangle tuple-ctor
const-eval, shard2 const-eval over slice/str consts (packed
const-context / bob t!/p!/m!), shard5 map K/V unit-10 surface
beyond translator shapes, shard6/7 documented approximations.
Gates (serial,亲跑, copies in /tmp/integ-accept):
compare 94/94 MATCH (twice, before/after R7 decl fix);
hello2 42 both modes, 33,192B; shard1 t1-t4 chain 42 + 5 rejects
P0-REJECT; shard5 unit ALL PASS + accept rc42 + set-contains
f1/h4/h5/g4 rc42 (hm_set_contains_native=1 r7_native=1);
shard6 unit 48/48 + f01/f02/t04/t21/a01/a02 chain ok + t09
as_chunks reject; shard7 14/14 stdout byte-identical to oracle +
2 rejects; B6 micro_mangle true/true, B4 micro_ensures 42,
B2 nested p7/p8/p9 ok, Display p10 loud frontend fail after drop;
packed probe stdout byte-identical to oracle (sha256 699617e5...
d6426d0, SAUTF8 escaped=10849, bin 72,440B);
conv_real + math/num probes: B5/B4/?->*/B2 all applied
(display_dropped=1 macro_qrep=4 nested_hoisted=1 conv / 2 math,
ensures_semi=1 math) and the ONLY remaining frontend error is B1
`$y:f64` fragment specifier — chain still rc1 on B1, not faked;
probe4 (hand end-state) byte-identical oracle sha256 0949bca1...,
64,768B; prev accept.rt byte-identical sha256 07c6d8f2...b881,
140,128B; bob at inline rc42 38,248B and true file-mod
(mod at; + tail, via assembler) rc42 38,256B.
Whole bob crate still CI-only (memory ~0.2GiB avail); next blockers
in order: B1+B3 frontend, const-eval packed context, SIMD/Arc/
Mutex/cli-IO clusters + pool/kernel closure (shard8 census).

## Self-implement frontend (2027-01-01, user: don't wait xiaomao, local copy is production; sala c726857 syntax ref)
B3 const-mangle FIXED in local frontend (struct registry in sla_const_eval; packed shard equivalent + B3 regression tests). Packed const-eval cluster FIXED: VBytes, per-site step budget, VStruct index, slice-of-struct consts; probe_scale 622 sites chain rc0 stdout=oracle bin 291,352B (was step-limit death), probe_k 67 sites rc0=oracle; test_sla 1856/0 (baseline 1853+3). Patch frontend-consteval.patch.
Clusters SIMD/Arc/Mutex/cli-IO/pool/kernel: census+fix, 25 probes rc0, minibob 81,224B ok, compare94 no regression; frontend patch frontend-clusters.patch (separate copy, apply-check clean at report). Whole bob assemble 33 files external kernel inlined; translator stops at glob import collision (blend crate::csg::* line 685) - next cluster.
B1 macro typed param: shard blocked by execution-risk check on sla-frontend dir, parked not asked; probe harness confirms conv_real/math_int/num each exactly one B1 error, probe4 oracle byte-identical. B1 remains sole blocker for conv+real/math/num original chain.
Glob collision FIXED (translator main.rt 10,442 -> 11,078 lines, bin
531,496B; work/glob-fix/REPORT.md): root cause was R5 binding every
direct child incl. private items -- blend csg::* private ear_clip vs
mesh::* pub ear_clip. Now Rust semantics: visibility-filtered glob
(pub/pub(crate)/pub(super)/ancestor-private/enum variants), pub-use
re-exports through glob + qualified/explicit paths, target-side
local/explicit shadowing over target globs (render::turn), reference
priority explicit > fn-glob > local > module-glob order-independent,
glob ambiguity only at use site within one namespace, method-body
let/param shadows. Probes g01-g23 translator 23/23 + chain rc42 9/9;
compare94 MATCH; hello2 42/33,192B both modes; accept sha256
07c6d8f2...b881 unchanged 140,136B; shard7 reject 11/11 (04 line
8->10). Whole bob assemble 33 files -> translator --p0 passes R5,
next blocker as_chunks/first_chunk turbofish (fall.rt:372, assembled
10295), translator 11.8s; whole-crate frontend still CI.

## Chunk turbofish (2027-01-01, 8 shards + integrate)
as_chunks::<N>().0 Vec-copy block; as_chunks_mut::<N>().0 statement
copy-in/call/lane copy-back + callee &mut [E]->&mut Vec<E> sig rewrite
(+ get_mut binder mut); .1 remainder Vec-copy; first_chunk::<N> per-N
helper Option<&[u8;N]> (inferred only before from_le/be_bytes);
first_chunk_mut exact if-let get_mut pattern -> get_mut(n..n+K)
copy_from_slice; last_chunk[_mut] verbatim (frontend modelled);
array len expr -> front const alias; (A..B).contains(&x) -> range cmp;
macro invocation not shadowed by local value binding (bob read.rt k!).
Rejects loud: N=0/non-literal/inferred as_chunks, whole-tuple, mut .1,
non-pattern first_chunk_mut. Translator main.rt 12,009 lines, bin
560,664B. Probe t1 (bob fall+uv shapes) chain values = oracle
(22/8/7, 2/9/200, 1, 0; float print 22.0 vs 22 frontend formatting).
compare94 MATCH; hello2 42/33,192B both modes; accept 140,136B sha256
07c6d8f2...b881 unchanged.
Whole bob translator --p0 PASSES (13.4s): as_chunks=2 as_chunks_mut=3
first_chunk=2 first_chunk_mut=1 len_alias=2 sig_rewrites=1
range_contains=1, bob.sla 1,832,212B. Frontend (consteval+clusters+
b1+chunks patches; chunks = const-pattern via const_env, stacked
attrs after derive, keyword field names go) progressed past chunk/
macro-k/or-pattern/repr/go blockers; next blocker Mutex tuple field
inference (bob.sla:1788 Mutex::new((files, usize::MAX, Ok(())))).
CI whole-bob pushed: ocaml-sa probe/sart-whole-20270101 bb63d09,
tag rt2sla-bob-whole-20270101a (workflow rt2sla-bob-whole; hard gates
test_sla/hello2/accept+oracle/bob assemble+translate, frontend/sart/
oracle readings). Frontend patch order consteval, clusters, b1, chunks
apply-check clean on 37e8404.

## Bob --help heap OOM root fix (2027-01-01, 8 shards + integrate)
Root cause: frontend lowering of Vec<Prim>.get(range)/get_mut(range)
materialised a packed copy of the WHOLE Vec per call and never freed it
(vec_slice_pair via __str_slice). bob uv block match-copy does both per
inner step with out.len 27k-42k, leaking ~2 whole-Vec copies/step until
the 256MiB SA arena filled (req=35188=out.len+1, rc235, --version ok).
Not inflate non-termination, not Vec growth, not find/SIMD (shards 1-8,
work/bob-oom/). 1024MiB heap build gave byte-identical help, finite leak.
Fix in local frontend (sla_lower.ml): vec_slice_pair_range packs only
[lo,hi); mut-view header 16B [len][lo], flush writes back at lo;
readonly get(range) copy slot pre-allocated before bounds branch and
freed at consuming statement end (scalar/array let, expr stmt, scalar
assign; slice/aggregate bindings keep). Call-arg claim loads slot.
Readings: getrange probe rc235->rc0, getmut offset writeback ok;
whole bob chain bob_bin 8,190,760B, --help/noargs 646B sha256
1b531e4f... byte-identical oracle 0.18s (was OOM 3.4s), spec/spec cli/
version/unknown byte-identical; hello2 42/33,240B, accept sha
07c6d8f2...b881 unchanged. plate/flange GLB still differ from oracle
(material name NULs in plate JSON/GLB +28B; pre-existing, old bob_bin
identical sha 2256e18b..., not this fix). test_sla +2 range-pack tests.
CI tag b: cumulative patch regenerated (work/bob-oom/), workflow draft
hard-gates help/noargs/version/spec cmp (shard7).
CI tag b done: ocaml-sa probe/sart-whole-20270101 2f4873d, tag
rt2sla-bob-whole-20270101b, run 53160208620 success (hard gate:
help/noargs/version/spec cmp + frontend/sart/link/oracle rc).
Local test_sla 1871/0, slabob subset 299/0.

## integBC: strref + fsin/fcos/tan + whole verification (2027-01-02)

Cluster B (bare String alias) + C (x87 trig reduction), on top of integA
(fd unify [ptr-8] + accounting + outline idx, frontend+sart both trees,
churn heap4 three arms pass). Evidence: work/plate-glb/integBC/.

Strref (sla_lower.ml): Prim Ptr (String pair) heap-duplicates on every
aggregate/Vec/array copy (deep_fixup, vec_copy_elem, array_copy,
prim_convert_copy), ty_needs_fixup/has_dup_releasable_interior include it,
release_dup_at frees the duplicate, memcpy_elem_ok excludes it (Vec grow
word-moves instead). Completion found by whole-bob verification: &str and
String share Prim Ptr, and aggregate slots release by freeing the buffer,
so construction (store_value_at) must always store an owned heap copy --
bob Quoted(&name,false) temporaries and (&str,&Mesh) picked tuples were
freeing the owner's part/material name buffers (probe8: ZZZZZ overwrite
before, intact after). Dup is outlined as __sla_str_dup (need_str_build
helpers) after the inline copy pushed export::glb to 5019 insns over the
5000 fn-size guard. probe/probe2/probe8 chain stdout identical to oracle.

Trig (emit_asm.ml + sart templates id19/id20 blob, tan plaintext, both
sart trees identical): Cody-Waite quadrant reduction for |x|<=256
(4-term fdlibm pio2 split), x87 path kept outside. sin(pi) f64 bits
0x3ca1a62633145c07 and f32 bits match oracle; f32 p1 stdout identical,
p2 residual 1-ulp tan/sin/cos at 3 points + pre-existing asin NaN sign,
p3 only pre-existing f32-literal to_bits diff. sa-cold rebuilt
10,894,848B sha256 e11542e83a0fb799996af44d10130f5bc150f641164856ad6
39fad1c882138ab. Sart T-blob greedy re-encode 693,426B (integA step
692,947B, +43,163B over the 649,784B original extraction; BEAR asked via
relay to re-extract with the extraction toolchain to reclaim).

Whole bob (RT2SLA_P0=1, 124.8s): bob_bin 8,342,424B sha256
d2eb1da31f0c199d9e35a5047889b4384c9f1201fb6857fbd6f87835a44e35cd.
plate GLB 35,788B sha256 53dc5309bdcec3673e244a609d941c35882cf2a8c4f
cc2f61ed25ce9c0dfd390 byte-identical oracle; flange 22,816B sha256
779ba8d2d4ba5ad9cabf9400eb12fe167a58e436f214eabfadab33c455556576
identical; y1 cut112 15,040B sha256 9c06beb8515b6031a85ef1245e2556f
438842659096ec2cba83bd75b3fb22780 identical; material steel in eval
JSON and GLB. Segs sweep 72..256 (10 points) GLB identical oracle.
help 646B, version/spec/spec cli/spec materials/unknown byte-identical.
Shard1 pipe set: 47 GLB identical; 20 two-part/small shapes still fail
(rc235 OOM garbage req / segfault / parse corruption) -- reproduced on
pre-integBC bob_bin too, pre-existing, not this cluster.

Regression: compare95 files=95 match=95 MATCH; hello2 output 42,
33,240B; accept rc0 stdout sha256 07c6d8f2d220de613254debc8ce3efaef
85e34561a00e12340f858101aa7b881 (bin 136,128B, was 140,136B);
test_sla full 1871 passed / 0 failed / 0 skipped (7m13s).
Cumulative frontend patch vs pristine 37e8404 regenerated:
work/bob-oom/frontend-cumulative-37e8404-to-prod.patch (252,271B,
8 files incl. emit_asm.ml), apply-check clean on pristine worktree.

## pipe20 integrate: extended-pattern borrowed-match UAF root fix + trig80 + asin/f32 (2027-01-02)

Root cause (not AST refcount, not quarantine): any or-pattern arm
sends the whole match through the parser's extended-pattern desugar
(`desugar_ext_match`), whose per-arm cond/extraction matches over a
borrowed scrutinee released the owner's interiors.  Bob `waits()`
scans ahead into the next statement and `reads(&Expr)` (or-pattern
arms Flat|Neg|Not, Bin|Index) freed that statement's
`Box<(String, Vec<Expr>, Vec<Kwarg>)>` block + args buffer and
String buffers before the first statement's CSG churn; quarantine
reuse past 32MiB then overwrote `args.len` with a geometry
coordinate (`req=18*n+8`, n=f64 -0.46194) -- rc235/139/1 by exit
shape, segs89 threshold, heal statements = scan stops before the
victim.  Probe `work/pipe20/integ/probe_waits.rt` reproduces
(args_len = coordinate bits after 86MB churn); plain match passes,
one or-pattern anywhere corrupts; reads SA had
`release_tuple(it); sa_mem_free(it)` on the borrowed Box.

Fix (sla-frontend): parser cond matches bind nothing (binders
stripped to `_`); `match_tail_borrow_ty` no longer requires a
synthetic scrutinee name, so extraction `let it = match e {
Call(it,..) => it }` over borrowed `e` binds a borrow;
String payload binder of a borrowed match marked durable and
excluded from arm-end binder release.  reads SA now emits zero
frees.  Shard3 B1/B2 also fixed: field/index assignment
materialises RHS into a temp home before releasing the old value
(`m.verts = xform(&m.verts)` UAF); Vec remove/pop byte-move
transfer + byte-move tail shift (was deep-copy, O(len) interior
leak), retain releases every releasable dropped element (was
Box/RefCell only), whole-array assignment builds into a temp home
then releases old elements.  Leak probes remove/retain/arrassign
20000 rounds rc235 -> ok; mesh_probe ALL OK.

Trig (shard5): Cody-Waite multiply-subtracts moved to the x87
80-bit stack, r feeds fsin/fcos/fptan from st(0) (emit_asm +
sart blob id19/id20 + tan plaintext, both sart trees;
`work/pipe20/integ/apply_trig80.py`, blob 693,467B roundtrip OK,
sa-cold 10,894,848B sha256 79cd5103...).  p2 thirty values
byte-identical oracle.  Shard6 patch applied (asin/acos NaN sign
blend, f32 literal/const/assoc materialisation via fptrunc,
to_bits/next_up defence) + interp sa_math_asin/acos NaN sign
mirrors the x87 template; six probes identical.

Readings: accept `--rebuild-small` pipe 67/67 (20 baseline
failures all fixed, no new), CLI 8/8, plate GLB 35,788B sha256
53dc5309...d390 and flange 22,816B sha256 779ba8d2...6576
byte-identical oracle (unchanged), hello2 42/33,240B, accept
stdout sha256 07c6d8f2...b881/136,128B.  Pipe set vs
rattle-direct oracle (CI caliber, local bob_oracle 1,823,296B):
69/69 (accept 67 + plate + flange).  test_sla full 1876/0
(1871 + 5 pipe20), slabob subset 302/0, compare95 MATCH.
Whole bob rebuilt: bob_bin 8,346,520B sha256 4d66d711...c6 in
work/bob-oom/ (was 8,342,424B).  Cumulative frontend patch
regenerated (279,505B, 9 files, apply-check clean on 37e8404);
sart cumulative patch vs cc0653a (1,388,773B, apply-check clean)
-- CI sart pin predates integA/BC+trig80, so the workflow applies
it like the frontend patch.

CI tag c: ocaml-sa probe/sart-whole-20270101 0d76dbf (translator
unchanged sha256 027ecbe1...c7a9, cumulative frontend+sart
patches, pipe manifest 69 -- draft said 67 but accept set is 67
excluding plate/flange, manifest is 69 rather than shrinking),
tag rt2sla-bob-whole-20270101c, run 53171596869 success
(artifact readings: TEST_SLA_COUNT 1876/0, PIPE_TOTAL/PASS
69/69, BOB_plate/flange_GLB_CMP=0, BOB_CHAIN_BYTES=8,346,520
= local bob_bin, APPLY frontend+sart cumulative both 0).

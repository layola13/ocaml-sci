# RESULT-W1REC-L2-PREP (candidate evidence, awaiting muse ruling)

Segment L2 candidate (from 63160 recon, reported in L landing
63215): remove the four scalar zero-fill loops in slanginx
outcome_init (path 1024 + ua 256 + remote 64 + method 16
stores per request). All Outcome readers are len-bounded:
copy_capped_* writes cap bytes and sets len=cap, seal_access
copies min(len, cap), log paths pass ptr+len.

## Build route

Current ocaml-sci build-asm rejects .sla text
(ForbiddenSyntax), so the candidate was applied to the .sa
form exactly as every W1 segment builds:
w1recL2_apply.py excises the loop blocks from
@sla__outcome_init in cell1/slanginx-main.sa (194 lines),
keeping the status/body_bytes/*_len resets. The matching
.sla edit is w1recL2-main.sla (md5 81d66cb8). check on the
variant: OK, 40437 instructions (base 40605-class).
Binaries: L2base (fresh rebuild of unmodified .sa)
8c5cab94, L2 07556be2, landed L1 d22febb2. asm diff
base-vs-L2: 309 lines, all inside outcome_init removal
plus label renumbering.

## Price (w1recL2_price.json, ABBA, bad=0 err=0 all cells)

- c8 pair0 cpu 0.1458 -> 0.1146 (-21.4%), utime 0.0354 -> 0.0183 (-48.3%)
- c8 pair1 cpu 0.1354 -> 0.1217 (-10.1%), utime 0.0354 -> 0.0200 (-43.5%)
- c32 pair0 cpu 0.1765 -> 0.1788 (+1.3%), utime 0.0365 -> 0.0292 (-20.0%)
- c32 pair1 cpu 0.1812 -> 0.1502 (-17.1%), utime 0.0362 -> 0.0227 (-37.3%)

utime falls in all four pair cells; cpu falls in three of
four (c32 pair0 stime noise +0.0096 swamps the utime win).

## Gates on L2 binary (md5 verified 07556be2 before run)

- acceptance 49/0 (w1recL2_acceptance.log)
- gtdiff 10/0 ALLPASS (w1recL2_gtdiff.log)
- silent 20/20 both arms (w1recL2_silent.log)
- counter classes match L1 (w1recL2_counter_ours.log)
- stale-tail counterexample PASS (w1recL2_staletail.log):
  DELETE + 300-char path + 200-char UA, then GET /hello.txt
  UA "X" on the same connection; log lines exact, no tail
  bytes from the long request in method/path/UA.
- test_sci not rerun: compiler unchanged, candidate is
  app .sa only; L1 test_sci 456/0 stands for the compiler.

## Landing-route question for muse

The change lives in slanginx app source (src/main.sla) and
its generated .sa, neither of which the ocaml-sci repo
carries. Options: (a) land as slanginx source patch +
regenerate slanginx-main.sa through the sla frontend;
(b) land the .sa excision as the build input of record
with w1recL2_apply.py in-repo; (c) close L2 and take the
handoff/EAGAIN residual next. Checkpoint commit carries
the evidence either way; nothing landed yet.

## Landing (muse 63220: L2 do it)

- slanginx source patch committed on branch
  xiaohuoji-l2-outcome: 1688e85 (src/main.sla, zero loops
  removed with len-bounded rationale comment).
- Build input regenerated: cell1/slanginx-main.sa now
  md5 2c725076 (pre-L2 backup slanginx-main.sa.preL2),
  produced by w1recL2_apply.py from the pre-L2 .sa.
- Final binary slanginx-ours-w1L2f md5 17d13083 (rebuild
  of the priced source; priced binary was 07556be2, same
  .sa md5, layout variance between rebuilds).
- Full gates on final binary (w1recL2_verify.log):
  test_sci 456/0, acceptance 49/0, gtdiff 10/0,
  silent 20/20, stallrepro rc0, counter parity ours=gt,
  pipefin baseline shape, staletail PASS.

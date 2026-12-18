# Segment K: utime residual (muse 63071)

## Root cause

J2 utime was 0.085-0.093 s/1k against GT 0.029-0.033
(w1recK_price.json), while stime was lower than GT and the
syscall census showed fewer calls (poll 3.49 vs GT 4.07/req).
The gap was pure userspace: slanginx outcome_init zeroes
1360 bytes per request in sla byte loops, and the generated
code paid about five free-check calls per iteration. The
referee annotated scalar temporary releases owned=true, so
emit_asm emitted call .Lsa_free for each; the helper is a
guaranteed no-op for scalars (null/range/magic checks) but
the call and stack traffic are paid per byte.

## Change

K1 (lib/referee.ml, Release annotation): a scalar temporary
(ephemeral, not an alloc root, not Ptr/Blob_handle typed)
owns no heap block, so its release is no longer annotated
owned. Heap owners keep their frees: alloc roots and
Ptr-typed registers are excluded, interior/borrow releases
were already no-ops. The interp ignores Release; only
emit_asm reads owned.

## Price (same-window paired, w1recK1_price.json)

utime c8: J2 0.0904 -> K1 0.0304 s/1k (GT 0.029-0.033);
c32: 0.0927 -> 0.0351-0.0367. CPU c8 0.188 -> 0.130
(-31%), rps 4582 -> 5465 pair1. RSS flat 11492 -> 11496 KB
over 5x24k c8 requests (no elided-free leak).

## Gates (K1 binary 4c395896, w1recK1_verify.sh)

test_sci 456/0, acceptance 49/0, gtdiff 10/0, silent
20/20 = GT, stallrepro rc0, counter parity (oversized/
drip/conn65/pipeline all GT class), pipefin identical to
baseline (pre-existing pipe+FIN gap unchanged).

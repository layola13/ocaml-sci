# RESULT ruili-c out_begin same-block nesting/alias
# evaluation + alignment (2026-12-18)

Registered residual (funnel-out RESULT): `sa_cx_out_begin`
nesting on the same block (an arm funnel-writing into its
own destination) would copy the real prefix over un-synced
shadow prefix bytes; no converted arm nests same-out.
Audit verdict: true begin-inside-begin nesting is
unreachable from the SA surface, but the one-call
same-block alias shapes a caller can construct did
diverge in the base64url arms; those are now aligned by
input snapshot on range overlap. Sequential same-block
reuse was already correct and is probe-pinned.

Baseline: `ruili-c` head
`48051880aaa15c9f0261918b9686531e961e2b64` (resweep10,
pushed, suite 734 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched (AGENTS.md C-deferred note read; dispatch
governs, as in prior segments). Not pushed; main
session pushes.

Commits: checkpoint `9fc2266` (probe) -> implementation
`4d46773` -> this RESULT. Full hashes in the worker
report.

## Audit

Converted `sa_cx_out_begin` arms (5): sock v4/v6 parse,
base64url encode/decode, crypto random_bytes. Between
begin and end each arm only writes plain bytes into the
returned pointer; none calls back into SA code or
another funnel arm, and none has an internal C caller
(dispatch-table entries only). The js callback surface
is poll-model (no SA invocation from C) and the thread
arms are synchronous, so a second begin on the same
block cannot interleave inside the first. The registered
nesting shape is unreachable as stated.

Reachable same-block shapes in one call, measured
against the interpreter (which snapshots input with
bytes_of_ptr before the out_len store and the out copy):

- base64url encode data==out, in-bounds block: C wrote
  in place, the expanding output overwriting unread
  input. DIVERGED. (Overshoot small block was already
  safe: input reads real memory, output lands in
  shadow.)
- base64url encode/decode out_len==data, in-bounds:
  the slot64 need store corrupted the input head before
  the read loop. DIVERGED.
- base64url decode data==out: shrinking, group reads
  precede writes; already matched.
- sock parse text==out: both ends zero the destination
  before reading the text (interpreter mem_copy_in zero
  first), so the parse fails rc 0 with the block zeroed
  on both ends. Already matched; no change.
- out_len==out small block: slot store, then encoded
  bytes over it, tail slot bytes retained past need;
  already matched.
- Sequential reuse of one small block across calls
  (encode -> sock parse -> encode): begin copies the
  authoritative real prefix over the shadow prefix, end
  syncs back, overshoot tail bytes from the earlier
  longer write retained exactly like the interpreter
  zero-grown block. Already matched; probe-pinned.

## Alignment

Prelude `sa_cx_overlap` (range test, overflow-safe
difference form) and `sa_cx_alias_snapshot` (malloc
copy of the staged input). Base64url encode/decode
snapshot the input before the out_len slot store when
the input range overlaps the out range (need bytes) or
the out_len slot (8 bytes); the snapshot is freed on
every exit (cap 9, out NULL, decode invalid group,
success). Non-alias calls pay two range compares and
no copy. Snapshot malloc failure returns 1 before the
slot store (OOM-only divergence, registered). Reserved
names +2. Sock parse and random arms unchanged.

Broader funnel alias (out_copy arms whose input aliases
the destination) was not audited here; most compute
into a temp before copying, but that is a separate
pricing item, not claimed.

## Probe and readings

`core_out_begin_alias`, 30 checks: encode in==out
in-bounds (rc, first/last byte, out_len), encode
out_len==data, decode out_len==data, decode in==out,
encode in==out small overshoot, sequential tiny-block
reuse encode/sock/encode with tail retention, sock
text==out zero-first, encode out_len==out tiny.
Expectations verified against the interpreter first
(ok exit 0). Manual fail-before: interpreter ok, C err
(cnt 25/30). Fail-before full suite: 734 passed;
1 failed, exactly the new probe.

Manual pass-after: build-c `cc -std=c99
-pedantic-errors -Wall -Wextra` clean, ok exit 0;
ASan/UBSan (detect_leaks=0) ok. Extra manual shapes
9 checks, both ends ok: partial-overlap encode
(out = data+4), cap-fail encode with out_len==data
(rc 9, slot written, out untouched), decode invalid
group in==out partial prefix. Emit-text check pins
`sa_cx_overlap`/`sa_cx_alias_snapshot`.

- Pass-after full suite: 736 passed; 0 failed;
  0 skipped, no failing names (734 baseline + probe +
  emit-text check).

## Residuals

- Snapshot malloc failure returns 1 before the out_len
  store; interpreter would store and proceed (OOM only).
- Broader out_copy-arm input/destination alias audit
  not done; separate pricing item.
- Recv/read cap sentinel-on-cap remains (muse 63269);
  const recv destination priced with that conversion.
- Unknown-pointer hole (provenance), abort-vs-sentinel,
  repo AGENTS.md deferred, emit_asm divergences:
  unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

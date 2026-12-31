# Drop-only smart-pointer values (epoch141)

## Root and generic repair

The compat drop-only call path in `lower_user_call` releases an argument
without making the ordinary entry copy. It passed every lowered operand
to `release_at`, which requires a home containing the value. Rc/Arc/Box/
RefCell expressions instead return the handle word itself; in particular
`mem::replace`/`take` loads the old handle from its temporary home.
`release_at` then loaded a second word and interpreted the allocation's
count/payload as an allocation pointer. Unchanged bob's ordinary part
replacement, instance replacement and reused names all SIGSEGV.

Use the existing `rc_drop_base` for Rc-family handles and
`release_box_base` for Box/RefCell values. Home-valued aggregates retain
their existing release path. Do not change helper recognition, ordinary
call copies, borrowed-call rules, backend, heap or borrow gates. There is
no helper/business-name test; Rc/Arc counts and nested payloads are
actually released rather than suppressed.

## Acceptance

- Sixteen new plus sixteen adjacent regressions: default and `SLA_MOVE=0`
  each32/32. Owner-container runtime32/32; build and AST/YAML/diff pass.
- Covers Rc/Arc/Box/RefCell replacement, fresh constructors/clone,
  mem::take, bound-old disposal, computed Vec tuple-field places, native
  control paths and UseAfterMove rejection.
- Nested Arc<Box<Payload>> pressure checks80 replacement pairs of
  65536-element f32 Vecs (80MiB cumulative buffers at8-byte stride),
  validates the final element, Rc inside2 and after-scope1, heap unchanged.
- Final unchanged bob cold compile exit0, single9.45s observation under
  concurrent subset work, existing fsin fallback only.
- Original instance7/7, pivot10/10, SVG4/4, version/help7/7 plus
  fills-picture, material-name and picture-that-shines3/3:31/31. The
  original loaded quad.obj emission subcase no longer SIGSEGV.
- Ordinary/instance/reused-name replacement GLB+OBJ (six artifact pairs)
  byte-identical to original-STD oracle; GLB validity checked. Instance
  GLB JSON summaries still report local bounds instead of oracle world
  bounds; OBJ summaries match. Do not count this as JSON parity.
- Six further geometry scenes and decoded emissive PNG7/7 in
  `/mnt/e/projects/bob-models-20261230/epoch141`.
- Five fresh decoded PNGs equal epoch140; cube/pocket remain nonexact
  oracle MAE0.0052083333/0.0104166667, three emissive scenes exact.

## Independent unresolved cases

External conditional smart-handle place replacement still updates the
wrong target in a control case; borrowed smart-handle disposal can change
Rc count. These are not accepted or hidden by weakening expectations.
Automatic Mutex cleanup, owned copy-tail/array leaks, remaining original
batch/Unicode/geometry/timeouts and nonexact PNGs remain unresolved.

Epoch140 compiler GHA52908023546 independently read completed/success.
Epoch140 unchanged sweep52908023568 was last queued, not successful.
Full epoch141 compiler and unchanged-bob sweeps belong in GHA after this
independent commit, not local full sweeps.

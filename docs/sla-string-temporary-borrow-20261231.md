# Computed String borrow pairs (epoch138)

## Root and repair

`ref_value_addr`'s compat temporary path lowered a String call to its
pointer/length result, then treated `Prim Ptr` like a scalar and allocated
only eight bytes. Borrowed String receivers and deref coercions load both
words, so the length read at `+8` was uninitialised. Preserve both words in
a sixteen-byte home, using the already-lowered result exactly once. Buffer
ownership and computed-buffer cleanup remain unchanged.

The escape checker previously saw no owned root for `&make()` and accepted
returning its local pair address. Computed address-of values now carry local
temporary taint; direct return, local alias return and container escape
reject with BorrowEscape. Literal borrows (notably the static empty slice)
retain their existing rules. Native computed borrow rejection is unchanged.

## Verification

- Fifteen new plus eighteen adjacent regressions: default and `SLA_MOVE=0`
  each33/33. Covers both String/str trait impls, direct/function forwarding,
  branches, aliases, shadowing, one evaluation, mutable temporary,
  native/compat isolation, UseAfterMove and three escape forms.
- Pressure uses20000 computed2048-byte formatted Strings (over40MiB of
  cumulative allocation), validates content and adjacent Rc cleanup.
  No heap expansion or release suppression. Owner-container runtime32/32.
- Unchanged bob original SVG4/4, version/help7/7 and material colour names1/1.
- Script-only16x12/spp1 cube, pocket and red emissive sphere decode
  **identically** to unchanged original-STD `--unproved` oracle (MAE0).
  Previously sphere was192 black pixels, MAE38.611111. Diagnostic preset
  source copies are not used for application acceptance.
- Original80x60/spp16 fills-picture cases still exit160 on all three shapes.
  Full bob correctness is not claimed.

## Separate unresolved issues

A large String built by repeated `push` inside a loop runs out of memory
even when bound and borrowed normally (owned and computed controls both
exit235); not caused by pair materialisation. Numeric reads of an adjacent
Rc through a combined boolean can also leave a live SA register. Existing
nested-owned-array, aggregate copy-tail and shadow-return cleanup defects
remain independent. None is hidden by changing their pressure expectations.

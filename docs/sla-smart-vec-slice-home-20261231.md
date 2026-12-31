# Borrowed smart-pointer Vec slice homes (epoch135)

## Root and generic repair

`Option<&Value>` matched with `Some(Value::List(xs))`, where the
payload is `Box<Vec<Value>>`, gave `xs` the borrowed Box handle-slot
address. `xs.len()` already loaded the handle and read the actual Vec,
but `slice_pair` treated the slot itself as a Vec home. Its data pointer
and length therefore came from the wrong addresses. The direct `&Value`
control passed while the Option-wrapped case returned 1 instead of 42.

The compat Box/RefCell/Rc identifier slice path now calls
`lower_vec_value` with an explicit dereference. This uses the existing
slot-aware pointer resolution, and skips the Rc header exactly once.
Calling it on the bare identifier would still return the borrowed slot,
so that intermediate attempt was rejected by the minimal reproduction.
No parser, backend, application-name special case or bob edit is involved.

## Safeguards and local verification

- Native smart-pointer slicing remains rejected; `UseAfterMove` after
  transferring a Box into Arc remains rejected.
- Ten new cases cover Box/Rc Option and Result, nested Option patterns,
  direct owners, empty/nonmatching slices, RefCell's existing
  `__slice_view` surface, and 300 scopes with Rc content/count cleanup.
  RefCell `as_slice().len()` is not claimed as a supported method surface.
- The pressure case compares the view's count with the live source count:
  `SLA_MOVE=0` deliberately keeps the source Vec alive too. Scope-exit
  counts must still return to one; releases are not suppressed.
- Ten new plus sixteen adjacent regressions: default **26/26**,
  `SLA_MOVE=0` **26/26**. Existing owner-container runtime **32/32**.
- `dune build bin/main.exe test/test_sla.exe` and `git diff --check` pass.
  New cases are registered in default and move-disabled GHA runs.

## Unchanged bob acceptance and remaining defects

Original pin: `689603988d84789473f795b675bbe93106859ee0`.
Cold build succeeded; single measured 9.28 s, not a benchmark. Existing
`fsin` fallback is the sole fallback. Original SVG **4/4** and
version/help **7/7** pass. Six model commands produce exit0, complete
successful scene JSON, and twelve newly decoded/validated GLB/OBJ files
(`commands-135.json`, `geometry-validation-135.json` in the audit model
directory).

An independent root using original `lang::parse` and `Interp::run` now
reports `16 12 1 true` for both tuple and list sizes; scalar size reports
`16 16 1 true`. Script-only deterministic 16x12, spp1 cube and sphere
renders produce valid PNG dimensions and successful JSON, with no CLI
dimension override and no heap change. RGB pixels were decoded against
the corresponding original-STD `--unproved` oracle: **not identical**
(cube MAE 18.203125, sphere MAE 38.6111111111). This is not final rendering
acceptance.

The shorthand pocket scene (`box(4,2,3) - ...`) exits229 with the existing
nonmatching-pattern extraction panic in both epoch134 and epoch135,
including plain eval; this is not an epoch135 regression and is not
hidden by reusing the successful original SVG fixture. Three bounded
original rendering/empty-scene tests remain failed (multi-thread render
exit160 and existing no-face CSG panic). Full bob/corpus sweep and pixel
oracle acceptance remain open; full suites belong in GHA.

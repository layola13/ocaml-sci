# Borrowed computed match joins (epoch146)

lower_match correctly detected borrowed scrutinees for payload binding,
but its join cleanup released every non-place syntactic scrutinee. A
function returning &Enum is computed, not an owned temporary. The join
therefore released an owner's String/Rc payload after if-let/match.
Reuse the existing scrut_borrowed classification to gate join cleanup.
This is not release suppression for owners: the computed owned enum
control still releases its nested Rc each iteration.

Evidence:
- Original far(&Vec<S>)->&S if-let control count3->2, exit1 before;
  same unchanged control exit42 after the fix.
- Four registered cases: compat single borrowed call,300-round borrowed
  content/count2->1,300-round owned computed enum count1, native rejection
  (direct matching &E is still unsupported). Nine adjacent cases;
  default/move0 each13/13. Full mixed reset/tuple control separately leaks
  with move0; this independent aggregate-copy defect is NOT accepted.
- Compiler build, AST/YAML/diff checks pass; owner-container runtime32/32;
  unchanged bob cold build0 epoch146 existingfsin fallback1; original
  adjacent31/31; six geometry scenes + decoded emissive PNG7/7.
- Original combined GLB+PNG remains exit1/no renderable part. Diagnostic
  trace_cache itself triggered the same borrowed-match join release, so
  its decreasing-count observations were observer-induced and must not
  be used to conclude Interp.reset is the remaining culprit. Expr Call
  becoming Num and combined failure from earlier traces remain real.

No bob/backend/heap modifications, no native gate expansion, no borrowed
payload ownership changes. Full suites only in GHA; animation/read/pixel
acceptance remains open.

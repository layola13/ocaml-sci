# RESULT ruili-c E-class toml whole-family expansion (2026-12-17)

Segment: E-class toml whole family into the emit_c core surface
(muse relay 60634 order multipart -> regex -> json -> toml ->
yaml; ts not mirrored; user ordered overnight work).  Branch
ruili-c, baseline head c50aa9e8455cbe3105f5ebc6adbf3d74839ccc92
(json negative-klen fix, pushed to remote), suite baseline
589 passed; 0 failed (tls mtls pre-existing flaky, judged by
failing names).

## Expanded names (29, whole family)

All `sa_toml_*` names in the interpreter dispatch:

- document: parse, new, free, last_error, stringify
- read: kind, get_string, get_datetime, get_i64, get_f64,
  get_bool, array_len, table_len, array_get_string,
  array_get_i64, table_key_at
- write: set_string, set_datetime, set_i64, set_f64,
  set_bool, set_table, array_push_string,
  array_push_datetime, array_push_i64, array_push_f64,
  array_push_bool, array_push_table, remove

## Semantics mirrored from lib/interp.ml

- Handles from the shared next_handle counter via sa_nh_alloc
  (base 100000, append-only, never reused; shared with the
  multipart family, distinct from fs_next 1000000).  The
  counter block moved out of the multipart-only emit into a
  shared emit gated on multipart_present || toml_present, so
  interleaved multipart/toml handles keep the interpreter
  numbering (probe: toml 100000, multipart parse 100001,
  toml 100002).  One doc table; cross-family handles miss.
  SA_CORE_LINK definitions, zero new link dependencies (libc
  only: malloc/realloc/calloc/free, memcpy/memcmp, strtod).
- tval kinds 1 string / 2 int / 3 float / 4 bool /
  5 datetime raw text / 6 array / 7 table, insertion order
  preserved.  created_as 0 implicit / 1 dotted / 2 header /
  3 inline; duplicate keys and table redefinitions are hard
  parse errors, never last-wins; inline tables cannot be
  extended; `[a.b]` then `[a]` is fine, `a.b = 1` then `[a]`
  is a duplicate error.  Root table created=2, header=true.
- Parser: basic/literal strings single and multiline
  (first newline trimmed, up to two extra closing quotes,
  backslash-whitespace trim), escapes incl. \e and
  \uXXXX/\UXXXXXXXX with surrogate and >0x10FFFF rejection;
  bare and quoted key segments; dotted keys; arrays and
  inline tables; strict TOML v1.0 scalar validation
  (leading zeros, underscore placement, signed radix, i64
  range, float form, leap-year dates, time/offset bounds,
  lowercase t/z; numeric token >128 chars rejected after
  the datetime category check; space-separated datetime
  joined with T without validating the time tail, exactly
  as the interpreter).
- Read codes 0 ok / 1 invalid or type mismatch / 2 bad doc /
  3 missing path.  Out slots cleared before doc lookup
  (kind/get_bool clear as u32, low 4 bytes only; get_f64
  clears double 0.0); null out -> 1 with no clearing.
  kind path "" -> 7; table_len/table_key_at path "" address
  the root; array index out of range or negative -> 3,
  element type mismatch -> 1.  Negative plen reads as the
  empty path (bytes_of_ptr mirror); plen > 0 with null path
  -> 1.  Parse len < 0 or len > 0 with null bytes returns 0
  with err `toml: invalid argument (null bytes)`; failed
  parses consume no handle.  last_error cleared at parse
  start only; empty err -> 3 with slots cleared; error text
  `toml: duplicate key (<key>) at line L, col C` /
  `toml: syntax error (<msg>) at line L, col C`.
- Paths dot-separated with quoted segments (no escapes),
  empty segments dropped, array elements only via explicit
  numeric segment (optional +, overflow-checked).  Write
  side: set replaces, intermediate tables created=1, inline
  tables descendable, arrays addressed only via numeric
  segment into a table element; set at `arr.0` -> 1; push
  creates the array when free, blocked by existing non-array
  or (aot and not push_table); set_table existing table ->
  0, existing non-table -> 1; push_table creates created=2
  header table and marks the array aot; remove key or array
  element, missing -> 3, empty path -> 1 for
  set/push/set_table/remove; bad doc -> 2 before plen
  checks; set_bool masks with 0xFFFFFFFF; negative vlen is
  the empty string.
- Stringify: scalars first, then `[table]` sections, then
  `[[aot]]` sections, insertion order per pass;
  inline-created tables still stringify as sections; inline
  form only inside arrays/inline values.  Float write: nan
  any sign -> `nan`, +-inf, else shortest fixed notation
  (never exponent) plus `.0` when no dot/e/E (1e20 ->
  100000000000000000000.0, 5e-7 -> 0.0000005, -0.0 -> -0.0).
  String escape on write incl. \u00XX uppercase hex for
  other control bytes; bare key iff nonempty [A-Za-z0-9_-]+.
- get_string/get_datetime/table_key_at/stringify/last_error
  return interned pointers (same text, same pointer, survive
  free); inputs snapshotted before out-slot clearing or
  mutation (aliasing), following the multipart/json
  precedent.

## Probes (fail-before / pass-after)

Three core_toml_* cases replace the stub_e_toml pin; expected
values verified against the interpreter (sa run ok x3) before
encoding:

- core_toml_parse (159 checks): parse/kind/get_*/array_len/
  table_len/array_get_*/table_key_at/last_error/free,
  quoted and dotted paths, interleaved multipart handle,
  bad doc/missing/type codes, out-slot clearing.
- core_toml_write (106 checks): new/set_*/push_*/set_table/
  push_table/remove/stringify exact bytes, aot sections,
  inline-table stringify form, float text forms.
- core_toml_edge (249 checks): scalar accept/reject table,
  string forms and escapes, duplicate/redefinition errors
  with exact last_error text, null/negative length edges.

Fail-before checkpoint f9795b330ab83e18f3e0eb479732de7a47ec4fbb:
full suite 588 passed; 3 failed (only the three new
core_toml_* cases).  Two probe encodings were corrected
during pass-after without changing semantics: the embedded
cases now define ERR_MSG (the shared prelude carries only
OK_MSG; the first fail-before run trapped UnknownRegister on
that encoding defect, re-verified fail-before with the
corrected encoding against the baseline emit_c: the three
cases FAIL on the weak-stub sentinel, multipart/json cases
ok), and the INT64_MIN expectation is checked via
add 9223372036854775807 / chk -1 (the literal is not
pedantic C).

Manual differential: each probe built with build-c and
cc -std=c99 -pedantic-errors -Wall -Wextra, all ok; ASan+UBSan
(detect_leaks=0) all ok (leaks are the append-only tables).
Two helper defects were caught and fixed by ASan during
pass-after: float-token strtod copy over-read/over-wrote by
one byte, and path snapshot dereferenced a null path with
plen > 0 before the r=1 check.  Hand checks: arity-mismatch
sa_toml_kind falls back to the weak stub (sentinel -1);
a program declaring no toml extern emits no toml helper
block and no sa_nh counter.

Pass-after full suite: 591 passed; 0 failed; 0 skipped
(baseline 589, stub_e_toml replaced by three cases).

## Commits

- f9795b330ab83e18f3e0eb479732de7a47ec4fbb ruili-c: E-class
  toml whole-family expansion probes checkpoint (fail-before)
- aca75960b2d5db071109c61cffc12dc41e935cf3 feat(emit_c):
  toml whole family in core surface (29 names, sa_nh_alloc
  base 100000)
- (this commit) docs: RESULT toml whole-family segment

Bundle ~/workspace/ocaml-sci-ruili-c.bundle updated and
verified (prerequisite 30b3d93); final md5 in the completion
report.  Not pushed by the worker; the main session pushes
ruili-c and readbacks the remote head.

## Residuals / registered divergences

- Doc/intern storage leaks by design (intern survival, same
  as fmt/D/E segments); tables are linear-scan like the
  other families.  Failed set/push values are not reclaimed.
- Oversized positive lengths with small buffers read out of
  bounds, same class as the existing core families
  (unprobed); wild-pointer inputs follow the family
  convention.
- Partial core-family runtime override splits semantics
  (no link-time enforcement), unchanged.
- Remaining stub surface: yaml whole family next per muse
  60634, ts not mirrored (separate ruling), F-class
  IO/stateful, abort-vs-sentinel and repo AGENTS.md
  C-deferred note still pending muse ruling.

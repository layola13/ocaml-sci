# RESULT ruili-c E-class yaml whole-family expansion (2026-12-17)

Segment: E-class yaml whole family into the emit_c core surface
(muse relay 60634 order multipart -> regex -> json -> toml ->
yaml, last of the five; ts not mirrored).  Branch ruili-c,
baseline head 5305080fdaa240ecdabe540430fd2eafb9cb9d22
(toml whole family, pushed to remote), suite baseline
591 passed; 0 failed (tls mtls pre-existing flaky, judged by
failing names).

## Expanded names (31, whole family)

All `sa_yaml_*` names in the interpreter dispatch:

- document: parse, parse_at, count_documents, new, free,
  last_error, stringify, to_json
- read: kind, get_string, get_i64, get_f64, get_bool,
  array_len, table_len, array_get_string, array_get_i64,
  table_key_at
- write: set_string, set_i64, set_f64, set_bool, set_null,
  set_table, array_push_string, array_push_i64,
  array_push_f64, array_push_bool, array_push_null,
  array_push_table, remove

## Semantics mirrored from lib/interp.ml

- Handles from the shared next_handle counter via sa_nh_alloc
  (base 100000, append-only, never reused; shared with the
  multipart and toml families, distinct from fs_next
  1000000; the counter emit gate now also fires on
  yaml_present).  One doc table; cross-family handles miss
  (probe: yaml 100000, multipart parse 100001, toml_new
  100002).  SA_CORE_LINK definitions, zero new link
  dependencies (libc only: malloc/realloc/calloc/free,
  memcpy/memcmp, snprintf, strtod, setjmp/longjmp for the
  parser failure unwind).
- tval kinds 1 null / 2 bool / 3 int / 4 float / 5 string /
  6 array / 7 table (numbering differs from toml), insertion
  order preserved.  YAML 1.2 config subset: block/flow
  collections, plain/single/double scalars (folding, escape
  table incl. \x/\u/\U and \N/\_/\L/\P), literal/folded
  block scalars (chomping and indent indicators), comments,
  multi-document streams (---/... markers, %YAML 1.x
  directive), anchors/aliases as deep copies, merge keys
  (explicit keys win, merge order preserved).  Tags,
  complex keys, tab indentation and duplicate keys are hard
  errors; last_error texts verbatim (`yaml: syntax error
  (<msg>) at line L, col C`, unsupported / duplicate key /
  unknown alias forms, document-index and null-bytes and
  non-finite-JSON messages).
- Plain scalar resolution: null spellings, true/false
  spellings only (yes/on stay strings), int syntax with
  0x/0o/0b/legacy-octal/underscore rules and exact i64
  range (overflow falls back to float via the interpreter's
  digit-accumulation, 1 ulp above the correctly rounded
  value at 2^63, probed by bit pattern), float syntax with
  .inf/.nan spellings and the 128-char cleaned-length cap.
- Read codes 0 ok / 1 invalid or type mismatch / 2 bad doc /
  3 missing path.  Out slots cleared before doc lookup
  (kind/get_bool clear as u32, low 4 bytes only; get_f64
  clears double 0.0); null out -> 1 with no clearing.
  Negative plen -> 1 (unlike toml's empty path); plen > 0
  with null path -> 1; bad doc -> 2 before plen checks.
  Parse len < 0 or len > 0 with null bytes returns 0 with
  err `yaml: invalid argument (null bytes)`; failed parses
  consume no handle.  parse_at index out of range -> 0 with
  the index message; negative index on a non-empty stream
  returns 0 with err cleared (the interpreter's List.nth
  exception swallowed by dispatch), on an empty stream the
  null root.  count_documents clears err, null out -> 1,
  invalid length -> 1 with the out slot zeroed, split
  failure -> 1 with err set.  last_error cleared at parse /
  parse_at / count_documents / new start; empty err -> 3
  with slots cleared.
- Paths split on plain dots (empty segments kept), array
  elements via all-digit segments (overflow -> missing).
  Write side: set creates intermediate tables and replaces
  in place, push creates the array when free and is blocked
  by an existing non-array (1) or a missing array index in
  the parent walk (3), remove deletes a key or numeric
  array element (missing -> 3), empty path -> 1 for
  set/push/remove; set_bool masks with 0xFFFFFFFF; negative
  vlen -> 1.  Inputs snapshotted before mutation
  (aliasing), following the multipart/json/toml precedent.
- Stringify: block mapping/sequence emission with plain-safe
  string quoting (null/bool/int/float spellings, `<<` keys,
  indicators, `: ` and ` #` force double quotes with the
  interpreter escape table), float write .nan/.inf/-.inf
  else shortest fixed notation plus `.0` when no dot/e/E.
  to_json: compact JSON, same float text, non-finite float
  anywhere -> 1 with err set and slots cleared.
- get_string/array_get_string/table_key_at/stringify/
  to_json/last_error return interned pointers (same text,
  same pointer, survive free).

## Probes (fail-before / pass-after)

Three core_yaml_* cases replace the stub_e_yaml pin; expected
values verified against the interpreter (sa run ok x3) before
encoding:

- core_yaml_parse (190 checks): parse/kind/get_*/array_len/
  table_len/array_get_*/table_key_at/last_error/free,
  anchors/merge/block scalars/flow, multi-document
  count/parse_at, interleaved multipart/toml handles,
  bad doc/missing/type codes, out-slot clearing incl. the
  u32-only clear.
- core_yaml_write (139 checks): new/set_*/push_*/remove,
  stringify/to_json exact bytes, non-finite to_json error,
  root scalar/array/null documents.
- core_yaml_edge (221 checks): scalar resolution table,
  quoted/flow/block-scalar forms, reject table with exact
  last_error text, directives, invalid arguments.

Fail-before checkpoint ec43afb: the three new core_yaml_*
cases FAIL on the weak-stub sentinel (code=139).

Manual differential: each probe built with build-c and
cc -std=c99 -pedantic-errors -Wall -Wextra, all ok (only
unused probe-helper warnings); ASan+UBSan (detect_leaks=0)
all ok (leaks are the append-only tables).  One helper
defect was caught by ASan during pass-after: sa_cx_ydup
allocated n bytes and wrote the NUL terminator at [n].
Hand checks: arity-mismatch sa_yaml_kind falls back to the
weak stub (sentinel -1); a program declaring no yaml extern
emits no yaml helper block and no sa_nh counter.  A 73-doc
differential program (count/parse_at/stringify/to_json/
last_error per document, incl. rejects) produces identical
output under the interpreter and the generated C.

Pass-after full suite: 593 passed; 0 failed; 0 skipped
(591 baseline - 1 stub pin + 3 yaml cases; tls mtls passed
this run).

## Commits

- ec43afb ruili-c: E-class yaml whole-family expansion
  probes checkpoint (fail-before)
- 57b7f34 feat(emit_c): yaml whole family in core
  surface (31 names, sa_nh_alloc base 100000)
- (this commit) docs: RESULT yaml whole-family segment

Bundle ~/workspace/ocaml-sci-ruili-c.bundle updated and
verified (prerequisite 30b3d93); final md5 in the completion
report.  Not pushed by the worker; the main session pushes
ruili-c and readbacks the remote head.

## Residuals / registered divergences

- Doc/intern storage leaks by design (intern survival, same
  as fmt/D/E segments); tables are linear-scan like the
  other families.  Failed set/push values are not reclaimed.
  Parser recursion depth is unbounded in C (the interpreter
  raises Stack_overflow, swallowed as parse failure 0, at
  extreme nesting; C recurses until stack exhaustion).
- Oversized positive lengths with small buffers read out of
  bounds, same class as the existing core families
  (unprobed); wild-pointer inputs follow the family
  convention.
- Partial core-family runtime override splits semantics
  (no link-time enforcement), unchanged.
- Remaining stub surface: E-class five families complete
  per muse 60634; ts not mirrored (runtime strong symbol
  route), F-class IO/stateful, abort-vs-sentinel and repo
  AGENTS.md C-deferred note still pending muse ruling.

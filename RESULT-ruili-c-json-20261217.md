# RESULT ruili-c E-class json whole-family expansion (2026-12-17)

Segment: E-class json whole family into the emit_c core surface
(muse relay 60634 order multipart -> regex -> json -> toml ->
yaml; ts not mirrored).  Branch ruili-c, baseline head
ece40c5f81926dc6f50f82108ce61fafc726e306 (regex segment, pushed
to remote), suite baseline 586 passed; 0 failed (tls mtls
pre-existing flaky, judged by failing names).

## Expanded names (64, whole family)

All `sa_json_*` names in the interpreter dispatch, verified by
set difference against lib/interp.ml (64 = 64, no remainder):

- node: parse, kind, object_get, array_get, object_key_at,
  object_get_string, object_get_bool, as_bool, object_get_i64,
  as_i64, object_get_f64, as_f64, object_set_string,
  object_set_i64, object_set_f64, object_set_bool,
  object_set_null, object_set_node, object_remove,
  array_push_string, array_push_i64, array_push_f64,
  array_push_bool, array_push_null, array_push_node,
  string_ptr, string_len, value_count, free, stringify
- buffer: buffer_data, buffer_len, buffer_free
- writer: writer_new, writer_begin_object, writer_begin_array,
  writer_write_bool, writer_write_i64, writer_write_f64,
  writer_write_string, writer_write_null, writer_write_node,
  writer_end_object, writer_end_array, writer_object_field,
  writer_field_string, writer_field_bool, writer_field_i64,
  writer_field_f64, writer_field_null, writer_field_node,
  writer_finish, writer_finish_buffer, writer_free
- scanner: scanner_new, scanner_feed, scanner_end_input,
  scanner_next, scanner_free
- stream: stream_new, stream_next, stream_get_slice_ptr,
  stream_get_slice_len, stream_free

## Semantics mirrored from lib/interp.ml

- Handles from the shared fs_next counter (base 1000000,
  append-only, never reused; shared with the D-class probe and
  regex families, distinct from next_handle 100000).  Five
  tables (nodes, buffers, writers, streams, scanners); a handle
  miss in one table never hits another, cross-family handles
  (probe/regex) miss here.  SA_CORE_LINK definitions, zero new
  link dependencies (libc only: malloc/realloc/calloc/free,
  memcpy/memcmp/strlen, snprintf/strtod/atoi).
- jval kinds 0 null / 1 bool / 2 i64 / 3 f64 / 5 string /
  6 array / 7 object (kind 4 raw-text arm unreachable from parse,
  still mirrored in conversions/stringify).  Duplicate keys
  replace in place keeping first position; depth > 128 rejects
  (129 nested empty arrays parse, 130 reject); i64 overflow
  falls back to f64; non-finite f64 rejects; strict number form;
  string escapes incl. surrogate pairs, lone surrogates and
  control chars reject; trailing garbage rejects.
- packed relationship: the D-class packed settings parser and
  this family now share one parser core.  The sa_cx_jval /
  sa_cx_jparse_document block moved out of the probe-only emit
  into a shared emit gated on probe_present || json_present;
  packed keeps its settings layer on top, json adds the
  node/buffer/writer/stream/scanner tables.  No second parser.
- Out slots cleared before table lookup in the interpreter's
  order (null out -> 1 before clearing where the interpreter
  does so; scanner_next pre-writes tok kind 4294967295, ptr
  null, len 0 before lookup).  Codes: 0 ok, 1 bad arg/type/
  conversion, 2 bad handle/wrong container kind, 3 missing
  key/index out of range, 9 scanner partial.  kind miss ->
  4294967295.  Empty key -> 1 in object_get/get_string/set/
  remove; get_bool/get_i64/get_f64 empty key or unreadable key
  bytes crash the interpreter (uncaught Not_found) -- C returns
  3, registered divergence below.
- object_get/array_get register the same child jval under a
  fresh handle (aliasing); set_node/push_node clone.  Node free
  retires only the handle, never releases the tree (the parent
  keeps the child alive, as in the interpreter); buffer free
  likewise keeps data alive (intern_text survival).  Pointer
  identity across free is the already-registered divergence
  family.
- Conversions: as_i64 kind3 only finite/integral/in range, with
  the interpreter's 9223372036854775807.0 literal rounding to
  2^63 so exactly 2^63 converts and wraps to INT64_MIN
  (mirrored explicitly, no UB cast); as_f64 finite only.
- json_f64_text: shortest round-trip digits, always fixed
  notation (no exponent, no trailing .0; 2^63 prints
  9223372036854776000), sign from bit pattern (-0 -> -0),
  non-finite fails stringify/write (writer nonportable mode
  emits quoted "nan"/"inf"/"-inf").  Distinct from
  sa_fmt_shortest, not reused.
- Writer: ws indent units 0..6 (1/2/3/4/8 spaces, tab),
  pending-field separator handling, field_* computes text
  before object_field, object_field appends separator before
  key validation (partial output on bad key, mirrored),
  escape_unicode with the interpreter's UTF-8 validation
  quirks, str_arr decimal byte arrays, finish idempotent
  returning the same buffer handle, write/begin on finished
  writer -> 2, complete root -> 1, end mismatch -> 1.
  writer_new emit_null argument is read and ignored, as in the
  interpreter.
- Stream/scanner token kinds 0 { / 1 } / 2 [ / 3 ] / 4 true /
  5 false / 6 null / 7 number (raw slice) / 9 string (decoded
  slice) / 15 EOF; separators space/tab/CR/LF/comma/colon
  skipped; scanner partial -> 9 with pos/slice unchanged
  (truncated literal/string/number, number ending exactly at
  buffer end), invalid -> 1; feed after end_input -> 1;
  stream_next miss/invalid -> 4294967295 with slice unchanged.

## Probes (fail-before / pass-after)

Four core_json_* cases replace the stub_e_json pin; expected
values verified against the interpreter (sa run ok x4) before
encoding:

- core_json_node (155 checks): parse/kind/get/get_string/
  bool/i64/f64/as_*/key_at/value_count/set_*/push_*/remove/
  string_ptr/len/free, errors, handle sequence, cross-table
  misuse (quic buffer, regex compile sharing fs_next),
  duplicate key, i64 overflow wrap.
- core_json_writer (231 checks): stringify/buffer/writer all
  names, f64 text forms, pretty ws 0..6, esc_unicode,
  str_arr, nonportable, field_*, finish/finish_buffer/free,
  errors.
- core_json_stream (158 checks): stream+scanner all names,
  token kinds, slice checksums, partial/invalid, feed-after-
  end, nulls.
- core_json_edge (186 checks): 40 parse rejects, depth
  128/129/130, escapes/surrogates, scalar kind/stringify
  roundtrips.

Fail-before checkpoint ac2c71db865cfa318068ab97b1c02062e6423c2d:
full suite 585 passed; 4 failed (only the four new core_json_*
cases on the weak-stub sentinel); baseline 586 passed; 0
failed.  Two probe encodings were corrected during pass-after
without changing semantics: the -0.0 f64 bit check uses byte
loads (INT64_MIN literal is not pedantic C), and the -0.0
writer form is built with fmul -1.0, 0.0 because emit_c drops
the sign of a -0.0 literal argument (pre-existing defect,
registered below; interpreter prints {"f":-0}, generated C
printed {"f":0} before the probe workaround).

Manual differential: each probe built with build-c and
cc -std=c99 -pedantic-errors -O1, all ok; ASan+UBSan
(-fno-sanitize-recover=all, detect_leaks=0) all ok.  Only
warnings are the pre-existing unused-parameter/const shape
(writer_new emit_null, unused probe consts/helpers).

Pass-after full suite: 589 passed; 0 failed; 0 skipped
(baseline 586, stub_e_json replaced by four cases; an
intermediate run showed 587 passed; 2 failed -- core_json_writer
on the unpatched -0.0 literal encoding above plus the
pre-existing tls mtls flaky -- before the probe encoding fix).

## Commits

- ac2c71db865cfa318068ab97b1c02062e6423c2d test(emit_c): json
  whole-family probes fail-before (E-class json, muse 60634)
- 1c0375f317f67722b2a38af4e9e0d0e312228e58 feat(emit_c): json whole family in core surface
  (64 names, fs_next, shared jparse core)
- 171f15f356a51ee8c2ddf247015a35dc1ae0cd7e docs: RESULT json
  whole-family segment
- (this commit) fix(emit_c): json negative klen is the empty
  key, not a reject (bytes_of_ptr mirror; klen 0 still rejects
  in object_get/get_string/set/remove, negative klen looks up,
  sets and removes the empty key; +5 probe checks, full suite
  re-run 589 passed; 0 failed)

Bundle ~/workspace/ocaml-sci-ruili-c.bundle updated and
verified (prerequisite 30b3d93): b1cc4148eccf0eaaa41fb9e6339b76d3 (pre-RESULT-commit; final md5 in the completion report).

## Residuals / registered divergences

- get_bool/get_i64/get_f64 with empty key or unreadable key
  bytes crash the interpreter (uncaught Not_found); C returns
  3 (missing).  Ruling pending if exact crash parity is wanted.
- emit_c -0.0 literal argument loses its sign (sa_bits(-0));
  pre-existing, probe works around it; fix belongs to a
  literal-emission segment, not json.
- Node/buffer/writer/stream/scanner storage leaks by design
  (aliasing + intern survival, same as fmt/D/E segments);
  tables are linear-scan like the other families.
- Lengths above the interpreter's 63-bit Int64.to_int
  truncation, and wild-pointer inputs, follow the existing
  family convention (int64 len, len <= 0 empty, null with
  len > 0 fails where the interpreter raises).
- Remaining stub surface unchanged: toml/yaml whole families
  next per muse 60634, ts not mirrored (separate ruling),
  F-class IO/stateful, abort-vs-sentinel and repo AGENTS.md
  C-deferred note still pending muse ruling.

# RESULT ruili-c F-class compress whole-family expansion (2026-12-18)

Segment: F-class compress whole family into the emit_c core
surface (F-class inventory suggested order 1, RESULT-ruili-c-
stub-f-20261218.md; family order reported to muse for ruling,
this segment taken first).  Branch ruili-c, baseline head
13c4485fce71c56ab8af2f938440bf2cb1447783 (F-class inventory,
pushed to remote), suite baseline 602 passed; 0 failed
(tls mtls pre-existing flaky, judged by failing names).

## Expanded names (6, whole family)

All `sa_std_compress_*` names in the interpreter dispatch:
supported, encode, decode, buffer_data, buffer_len,
buffer_free.  Set difference against interp.ml dispatch:
no compress name remains on the weak-stub surface.

## Semantics mirrored from lib/interp.ml

- Handles from the shared next_handle counter via sa_nh_alloc
  (base 100000, append-only, never reused; shared with the
  multipart/toml/yaml families, distinct from fs_next
  1000000; the counter emit gate now also fires on
  compress_present).  Interleaved toml_new handle 100001
  between compress handles 100000/100002 is probe-pinned.
  Failed encode/decode and supported consume no handle.
- Stored-block deflate only, self-written, no -lz (byte form
  differs from zlib): 65535-byte chunks, header byte 1/0,
  LEN/NLEN little-endian.  fmt 1 gzip (10-byte header
  1f 8b 08 00 00000000 00 ff, crc32 + isize trailer),
  fmt 2 zlib (78 01 header, adler32 big-endian trailer),
  fmt 3 raw deflate, fmt 4 returns 8, any other fmt 1;
  out slot untouched on every failure.  crc32/adler32 mirror
  the interpreter arithmetic byte for byte.
- Decoder leniency mirrored exactly: NLEN unchecked, header
  bits above BTYPE ignored (0xF9 accepted), trailing bytes
  after the final block ignored, zlib header bytes and adler
  unchecked, gzip crc/isize unchecked, gzip FEXTRA/FNAME/
  FCOMMENT/FHCRC flag skips with the interpreter bounds
  (unterminated name and xlen overrun reject), gzip n < 18 /
  bad magic / method != 8 reject, zlib n < 2 reject,
  truncated block header/payload reject, Huffman streams
  (BTYPE != 0) reject with 1 -- system zlib/gzip output is
  therefore not decodable, probe-pinned with Python
  zlib.compress/gzip.compress vectors.  Conversely the
  encoded byte forms were cross-checked against Python
  zlib.decompress/gzip.decompress (empty, "hi", "hello
  world", 70000 bytes, all-256-bytes) before encoding.
- supported stores u32 1 at out (high 4 bytes of the slot
  untouched, probe-pinned) and returns 0.
- Input len <= 0 as int64 is empty data (bytes_of_ptr),
  including the 2^63 slot; null data with len 0 encodes the
  empty block.  Buffer trio: data is the retained copy
  (same pointer across calls on one handle), len exact,
  free 0; miss/dead/cross-family handle: data null, len 0,
  free 2.  Free marks dead and retains bytes (interpreter
  intern_text pointers survive free), same as multipart.
- SA_CORE_LINK definitions from the declared signature;
  arity mismatch falls back to the weak stub (hand-verified:
  3-arg encode declaration stubs with sentinel -1); a
  program declaring no compress name emits no sa_cx_comp_*
  helper and no sa_nh counter (hand-verified).  Zero new
  link dependencies (libc only).

## Probes

Three cases replace the stub_f_compress pin; expected values
verified against the interpreter (sa run, all three ok)
before encoding:

- core_compress_encode (222 checks): supported slot width,
  gzip/zlib/deflate exact bytes for "hi" and empty, binary
  data with NULs, len-shorter-than-const, 65535/65536 block
  boundary and 70000-byte multi-block gzip header/trailer
  bytes, bad fmt 4->8 / 0,5,6,-1->1 with out untouched,
  negative len, null data len 0, shared-counter toml
  interleave, buffer trio miss/free/double-free/cross-family.
- core_compress_decode (159 checks): roundtrips all formats,
  two-block/NLEN-bad/header-high-bits/trailing-junk const
  streams, zlib header/adler leniency, gzip flag skips and
  crc/trailing leniency, empty result, reject table
  (BTYPE 1/2/3, truncated, empty, zlib short, gzip magic/
  method/17-byte/name/extra, Python Huffman zlib+gzip),
  bad fmt, len-arg truncation, negative len, failure
  consumes no handle, 70000-byte roundtrip.
- core_compress_edge (15 checks): supported on zeroed slot,
  len 2^63 empty, supported consumes no handle, out slot
  reuse/overwrite.

One probe correction during the segment: an initial
fmt=4294967297 case expected the interpreter full-slot
reading, but the declared i32 parameter truncates at the C
call site (the registered narrow-declaration truncation ABI
divergence, same class as hash_alg); the case now uses
fmt=6.  Registered, not fixed here.

## Readings

- fail-before (checkpoint 310652e): full suite 601 passed;
  3 failed; 0 skipped -- the only FAILs are the three new
  core_compress_* cases (code=139 weak-stub sentinel).
- pass-after: full suite 604 passed; 0 failed; 0 skipped
  (602 baseline - 1 stub pin + 3 probes), no new failing
  names; tls mtls passed this round.
- Manual differential: three probes build-c +
  cc -std=c99 -pedantic-errors -Wall -Wextra, zero warnings;
  ASan+UBSan (-fno-sanitize-recover=all, detect_leaks=0)
  three probes ok, no reports (append-only table retention
  is by design).

## Commits

- 310652ea950cb1dd3a89f030315240b6096c9d72 probes checkpoint
  (fail-before)
- b92e953c6ad5e6d4a79dbd6b924656fae9952627 feat(emit_c):
  compress whole family (emit_c.ml +271/-2, test probe
  fmt correction included)
- this RESULT commit (head; main session pushes to remote
  and reads back)

## Residuals

- next_handle skip numbers irreproducible when still-stub
  same-counter producers (cookie/ssh/db/http/...) interleave;
  narrows as families expand, same registration as D/E.
- intern pointer identity across handles differs (same text
  from two handles, two pointers; interpreter interns);
  free-then-read through a saved data pointer keeps working
  in both.  Same class as fmt/D/E.
- Null out pointer: C returns 1 where the interpreter
  raises Runtime_error on the success store; null data with
  len > 0 likewise returns 1 instead of raising; bad data
  pointer with bad fmt returns 8/1 where the interpreter
  reads data before the fmt check and raises.  Registered
  safer-side divergence, same class as earlier families.
- Oversized positive len with a small buffer over-reads,
  same registered core-family class, unprobed.
- Narrow-declaration parameter truncation (fmt declared
  i32) registered above; partial core override splits
  semantics, archive members not auto-pulled by weak refs,
  abort-vs-sentinel, repo AGENTS.md C-deferred note and
  emit_asm divergences unchanged, awaiting muse rulings.
- Remaining stub surface: 1047 names (1053 - 6); F-class
  family order and protocol-heavy routes (tls/ssh/quic/db)
  still awaiting muse ruling; cookie is next in the
  suggested order.

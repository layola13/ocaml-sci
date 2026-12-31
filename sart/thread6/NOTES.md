# Thread 6/8 — sart transcription: interp

- Source: `~/workspace/bear-ocaml/wasm-replay-20261231/repo/lib/interp.ml`
  — 34,201 lines, 1,319,844 bytes,
  sha256 `8f06c010a2498f2cdbcf81ee5d9d20f82f2827ce484e1b00a0ec66cf3b356a72`.
- Target: `interp.rt` — 34,219 lines = 18-line sart header + 34,201-line
  body. The body is a mechanical verbatim transcription of the source
  (byte-identical after the header, checked by direct byte comparison;
  original comments and comment structure preserved unchanged).
- Convention (stated in the `interp.rt` header): bindings are immutable
  by default; a mutable binding must be written explicitly as `let mut`.
  The source contains no `let mut`; its `mutable` fields, `ref` cells and
  in-place updates below are the not-yet-converted mutable points.
- `.rti` reservation (rattle + `.rti`): the structure reserves a sibling
  `interp.rti` (6 lines, reservation note only) as the precompiled-interface
  slot for interface reuse, so a future precompiled interface can be reused
  without re-reading the full `interp.rt` body. No interface signatures are
  generated in this thread.
- No compilation or execution was performed, and none is claimed as proof
  of correctness.

## Mutable-point inventory (grep statistics on the source)

Counts are grep/regex occurrences and matching lines. Categories overlap
(e.g. a `let x = ref …` line also counts under `ref`; `.(i) <-` also
counts under `<-`), so rows must not be summed.

| Mutable point | Pattern | Occurrences | Lines |
|---|---|---:|---:|
| `mutable` field declarations (91 distinct field names) | `mutable <name> :` | 91 | 91 |
| `ref` (type or constructor) | `\bref\b` | 781 | 707 |
| `let <name> = ref …` bindings | `let <name> = ref` | 581 | 579 |
| ref assignment | `:=` | 1,048 | 1,010 |
| field/array assignment | `<-` | 307 | 303 |
| — of which array-index assignment | `.(…) <-` | 56 | 56 |
| `incr` | `\bincr\b` | 457 | 454 |
| `decr` | `\bdecr\b` | 15 | 15 |
| `Bytes.set` / `set_int32_le` / `set_int64_le` | `Bytes.set*` | 55 | 55 |
| `Array.set`/`fill`/`blit` (no `Array.set`; 1 `fill`, 5 `blit`) | `Array.(set\|fill\|blit)` | 6 | 6 |
| `Hashtbl` mutation (`replace` 196, `remove` 120, `clear` 5, `add`/`reset` 0) | `Hashtbl.(add\|replace\|remove\|clear\|reset)` | 321 | 321 |
| `Buffer` mutation (`add_char` 310, `add_string` 172, `add_substring` 15, `add_bytes` 2, `add_subbytes` 1, `clear` 1) | `Buffer.(add_*\|clear\|reset)` | 501 | 500 |
| `Queue` mutation (`add` 4, `pop` 3) | `Queue.(add\|pop\|clear)` | 7 | 7 |
| `Stack` mutation | `Stack.(push\|pop\|clear)` | 0 | 0 |

- Union of core in-place mutation lines (`mutable`, `:=`, `<-`,
  `incr`/`decr`, `Bytes.set*`, `Array.set/fill/blit`, `Hashtbl`/`Buffer`/
  `Queue` mutation): **2,738 lines** of 34,201 (~8.0%).
- Context: ~6,813 `let`-starting lines; 313 lines contain a comment opener
  `(*` (comment structure preserved verbatim in `interp.rt`).
- Caveat: plain `grep -c mutable` gives 92 because the header comment
  contains “immutable”; the word-boundary count above (91) is the real
  `mutable`-field count. Grep counts are textual, not semantic: they do
  not distinguish local scratch mutation from externally visible state,
  which is the classification a later `let mut` conversion pass must do.

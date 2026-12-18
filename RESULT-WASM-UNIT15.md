# WASM unit 15 — follow bear new head, census rerun (Muse 60950)

Base `8584eda1` (unit14), census 1942/1942 all pass,
test_wasm 34/34. Bear branch `bear-ocaml-asm` last merged at
`0663ad7` (unit11); remote head now `0250c53`.

## 15a merge bear 0250c53 — remote `3ab8608a`, DM 60956

Seven bear commits since `0663ad7`: heap recycle classes to
128MiB + realloc validation, ssh session/buffer frees, bun
preset TLS 1.2 in supported_versions, interp alloc cap checked
before truncation, sqrequest backend docs, tls start_tls raw-fd
dual route + ASM 15s socket timeout, flattener/referee
tail-recursive traversals for large .sa. Files: docs/SQREQUEST.md,
docs/TLS_SHAPED_BATCH.md, lib/emit_asm.ml, lib/flattener.ml,
lib/interp.ml, lib/referee.ml, lib/util.ml, test/test_sci.ml.

Clean merge into xiaohuoche-wasm, zero conflicts; no wasm file
touched, unit12 interp rand53/escape-analysis fixes retained.
`dune build -j2` rc0 (35s), test_wasm 34/34.

## 15b census rerun + RESULT

Census rerun on the merged head (jobs 4, 4m08s, corpus
~/workspace/sci-corpus, out /tmp/wasm_census15.jsonl):
**1942/1942 pass**, build_fail/oracle_fail/mismatch/
host_missing/wasm_trap all 0. Per-case diff vs unit14
(/tmp/wasm_census14.jsonl): zero movement, no regression —
bear's interp/flattener/referee changes do not disturb the
wasm-vs-oracle agreement on any corpus program.

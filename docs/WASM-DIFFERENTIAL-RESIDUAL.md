# Differential residual list (muse DM114370, BEAR audit supplement)

Base: komodo-adapter head 4600692 differential (diff.log in komodo-adapter-sart evidence):
exact 1924 / DIFF 3 / trap 1 / build-fail 6 / interp-timeout 2 / link 0, total 1936.
No heavy rerun this section (memory tight); names verbatim from that diff.log.

## DIFF 3
1. demos/js/181_file_descriptor_raii/main.sa — wasm rc1 "error" vs interp.
   Root: interp fd_read stub returns 3; wasm true virtual FS returns 0 (EOF).
   BEAR ruling: true semantics, do not fake stub to gain exact. Class: interp-stub difference, disclosed.
2. demos/rosetta/181_file_descriptor_raii/main.sa — same as above (rc1 "error").
3. demos/js/302_http_server_saasm/main.sa — accept throws empty seeded queue.
   Root: http-server face opens no socket (Node/browser disclosed); sync accept only serves
   options.httpServerRequests seed; unseeded differential run has empty queue -> loud throw.
   Seeded probe is green gate (family-http-server). Class: disclosed no-socket design, not defect.

## trap 1 (wasm-trap-only)
1. demos/rosetta/302_http_server_saasm/main.sa — same empty-seeded-queue accept throw;
   classified trap-only because interp side completes. Same root/class as DIFF-3 above.

## build-fail 6 (all rosetta reject cases, build rc!=0 expected)
1. 205_pkg_cyclic_dependency_reject — cyclic dependency must reject.
2. 207_pkg_multiple_versions_conflict — version conflict must reject.
3. 226_mod_cyclic_import_detect — cyclic import must reject.
4. 227_mod_shadowing_prevention — shadowing must reject.
5. 243_contract_sig_mismatch_link — contract signature mismatch must reject.
6. 502_bare_crossdir_import_reject — bare cross-dir import must reject.
Class: expected-reject demos; differential counts any build rc!=0 as build-fail regardless of
interp agreement, so these are accounting shape, not wasm defects. No exact claimed for them.

## interp-timeout 2
1. minim_task107.sa — wasm rc0 completes; interp oracle times out.
2. minim_task107_no_double_free.sa — wasm rc0 completes; interp oracle times out.
Class: oracle-side timeout, wasm side correct completion; not counted exact (no oracle output).

## Summary for BEAR audit
Residual 12 = 2 interp-stub (181x2, ruled true-semantics) + 2 no-socket disclosed (302 js/ro)
+ 6 expected-reject accounting + 2 oracle timeout. Zero unexplained wasm defects in residual;
link-fail 0. Frozen batch 60db9bc untouched; this is documentation only, no code change.

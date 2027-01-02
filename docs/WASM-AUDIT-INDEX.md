# Sart WASM full-stack audit index (muse DM114424, 2027-01-02)

One page: 36 cuts + residual + exact-1924 evidence. Audit material only,
not a merge claim; BEAR personal verification / audit merge pending.

## Heads
- Base sart mainline: 41d64187205ebcc911dc87ff3259615f2ab198f5 (next14)
- Full-stack remote: xiaohuoche-sart-wasm-fullstack-latest2 = 582a135b6a44d28539b90b37a683f69fa85e99be (read-back, tree 5d9522f17bb37518b3359b156dbc9bf4e9aece4f = local 4600692 tree)
- Frozen batch untouched: xiaohuoche-sart-wasm-replay-latest = 60db9bc49aa28e35cdc18cd96fbb0a07cf7b2292 (exact 1921)
- Residual doc commit on top of 4600692: 3873ea5 (docs/WASM-DIFFERENTIAL-RESIDUAL.md)

## 36 cuts (local sha, in replay order; remote mapping in evidence push.log)
1. `4748eb2` sart wasm family-libc: libc memory/string default host
2. `e7832fc` sart wasm glue split: p03 1045->783 lines, glue head/sysDefaults p11 + libc/tail p12
3. `3c7014e` sart wasm emit-width: source-width zext/sext, target-typed bitcast
4. `0085b48` sart wasm emit-unsigned: lhs-signedness alias div/rem/gt/lt/shr, lshr width mask, join dataflow unsigned-wins; differential DIFF 13->5 exact 1869->1877 link-fail 45, Chrome 60/60
5. `7091c06` sart wasm emit-matchguard: signed i32 reg widening sign-extends
6. `da2780e` sart wasm family-mem: sa_mem_free/mmap/munmap/mprotect default host
7. `3f9b928` sart wasm replay8ef fix: glue_threaded body from split HEAD/SYS/LIBC/TAIL
8. `6bb68c3` sart wasm family-npm-simple: npm_totalmem/parallelism/isabs/iseq/ns faces default host
9. `9c8ef69` sart wasm family-strtrim: sa_str_trim_ascii pair default host
10. `baa4525` sart wasm emit-354: Op_not xor opcode i32.xor 0x73 -> i64.xor 0x85
11. `176efa5` sart wasm family-fd: cap_fs-gated virtual FS fd_open/fd_read/fd_close default host
12. `cad7009` sart wasm family-kit-pc: pc_* extern f64 params as i64 bits in wasm import + Kit-shape glue adapter
13. `4056340` sart wasm family-sync: chan_select/waitgroup/time default host
14. `1313055` sart wasm family-npm-handle+compress: JS handle table ee/userinfo/hash/callback default host
15. `bced3a5` sart wasm family-signal: synthetic signal registration default host
16. `4e27e08` sart wasm family-dlopen: synthetic dlopen/dlsym/dlclose default host
17. `a6f8bb8` sart wasm family-sqlite: SYNTHETIC sqlite3_prepare/step/finalize default host
18. `f2f1269` sart wasm family-http-client: synchronous sa_http_client_* 12-extern default host
19. `dc9564f` sart wasm family-http-server: seeded-queue sa_http_server_* 13-extern default host
20. `f722d51` sart wasm sort_probe: call_indirect i32 return sign-extend
21. `1ec56d0` sart wasm family-sqlite-g7: real sqlite engine sa_sqlite_open/run/read/close default host
22. `1f60436` sart wasm jspi cut: options.jspi Suspending/promising parking shape unconditional in glue
23. `885057a` sart wasm fetch cut: sa_fetch_start/read/close/status transport need_fetch-gated glue p16
24. `21c19ad` sart wasm width-mask+threaded cut: neg/not narrow target_ty mask
25. `7c54913` sart wasm binary-width-mask cut: binary op narrow target_ty mask + fptosi
26. `7ee2adf` sart wasm fullstack replay: p01 blank-line compress 1021->996 lines
27. `309a3c6` sart wasm 962 realloc clobbered bound cap-64->cap-8
28. `1eeb803` sart wasm trap290 arg_hint load i32/u32 hint
29. `e6a1fdf` sart wasm fdwrite cut1: sa_fd_write default host + sa_last_errno slot
30. `6e0e53a` sart wasm tls cut2: sa_thr_tls/yield + sa_fd_close faces, claim-once
31. `d33229e` sart wasm sla-direct cut3: build-wasm .sla in-memory frontend
32. `1460ef6` sart wasm sla build/build-js routing
33. `51b3f11` sart wasm sla build flags/project/multi-unit
34. `20e32c6` sart wasm threaded JSPI/fetch main-thread face
35. `41bf752` sart wasm threaded sqlite OPFS multi-instance
36. `4600692` sart wasm komodo adapter whole-chain

## Exact-1924 evidence (fullstack-package2, 2027-01-02)
- Cold build 17/17, 5.762s, bin 11274592B, sha256 a4732d45fb037f226795a2e2baee6bdaf46a40960f290833745adc2f3abf0925, --version rc0
- Differential /1936: exact 1924, DIFF 3, trap 1, link-fail 0, build-fail 6, interp-timeout 2 (prediction hit)
- Chrome 60/60 (159.0.8154.112) same manifest rebuilt; Node js/validate/glue 20/20
- Evidence: ~/workspace/rattle-evidence/fullstack-package2/REPORT.md (+ diff.log, chrome60.log, node20.log, push.log)

## Residual 12 (detail: docs/WASM-DIFFERENTIAL-RESIDUAL.md)
- DIFF 3: 181 js+rosetta interp fd_read stub=3 vs true virtual FS EOF=0 (BEAR ruled true semantics, do not fake); 302 js empty seeded http-server queue (no-socket disclosed)
- trap 1: 302 rosetta, same empty-seeded-queue root
- build-fail 6: rosetta 205/207/226/227/243/502 expected-reject accounting, not wasm defects
- interp-timeout 2: minim_task107 + minim_task107_no_double_free, wasm rc0, oracle timeout
- Zero unexplained wasm defects; link-fail 0

## Disclosures
- Real LLM turn not run, mock only; child-thread fetch/sqlite loud disclosed
- Synthetic faces (signal/dlopen/sqlite3_*/http-server seeded) disclosed in each cut; real-db claim only sa_sqlite_* G7 faces

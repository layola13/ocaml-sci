# RESULT ruili-sart 段25：mismatch余13逐件 2027-01-02

基线 523ab277（段24 match336/mismatch13/silent0）。
DESIGN 39e8d2a7先行。

## 实现

1. ec_to_c整数型全槽传递：声明宽度窄化cast去掉，
   改(uint64_t)全槽（OCaml口径）。0f8cea
   print_bytes len=4294967299不再截断为3，
   guard panic101 rc229同OCaml。
2. global五臂改指st版：ec_helpers_ar补
   sa_cx_st_global_u64_set/set_once/get、
   bytes_set/bytes_get+bytes表（st_in bad检查：
   null+len>0或len>DATA_MAX返1、len<=0空键、
   bytes_get空out只报olen、cap<n返9仍拷cap），
   ec_body_a五臂改指。global族9件全转match
   （含9c916a崩溃-11消除）。
3. fd_read/fd_write臂len<0守卫：
   sa_cx2_errno=22 return -1。thr_gaps k16
   last_errno 14->22，整件rc0 fdwok同OCaml。
4. http2settings登记口径差（OCaml weak stub
   响亮233、sart真实现0），不修。

冷编17/17 rc0 3.401s，bin 11,627,008B。
hello/fib/vtable生成C 10077/11896/12473B与
段24逐一相同，cc运行rc0。逃逸hello两路
md5同475c4feb…，890,773B（新shard全发）。

## 478重跑（同口径三段，diff25.py）

| cat | 段24 | 段25 |
|---|---|---|
| match | 336 | 348 |
| both_reject | 96 | 96 |
| cc_fail_sart | 7 | 7 |
| mismatch | 13 | 1 |
| ocaml_reject_sart_run | 16 | 16 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 3 |
| ocaml_reject_sart_cc_fail | 3 | 3 |
| silent | 0 | 0 |

mismatch余1=http2settings口径差。match348与
OCaml线478口径有效match348同数。
余项：cc_fail7（fallible type对齐6+_getpid1）、
ocaml_reject19前端校验口径、timeout7。

证据：~/workspace/rattle-refactor/diff25.py、
diff25-out/sweep-{0-160,160-320,320-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。

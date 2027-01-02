# RESULT ruili-sart 段22：r18 guard移植+silent分类 2027-01-02

基线 a3e6725f（段21：match215/both_reject96/cc_fail_sart7/
mismatch135/silent10/ocaml_reject_sart_run17/timeout_both4/
timeout_ocaml2/ocaml_reject_sart_cc_fail2）。
DESIGN a321b600先行。

## 实现

1. guard helper shard ec_helpers_at（sa_ec_d/p01.rt末）：
   48个sa_cx_guard_*/sa_cx_abort_text定义逐字移植自
   OCaml emit_c生成C（头b0c908d，语料478生成C并集，
   长版字面量形）；loud/store_out已有不重复。
   适配登记：sart无分配registry/glock，
   sa_reg_lookup恒-1（unknown-foreign放行，同OCaml
   注册洞）、sa_derived_find恒0、glock/gunlock空操作；
   streams/closed/ifaddrs状态全局随迁；
   SA_CPOOL_0三处恢复字面量（fgets/select/realpath）；
   snprintf_buf memo谓词中和；shard头补stdarg.h
   （首跑cc_fail 19件根因，补后回7）。
   已知缺口：cap/cap_in/fread等registry剩余字节检查
   不生效（lookup恒-1），wild<1MiB/null/mode/stream/
   fmt/bad-ptr守卫生效。
2. 调用点（sa_ec_d/p02.rt ec_r18_guard/ec_r18_post，
   ec_inst Call分支前置guard、后置post）：OCaml
   r18_guard match全表移植（send/write cap、null-path、
   bad-ptr、stream、fmt、dir/ifaddrs/abort等约90名，
   raw slot参缺参补0）；post注册fopen/fdopen/tmpfile/
   freopen/getifaddrs。仅extern无body时加。
3. 条件call改写（ec_call_expr）：open accmode、
   fgets/realpath inbound-cap wrapper，同OCaml。
4. variadic extra f64转换：ec_variadic_arg按
   flow-insensitive may-set近似（参数/Op target_ty/
   Call返回/Load/Assign/Raw_cast/Try_op定义全float
   才转）经sa_f64，修silent f64 varargs类。
   ec_call_expr签名加当前函数参。

冷编17/17 rc0 3.49s，bin 11,614,720B。
hello/fib/vtable生成C 8761/10538/10900B
（段21为8684/10461/10823，+77B guard shard无名块），
cc运行rc0输出不变。逃逸新基线：hello --shrink=0与
SA_EMIT_C_SHRINK=0两路md5同65f61c17…，883,991B。

## 478重跑（同口径三段，diff22.py）

| cat | 段21 | 段22 |
|---|---|---|
| match | 215 | 310 |
| both_reject | 96 | 96 |
| cc_fail_sart | 7 | 7 |
| mismatch | 135 | 39 |
| ocaml_reject_sart_run | 17 | 17 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 2 | 3 |
| ocaml_reject_sart_cc_fail | 2 | 2 |
| silent | 10 | 5 |

逐件迁移：mismatch 135件中96转match、39保持；
match 215件中214保持、1转timeout_ocaml（时序件）；
其余类逐件不变。cc_fail 7件同段21
（6件sa_fs_metadata/_free fallible loss待裁决、
1件_getpid）。

## silent10分类与处置

- f64 varargs未转换5件已修转match：
  7b0e71eae0/e792e2da46/1921eb84c2/f35e3aba7a
  （printf/snprintf %f打印0.00、%n错位）与
  a4d978fcbb（errno 22 vs 21，连带转match）。
- 余5件：sin/cos/tan/pow _src errno口径
  （inf/pole OCaml设33 EDOM/34，sart直达libm
  errno未动42；math wrapper errno语义未移植）；
  bca931cadb字符串填充+fmt f64
  （sa_fmt pad族，非printf varargs）。
- mismatch余39构成：guard仍放行/崩溃约15件
  （-6×5/-11×1、rc1 vs rc0约9件，registry缺口与
  前端校验口径）、rc编码差（233/235/229类约10件）、
  silent5、其余行为差。下一段候选：math errno
  wrapper、fmt pad、registry真实现评估。

证据：~/workspace/rattle-refactor/diff22.py、
diff22-out/sweep-{0-160,160-320,320-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。

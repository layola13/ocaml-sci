# RESULT ruili-sart 段21：cc_fail两根因修复+478重跑 2027-01-02

基线 daebec9b（段20：match115/both_reject96/cc_fail_sart209/
mismatch34/ocaml_reject_sart_run17/timeout_both4/
timeout_ocaml1/ocaml_reject_sart_cc_fail2，silent2）。
DESIGN 310d8bd先行。

## 实现

1. libc弱桩抑制：ec_is_libc_extern（sa_ec_a/p01.rt）由约40名
   扩为188名——OCaml libc_externs 172名逐字移植
   （lib/emit_c.ml:2924，只读对照）+ sart既有16名。
   声明的libc extern不再发SA_WEAK弱桩，call点原有签名转换
   （sa_bits/sa_f64/(uintptr_t)）直达真libc/libm。
2. include前置：ec_emit_module（sa_ec_d/p02.rt）头部加
   feature宏（_GNU_SOURCE/_DEFAULT_SOURCE/_POSIX_C_SOURCE
   200809L，未定义才定）+ EC_PRELUDE后统一include块
   （errno/limits/strings + POSIX 22头 !_WIN32守卫 +
   __errno_location显式声明，同OCaml口径）。shard内include
   保留，guard使其no-op。

冷编17/17 rc0 3.551s，bin 11,519,552B。
hello/fib/vtable生成C 8684/10461/10823B（段20为
7906/9683/10045，+778B include块代价），cc运行rc0输出不变。
逃逸新基线：hello --shrink=0与SA_EMIT_C_SHRINK=0两路
md5同8a56a65d…，842,824B（旧基线842,046B，差为include块
与弱桩抑制净额）。exp件（1c895ed8ec）cc运行rc0
fails=0。

## 478重跑（同口径三段，diff21.py）

| cat | 段20 | 段21 |
|---|---|---|
| match | 115 | 215 |
| both_reject | 96 | 96 |
| cc_fail_sart | 209 | 7 |
| mismatch | 34 | 135 |
| ocaml_reject_sart_run | 17 | 17 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 1 | 2 |
| ocaml_reject_sart_cc_fail | 2 | 2 |
| silent | 2 | 10 |

逐件迁移：cc_fail 209件中111转match、89转mismatch、
2转timeout_ocaml、7仍cc_fail；match 115件中102保持、
13转mismatch；mismatch 34件中1转match、33保持；
timeout_ocaml 1件转match（时序件）。

## 剩余cc_fail 7件（非本段两根因）

- 6件（open/link/mkdir/mkfifo/chown/fchown _src）：
  sa_fs_metadata/_free raw-fallible臂return struct
  sa_fallible而wrapper uint64形，fallible loss真type对齐
  已知项（段7登记），待裁决未改语义。
- 1件 _getpid_src：链接undefined reference _getpid
  （Windows名，Linux无此符号；OCaml版有process.h口径，
  sart未移植该映射）。

## mismatch 135构成（新暴露面登记）

cc_fail清掉后89件转为可运行对照，其中多数是误用守卫面：
OCaml有r18 guard（null/bad指针响亮rc1），sart直达真libc
后rc0放行或崩溃（-11/-6）。match转mismatch 13件同源
（例45f101fd94 lstat(&P,74565)：旧弱桩exit(1)恰与OCaml
守卫rc1同形，真libc写入野指针后rc0）——非正确程序回归，
是守卫缺口被真libc暴露。silent 10件（旧2+新8：
sin/cos/pow/tan _src浮点格式化类、a4d978fcbb、
7b0e71eae0、1921eb84c2、f35e3aba7a）。
下一段候选：r18 guard移植（OCaml r18_guard_externs约90名
+ guard helper）与silent浮点件。

证据：~/workspace/rattle-refactor/diff21.py、
diff21-out/sweep-{0-120,120-300,300-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。

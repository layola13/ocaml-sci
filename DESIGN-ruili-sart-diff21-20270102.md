# DESIGN ruili-sart 段21：478差分cc_fail两根因修复 2027-01-02

基线 ruili-sart daebec9b（段20差分：match115/both_reject96/
cc_fail_sart209/mismatch34/ocaml_reject_sart_run17/timeout5）。

## 根因复核（盘上证据）

1. libc弱桩冲突：ec_is_libc_extern（sa_ec_a/p01.rt）只有约40名，
   语料裸extern 159名（__errno_location113件、close31、open29、
   remove21、write18、waitpid17、socket16、fork13...），未登记名
   发 SA_WEAK uint64_t name(...) 弱桩，与系统头原型冲突
   conflicting types。call点本身已按签名转换
   （sa_bits(expm1(sa_f64(...)))、(uintptr_t)__errno_location()），
   抑制弱桩、靠头文件原型即可。OCaml版有完整 libc_externs 表
   （lib/emit_c.ml:2924，约170名）且不发声明/桩。
2. include在用后：shard内include随shard位置（sys/time.h在529行、
   timeval用处295行），定义级shrink保留无名块但不前置；
   --shrink=0同样失败。shard include集共29个头。

## 修法（最小闭环）

- ec_is_libc_extern 扩为 OCaml libc_externs 全表 + sart既有
  （strcmp/strcpy/strcat/printf族/qsort/rand/ctype族等），
  逐字移植名单，不改call点。
- ec_emit_module 头部前置：feature宏（_GNU_SOURCE/
  _POSIX_C_SOURCE/_DEFAULT_SOURCE，未定义才定）+ EC_PRELUDE
  后统一include块（shard 29头 + strings/limits/sys/types，
  POSIX头 !_WIN32 守卫）+ __errno_location显式声明
  （同OCaml口径）。shard内include保留，include guard使其成no-op。
- 代价登记：hello等生成C头部增大（include块约1KB量级），
  逃逸byte-identical基线随之换代（新基线自洽登记）；
  shrink闭包seed含head token口径不变（head变大只增head_toks）。

## 验证

重跑478差分同口径（diff20.py三段），报新cat计数与逐件变化；
hello/fib/vtable字节与cc运行；逃逸两路md5。

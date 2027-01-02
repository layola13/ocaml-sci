# RESULT ruili-sart 移植段17：fd/pidfd/string/fmt/mem/ws/coop 34名

承 gap16（3d1f053f），DESIGN d0e21b80。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap17-out/。

## 做了什么

ec_body_ac 加 34 臂（全 value），新 shard
ec_helpers_aq（p02.rt 接线 ap 后，23,817B，
helper 闭包逐字移植 OCaml 生成 C）。适配登记：
sa_cx_fs_i63->sa_cx_i63；SA_CX_DATA_MAX->
1073741824LL；SA_INLINE/TM_POSIX/FS_CLOSE/DUP/
ISATTY prelude（POSIX 名）；sa_cx_stage 去除
（恒等）；sa_cx_out_ok/sa_reg_add/glock 去除；
mem 闭包的 reg/shadow 以 stub 替代（reg_lookup
恒 -1 走 raw memmove/memset，shadow_write/memset
直写 blk+at，sa_raw_mem* -> libc 名，mem_ent/
shadow_ent typedef 手工补）；pidfd 复用段6 既有
proc helper，wait 臂改名 sa_cx_proc_wait2（sart
占名，段6 口径）；sa_mem_copy/nonoverlapping/
realloc 的 OCaml wrapper 块不移植（臂已覆盖）。

## 读数（rattle+.rti 冷编 17/17 rc0 3.859s，bin 11,449,920B）

- 34 名探针：sart 生成 C 60,805B，OCaml
  127,133B；臂行 34/34 逐字 IDENTICAL（除
  sart 固有 n_ 行与 proc_wait2 改名）。cc 两版
  rc0（sart 10 警告）；全零参两版同 loud store
  rc1。
- 真 harness 两版逐行一致 rc0：fd from_raw/
  as_raw/is_terminal/dup/dup_raw/close_raw、
  pidfd 坏句柄六路 rc2、string concat/from_
  bytes/char_code/code_point/cp_at/index_rel、
  fmt i64=42/u64hex=ff/bool=true/f64=1.50/
  shortest=1.5、mem set/copy/nonoverlapping/
  realloc、ws accept_key=s3pPLMBiTxaQ9kYGzzhZ
  RbK+xOo=/frame/unmask、coop finish/take。
- 覆盖（census.py 复核）：1164->1198，七族
  清零，登记臂缺口 77->43。下一族 sa_growvec 3。
- 不回归：hello/fib/vtable shrink
  7,733/9,510/9,872B（gap16 7,532/9,309/9,671，
  +201 无名块），cc 运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 9fb2d6fc…
  （793,177B，gap16 769,360，+23,817
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

下一族 sa_growvec 3（+sa_js 3/sa_term 3 及
2 名族、单名族，余 43 名）。未推远端，等主
会话推回读。未碰 OCaml 树/held/SAB。

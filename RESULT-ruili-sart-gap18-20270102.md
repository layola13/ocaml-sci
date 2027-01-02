# RESULT ruili-sart 移植段18：登记臂缺口43名整批清零

承 gap17（e8e1f66e），DESIGN b796d5d5。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap18-out/。

## 做了什么

ec_body_ac 加 43 臂（全 value），新 shard
ec_helpers_ar（p02.rt 接线 aq 后，40,777B，
helper 闭包逐字移植 OCaml 生成 C）。适配登记：
sa_cx_fs_i63/sa_cx_js_i63->sa_cx_i63；
SA_CX_DATA_MAX->1073741824LL；SA_INLINE/
TM_POSIX/FS_CLOSE/ISATTY prelude（POSIX 名）；
sa_cx_stage 去除（恒等）；sa_cx_out_ok/
sa_reg_add/glock 去除；sa_cx_out_begin/end
恒等/noop（sart 无 reg/shadow/glock）；
sa_cx_st_gv/sa_cx_tk_entry/SA_CX_RX_* enum/
sa_cx_rx_alt/sa_cx_rx_ctx typedef 手工补
（gv 含 data 首字段）；sa_cx_js_rand_state
初值逐字补入。无 sa_ 前缀名与既有定义无冲突。

## 读数（rattle+.rti 冷编 17/17 rc0 3.462s，bin 11,499,072B）

- 43 名探针：sart 生成 C 73,072B，OCaml
  152,252B；臂行 43/43 逐字 IDENTICAL（除
  sart 固有 n_ 行）。cc 两版 rc0 零警告；
  全零参两版同 loud store rc1。
- 真 harness 两版逐行一致 rc0：fd 常量、
  growvec cap/empty/rsv、b64 hello/hex dead/
  esc_html、crypto rand/timing、mfind、
  npm isabs/iseq/parallelism/totalmem、
  global_u64_add 两次、math_random in [0,1)、
  assert/debug、js/ee/regex/hash 坏句柄、
  term 坏句柄三路、signal_pending、
  sigprocmask 坏 how、std_close 坏句柄、
  compress_supported、pthread_spawn_detached。
- 覆盖（census.py 复核）：1198->1241，
  登记臂缺口 43->0 清零。
- 不回归：hello/fib/vtable shrink
  7,906/9,683/10,045B（gap17 7,733/9,510/
  9,872，+173 无名块），cc 运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 a1198283…
  （833,954B，gap17 793,177，+40,777
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

登记臂缺口清零。未推远端，等主会话推回读。
未碰 OCaml 树/held/SAB。

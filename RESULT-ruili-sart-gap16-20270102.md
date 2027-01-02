# RESULT ruili-sart 移植段16：bytes/thr/thread/json/pty 33名

承 gap15（98413dc9），DESIGN ad8fad3d。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap16-out/。

## 做了什么

ec_body_ac 加 33 臂（全 value），新 shard
ec_helpers_ap（p02.rt 接线 ao 后，31,766B，
helper 闭包逐字移植 OCaml 生成 C）。适配登记：
sa_cx_fs_i63->sa_cx_i63；SA_CX_DATA_MAX->
1073741824LL；SA_INLINE/SA_CX_TM_POSIX/THR_TS/
FUTEX_NR prelude；sa_cx_stage 去除（恒等）；
sa_cx_out_ok/sa_reg_add/glock 去除（sart 无
reg/shadow/glock，tk_local_slot wrapper 去
glock 直调 impl）；json node/writer ent typedef
手工补入（struct 前置）；sa_cx_json_writer_write
7 参版与 sart 既有 6 参版冲突改名 _ap（臂行
同步改名）；thr_tls/tk_tls thread_local 块手工
抽取。真 type 对齐登记：sa_thread_as/into_
pthread_t i32 vs u64 按 OCaml 口径逐字移植，
不改语义。

## 读数（rattle+.rti 冷编 17/17 rc0 3.322s，bin 11,417,152B）

- 33 名探针：sart 生成 C 60,419B，OCaml
  131,678B；臂行 33/33 逐字 IDENTICAL
  （除 sart 固有 n_ 行与 writer_write_ap 改名）。
  cc 两版 rc0；全零参两版同 timeout（cond_wait
  零参阻塞，timeout 2 同 124）。
- 真 harness 两版逐行一致 rc0：bytes buffer
  new/free、append 坏形 rc2 两版同；mutex
  lock/unlock、cond_broadcast、tls set/get；
  current_id 非零、yield、local_supported、
  local_slot 同 key 同 cell；as/into_pthread_t
  坏句柄 rc2、raw_join rc2、thr_join -3；
  json as_*/key_at/write_node 坏句柄 rc2、
  writer_finish 坏句柄 0；pty 坏句柄六路 rc2。
- 覆盖（census.py 复核）：1131->1164，
  五族清零，登记臂缺口 110->77。下一族
  sa_std_fd 6。
- 不回归：hello/fib/vtable shrink
  7,532/9,309/9,671B（gap15 6,661/8,438/8,800，
  +871 无名块），cc 运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 02add568…
  （769,360B，gap15 737,594，+31,766
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

下一族 sa_std_fd 6（+sa_std_pidfd 6/sa_string 6
可同批）。未推远端，等主会话推回读。未碰
OCaml 树/held/SAB。

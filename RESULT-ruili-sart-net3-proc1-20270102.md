# RESULT ruili-sart 移植段5：net fd/clone 12 名 + process 首批 13 名

承 net2（485d26f），DESIGN e4bfd30。OCaml 对照只读
头 b0c908d。

## 做了什么

ec_body_ac 加 25 臂（sa_ec_d/p01.rt），新 shard
ec_helpers_ae（p02.rt 接线）：

- net from_raw_fd 6 + try_clone 6（n>=2，kind
  listener=1/stream=2/udp+unix_datagram=3）。
- process exit_status_* 5、group/parent/user_id 3、
  kill/kill_process_group、send_signal/
  send_process_group_signal、abort（void 臂）。
- helper 从 OCaml 生成 C 逐字提取：proc_find、
  net_try_clone/from_raw_fd、proc_exit_code/
  status_field/id_field/raw_of_status/signal/abort，
  改名 sa_cx_fs_i63->sa_cx_i63。盘点修正：sart 既有
  shard 已有 fs_err、net_fd 表/find/add、proc_ent
  {h,pid,live} 表（DESIGN 误判缺失，首版重复定义
  cc 报错后收窄）。适配两处登记：do_wait 无 status
  缓存（live 标记）；signal 组目标用 getpgid（sart
  spawn 未记 pgid），pidfd kind 4/5 本批未含
  （sart 无 pidfd 表，proc_arm/pidfd 留后续）。

## 读数（rattle+.rti 冷编 17/17 rc0，bin 11,056,704B）

- 25 名探针：sart 生成 C 23,105B，cc rc0（仅探针
  未用标签警告）运行 ok；OCaml 同探针 84,449B
  运行 ok。24 条 value 臂行逐字 IDENTICAL
  （除 sart 固有 n_ 行），abort void 臂同形。
  运行 rc 两版不同（id_field 真 pid/gid 入 acc，
  不可比，已登记）。
- 覆盖（inventory.py 复核）：sart 771->796，
  net 缺口 99->87，process 缺口 46->33，
  登记臂缺口 470->445。
- 不回归：hello shrink 5,585B（net2 5,557，+28）、
  fib 7,362B（7,334，+28）、vtable 7,724B，
  cc+运行 rc0。wsprobe 源未随附、复刻口径不同
  （5,878B 弱桩 rc1）不冒认不回归。
- 逃逸：hello --shrink=0 与 SA_EMIT_C_SHRINK=0
  md5 同 c97a531d…（500,353B，net2 495,784，
  +4,569 为新 shard 全发）；fib 两路同 1ab07704…。
- 478/541 语料未随附，未跑，不冒认。

## 后续

process 余 33 名：proc_arm 21（spawn_common 大
闭包）、pidfd 2、read_pipe 2、try_wait_arm 2、
child_id/close/wait_raw 各 1 等。net 余 87 名。
未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。

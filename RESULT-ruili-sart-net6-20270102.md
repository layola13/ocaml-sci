# RESULT ruili-sart 移植段12：net 数据面余 25 名整批（net 清零）

承 net5（49fbed9e），DESIGN 0afc8fb1。OCaml 对照
只读头 b0c908d。

## 做了什么

ec_body_ac 加 25 臂（p01.rt），新 shard
ec_helpers_al（p02.rt 接线，ak 后，26,362B）：
poll_wait/raw_socket、tcp accept_addr/
connect_timeout 2/stream peek/read/write/
read/write vectored/send_file、udp connect
(_addr)/peek(_from)/recv(_from)/
recv_from_vectored/recv_msg/recv_multi/send/
send_to(_addr)/send_to_vectored/send_vectored。
helper 闭包 27 块逐字移植 OCaml 生成 C
（host/poll_fd/connect_timeout/stream_peek/
stream_write/udp_connect_na/udp_send_to_na +
20 主 helper）。适配登记：sa_cx_fs_i63->
sa_cx_i63、SA_CX_DATA_MAX->1073741824LL、
sa_cx_stage 去除（恒等，注释形）、
sa_cx_out_ok 检查去除（sart 无 reg 表，
6 处子句置 0）、sa_cx_net_accept 4 参改名
accept_addr4（sart 2 参 accept 既有）、
addr_ent 嵌套 a（e->a.ip 等 3 处）、
SA_CX_FS_WRITE/LSEEK->write/lseek。
不改语义（out_ok/stage 去除为既有口径）。

## 读数（rattle+.rti 冷编 17/17 rc0 3.572s，bin 11,257,408B）

- 25 名探针：sart 生成 C 58,436B，OCaml
  120,037B；臂行 25/25 逐字 IDENTICAL
  （accept_addr 改名适配，除 sart 固有 n_ 行）。
  cc 两版 rc0 零警告，全零参两版同 loud
  store rc1。
- 真 socket 数据面 harness 两版逐行一致
  rc0：tcp connect_timeout_all/accept_addr/
  stream write/peek/read hello、vectored
  write/read abcd、poll_wait ready=1 mask=2、
  connect_timeout_addr rc3（对端临时端口
  无监听，两版同）、raw_socket rc0；
  udp 数据面经 unix datagram pair（kind3
  注册）send/peek_from/recv_from dgmsg、
  peek/recv reply、send_vectored/
  recv_from_vectored abcd、recv_msg msg1、
  recv_multi count=2 lens=2,3。环境拦 IP
  UDP sendto（EPERM，plain C/python 同证）：
  udp_send_to/send_to_addr/connect_addr
  rc6 两版同，登记环境非代码；send_file
  fh 非 fs 表句柄 rc2 两版同（helper 逐字）。
- 覆盖（net_gap2.py 复核）：sart 1008->1033，
  net 缺口 25->0 清零，登记臂缺口 233->208。
- 不回归：hello/fib/vtable shrink 6,153/
  7,930/8,292B 与 net5 逐一相同，cc rc0
  运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 7a355ed2…
  （637,761B，net5 611,420，+26,341
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

net 族清零。登记臂缺口 208（sa_net_ 21
等余族待盘点）。未推远端，等主会话推回读。
未碰 OCaml 树/held/SAB。

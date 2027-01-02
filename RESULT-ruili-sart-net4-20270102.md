# RESULT ruili-sart 移植段10：net 首批 32 名

承 fs2（ba1c2869），DESIGN dded7385。OCaml 对照
只读头 b0c908d。net 余 87 名分组见 DESIGN。

## 做了什么

ec_body_ac 加 32 臂（p01.rt），新 shard
ec_helpers_aj（p02.rt 接线，ai 后，约 12.5KB）：

- 常量 5（error_platform=1、udp join/leave
  multicast v4/v6=0）、err 5、hostname、
  addr_reverse_lookup、addr_list
  remaining/reset、local_addr 3、peer_addr 2、
  take_error 3、set_nonblocking 3、
  socket get/set sockopt(_int) 4、
  udp multicast_if get/set 3。
- helper 闭包 23 块逐字移植。适配登记：
  sa_cx_fs_i63->sa_cx_i63；sockopt typedef/
  全局前置（C 顺序）；sart addr_ent 嵌套
  sa_cx_net_addr a（OCaml 平铺 ip/v6），
  addr_reverse 改 e->a.*、addr_of_sockaddr
  改构造 na 后 addr_add(&na,text)（sart
  addr_add 签名 (addr*,host)）；sart alist
  单 addr，remaining 改 idx>=1?0:1；
  fd_ent {h,fd,kind} 两版同形不重复定义。
  err_from_status 初版闭包漏抽（defnames
  误判已有），cc 链接报错后补入。

## 读数（rattle+.rti 冷编 17/17 rc0 3.234s，bin 11,191,872B）

- 32 名探针：sart 生成 C 38,402B，OCaml
  273,385B；臂行 32/32 逐字 IDENTICAL。
  cc 两版 rc0 零警告，全零参两版同
  loud store rc1。
- 真 socket harness 两版逐行一致 rc0：
  udp bind 后 local_addr port 非零、
  take_error=0、set_nonblocking 往返、
  setsockopt_int/getsockopt_int 往返、
  hostname 非空、platform=1/join=0、
  err 映射 posix111->3/status3->12/
  wsa10061->3、err_name、alist 坏句柄 rc2。
- 覆盖（net_gap2.py 复核）：sart 946->978，
  net 缺口 87->55，登记臂缺口 295->263。
- 不回归：hello/fib/vtable shrink 字节与
  fs2 逐一相同（5,969/7,746/8,108），
  cc 零警告运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 af29a1b1…
  （586,624B，fs2 573,776，+12,848
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

net 余 55 名：digest 3、unix 约 25、
stream/udp 数据面约 20（vectored/
stream_read/udp_recv_from 带 out_ok+reg
闭包约 15KB 需单独口径）、poll/raw、
connect/accept。登记臂缺口 263。
未推远端，等主会话推回读。未碰
OCaml 树/held/SAB。

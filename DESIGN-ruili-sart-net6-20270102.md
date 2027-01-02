# DESIGN ruili-sart 移植段12：net 数据面余 25 名整批

承 net5（49fbed9e），OCaml 对照只读头 b0c908d。
起点覆盖 1008、登记臂缺口 233、net 缺口 25
（net_gap2.py 复核：arms 1098、gap 233、
sa_std_net 25、sa_net_ 21）。

## 本段 25 名（net 清零）

- poll_wait、raw_socket
- tcp：accept_addr、connect_timeout_addr、
  connect_timeout_all、stream peek/read/write、
  stream read/write vectored、send_file
- udp：connect(_addr)、peek(_from)、recv(_from)、
  recv_from_vectored、recv_msg、recv_multi、send、
  send_to(_addr)、send_to_vectored、send_vectored

全 value 臂单 helper（guard 2..9），helper：
poll_wait/raw_socket/accept/connect_timeout 2/
stream_peek_std/stream_read/stream_write_std/
vectored/send_file/udp_connect(_addr)/udp_recv/
udp_recv_from/udp_vectored/udp_recv_msg/
udp_recv_multi/udp_send/udp_send_to(_addr)。

## 闭包与适配口径

新 shard ec_helpers_al 逐字移植 OCaml 生成 C
helper 闭包（blocks.py 闭包抽取，预处理合并块
手工补入、块按 C 声明序重排）。适配沿前段：
sa_cx_fs_i63->sa_cx_i63、SA_CX_DATA_MAX->
1073741824LL、sa_cx_stage 去除（注释形）、
sa_cx_out_ok/sa_reg_* 按既有口径处理并登记
（sart 无 staging/reg 表则去调用保语义形，
逐处登记）；sart 既有定义不重复。
不改语义。

## 验证

25 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 socket
数据面 harness：tcp listen/connect/accept_addr/
stream write/read/peek/vectored/send_file、
connect_timeout、udp bind/connect/send/recv/
peek(_from)/send_to(_addr)/vectored/recv_msg/
recv_multi、poll_wait、raw_socket（权限不足
两版同形登记）；hello/fib/vtable 不回归；
逃逸两路 md5 登记。478/541 未随附不冒认
（541 整合时 BEAR 跑）。
预期覆盖 1008->1033，登记臂缺口 233->208，
net 缺口 25->0。

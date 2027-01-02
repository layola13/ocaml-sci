# DESIGN ruili-sart 移植段10：net 余 87 名盘点 + 首批 32 名

承 fs2（ba1c2869），OCaml 对照只读头 b0c908d。
起点覆盖 946、登记臂缺口 295、net 缺口 87
（net_gap2.py 复核：arms 1098、gap 295、
sa_std_net 87、sa_net_ 21）。

## net 余 87 名分组（按 helper）

- 常量 5：error_platform(=1)、udp join/leave
  multicast v4/v6(=0)，guard 0 无 helper。
- err 5：error_code_from_native_error/
  from_posix_errno(err_from_posix)、
  from_status(err_from_status，sart 已有)、
  from_wsa_error(err_from_wsa)、
  error_code_name(err_name)。
- digest 3：ja3/ja4/sha256_hex
  (digest_hex+md5+sha256 闭包约 7.6KB)。
- addr 类：local_addr 3、peer_addr 2、
  unix_local_addr 3、unix_peer_addr 2、
  addr_list_remaining/reset、addr_reverse_
  lookup、hostname。
- fd 状态：take_error 3、set_nonblocking 3、
  socket get/set sockopt(_int) 4、
  udp multicast_if get/set 3。
- stream/udp 数据面：stream read/write/peek、
  vectored 2、udp recv/peek(_from)、send、
  send_to(_addr)、vectored 3、recv_msg/multi、
  send_file、connect(_addr/timeout) 4、accept_addr。
  其中 vectored/stream_read/udp_recv_from
  闭包带 sa_cx_out_ok+sa_reg_* 约 15KB，
  单独后续段处理（out_ok 去除口径另议）。
- unix 余部约 25：accept(_addr)、addr_from 2、
  pair 2、peer_cred 2、connect/listen/
  datagram bind/connect/send_to/recv_from/
  shutdown/unbound 等（uaddr 表闭包）。
- poll_wait、raw_socket 各 1。

## 本段首批 32 名

常量 5 + err 5 + hostname/addr_reverse/
addr_list 2 共 4 + local_addr 3 + peer_addr 2
+ take_error 3 + set_nonblocking 3
+ sockopt 4 + udp multicast_if 3 = 32。
helper 闭包约 11KB 新 shard ec_helpers_aj，
逐字移植 OCaml 生成 C；fd_ent/addr 表 sart
既有同形（{h,fd,kind}）不重复定义。
适配沿前段口径登记（i63 改名、宏/typedef
若有），不改语义。

## 验证

32 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 socket
harness：udp bind 后 local_addr/take_error/
set_nonblocking/sockopt int 往返、hostname、
error_code 映射、sha 不在本批；
hello/fib/vtable 不回归；逃逸两路 md5 登记。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 946->978，登记臂缺口 295->263，
net 缺口 87->55。

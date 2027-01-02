# DESIGN ruili-sart 移植段11：net digest 3 + unix 27 名

承 net4（fa0b8df4），OCaml 对照只读头 b0c908d。
起点覆盖 978、登记臂缺口 263、net 缺口 55
（net_gap2.py 复核：arms 1098、gap 263、
sa_std_net 55、sa_net_ 21）。

## 本段 30 名

- digest 3：ja3_hash/ja4_hash12/sha256_hex
  （digest_hex + md5/sha256/rotr32/rotl32
  自含核心闭包）。
- unix 27：accept(_addr)、addr_from 2、
  connect(_addr)、datagram bind(_addr)/
  connect(_addr)/local_addr/pair/peek_from/
  peer_addr/peer_cred/recv_from/send_to
  (_addr)/shutdown/unbound、listen(_addr)、
  listener/stream local_addr、pair、
  stream peer_addr/peer_cred。
  uaddr 表（ent/uaddrs/uaddrs_n/find/add）+
  unix_sockaddr/addr_of_sockaddr/listen_common/
  connect_common/bind_common 等闭包。

helper 闭包约 31 块 22.7KB + 漏抽补入
（rotr32、unix_sockaddr、listen_common、
uaddrs 全局，预处理行合并块需手工抽取），
新 shard ec_helpers_ak 逐字移植 OCaml
生成 C。适配沿前段口径登记：
sa_cx_fs_i63->sa_cx_i63、SA_CX_DATA_MAX->
1073741824LL、sa_cx_stage 去除（sart 无
staging，已登记注释形）、sys/un.h 守卫
include 与 AF_UNIX 兜底随 shard；fd_ent/
fs_path/guard_store_out/slot64/fs_err/
fd_add/fs_alloc sart 既有不重复定义。
不改语义。

## 数据面 out_ok 盘点（本段只登记不动）

net 余 25 名全为数据面/连接类：
poll_wait、raw_socket、tcp accept_addr/
connect_timeout 2/stream peek/read/write/
read_vectored/write_vectored/send_file、
udp connect(_addr)/peek(_from)/recv(_from)/
recv_from_vectored/recv_msg/recv_multi/send/
send_to(_addr)/send_to_vectored/
send_vectored。vectored/stream_read/
udp_recv_from 闭包带 sa_cx_out_ok+sa_reg_*
约 15KB，out_ok 去除口径另议，后续段定。

## 验证

30 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 unix
socket harness：pair/stream 往返、
listen/connect/accept、datagram
bind/send_to/recv_from、addr_from pathname/
abstract、local/peer addr、peer_cred、
digest 已知向量（sha256 空串/abc、ja3/ja4
形状）；hello/fib/vtable 不回归；逃逸两路
md5 登记。478/541 未随附不冒认
（541 整合时 BEAR 跑）。
预期覆盖 978->1008，登记臂缺口 263->233，
net 缺口 55->25。

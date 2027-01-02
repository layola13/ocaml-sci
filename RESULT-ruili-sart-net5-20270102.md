# RESULT ruili-sart 移植段11：net digest 3 + unix 27 名

承 net4（fa0b8df4），DESIGN 64f79ae7。OCaml 对照
只读头 b0c908d。数据面 out_ok 只盘点登记，
本段未动（见 DESIGN）。

## 做了什么

ec_body_ac 加 30 臂（p01.rt），新 shard
ec_helpers_ak（p02.rt 接线，aj 后，24,796B）：

- digest 3（ja3/ja4/sha256_hex）+ unix 27
  （accept/addr_from/connect/datagram 全族/
  listen/local/peer addr/peer_cred/pair 等）。
- helper 闭包逐字移植：uaddr 表、unix_sockaddr/
  addr_of_sockaddr、listen/connect/bind/
  datagram connect/send common、md5/sha256/
  rotr32/rotl32/digest_hex 等。预处理行合并块
  （rotr32、unix_sockaddr、listen_common、
  uaddrs 全局）手工抽取补入，块按 C 声明序
  重排。适配登记：sa_cx_fs_i63->sa_cx_i63、
  SA_CX_DATA_MAX->1073741824LL、sa_cx_stage
  去除（sart 无 staging，注释形）、sys/un.h
  守卫 include + AF_UNIX 兜底随 shard；
  fd_ent/fs_path/guard_store_out/slot64/
  fs_err/fd_add/fs_alloc sart 既有不重复定义。

## 读数（rattle+.rti 冷编 17/17 rc0 3.909s，bin 11,224,640B）

- 30 名探针：sart 生成 C 49,546B，OCaml
  105,924B；臂行 30/30 逐字 IDENTICAL
  （除 sart 固有 n_ 行）。cc 两版 rc0，
  全零参两版同 loud store rc1。
- 真 unix socket harness 两版逐行一致 rc0：
  sha256("abc")=ba7816bf…、ja3("abc")=
  90015098…（md5)、ja4("")=e3b0c44298fc；
  stream pair 往返 ping、listen/connect/
  accept_addr hello、abstract listen_addr/
  connect_addr/accept、datagram bind/
  send_to/peek/recv dgmsg、bind_addr/
  send_to_addr/connect(_addr)、pair/shutdown、
  local/peer addr 非零、peer_cred pid/uid
  为自身、dg_peer rc6 两版同。
- 覆盖（net_gap2.py 复核）：sart 978->1008，
  net 缺口 55->25，登记臂缺口 263->233。
- 不回归：hello/fib/vtable shrink 6,153/
  7,930/8,292B（net4 5,969/7,746/8,108，
  +184 无名块恒保留），cc rc0（仅既有
  unused-label 警告）运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 c3275f53…
  （611,420B，net4 586,624，+24,796
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

net 余 25 名全为数据面/连接类（poll_wait、
raw_socket、tcp accept_addr/connect_timeout
2/stream peek/read/write/vectored 2/send_file、
udp connect(_addr)/peek(_from)/recv(_from)/
vectored 3/recv_msg/recv_multi/send/
send_to(_addr)），vectored/stream_read/
udp_recv_from 带 out_ok+reg 闭包约 15KB，
out_ok 去除口径待定。登记臂缺口 233。
未推远端，等主会话推回读。未碰
OCaml 树/held/SAB。

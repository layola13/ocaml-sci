# RESULT ruili-sart 移植段4：net opt 余部 30 名

承 net1（713393a），DESIGN 637896c。OCaml 对照只读
头 b0c908d。

## 做了什么

ec_body_ac 加 30 臂（sa_ec_d/p01.rt +60 行，纯加臂，
helper 已在 helpers_ad shard）：

- set n>=2 单调用 16 名：udp set_broadcast(bcast)/
  set_multicast_hops_v6(mhops6)/set_multicast_if_v6
  (mif6)/set_multicast_loop_v4(mloop4)/
  set_multicast_loop_v6(mloop6)/set_multicast_ttl_v4
  (mttl4)/set_only_v6(onlyv6)/set_read_timeout(rtime)/
  set_recv_buffer_size(rcvbuf)/set_send_buffer_size
  (sndbuf)/set_ttl(ttl)/set_write_timeout(wtime) +
  unix datagram/stream set_mark(mark)/set_passcred
  (passcred)，check_kind 0。
- get n>=2 单调用 11 名：udp broadcast/multicast_
  hops_v6/multicast_loop_v6/only_v6/read_timeout/
  recv_buffer_size/send_buffer_size/ttl/write_timeout
  + unix datagram/stream passcred。
- 多调用 3 名：tcp_stream_set_linger n>=3
  （linger_on+linger_ns 两 set_arm 相加）、
  tcp_stream_linger n>=3（两 get_arm 相加）、
  tcp_stream_set_keepalive_params n>=4（ka_idle+
  ka_intvl+ka_cnt 三 set_arm 相加）。
- 注：udp_multicast_loop_v4/multicast_ttl_v4 两 get
  名已有 intern-id 臂覆盖，不在余部。

## 读数（rattle+.rti 冷编 17/17 rc0 3.97s，bin 11,048,512B）

- netprobe2.sa（30 名逐名声明+调用，无效句柄 424242）：
  sart 生成 C 23,944B，cc rc0 运行 ok rc0；OCaml 版
  同探针 83,627B 运行 ok rc0。30 条臂行与 OCaml
  生成 C 逐字 IDENTICAL（排序对照 30/30）。
- 覆盖（net_gap2.py 复核）：sart 覆盖 741->771，
  net 缺口 129->99，登记臂缺口 500->470。
- 不回归：hello shrink 5,557B / fib 7,334B /
  wsprobe 7,135B，与 shrink2/net1 逐一相同，
  cc+运行 rc0。
- 逃逸：hello --shrink=0 与 SA_EMIT_C_SHRINK=0
  md5 同为 379fbd04…（495,784B，与 net1 逃逸
  相同，纯加臂不增 shard 全发量）；fib 两路
  md5 同 e52d2330…。
- 478/541 语料未随附，未跑，不冒认。

## 后续

net 余 99 名：from_raw_fd/try_clone 各 6、空引用 5、
小族约 82。下一批可收 from_raw_fd+try_clone 12 名
（helper 闭包另查）或 process 族 46 名盘点。
未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。

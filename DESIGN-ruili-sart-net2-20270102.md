# DESIGN ruili-sart 移植段4：net opt 余部 30 名

承 net1（713393a）。net_gap2.py 复核：sart 覆盖 741、
登记臂 1098、缺口 500、sa_std_net 缺口 129。
opt 余部 set 18 + get 12 = 30（helper
sa_cx_net_opt_set_arm/get_arm 已在 helpers_ad shard，
纯加 ec_body_ac 臂）。注：udp_multicast_loop_v4 /
multicast_ttl_v4 两 get 名已有 intern-id 臂覆盖，
不在余部（初查 32 名差集由此修正为 30）。

形状（OCaml emit_c 登记表 + body 生成逐名核）：
- set n>=2 单调用 16 名：udp 12（broadcast/
  multicast_hops_v6/multicast_if_v6/multicast_loop_v4/
  multicast_loop_v6/multicast_ttl_v4/only_v6/
  read_timeout/recv_buffer_size/send_buffer_size/ttl/
  write_timeout）+ unix 4（datagram/stream set_mark/
  set_passcred），key 见 RESULT 表，check_kind 0。
- get n>=2 单调用 11 名：udp 9 + unix passcred 2。
- 多调用 3 名：tcp_stream_set_linger n>=3
  （linger_on+linger_ns）、tcp_stream_linger n>=3
  （两 get_arm 相加）、tcp_stream_set_keepalive_params
  n>=4（ka_idle+ka_intvl+ka_cnt 三 set_arm 相加）。

验证：30 名探针逐名 build-c，臂行与 OCaml 生成 C
逐字对照，cc+运行；hello/fib/wsprobe shrink 字节
不回归；逃逸两路 md5 登记。478/541 未随附不冒认。
预期 net 缺口 129->99，登记臂缺口 500->470。

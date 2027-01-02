# DESIGN ruili-sart 移植段5：net from_raw_fd/try_clone 12 名 + process 首批 13 名

承 net2（485d26f）。inventory.py 复核：sart 覆盖 771、
登记臂 1098、缺口 470、net 缺口 99、process 缺口 46。

process 46 名按 helper 分组：proc_arm 21（run/spawn/exec
ext 家族，n>=3..21）、status_field 5（n>=1）、id_field 3
（n>=0）、signal 4（kill 组 n>=1 + send 组 n>=2）、
pidfd 2、read_pipe 2、try_wait_arm 2、abort/child_id/
close/wait_raw 各 1。

本批 25 名（同单 helper value 形状，臂行已由 OCaml 版
探针生成 C 逐名核）：
- net from_raw_fd 6 + try_clone 6（n>=2，kind:
  tcp_listener/unix_listener=1，tcp_stream/
  unix_stream=2，udp/unix_datagram=3）。
- process exit_status_* 5（status_field field
  code=0/signal=1/core_dumped=2/stopped=3/continued=4）、
  group/parent/user_id 3（id_field 3/1/2）、kill/
  kill_process_group（signal 9, mode 0/3）、send_signal/
  send_process_group_signal（signal p1, mode 1/2）、
  abort 1（void 臂，探针不可达标签调用）。

helper 闭包（sart 现无，OCaml 生成 C 逐字提取为新
shard ec_helpers_ae，唯一改名 sa_cx_fs_i63->sa_cx_i63）：
net_fd_ent 表 + fd_find/fd_add/try_clone/from_raw_fd；
proc_ent/pidfd_ent 表 + proc_find/pidfd_find/exit_code/
status_field/id_field/raw_of_status/do_wait/of_pidfd/
signal/abort + fs_err。注：sart 既有臂已引用
sa_cx_net_fd_find 但定义缺失（latent），本 shard 补齐。
proc_arm 21 名留后续段（spawn_common 大闭包）。

验证：25 名探针逐名 build-c，臂行与 OCaml 生成 C
逐字对照，cc+运行；hello/fib/wsprobe shrink 字节
不回归；逃逸两路 md5 登记（新 shard 全发增量登记）。
478/541 未随附不冒认。
预期覆盖 771->796，net 缺口 99->87，
process 缺口 46->33，登记臂缺口 470->445。

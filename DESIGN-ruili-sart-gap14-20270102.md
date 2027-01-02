# DESIGN ruili-sart 移植段14：sa_net21+sa_env17整批38名

承 gap13（f622f293，http 清零），OCaml 对照只读头
b0c908d。起点覆盖 1062、登记臂缺口 179
（gap13 census 复核；本段脚本/产物在
~/workspace/rattle-refactor/gap14-out/）。

## 本段38名（census arms 口径：guard/helper/status）

sa_net 21（fallible/unix_addr 形，与已清零
sa_std_net_* 不同族）：
- addr_family g1；tcp_connect g3 status
  connect_fallible；listener_accept g1 status、
  bind g3 status、close g1 status、local_addr
  g1 status；stream_close g1 status（同
  close_fallible）；stream_flush g0 无 helper
  （常量臂）；stream_read/read_exact/write_all
  g3 status；read/write_timeout g2
  opt_get_arm（net1 shard 已在）；shutdown g2。
- unix_addr 7：abstract_len/ptr、is_unnamed、
  kind、path_len/ptr g1 value；free g1 status。

sa_env 17（全 value）：
- g0：current_dir、current_exe、home_dir、
  temp_dir、vars_json、xdg cache/config_home/
  data_home/state_home（xdg_home 共用）、
  xdg config/data dirs（xdg_dirs 共用）。
- g2：has、join_paths_json、remove_var
  （set_var helper）、set_current_dir、
  split_paths_json；set_var g4。

## 闭包与适配口径

新 shard ec_helpers_an 逐字移植 OCaml 生成 C
helper 闭包（闭包抽取，预处理合并块手工补入、
块按 C 声明序重排；sart 既有定义不重复，
冲突改名登记）。status 臂形与既有 ec_body_ac
status 臂对齐（fallible 包装口径照抄 OCaml
wrapper 臂体）。适配沿前段：sa_cx_fs_i63->
sa_cx_i63、SA_CX_DATA_MAX->1073741824LL、
sa_cx_stage 去除、sa_cx_out_ok/sa_reg_* 按
既有口径处理并逐处登记。不改语义。

## 验证

38 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真 harness：
env set/has/remove/vars_json、current_dir/
exe/home/temp/xdg 非空、join/split_paths
往返；net loopback bind/connect/accept/
write/read/shutdown/close、unix_addr
kind/path/abstract/free。环境拦则两版同形
登记。hello/fib/vtable 不回归；逃逸两路
md5 登记。478/541 未随附不冒认（541 整合
时 BEAR 跑）。预期覆盖 1062->1100，登记臂
缺口 179->141，sa_net/sa_env 缺口清零。

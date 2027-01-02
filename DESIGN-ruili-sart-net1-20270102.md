# DESIGN ruili-sart 移植段3：net 族 body 臂首批

承 shrink2（cd3b102）：sart 覆盖 core 670/1195，缺口 525，
登记臂缺口 524 中 sa_std_net 153 最大。OCaml 对照只读
头 b0c908d lib/emit_c.ml。

## 盘点（脚本提取，复核 shrink2 读数）

- sart ec_body_* 覆盖 717 名（intern 解析后）；
  OCaml core_batch_refs 登记臂 1098 名，缺口 524，
  其中 sa_std_net 153 名，全部单 helper value 臂
  （无 status、无条件引用；5 名空引用）。
- net 缺口按 helper 分组（前列）：
  sa_cx_net_opt_set_arm 31、sa_cx_net_opt_get_arm 23、
  sa_cx_net_from_raw_fd 6、sa_cx_net_try_clone 6、
  空引用 5（error_platform + udp join/leave multicast）、
  digest_hex/local_addr/set_nonblocking/take_error/
  udp_vectored/unix_local_addr 各 3，其余 1-2 名小族约 60。
- sart 现有 shard 无 opt_set/opt_get helper 定义
  （hello 全量 C 中 sa_cx_net_* 仅 addr/fd/listen 等 31 名）；
  移植单位 = ec_body 臂 + helper 定义文本 + 依赖闭包，
  helper 文本以 OCaml 版生成 C 为源逐字移植，
  定义级 shrink 闭包按名保留。

## 首批（约 16 名，同形状单 helper value）

tcp listener/stream 的 opt set/get 子集，guard 均 n>=2：
set（sa_cx_net_opt_set_arm，key 区分）：
listener set_only_v6/set_reuseaddr/set_reuseport/set_ttl，
stream set_deferaccept/set_keepalive/set_nodelay/
set_quickack/set_read_timeout/set_recv_buffer_size/
set_send_buffer_size/set_ttl/set_write_timeout（13 名）；
get（sa_cx_net_opt_get_arm）：
listener only_v6/ttl，stream deferaccept/keepalive/
nodelay/quickack/read_timeout/recv_buffer_size/
send_buffer_size/ttl/write_timeout（11 名）。
合计 24 名——超首批上限则 set 13 先行、get 次段，
以 helper 依赖闭包大小实测为准（opt_set/opt_get
共用 opts 表，闭包一次带入后 get 增量小）。

body 形状镜像 OCaml emit_core：
set: return (uint64_t)(int64_t)sa_cx_net_opt_set_arm(
  (int64_t)sa_p0, "<key>", (int64_t)sa_p1, 0);
get: return (uint64_t)(int64_t)sa_cx_net_opt_get_arm(
  (int64_t)sa_p0, "<key>", (void *)(uintptr_t)sa_p1);
（int_p/ptr_p 槽转换以 sart 既有臂口径核对后定稿。）

## 实现

- 新 ec_body_ac（sa_ec_d/p01.rt）+ ec_extern_body 接线
  （置于 ec_body_ab 后，名字字面量匹配，不新增 intern）。
- helper 定义：ec_helpers_ad 新 shard 文本（OCaml 生成 C
  逐字提取 opt_set_arm/opt_get_arm 及其依赖闭包：
  opt_set/opt_get/opts 表/fd_find 等，以生成 C 实际
  引用为准），加入 ec_emit_module shards 列表尾。
  shrink 关时全发（逃逸字节变化登记：新增 shard 使
  --shrink=0 输出变大，byte-identical 门改为与本段
  基线对照并登记差异原因，不冒认与 shrink2 逃逸相同）。
- 探针 .sa 逐名声明+调用（无效句柄路径，期望错误码
  与 OCaml 版生成 C 编译运行对照），build-c 生成 C
  中 helper 文本与 OCaml 版逐字 diff，cc 运行。

## 门

- hello/fib/wsprobe shrink 开字节/cc/运行不回归；
  --shrink=0 与本段新基线 byte-identical（逃逸自洽）。
- 探针逐名：生成 C 含臂、helper 文本 diff0、cc 运行
  错误码与 OCaml 版一致。
- rattle+.rti 冷编 17/17。478/541 未随附不冒认。

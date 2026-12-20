# RESULT-WASM-UNIT158 — 自选热点（target_info 索引 + returns_owning 索引数组）

Muse DM 71725 派 unit158 自选热点
定价（ack 71728）。基线远端 4fc5e4b5
（unit157 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 158a 定价（远端 a8509f96，DM 71737）

新增 tools/wasm_pricing158.py。
plain 墙中位21：963_check 43.7 /
si_check 46.4 / si_build 86.7 /
963_build 47.2ms。profile 中位15：
si classify 24.8（assign_call 12.2
最大单项、process 9.5 referee
核不动）；963 collect_macros 12.2、
check_forbidden 7.2；si_build code
29.7（whole 10.7、analyses 9.8、
returns_owning 4.5、peephole 4.5）、
verify 15.7。自选 emit_range
targets 全表扫描预计算面。

## 158b target_info 索引（远端 06ab61ff，DM 71743）

emit_range 与 unit 形成原在每
segment lo 处全表扫描 targets
（back_extent List.mem 扫 [lo,hi)、
single_entry/fwds/join Array.iteri
全表），whole 试发内二次。改
per-function target_info 预计算：
ti_src_min/max + ti_srcs 降序源表；
back extent/single entry/forward
claim 为原判定精确重述，join
闭包改增量扫描（cur 只增、已扫
segment 目标皆 <= cur，同最小
不动点），unit_of_seg 改区间填充
（原每 segment 扫全部 units）。
A/B 交错中位21：963_build -2.9%/
反序新快 1.2% 方向一致；
si_build +0.8%/反序基线慢 1.7%
方向不一致，whole 10.7ms 未动
（扫描非瓶颈、emit 本体才是），
结构性消除二次扫描如实披露。

## 158c returns_owning 索引数组（远端 3b4995d4，DM 71750）

compute_returns_owning 轮次状态
改 defined 索引数组（原每函数
每轮约 6 次哈希查找：returns_
owning/skip/last_eval/never_
provable/callees/proven_tick，
加哈希键 insts/owning 缓存）。
callee 映射 defined 索引；非
defined callee 永不证（证明只
加 defined 函数），剔除出 dirty
判定精确；proven_tick 0=未证、
last_eval -1=未评，tick 增点与
defined 顺序不变；owning_cache
收尾按原 stale 规则建表。累计
A/B vs 基线：si_build +0.5%/
反序基线慢 2.7% 方向一致、
963_build -2.5%。

## 验证

探针 26 例（CFG：直行/单循环/
嵌套/forward join/diamond/循环
diamond/入环体/入 join 内部/
双循环/break/multi-forward/
自环/头前回边/join 链/void
循环/12 段链 + owning：链/逆序
链/void·float/坏形/不可达/无
release/indirect carried/extern/
递归/imm0）基线/新 check+
build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

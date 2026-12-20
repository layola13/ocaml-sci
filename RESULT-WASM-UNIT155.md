# RESULT-WASM-UNIT155 — 自选热点（returns_owning 门控 + collect/intern 顶层化）

Muse DM 71432 派 unit155 自选热点
定价（ack 71433）。基线远端 0fd44df7
（unit154 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 155a 定价（远端 e38b06c8，DM 71438）

新增 tools/wasm_pricing155.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 81.8 / si_check
94.2 / si_build 180.9 / 963_build
84.0ms。profile 中位15：si classify
41.9（assign_call 21.5 最大单项、
process 19.6 referee 核不动）；963
collect_macros 24.6、check_forbidden
14.2；si_build code 61.9（whole 21.6、
analyses 16.1、expand 12.3、
rewrite_copies 10.9、returns_owning
8.8、peephole 8.3、owning_scan 7.1、
collect 6.4、site_count 6.4、
owning 6.0）、verify 31.9。自选
returns_owning 永不可证门控 +
collect_uses_defined/intern_ensure
闭包顶层化。

## 155b returns_owning 门控（远端 9d9cc305，DM 71458）

Void/float 返回或坏 return 形（非零
imm/early_return，returns_owning_of
直接拒绝）函数永不可证，却每轮
dirty 重扫 owning。改至多评估一次
（供 site_count owning 缓存；callee
后证时缓存照旧失效、site_count
重算，结论不变），unreachable 或
无 release 者完全跳过（site_count
只消费 reachable+有 release 的
缓存）。tick 比较只排序 eval/proof
事件，增量减少不改变比较结果。
A/B 交错中位21：si_build -3.5%/
反序基线慢 2.1% 方向一致、
963_build +0.1%。

## 155c collect/intern 顶层化（远端 640c3aa7，DM 71468）

collect_uses_defined 顶层化
（cud_walk/cud_args/cud_add/use/def，
原每调用 5 闭包+7 ref，改状态
记录+flags 数组）；intern_ensure
顶层化（ie_walk/ie_args，原
add/add_value 闭包每函数调用）。
arm 顺序与副作用不变。累计 A/B
交错中位21 vs 基线：si_build
-2.6%/反序基线慢 2.4% 方向一致、
963_build +1.2%、si_check -0.7%
（漂移披露）。

## 验证

探针 15 例（void caller callee 后证/
先证、void unreachable/无 release、
float 返回/unreachable、坏 return
imm/混合、provable 链、递归 void +
all_shapes/indirect+try/panic/
move-release 序/多 reg 序）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

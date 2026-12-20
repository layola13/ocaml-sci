# RESULT-WASM-UNIT171 — 自选热点（line fnw 缩进缓存 + returns_owning 预扫融合）

Muse 派 unit171 自选热点定价
（DM 72517，ack 72518）。基线远端
d435ce6d（unit170 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 171a 定价（远端 56a5b9c4，DM 72535）

新增 tools/wasm_pricing171.py。
plain 墙中位21：963_check 40.8 /
si_check 42.3 / si_build 81.1 /
963_build 41.8ms。profile 中位15：
963 collect_file 11.6、
collect_macros 11.1、check_forbidden
6.7；si classify 22.1（assign_call
10.5 profile 膨胀、process 9.2
referee）；si_build whole 9.8、
analyses 8.8、peephole 4.6、
returns_owning 4.1、verify 14.5。
自选 collect 走查重复缩进扫描面 +
returns_owning 预扫面。

## 171b line fnw 缓存（远端 3bff8958，DM 72543）

line 记录加 mutable fnw（首非 ws
绝对偏移，-1 未知；纯函数于
src/off/len，line_of_text 重置，
构造点 4 处）。import 门、
cm_bracket_kind、first_non_ws、
trim_text 共用 line_fnw（原各走查
重扫缩进，ws 集逐字同 ws_tab）；
bk_skip/fnw_scan 退役。

A/B 交错中位21 漂移盖过收益如实
披露（963_check +0.5%/反序新快
1.6%、si_build +1.4%/反序新快
1.1%、963_build +2.6%/反序新快
2.8%），结构性消除。

## 171c returns_owning 预扫融合（远端 018c36d7，DM 72549）

compute_returns_owning 预扫融合：
bad_shape + has_release 单趟
（原两趟全 inst 扫 + 两次
func_range；skip 判定逐字同，
void/float 不可达仍免扫）。
callees 去重改 stamp 数组
（原 List.mem 逐 call inst，
首现 cons 序同）。

累计 A/B vs 基线中位21：
963_check -1.5%、si_check 平、
si_build +0.6%/反序基线慢 0.6%、
963_build +1.0%/反序基线慢
0.5%——漂移披露。

## 验证

探针 300 例（unit170 的 280 +
fnw tab 宏/ws 空行/缩进 #def/
#def 重复/冲突/宏尾 ws/坏尾/
括号异行/深缩进/CR 行/缩进
@const/缩进 label 12 + owning
void-release/float/early/不可达
坏形/多 callee/链/return 0/
return 表达式 8）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u171/。

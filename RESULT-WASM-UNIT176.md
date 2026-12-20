# RESULT-WASM-UNIT176 — 自选热点（returns_owning + fallible 闭包顶层化）

Muse 派 unit176 自选热点定价
（DM 72867，ack 72871）。基线远端
a39cbcce（unit175 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 176a 定价（远端 006fc074，DM 72887）

新增 tools/wasm_pricing176.py。
机器约 2× 慢，plain 墙中位21：
963_check 76.3 / si_check 85.4 /
si_build 172.1 / 963_build 80.0ms，
相对值可读。profile 中位15：
963 collect_file 22.0、collect_macros
21.7、check_forbidden 14.0；si
classify 29.2（assign_call 10.3、
process 20.2 referee）；si_build
whole 23.4、analyses 16.7、
returns_owning 13.4、peephole 9.0、
owning_scan 7.3、site_count 6.0。
自选 compute_returns_owning 闭包面
+ emit_function fallible 事件面。

## 176b returns_owning 闭包顶层化（远端 a9d00a75，DM 72892）

ro_scan / ro_dirty / ro_callees_walk /
ro_insts_slice / ro_prescan_scan 顶层化
（原 returns_owning_of for_all 闭包、
callees List.iter 闭包+ref、dirty/stale
List.exists 闭包、prescan Array.iteri
闭包+bad/has_release refs、insts_of
List.init 闭包、index_of Array.iteri
闭包）。扫描序、tick 点、判定逐字同；
prescan 双旗齐可早停（原循环只置旗）。

A/B 漂移披露：si_build -0.8% /
反序基线快 1.5% 方向不一致，
963_build +1.5%，结构性消除。

## 176c fallible 事件面顶层化（远端 7eeded8c，DM 72901）

fb_event_walk / fb_resolve / fb_replay /
fb_rounds / local_index_fill 顶层化
（原 List.iter/rev_map/Array.iter/
List.iteri 闭包 + has_seed/events/
n_fallible/pass/continue refs）；
emit_function insts 切片复用
ro_insts_slice。事件 cons 序、重放序、
in-pass 可见性、早停与 4 趟上限逐字同。

累计 A/B vs 基线漂移披露：
si_build +1.0% / 反序基线慢 0.8%
方向不一致，si_check -1.1%。

## 验证

探针 391 例（unit175 的 380 +
returns_owning/fallible 形 11：imm0、
bad/release 序、重复 callee、void
reachable release、fallible 链/
borrow/indirect/逆序链、无 seed、
多 reg、float unreachable）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186 705,535B
聚合 sha256 d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u176/。

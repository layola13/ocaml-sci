# RESULT-WASM-UNIT184 — 自选热点（emit_segment + form_units/dispatch 顶层化）

Muse 派 unit184 自选热点定价
（DM 73235，ack 73239；用户令
72911 禁止偷工减料）。基线远端
f5c7b513（unit183 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 184a 定价（远端 e0080609，DM 73244）

新增 tools/wasm_pricing184.py。
plain 墙中位21：963_check 45.2 /
si_check 49.3 / si_build 89.8 /
963_build 45.5ms。profile 中位15：
963 collect_file 12.6、
collect_macros 12.0、
check_forbidden 6.8；si classify
17.3（assign_call 5.4）；si_build
whole 9.9、analyses 9.6、
returns_owning 5.2、peephole 4.6、
verify 16.9、layout 3.1。自选
emit_segment 每指令闭包群 +
emit_function form_units/emit_unit/
dispatch 闭包面。

## 184b emit_segment（远端 7653b543，DM 73245）

eseg_state/eseg_walk/eseg_uses_of/
eseg_eligible/eseg_consumer_idx/
eseg_skip_from/eseg_chain/
eseg_chain_slot/eseg_fwd_slot/
eseg_cmp_cond/eseg_emit_range/
eseg_gaps 顶层化，替换每段/每指令
uses_of/emit_intervening/eligible/
skip_from/chain 闭包与 i/j/k refs；
dead/consumer 扫描/br 融合/链转发/
gap 发射序逐字同。A/B 中位21：
si_build -4.4%/反序基线慢 1.0%
方向一致，963_build +0.3%，
si_check -1.0%（漂移披露）。

## 184c form_units/dispatch（远端 d654316b，DM 73248）

ef_state/ef_units_walk/ef_form_units/
ef_emit_unit/ef_blocks/ef_br_table/
ef_units_emit/ef_dispatch 顶层化
（去闭包+acc/i refs+for 循环，
trial 序/ctx 重置/字节序逐字同）；
seg_can_fallthrough 尾走查 seg_last
去 List.rev 分配；helper_ctx
hc_intern/hc_fill 去 List.map/iter
闭包。累计 A/B 中位21 漂移披露：
si_build +0.8%/反序基线慢 3.0%
方向不一致，963_build -2.5%，
963_check -2.1%，结构性消除。

## 验证

探针 559 例（unit183 的 537 +
emit_segment 形 12 + form_units/
dispatch 形 10）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同（0 diffs）；
SA_WASM_AUDIT 40 例对拍输出与
wasm 逐字同；examples186 705,535B
聚合 sha256 d9d811a37bc04a0f
全程不变；test_wasm 76/76；
缺口 missing 0（1347/1347）；
普查复跑 1942/1942（rc=0）。
契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u184/。

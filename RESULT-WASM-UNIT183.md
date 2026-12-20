# RESULT-WASM-UNIT183 — 自选热点（build_layout + 模块装配顶层化）

Muse 派 unit183 自选热点定价
（DM 73210，ack 73212；用户令
72911 禁止偷工减料）。基线远端
92884d91（unit182 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 183a 定价（远端 2b38fa1c，DM 73218）

新增 tools/wasm_pricing183.py。
plain 墙中位21：963_check 42.0 /
si_check 44.0 / si_build 82.6 /
963_build 43.4ms。profile 中位15：
963 collect_file 12.1、
collect_macros 10.6、
check_forbidden 6.8；si classify
16.8（assign_call 5.2）；si_build
whole 9.3、analyses 8.9、
returns_owning 4.8、peephole 4.4、
verify 14.1、layout 2.2。自选
build_layout 残余闭包面 + 模块装配
（emit_wasm sections/data）闭包面。

## 183b build_layout（远端 36339bda，DM 73220）

ic_candidates_walk 顶层化（复用
lso_params/lso_scan 同谓词，去
List.iter/for_all 闭包与 ok ref/for
循环）；cr_roots_walk/cr_vtable_walk；
bl_sig_fill/bl_partition/
bl_filter_reachable/bl_func_index_fill
（三段填免 externs@intrinsics@defined
append）/bl_alias_fill/
bl_any_callback/bl_any_vtable/
bl_const_layout/bl_text_layout
（cursor/texts 状态传递）/
bl_devirt_walk。列表与表序逐字同。
A/B 漂移披露（si_build 新慢 2.0%/
反序基线慢 1.0% 方向不一致，
963_build +1.8%），结构性消除。

## 183c 模块装配（远端 1b3b72be，DM 73222）

em_indirect_walk（em_has_indirect
数组扫描）/em_types_walk/
em_imports_walk/em_func_section_walk
（两段填免 append）/
em_exports_collect+walk/
em_element_walk/em_code_intrinsics/
em_code_defined/em_data_const_segs/
em_data_text_segs（段序 consts@texts
逐字同）/em_data_merge/
em_split_walk 零跑分裂/
em_data_walk/em_entry_sum 审计面
顶层化。累计 A/B 漂移披露
（si_build -0.1%/反序基线慢 0.7%，
963_build +2.2%，si_check +0.5%），
结构性消除。

## 验证

探针 537 例（unit182 的 515 +
layout 形 12 + 装配形 10）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同；SA_WASM_AUDIT 输出
逐字同；examples186 705,535B 聚合
sha256 d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import
名缩短与 memory64 未动等裁决；
ococ 未动；未登 24。未跟踪
pycache/probe 未提交。基线二进制
与探针在 ~/workspace/u183/。

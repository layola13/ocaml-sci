# RESULT-WASM-UNIT190 — 自选热点（flattener/syntax/layout/emit 残余闭包顶层化）

Muse DM 73520 派 unit190
（21:00 催报 73579，ack
73596 报首小节 190a 定价；
用户令 72911 禁止偷工减料）。
基线远端 4970e6e2（unit189
收官，examples186 705,535B
聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm
76/76，缺口 0。契约项
export/import 名缩短、
memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，
本地做。工具链 dune 3.14.0 /
ocaml 4.14.1（toolchain142
解包版）/ node v24.22.1。

## 190a 定价（远端 98f29bbd，DM 73610）

新增 tools/wasm_pricing190.py。
plain 墙中位21：963_check
39.7 / si_check 42.2 /
si_build 79.4 / 963_build
43.9ms。profile 中位15：
963 collect_file 11.0、
collect_macros 10.6、
check_forbidden 6.5；si
classify 21.9（assign_call
4.9）；si_build verify 14.1、
analyses 9.4、returns_owning
4.8、peephole 4.4。自选
剩余闭包面：flattener
parse_ty Option.map/宏内建/
[REP] 走查 + syntax/layout/
emit 残余闭包。

## 190b flattener（远端 ca97d173，DM 73620）

env_nonempty（env_list
filter 闭包）、parse_ty_opt
（5 处 Option.map 闭包，
store/op/atomic/cmpxchg 的
as TYPE；cmpxchg 恒等
Option.map 一并去除）、
[REP] rep_subst_walk/
rep_exclude_walk/
rep_texts_walk/rep_lines_walk
（去每迭代 Util.map/
concat_map/filter_map/map2
闭包与 identity map，
exclude 序逐字同）、宏内建
mb_emit_synth/mb_unquote_arg/
mb_escape_sa_string/
mb_hex_escape_bytes/
mb_read_all_file 顶层化
（去每 EXPAND 五个本地闭包
与 String.iter 闭包，扫描
改索引递归；转义字节/trap
点逐字同）。examples186
哈希不变。A/B 交错中位21
漂移披露：963_check +1.0%/
反序基线快 0.3%、si_check
+1.3%/反序基线快 1.0%、
si_build +1.5%/反序基线快
0.7%、963_build +0.5%/反序
基线快 0.3%。结构性消除。

## 190c syntax/layout/emit（远端 2f1863f5，DM 73626）

syntax：wh_params_walk
（write_header List.iter
闭包+first ref）、
mi_sigs_walk/mi_consts_walk
（module_indexes 两 List.iter
闭包，首定义胜出序逐字同）、
fr_next_walk（func_range
fold_left 闭包）。layout：
lay_walk 状态记录（去
List.map 闭包+offset/
max_align refs）、pf_walk/
rt_walk/rj_walk（parse_fields/
render_text/render_json
闭包，偏移/序/trap 逐字同）。
emit：bl_const_rank_cmp
（const 排序 rank+sort 闭包，
stable 序逐字同）、
ei_esc_special_one（esc_html
SWAR special_mask 的
List.iter 闭包改五次直调，
发射字节逐字同）。

累计 A/B 交错中位21（基线
unit189 收官二进制）漂移
披露：963_check +2.2%/
反序基线快 1.1%、si_check
+2.0%/反序基线快 0.6%、
si_build -1.0%/反序基线快
0.4%、963_build -1.2%/反序
基线快 2.2%，方向不一致。
结构性消除，不 claim 收益。

## 验证

探针 683 例（unit189 的 661 +
[REP] 基本/零次/pct-lhs/坏
count/未终止、store/op/
atomic as TYPE 与坏 type、
cmpxchg 一/二 ordering、
LINE!/COLUMN!/ENV! 缺失/
ENV_OPT!/INCLUDE_STR! 缺失、
const 混合序、esc_html、
header 参数/variadic、重复
const、多函数 range 形 22）
基线/新 check+build-wasm rc
与输出逐字同、wasm 逐字节同
（0 diffs）；layout 命令对拍
8 例（text/json/target32/
空字段/坏 type/无冒号/空格）
rc/stdout/stderr 逐字同
（0 diffs）；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口
missing 0（1347/1347）；
普查复跑 1942/1942（rc=0）。
契约项 export/import 名
缩短与 memory64 未动等
裁决；ococ 未动；未登 24。
未跟踪 pycache/probe 未
提交。基线二进制与探针在
~/workspace/u190/。

# RESULT-WASM-UNIT189 — 自选热点（emit audit 闭包面 + flattener const/subst 残留顶层化）

Muse DM 73447 派 unit189
「unit188入账，unit189继续」
（ack 73449；用户令 72911
禁止偷工减料）。基线远端
f6338ebc（unit188 收官，
examples186 705,535B 聚合
sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm
76/76，缺口 0。契约项
export/import 名缩短、
memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，
本地做。工具链 dune 3.14.0 /
ocaml 4.14.1 / node v24.22.1。
189c 与收官由接手轮完成
（前轮 189a/189b 已推后超时）。

## 189a 定价（远端 837d49c8，DM 73455）

新增 tools/wasm_pricing189.py。
plain 墙中位21：963_check
42.8 / si_check 45.1 /
si_build 82.7 / 963_build
43.5ms。profile 中位15：
si classify 24.1
（assign_call 5.2）；si_build
verify 14.9、analyses 9.5、
returns_owning 4.9、
peephole 4.5；963
collect_file 11.5、
collect_macros 11.1、
check_forbidden 6.5。自选
剩余闭包面：emit
audit_loops/audit_copies/
audit_perf（analyses 区）+
flattener struct 字面量 /
sp assoc / check_forbidden
残留。

## 189b emit audit loops/copies（远端 45db1285，DM 73459）

audit_loops/audit_copies
闭包面顶层化（al_*/ac_*
状态记录走查，去 Array.map/
iteri、List.iter、
Hashtbl.iter、uses_of/wty/
classify/adjacent/go 闭包与
refs；扫描序/extent 更新/
计数逐字同）。examples186
哈希不变。A/B 交错中位21：
si_build -1.8%、963_check
-0.9%、si_check +0.3%、
963_build +1.7%（漂移披露）。

## 189c audit_perf + flattener 残留（远端 d3c18b6e，DM 73465）

audit_perf 全面顶层化：
apf_state 状态记录（27
计数器 mutable 字段）、
apf_uses_of/apf_addv/
apf_args/apf_operand_regs
（cons 序逐字同）、
apf_is_pow2/apf_imm_val/
apf_imm/apf_pow2_imm、
apf_bodies/apf_shape/
apf_select_cand（else 形先
绑定，对应原元组右到左
求值；两形纯查找）、
apf_leaf_go/apf_leaf_small、
apf_barrier、apf_go、
apf_seg_walk（每段
last_store/loads_seen/
imm_def 重置逐字同）；去
uses_of/operand_regs/
select_cand/leaf_small/
barrier/go 闭包、27 个
counter refs 与 Array.iter
闭包；从未被读的 allocs
累积器删除；ap_args
（unit188 顶层化）随之无
调用方，一并移除。
flattener：vt_slots_walk
（vtable slot filter_map
闭包）、st_fields_walk
（struct field List.iter
闭包）、sp_names_walk +
sp_len_cmp（subst_params_map
的 Util.map fst + sort
比较闭包）顶层化；part 序、
trap 点、buffer 字节、名字
入 sort 序逐字同。
check_forbidden 已是状态
记录机、无残留闭包，未动。

累计 A/B 交错中位21（基线
unit188 收官二进制）漂移
披露：963_check +0.2%、
si_check +1.4%、si_build
-0.3%（反序基线慢 0.7%
方向不一致）、963_build
+2.9%。audit_perf 仅
SA_WASM_AUDIT 档运行；
audit 档增量 A/B（189b vs
新，中位21）：si_build
-1.2%、963_build +0.6%。
结构性消除，不 claim
plain 档收益。

## 验证

探针 661 例（unit188 的 637 +
vtable slot 空格/无 @/坏
slot/空/未终止、struct
hex+utf8/尾逗号/坏 size/
无冒号/无等号/坏 literal/
size 不符/未终止、subst
前缀名与同长名、audit
alloc-release/call 形/tail/
mul-div/load-store/br-
select/cmp-br/dead-adj/
memops 形 24）基线/新
check+build-wasm rc 与输出
逐字同、wasm 逐字节同
（0 diffs）；SA_WASM_AUDIT
对拍 661 例（189b vs 新）
rc/stdout/stderr（含 audit
计数器）与 wasm 逐字同
（0 diffs）；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口
missing 0（1347/1347）；
普查复跑
1942/1942（rc=0；首跑服务
重启中断于 1804/1942，
复跑全过）。
契约项 export/import 名
缩短与 memory64 未动等
裁决；ococ 未动；未登 24。
未跟踪 pycache/probe 未
提交。基线二进制与探针在
~/workspace/u189/。

# RESULT-WASM-UNIT181 — 自选热点（Call 参数 zip 走查 + consumer-slot 顶层化）

Muse 派 unit181 自选热点定价
（DM 73130，ack 73132；用户令
72911 禁止偷工减料）。基线远端
2ab1a500（unit180 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 181a 定价（远端 615deebc，DM 73134）

新增 tools/wasm_pricing181.py。
plain 墙中位21：963_check 79.5 /
si_check 86.2 / si_build 167.2 /
963_build 80.5ms。profile 中位15：
963 collect_file 21.5、collect_macros
20.1、check_forbidden 13.1；si
classify 29.1（assign_call 10.4）；
si_build whole 21.4、analyses 16.9、
returns_owning 10.2、peephole 8.6、
verify 28.5。自选 emit_inst Call
参数 iteri+List.length/nth 每参
（O(n²)）zip 走查 + consumer-slot
闭包顶层化（operand_regs/select_cand
仅 SA_WASM_AUDIT 门内，不动）。

## 181b Call 参数 zip（远端 caf148e4，DM 73148）

emit_call_args/emit_args_wty 顶层
zip 走查替换 emit_inst +
emit_producer_stack 两处 Call iteri
（每参 List.length/List.nth）与两处
indirect iter2 闭包；超参/未知
callee 取 WI64、长度不符 raise
Invalid_argument，逐字同。
A/B 漂移披露（si_build 新慢 2.3%/
反序基线慢 0.3% 方向不一致，
963_build -1.3%/反序基线慢 1.1%），
结构性消除。

## 181c consumer-slot 顶层化（远端 2354aa5c，DM 73155）

args_has_reg/emit_call_args_slot/
args_slot_float/emit_args_wty_slot
顶层化替换 emit_consumer_slot 的
exists/exists2/iteri/iter2 闭包与
每参 length/nth；slot/spill 选择与
长度不符 raise 逐字同。
累计 A/B 机器漂移大如实披露
（si_build 新慢 4.4%/反序基线慢
4.0% 方向不一致，963_build -3.2%/
反序基线慢 3.2%），结构性消除。

## 验证

探针 501 例（unit180 的 479 +
call 形 12 + consumer-slot 形 10）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（首跑服务重启中断于 1800/1942，
重跑 rc=0）。契约项 export/import
名缩短与 memory64 未动等裁决；
ococ 未动；未登 24。未跟踪
pycache/probe 未提交。基线二进制
与探针在 ~/workspace/u181/。

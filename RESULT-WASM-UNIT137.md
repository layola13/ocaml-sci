# RESULT-WASM-UNIT137 — 自选热点（flattener 闭包提升）

Muse DM 70125 派 unit137 自选热点（ack 70129）。
基线远端 f3d4b4a2（unit136 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 137a 定价（远端 77b94b6d，DM 70137）

新增 tools/wasm_pricing137.py。plain 墙中位21：
963_check 46.6 / si_check 46.4 / si_build
92.9 / 963_build 48.5ms。profile 中位15：
si classify 27.3（assign_call 10.6、direct
5.4、find_assign 2.2、assign_op 2.2）；963
collect_file 20.8（collect_macros 7.9、
check_forbidden 7.0、read_split 6.5、
import_scan 2.4）；si_build code 28.9
（whole 10.4、analyses 7.4）、verify 12.8
（process 7.8 referee 核不动）。自选
flattener 剩余每调用/每行闭包消除：
trim_span_sub、parse_call_rhs、assign_op、
collect_macros。

## 137b trim_span_sub + parse_call_rhs（远端 fc65d757，DM 70144）

trim_span_sub 的 is_ws/lo/hi 闭包提升顶层
tss_lo/tss_hi（op/alloc/load rest 每行调用；
hi 下界改 lo 后位置，全空白/有非空白两形
结果逐字等价）；parse_call_rhs 的 scan/jump
闭包提升 pcr_scan/pcr_jump，start 的 ref
循环改 ca_skip_ws。探针 41 例（call 嵌套/
引号括号/转义/indirect 签名/坏形 + op/
alloc/load/macro 形）基线/新 check+
build-wasm rc 与输出逐字同、wasm 逐字节
同。交错 A/B 中位21 方向不一致（si_check
+1.9%/反序 -1.0%、963_check +0.9%/反序
-1.9%、si_build +1.1%/反序 -0.9%），收益
在噪声内，闭包消除为结构性收益，披露。

## 137c assign_op + collect_macros（远端 9670dbfc，DM 70155）

assign_op 的 clean/rskip 闭包提升顶层
op_rest_clean/op_rskip、eval 闭包内联
value_of_text、arg_text 空判去 trim 拷贝
（arg_text 为空串或首字符非空白：rest 已
span-trim，concat 路径 join split_ws 字段，
等价已证）；collect_macros 的
maybe_bracket/find_first/take_rev/walk/
scan/eq_body/eqc 闭包提升顶层 cm_*
（maybe_bracket 每行闭包调用消除，trap/
注册序不变）。探针 41 例逐字同、wasm
逐字节同。累计交错 A/B 中位21 vs 基线：
si_check +0.2%/反序基线慢 3.8%、
963_check -0.3%/反序 -0.5%、si_build
+3.0%/反序基线慢 2.4%、963_build
-1.5%/反序 -1.1%（方向多不一致，收益在
噪声内披露，闭包/拷贝消除为结构性收益）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

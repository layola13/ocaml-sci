# RESULT-WASM-UNIT136 — 自选热点（Util 闭包/ref 消除 + 首字符门）

Muse DM 70061 派 unit136 自选热点（ack 70067）。
基线远端 53ee6fb8（unit135 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 136a 定价（远端 bba1f4ab，DM 70077）

新增 tools/wasm_pricing136.py。plain 墙中位21：
963_check 47.7 / si_check 51.1 / si_build
89.9 / 963_build 51.2ms。profile 中位15：
si classify 27.0（assign_call 10.8、
find_assign 5.9、assign_op 2.3、direct
1.6）；963 collect_file 21.2
（collect_macros 8.1、read_split 7.0、
check_forbidden 7.1、import_scan 2.4）；
si_build code 33.8、verify 13.5
（referee 核不动）。自选 Util.trim 等
每调用闭包/ref 消除 + classify_assignment
首字符门。

## 136b Util 闭包/ref（远端 b4ab8b2f，DM 70085）

Util.trim（原每调用 is_ws 闭包 + 2 ref，
flattener 110 处调用、每赋值行多次）/
starts_with/ends_with/is_ident/first_word
扫描助手提升顶层（trim_is_ws/trim_lo/
trim_hi、prefix_eq/suffix_eq、ident_rest、
fw_skip_ws/fw_scan），语义逐字等价
（trim 全空白→空串、已 trim 返回原串）。
探针 20 例 check+build-wasm 基线/新 rc 与
输出逐字同、wasm 逐字节同。交错 A/B
中位21：si_check -2.3%/反序基线慢
3.6% 方向一致、963_check -1.4%、
si_build -1.5%。

## 136c 首字符门（远端 dfd0108a，DM 70090）

classify_assignment 特殊关键字 16 次
fw_eq_span/fw_starts_span 改首字符门
is_special_fw（首字符不同必不匹配，
结果逐字等价）；fw_len 闭包提升顶层
fw_len_scan。探针 20 例逐字同、wasm
逐字节同。累计交错 A/B 中位21 vs
基线：si_check -6.0%/反序基线慢 2.4%
方向一致、963_check -1.4%、si_build
+0.5%（噪声披露）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

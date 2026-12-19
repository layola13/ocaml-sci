# RESULT-WASM-UNIT141 — 自选热点（数值操作数扫描 + fold/decode 去 ref）

Muse DM 70345 派 unit141 自选热点（ack 70346）。
基线远端 c407821e（unit140 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 141a 定价（远端 cf7a0734，DM 70361）

新增 tools/wasm_pricing141.py。plain 墙中位21：
963_check 46.3 / si_check 49.1 / si_build
93.7 / 963_build 48.9ms。profile 中位15：
si classify 24.7（assign_call 12.3、
find_assign 2.3、assign_op 2.2、direct 1.3）；
963 collect_file 21.7（read_split 7.2、
check_forbidden 7.0、collect_macros 3.9、
import_scan 2.6）；si_build code 29.5
（whole 10.1、analyses 8.3、site_count 5.1）、
verify 14.3（process 5.6 referee 核不动）。
自选数值操作数扫描去 ref + fold_defs/
decode 去 ref。

## 141b 数值扫描状态传递（远端 a1703aa1，DM 70365）

parse_int_token 的 acc/ok/i ref + go 闭包改
顶层 pit_scan（首字符须为数字的 has_digit
语义保留）；is_int_pattern 的 ok/any_digit
ref 改 iip_scan；parse_value_atom 融合整数环
acc/ok/any_digit ref 改 pva_scan（坏字符/
全下划线/0x_1 陷阱语义逐字保留）。探针
34 例（dec/neg/plus/hex/下划线/u64max/
坏形/float/cast/call/op/alloc/#def/repeat/
load offset/字符串转义/@const/fold）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21：si_check
+0.2%/反序基线慢 0.7%、963_check -0.6%/
反序基线慢 1.3%、si_build +0.9%（噪声披露，
ref/闭包消除为结构性收益）。

## 141c fold/decode 去 ref（远端 b565491d，DM 70368）

fold_defs 改状态传递 fd_scan（原每行
buf/in_q/esc/i ref + emit_upto 闭包，token
尾点剥离 fd_tok_end/fd_dot_end；lazy buffer
与 token 后分隔符语义逐字保留）；
decode_string_literal/decode_escape_bytes 改
尾扫描 dsl_scan/deb_scan 去 i ref（\x 步进/
坏 hex 陷阱语义保留）。探针 34 例逐字同、
wasm 逐字节同。累计 A/B 中位21 vs 基线：
963_check -3.2%/反序基线慢 2.5% 方向一致、
si_build -1.4%、963_build -2.8%、si_check
+1.4%/反序新快 1.7%（噪声披露）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

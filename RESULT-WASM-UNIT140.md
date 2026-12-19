# RESULT-WASM-UNIT140 — 自选热点（trim/import/target 每行 ref/闭包消除）

Muse DM 70288 派 unit140 自选热点（ack 70290）。
基线远端 d75b9bb6（unit139 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 140a 定价（远端 822681d5，DM 70305）

新增 tools/wasm_pricing140.py。plain 墙中位21：
963_check 46.4 / si_check 49.9 / si_build
93.1 / 963_build 47.4ms。profile 中位15：
si classify 25.2（assign_call 6.8）；963
collect_file 21.9（read_split 7.3、
check_forbidden 7.0、collect_macros 4.0、
import_scan 2.4）；si_build code 30.0
（whole 10.4、analyses 8.2）、verify 15.6
（referee 核不动）。自选每行
trim_text/trimmed_text 闭包+ref 消除
（classify/emit 逐行调用）+ is_import_line
每行 ref 消除。

## 140b trim 顶层扫描（远端 96c110e3，DM 70314）

trim_text/trimmed_text 改顶层
tt_lo/tt_hi/tt_cut 扫描，去每行 2-3 ref +
scan 闭包，界逐字等价。探针 22 例（缩进/
注释/引号内 // /转义/斜杠/空行/CRLF/
import 形/宏/REP/call/op/坏行/formfeed）
基线/新 check+build-wasm rc 与输出逐字同、
wasm 逐字节同。交错 A/B 中位21：si_check
-3.1%/反序基线慢 1.4%、963_check -1.6%/
反序基线慢 2.3% 方向一致，si_build +0.4%
（噪声披露）。

## 140c import/target 去 ref（远端 1959bc6b，DM 70327）

is_import_line 与 target_marker_of 改 tt_lo
扫描去每行 ref（ws 集逐字同；materialize
逐行测 target marker）。探针扩至 27 例
（加 @target native/异 variant/注释
marker/未终止/@const/@extern 行）逐字同、
wasm 逐字节同。累计 A/B 中位21 方向不
一致（si_check +3.2%/反序新快 2.4%、
963_check +3.1%/反序新快 2.5%、si_build
-3.0%、963_build +3.5%，漂移噪声披露，
ref 消除为结构性收益）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

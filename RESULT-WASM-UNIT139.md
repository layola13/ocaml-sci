# RESULT-WASM-UNIT139 — 自选热点（starts_word/bracket/macro opener 闭包提升）

Muse DM 70241 派 unit139 自选热点（ack 70243）。
基线远端 f15316cd（unit138 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 139a 定价（远端 5b72ffcf，DM 70254）

新增 tools/wasm_pricing139.py。plain 墙中位21：
963_check 50.0 / si_check 53.1 / si_build
96.5 / 963_build 51.2ms。profile 中位15：
si classify 26.2（assign_call 13.5、
assign_op 2.6、find_assign 2.3、direct
1.4）；963 collect_file 21.0
（check_forbidden 7.2、collect_macros 6.9、
read_split 6.5、import_scan 2.4）；
si_build code 30.3（whole 10.4、analyses
8.1）、verify 15.5（process 9.7 referee
核不动）。自选 starts_word 每调用三闭包
（26 调用点）+ bracket_kind 每 bracket 行
三闭包 + parse_macro_opener 每 opener 约十
闭包（4725 openers）提升顶层。

## 139b starts_word + bracket_kind（远端 1caff5bb，DM 70257）

starts_word 的 skip/eq/rest_ws 闭包提升顶层
sw_skip/sw_eq/sw_rest_ws；bracket_kind 的
skip/eq/rest_ws 提升 bk_skip/bk_eq/
bk_rest_ws，界与分支逐字等价。探针 20 例
（macro 正常/缩进/无名/嵌套/未终止/近似词/
END 杂散与 ws、REP/IF/EXPAND、@const/
#def、alloc/call、缩进）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21：si_check
+1.0%/反序新快 2.9%、963_check +1.4%/
反序基线慢 3.4%、si_build +1.1%/反序
新快 1.7%（方向不一致，噪声披露，闭包
消除为结构性收益）。

## 139c macro opener + first_non_ws（远端 d58ffbbb，DM 70261）

parse_macro_opener 约十闭包（is_ws/skip_ws/
trim_end/is_sep/skip_sep/tok_end/
strip_span+3/params）提升顶层 pmo_*；
first_non_ws 去 ref 改 fnw_scan
（collect_defs 逐行调用）。探针 20 例
逐字同、wasm 逐字节同。累计交错 A/B
中位21 vs 基线：963_check -7.7%/反序
基线慢 7.4%、963_build -8.7%/反序基线
慢 5.9%（方向一致）；si_check +5.4%/
反序新快 6.7%、si_build +0.9%（噪声
披露）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

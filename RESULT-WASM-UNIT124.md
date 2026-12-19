# RESULT-WASM-UNIT124 — 自选热点（call args span/collect 数组压实）

Muse DM 69268 派 unit124 自选热点（ack 69273）。
基线远端 c116d6a4（unit123 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 124a 定价（远端 5b1cc45e，DM 69277）

新增 tools/wasm_pricing124.py。plain 墙中位21：
963_check 49.1 / si_check 52.1 / si_build
103.5 / 963_build 52.0ms。profile 中位15：
si classify 29.0（body 20.5、assign_call
16.1 最大单项）；963 collect_file 23.7
（collect_macros 8.4、read_split 7.3、
check_forbidden 6.1）；si_build code 32.6
（whole 13.7、analyses 8.0）、verify 14.5
（process 6.1 referee 核不动）。自选
assign_call 路径 + 963 collect 面。

## 124b call args span（远端 ab09987d，DM 69281）

parse_call_args 改 span 版：call rhs 直接传
[open+1, close)，免 args_text 拷贝+trim，
存在性扫描以 span 为界；callee span-trim
单次 sub（原 sub+trim）。探针（空参/全空白
参/&mut/引号逗号/嵌套括号/call_indirect/
空操作数）基线/新逐字同。交错 A/B 中位21：
si_check -2.2%（反序基线慢 +4.4%，方向
一致）、963_check +0.5% 噪声、si_build
-0.4%。

## 124c collect 面（远端 f8ceb59b，DM 69287）

materialize_target_native 无 @target marker
时恒等返回（原全行 cons+rev）；collect_macros
改数组原地压实（原 cons+rev 双份 cons/行，
扫描/trap/注册顺序不变，写指针不超读指针，
body 切片先于后续写入物化）。探针 nested/
unterminated/duplicate/无名宏/@target
基线/新逐字同。A/B 中位21 vs 124b：
963_check -0.5%（反序 124c 快 3.5%，方向
一致）；累计 vs 基线 si_check -1.1%、
963_build -1.8%、si_build +0.1% 噪声。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

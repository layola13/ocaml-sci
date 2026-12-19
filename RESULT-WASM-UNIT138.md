# RESULT-WASM-UNIT138 — 自选热点（flattener 闭包/ref 提升续）

Muse DM 70174 派 unit138 自选热点（ack 70176）。
基线远端 d2902804（unit137 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 138a 定价（远端 ed1c3d6f，DM 70189）

新增 tools/wasm_pricing138.py。plain 墙中位21：
963_check 49.1 / si_check 50.3 / si_build
91.6 / 963_build 49.5ms。profile 中位15：
si classify 23.1（body 14.5、assign_call 6.6、
assign_op 6.5、find_assign 2.2、direct 1.4）；
963 collect_file 20.8（check_forbidden 7.0、
collect_macros 6.6、read_split 6.4、
import_scan 2.4）；si_build code 30.0
（whole 11.1、analyses 8.0、returns_owning
6.4、peephole 4.2、rewrite_copies 4.1）、
verify 15.2（process 5.5 referee 核不动）。
自选 flattener 剩余每行闭包/ref 消除：
fw_eq_span/fw_starts_span、classify_direct
首词扫描、parse_value cast 扫描、
parse_base_offset、split_as_type/
split_ordering_suffix、find_matching_paren。

## 138b fw eq + direct 首词扫描（远端 33b3bb6e，DM 70200）

fw_eq_span/fw_starts_span 的 eq 闭包提升顶层
fw_eq_from（原每调用分配闭包，assignment/
direct 行多次调用）；classify_direct 首词
fw_start/fw_len 两 go 闭包改顶层
fw_start_scan/fw_len_scan，界逐字等价。
探针 16 例（direct store/atomic/memcpy/
memmove/memset/fence/br/ret、近似词
storex/brx、cast as/to、base±off、store
ty、header paren、ordering、op、call
实参、panic_msg、缩进 direct）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21：si_check
-0.2%/反序基线快 1.5%、963_check
+0.2%/反序基线慢 0.7%、si_build +0.5%
（噪声披露，闭包消除为结构性收益）。

## 138c operand/store/header 闭包提升（远端 3ccac827，DM 70216）

parse_value cast 后缀扫描 is_sep/skip/take
闭包提升 pv_skip_sep/pv_take_tok；
parse_base_offset go 闭包+idx ref 改
pbo_ident_end/pbo_skip_blank；
split_as_type/split_ordering_suffix 的
find_rev/drop_last2/go 提升 sat_*/sos_go；
find_matching_paren 三 ref+go 改状态传递
fmp_scan（分支序/状态迁移逐字等价，含
引号外反斜杠置 esc 原语义）。探针 18 例
（138b 16 例 + @test 名内括号/转义引号）
逐字同、wasm 逐字节同。累计交错 A/B
中位21 vs 基线：si_check -0.9%/反序
0.0%、963_check -0.8%/反序基线慢 1.7%、
si_build -0.1%、963_build -2.1%（方向多
一致，噪声披露）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

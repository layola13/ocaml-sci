# RESULT-WASM-UNIT134 — 自选热点（starts_word/emit 门 + forbidden 状态复用）

Muse DM 69974 派 unit134 自选热点。
基线远端 9a6f620f（unit133 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 134a 定价（远端 e6fe6796，DM 69984）

新增 tools/wasm_pricing134.py。plain 墙中位21：
963_check 48.0 / si_check 50.1 / si_build
100.5 / 963_build 49.0ms。profile 中位15：
si classify 25.9（assign_call 9.8、direct
4.6、precheck 3.6、find_assign 2.5、
assign_op 2.4）；963 collect_file 20.7
（collect_macros 8.1、read_split 6.5、
check_forbidden 6.3、import_scan 2.4）；
si_build code 31.8（whole 13.1、analyses
7.9、peephole 4.4）、verify 14.1（process
6.1 referee 核不动）。自选 emit_lines
starts_word 分配 + check_forbidden 每行
ref/闭包分配。

## 134b starts_word/emit 门（远端 d74a1088，DM 69986）

starts_word 去 ref（原每调用分配一个 ref，
emit_lines 每行调 3 次 [REP/[IF/EXPAND）；
emit_lines 加首字符门（t 已 trim 无前导
ws，[REP/[IF 需 '['、EXPAND 需 'E'，与
starts_word 判定逐字等价）。探针 33 例
（REP/IF/EXPAND 正常/缩进/未终止/坏计数/
近似词/孤 END + forbidden brace/kw/
chain/引号/注释/转义/$/@const）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21 si_check
+0.6%/反序 -0.3%、963_check -0.0%、
si_build -0.6%（噪声内披露，分配消除为
结构性收益）。examples186 哈希不变。

## 134c forbidden 状态复用（远端 f3223289，DM 69988）

check_forbidden 状态改共享可复用记录
（原每行 ~12 个 ref + bad 闭包分配，963
扫描 49,794 行）；函数无回调不可重入、
陷阱抛异常、每字段入口重置，逐字等价；
bad 提升顶层 fb_bad。探针 33 例逐字同。
累计交错 A/B 中位21 vs 基线：963_check
-0.9%/反序基线慢 0.4%、si_check -2.7%、
si_build -0.4%、963_build -0.2%（方向
一致，噪声披露）。examples186 哈希不变。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。普查
复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

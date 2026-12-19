# RESULT-WASM-UNIT133 — 自选热点（call 嵌套跟踪 + collect_macros 定位融合）

Muse DM 69911 派 unit133 自选热点。
基线远端 86d55fe4（unit132 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 133a 定价（远端 ec5053a3，DM 69945）

新增 tools/wasm_pricing133.py。plain 墙中位21：
963_check 46.8 / si_check 48.0 / si_build
93.5 / 963_build 49.1ms。profile 中位15：
si classify 25.4（body 16.4：assign_call
12.4、assign_op 2.3、find_assign 2.2、
direct 1.6）；963 collect_file 20.6
（collect_macros 7.9、read_split 6.4、
check_forbidden 6.3、import_scan 2.4）；
si_build code 30.8（whole 12.6、analyses
7.6、peephole 4.3）、verify 13.6（process
5.8 referee 核不动）。自选 parse_call_rhs
嵌套跟踪 + collect_macros 定位融合。

## 133b call 嵌套跟踪（远端 929e93f6，DM 69949）

parse_call_rhs 括号匹配（无引号 memchr jump
路径）跟踪 nested：args span 含 '(' 恰为
depth 超过 1；parse_call_args_span 新增
no_paren 参数跳过 present('(') 全 span 重扫
（引号路径 nested=true 保守走原扫描）。
探针 18 例（嵌套/引号内括号逗号/转义/
间接+签名/caps/不平衡/无括号/坏 callee/
尾括号/杂散右括号/空参/op 行）基线/新
check+build-wasm rc 与输出逐字同、wasm
逐字节同。交错 A/B 中位21 si_check
+0.4%/反序 -0.1%、si_build +0.8%（噪声
内披露，扫描消除为结构性收益）。
examples186 哈希不变。

## 133c collect_macros 定位融合（远端 388504aa，DM 69953）

首个 [MACRO] opener 只定位一次（原
List.exists 预扫后 walk 对前缀重查
bracket_kind）；无 opener 仍返回原列表
identity，前缀 cons 一次入 walk 累加器
不重查。扫描/陷阱/注册序不变。探针宏
12 例（无宏/首行/中段/缩进/同重/异重/
嵌套/未终止/无名/异括号/孤 END/双宏）
+ 133b 18 例逐字同。累计交错 A/B 中位21
963_check -1.5%/反序 +0.1%、si_check
+0.4%（噪声披露）。examples186 哈希不变。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。普查
复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

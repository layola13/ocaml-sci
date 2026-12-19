# RESULT-WASM-UNIT116 — classify 热点

Muse DM 68550 派 unit116（ack 68555）。基线远端
b890d7a0（unit115 收官，examples186 705,535B
聚合 sha256 d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短、memory64 仍等裁决，未动。ococ 未动。

## 116a 定价（远端 6e0d5913，DM 68566）

新增 tools/wasm_pricing116.py（SA_PROFILE 中位15
+ plain 墙中位21 + --hash/--ab）。si_check plain
墙 52.3ms；profile 口径 classify 31.4ms/15,892
行：body 12.7（assign_call 8.3、assign_op 3.1、
direct 1.3、assign_other 0.0）、find_assign 4.3、
fold 1.0，余约 13ms 在 classify_line_go 前缀链
与 profile 每行 4 次 gettimeofday 计时膨胀
（profile 墙 66.9 vs plain 52.3）。963 classify
仅 3.5ms/8,007 行，非热点。examples186 基线
705,535B 哈希 d9d811a37bc04a0f 复核一致。

## 116b 首字分派（远端 02b3775c，DM 68575）

classify_line_go 按首字（#/@/$/其他）计算分支
布尔，前导空白（防御）走原谓词链；label 谓词
对 #/@/$ 恒假（is_ident 拒首字）已证，分支
选择逐字等价。交错 A/B 中位21：si_check
52.9→52.2ms（-1.3%）、963_check 50.0→49.4
（-1.1%）。收益小，如实披露：116a 余量约
13ms 主要是 profile 计时膨胀，前缀链本身
约 0.7ms。分支探针（#loc/@const/#def/@extern/
label/赋值/direct/$ native）dump-ir 逐字同，
7 例报错文案+rc 同。examples186 哈希不变。

## 116c assign/call 微门控（远端 6bbc29c0，DM 68579）

alloc 谓词重排（纯谓词 && 交换，starts_word
只对 alloc 行跑）；parse_call_args 去冗余 trim
（push 已预 trim，同 ws 集）+ &mut 首字门控；
parse_value &name/*name 名称绑定一次（原条件
与分支各算一次 substring+trim）。累计交错 A/B
中位21（116b+c vs 基线）si_check 三轮
-0.7/-0.5/-0.2ms 量级，噪声 ±0.5ms，收益小
披露。examples186 哈希不变。

## 116d find_assignment 顶层化（远端 af105531，DM 68580）

bounds/span_ident/validate/clean/scan 辅助提
顶层显式传 t/n，去每行闭包+ref 分配；校验
逻辑与 unit112 逐字等价，慢路径状态机
（quote/escape/depth）等价。交错 A/B 中位21
si_check：vs 116c 51.3→50.4ms（-1.9%），
vs 基线 53.0→51.2（-3.4%，含 116b/c）。
赋值形态探针（pair lhs/引号内 =/括号）
dump-ir+rc 与基线同。examples186 哈希不变。

## 116e parse_call_args 状态传递（远端 4213034f，DM 68583）

扫描改顶层 ca_scan 状态传递尾递归（原 ref
循环 + push 闭包）；分割语义与 unit113 同
（depth-0 逗号、quote/escape、预 trim 同
ws 集）。交错 A/B 中位21 si_check vs 116d
50.1→49.9ms（-0.3%，小）。call 参数探针
（引号逗号/转义/空格/hex）dump-ir 逐字同。
examples186 哈希不变。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm 76/76。
缺口 missing 0（1347/1347）。普查复跑
1942/1942。契约项 export/import 名缩短与
memory64 仍等裁决，未动。

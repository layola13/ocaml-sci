# RESULT-WASM-UNIT101 — wasm 编译速度定价到优化

Muse DM 67155 派 unit101（ack 67180 起逐节报号；
DM 67211 裁决 101c 入账、101d 后接二进制瘦身
定价试形）。基线远端 4427f359（unit100 收官），
宿主缺口 0（1347/1347），普查 1942/1942，
test_wasm 76/76。契约项 export/import 名缩短与
memory64 仍等裁决，未动。全程 examples 180
发射哈希 0 变化。

## 101a 定价（远端 299e476f，DM 67180）

新增 tools/wasm_compile_pricing.py（大例交错 A/B
+ GC 变体）。423 输入聚合（wasm_load_pricing）：
startup 14.5ms/进程共 6190ms，占 check 墙钟
~82%（help 16.9ms、hello check 17.0，地板即
进程启动）；in-process load 聚合 556ms =
classify 244 + collect 154（read_io 49 /
read_split 30 / import_scan 10）+ forbidden 76
+ macros 34，verify 106；emit 聚合 571ms 集中
string_index 86.7。string_index 单例
classify_body 27.7 / classify 40.6。
GC 交错 A/B：s=768k~1M string_index check
77.7→74.9/73.7、963 104.6→98.8/97.8、
si_build 172.8→156.0，hello 持平；s=4M 反伤
string_index 103.0。release profile 复测仅
-3%、启动不变，不追。

## 101b GC minor heap（远端 3c769aad，DM 67186）

bin/main.ml 启动设 Gc.minor_heap_size = 1M
words（OCAMLRUNPARAM 存在时不覆盖）。交错
A/B reps21：default 行与 env s=768k/1M 行同档
（string_index check 77.1、963 96.7、
si_build 155.9；对 101a default
77.7/104.6/172.8，963 -8%、build -10%，
hello/help 持平）。

## 101c classify 快路径（远端 d5ecfe92，DM 67206）

先加 classify_body 分项计时（SA_PROFILE 新增
assign_call/op/other/direct）：string_index
body 15.0ms 中 assign_call 11.0（6198 行）、
op 2.8、direct 1.2。优化：parse_call_args
无引号/反斜杠单遍深度 0 逗号切分（免
split_top_level+trim 双拷贝）、op 分支无
引号/tab/CR/双空格时索引找 as/to 尾（免
split_ws+concat）、parse_value_atom
is_int_pattern+parse_int_token 单扫描融合
（0x_1 陷阱探针新旧同报 bad integer）。
交错 A/B 对 101b：si_check 77.6→75.9、
si_build 158.2→155.9、str_utf8 43.2→42.5、
963 持平。

启动地板复核：ocaml hello 1.1ms vs sa help
16.7ms，二进制 24MB / 文本 10.6MB / 数据
8.7MB 模块初始化绑定，非 GC 参数可压
（s=16k~1M 全 ~16ms）；瘦身二进制接续
DM 67211 试形。

## 101d collect 恒等快路径（远端 e217206d，DM 67209）

963 分项：collect_file 34 / check_forbidden 26
/ collect_macros 12（963 含宏）/ emit 7 /
verify 1.5。collect_macros/collect_defs 无
'[' / '#' 首行时恒等快路径（免 Array.of_list
+ cons + rev 双拷贝）。交错 A/B reps25 对
101c：si_check 75.5→73.7（-2.4%），963 与
si_build 持平噪声内。

## 收官验证

普查复跑 1942/1942 全 pass，test_wasm 76/76，
缺口审计 missing 0（1347/1347），examples 180
发射哈希与 unit100 基线全同。契约项
export/import 名缩短与 memory64 未动，等裁决；
二进制瘦身定价试形接续 DM 67211。

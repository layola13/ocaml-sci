# RESULT-WASM-UNIT126 — 自选热点（前缀 span-trim/collect 列表行走）

Muse DM 69396 派 unit126 自选热点（ack 69405）。
基线远端 ea93b42c（unit125 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 126a 定价（远端 aa43857d，DM 69418）

新增 tools/wasm_pricing126.py。plain 墙中位21：
963_check 49.9 / si_check 49.4 / si_build
96.9 / 963_build 52.2ms。profile 中位15：
si classify 27.5（body 19.0、assign_call
14.4 最大单项、assign_op 2.8）；963
collect_file 23.1（collect_macros 8.5、
read_split 6.6、check_forbidden 6.0、
import_scan 3.4）；si_build code 33.9
（whole 10.4、analyses 8.9、peephole 4.4）、
verify 14.6（process 8.9 referee 核不动）。
963 宏面：macros=4725 body=32608 行。自选
assign_call 前缀拷贝 + collect_macros 数组化。

## 126b 前缀 span-trim（远端 b364d757，DM 69433）

build_one/parse_value 前缀操作数（&mut/&/^/*）
sub+trim 双拷贝改 trim_span_sub 单拷贝（同
Util.trim ws 集）；parse_call_rhs 加
known_indirect，classify 两调用点 first_word
已分发，免 starts_with/starts_word 重扫
（边界在分发处已成立）。探针 8 例（前缀
空白/&mut/indirect/bare call/无参表/callx/
空前缀）基线/新逐字同。交错 A/B 中位21：
si_check +0.1%（反序基线慢 2.5%）、
963_check +2.4%、si_build +0.6%，墙噪声
平坦披露，分配确减。

## 126c collect 列表行走（远端 102851c4，DM 69436）

collect_macros 数组原地压实改列表行走
（免 Array.of_list 全行；扫描/trap/注册
顺序不变，body 扫描同序）。探针 8 例
（normal/nested/unterminated/dup 同异/无名/
缩进尾空白/无宏）基线/新逐字同。交错 A/B
中位21 963_check vs 126b -0.4%（反序
+1.0% 方向混杂）、累计 vs 基线 -0.7%，
噪声级披露。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

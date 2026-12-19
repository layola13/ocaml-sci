# RESULT-WASM-UNIT127 — 自选热点（import span/rest 单拷贝/assign_op 提前分发）

Muse DM 69449 派 unit127 自选热点。
基线远端 4049b757（unit126 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 127a 定价（远端 743c897d，DM 69510）

新增 tools/wasm_pricing127.py。plain 墙中位21：
963_check 47.5 / si_check 47.6 / si_build
96.4 / 963_build 49.1ms。profile 中位15：
si classify 22.5（body 14.1、assign_call
7.2、assign_op 5.7）；963 collect_file 22.4
（collect_macros 9.0、read_split 6.3、
check_forbidden 6.0、import_scan 3.4）；
si_build code 33.2（whole 11.0、analyses
11.3、peephole 4.4）、verify 14.0（process
5.6 referee 核不动）。自选 import_scan
span 检查 + classify rest_of/前缀单拷贝 +
assign_op 提前分发。

## 127b import span + rest 单拷贝（远端 77ed6cfd，DM 69515）

is_import_line 改 span 检查 "@import"
（@const/@extern/@export 等 @ 行免
trimmed_text 物化；注释切在词内两形同
不匹配）。classify_assignment/direct 的
rest_of 与 &mut/&/*/^/?/! 前缀改
trim_span_sub 单拷贝（was sub+trim）。
探针 4 例（合法 import+alloc/load/call/
借用、@importx、缩进 import 尾注释、
注释掉 import+坏借用）基线/新 rc 与
输出逐字同、main wasm 逐字节同。交错
A/B 中位21：963_check -1.0%（反序基线
快 1.5% 噪声）、si_check -0.3%、
si_build +1.5% 噪声披露。

## 127c assign_op 提前分发（远端 80659ad3，DM 69524）

op 名与 call/alloc/load/atomic_*/
cmpxchg/ptr_add/assume_*/rdtsc/va_arg 及
&/*/^/? 前缀形状不交叠，op 分支内联
提前到长 else-if 链之前（无闭包，免约
20 次字符串比较/op 行；多目标 op 仍在
dst 处 trap）。探针 7 例（add/sub/neg/
eq/ctsel/alloc/load/ptr_add/rdtsc/
assume_safe/无参 add、多目标 add、
shuffle_v128 二参、main/bad1-3）基线/新
逐字同。profile assign_op 5.7→2.7ms；
墙 A/B 中位21 si_check vs127b +1.9%/
反序 -1.1%、累计 vs 基线 +3.0%（机器
漂移噪声披露，阶段证据为准）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

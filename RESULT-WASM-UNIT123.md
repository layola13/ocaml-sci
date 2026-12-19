# RESULT-WASM-UNIT123 — 自选热点（call rhs memchr/collect_macros 恒等）

Muse DM 69215 派 unit123 自选热点（ack 69226）。
基线远端 048ddf25（unit122 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 123a 定价（远端 59a2334a，DM 69236）

新增 tools/wasm_pricing123.py。plain 墙中位21：
963_check 53.4 / si_check 56.1 / si_build
104.7 / 963_build 55.8ms。profile 中位15：
si classify 31.4（body 22.4、assign_call
18.3 最大单项）；963 collect_file 23.8
（collect_macros 9.8、read_split 7.3、
check_forbidden 6.0）；si_build code 35.4、
verify 17.0（process referee 核不动）。
自选 assign_call 路径 + collect_macros。

## 123b call rhs（远端 60318802，DM 69238）

parse_call_rhs 无引号时括号匹配改 memchr
跳转（原逐字状态扫描）；esc 吞首字怪癖保留
（`call (1)` 仍报 requires an argument
list），')' 在 open 前忽略同原扫描。探针
6 例（空 call/括号首字/嵌套/引号内括号/
不平衡/call_indirect）基线/新逐字同。
交错 A/B 中位21 si_check 两序方向翻转
（+1.0%/-1.3%）噪声级，963_check -1.7%。

## 123c collect_macros/call 分发（远端 c54d1386，DM 69240）

collect_macros 无实际 [MACRO] opener 时
恒等返回（原 bracket-led 预扫后仍 cons+rev
全文件）；classify_assignment call 分支
前置分发（first_word 互斥，语义不变）。
A/B 中位21 vs 123b：si_check -1.5%、
963_check +0.7%（反序新仍快 0.5%，方向
混杂）；累计 vs 基线 si +1.0%、963 +0.5%。
墙平坦噪声披露，分配确减。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

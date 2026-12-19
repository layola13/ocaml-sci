# RESULT-WASM-UNIT132 — 自选热点（classify 闭包消除）

Muse DM 69820 派 unit132 自选热点（ack 69823）。
基线远端 754ec20d（unit131 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 132a 定价（远端 7b6da221，DM 69858）

新增 tools/wasm_pricing132.py。plain 墙中位21：
963_check 48.4 / si_check 48.7 / si_build
94.1 / 963_build 49.7ms。profile 中位15：
si classify 25.8（body 17.1：assign_call
7.7、direct 7.0、assign_op 2.3、
find_assign 2.2）；si_build code 34.3
（whole 14.3、analyses 8.2、peephole
4.3、rewrite_copies 4.4）、verify 13.7
（process 5.8 referee 核不动）；963
collect_file 21.5（collect_macros 8.0、
read_split 7.1、check_forbidden 6.4、
import_scan 2.5）。自选 classify
assignment/direct 每行闭包分配消除 +
collect_macros walk 拷贝削减试形。

## 132b classify_assignment 闭包消除（远端 a42b39c7，DM 69867）

fw_eq/fw_starts 改顶层 fw_eq_span/
fw_starts_span（span 参数显式传）；
first_word 缓存闭包+ref 消除（op 分发/
陷阱消息处才 String.sub 物化）；rest_of
内联 trim_span_sub（长度用 fw_len/字面量，
load/take 同为 4）；one_dst 内联。探针
22 例（op/call/indirect/alloc 三形/
load/take/atomic_load/atomic_rmw(_add)/
cmpxchg 单双 dst/ptr_add/assume_safe·
borrow/rdtsc/va_arg/多 dst op/缺操作数/
未知 op/近似词 callx·allocx）基线/新
check+build-wasm rc 与输出逐字同、ok
wasm 逐字节同。交错 A/B 中位21
si_check 新快 4.0%、反序基线慢 2.4%
方向一致。examples186 哈希不变。

## 132c classify_direct 闭包消除（远端 15d105a3，DM 69873）

同形：fw_eq 改 fw_eq_span t fw_start
fw_len，first_word 缓存/rest_of 内联
（panic/panic_msg rest 长度 5/9）。
探针 direct 20 例（store/atomic_store/
jmp/br/br_null/call/indirect/return/
ret/panic/panic_msg/fence·lfence·verw/
transfer/memcpy·memmove·memset·wipe/
va_start·va_end/!/^/?/近似词/坏形/
return ^x）+ assign 22 例逐字同。
累计 vs 基线交错 A/B 中位21 si_check
新快 1.0%、反序基线慢 2.7% 方向一致
（噪声披露）。examples186 哈希不变。

## 132d 试形撤回（未推）

collect_macros walk cons+rev 已是不可变
列表 2 cells/行下限（前缀共享需截断
拷贝抵消收益），未改。site_count
insts 列表改数组区间计数、仅有
Release 时建列表：si_build A/B
+0.2%/反序 +0.5% 平坦（site 函数
均有 Release），撤回披露。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

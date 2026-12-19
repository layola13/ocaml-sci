# RESULT-WASM-UNIT121 — 自选热点（classify/forbidden 分配与类表）

Muse DM 69059 派 unit121 自选热点（ack 69068）。
基线远端 1accd8bd（unit120 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。

注：定价时本机绝对值仍约 1.85 倍放大；121c
时速度恢复（si_check plain 约 55ms）。
dune/ocaml 中途消失，apt 缓存恢复
3.14.0/4.14.1（含 libstdlib）。

## 121a 定价（远端 1452b112，DM 69099）

新增 tools/wasm_pricing121.py。plain 墙中位21：
963_check 92.8 / si_check 102.8 / si_build
197.2 / 963_build 98.3ms。profile 中位15：
si classify 50.1（body 36.2、assign_call
22.5、direct 7.5）；963 collect_file 40.8
（collect_macros 16.7、check_forbidden
14.0、read_split 13.9）；si_build code 72.0
（whole 26.0、analyses 24.2）、verify 29.5
（process 17.2 referee 核）。自选 classify
assign_call/body 分配与扫描结构。

## 121b classify/forbidden（远端 358ecb76，DM 69146）

parse_call_args 单次 rev 构建（原 Util.map
= rev_map + rev 双链表）；classify_assignment
无逗号 lhs 跳过单元素表（lhs_single，
cmpxchg/op arity 路径不变）；check_forbidden
类表 Bytes + 每字节 Char.code 改 int 数组，
加 fb_ident 布尔表供 ident 内循环。

交错 A/B 中位21 vs 基线：963_check
91.4→88.1ms（-3.6%）、si_check
112.7→110.3ms（-2.2%）。前两项单独 A/B
平坦噪声，收益主要来自类表，如实披露。

## 121c op 参数（远端 e49f8bfe，DM 69157）

op 分支参数分割 split_top_level + map trim
改 ca_scan 预 trim（同 quote/escape/depth
状态、同 ws 集，parts 逐字等）；arity 直接
匹配参数表（原 List.length/List.nth 逐
操作数）；在场操作数仍按序求值后才 arity
trap，trap 顺序/文本不变。

A/B 中位21 vs 121b：si_check -0.5%/反序
+2.3% 方向翻转、963_check +2.1%，噪声级
披露（分配确减、墙不可测）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。

# RESULT-WASM-UNIT166 — 自选热点（parse_header/parse_param span 化 + classify_direct br/ca_scan 面）

Muse DM 72258 派 unit166 自选热点
定价（ack 72260）。基线远端 ec452e5e
（unit165 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 166a 定价（远端 f6b1ceb9，DM 72264）

新增 tools/wasm_pricing166.py。
plain 墙中位21：963_check 41.3 /
si_check 42.8 / si_build 84.0 /
963_build 43.3ms。profile 中位15：
963 collect_macros 12.3、
collect_file 11.2、check_forbidden
6.9；si classify 17.0（assign_call
5.0、process 9.5 referee）；si_build
whole 9.8、analyses 9.2、peephole
4.7、returns_owning 4.2、verify
15.6。自选 parse_header/parse_param
span 化 + classify_direct
split_top_level+trim / br span 面。

## 166b header/param span 化（远端 c0fdd732，DM 72267）

soq_index 索引扫描（Util.
split_once_outside_quotes 同状态机，
原两 substring 拷贝）；ph_open_scan
单趟（无引号外 '(' 则 trap、否则
首个 '(' 含引号内，与原
split_once+find 逐字同）；头部各段
trim_span_sub（原 sub+trim 拷贝对）；
参数 ca_scan（parts =
split_top_level ',' + trim 逐字同，
unit121）+ 顶层 ph_params 走（原
iteri 闭包+双 ref+逐 '...'
List.length）；parse_param 名/类型
span trim、冗余 re-trim 去除（frag
已修剪）；@test 首 token span
（split_ws ws 集 space/tab/CR）；
header_kind '@' 首字节门；tail
"->" 字节检；parse_cap_prefix 结果
已修剪，冗余 trim 去除。A/B
si_check -4.2%/反序基线慢 2.0%
方向一致，963_check/si_build/
963_build 漂移不一致披露。

## 166c classify_direct span/ca_scan（远端 d697ecc7，DM 72269）

br/br_null span 化（soq_index '-'
+ tss_lo 箭头 + ca_scan 标签，原
split_once 拷贝+trim 拷贝+
split_top_level/map-trim 逐 br 行；
旧 labels 外层 trim 不改变 parts）；
panic/transfer/memcpy/memset/wipe/
va parts 改 ca_scan；return '^'、
panic/va 括号字节检；fence 冗余
trim 去除；#version/#npm_bind/
@target- 首字节门。累计 A/B vs
基线漂移盖过收益如实披露
（si_build 反序基线慢 1.7%，余平/
方向不一致），结构性消除。

## 验证

探针 208 例（unit165 的 166 例 +
166 形 42：header cap/nominal/
variadic 三形/空参/无冒号/坏名/
坏类型/无括号/不平衡/无尾冒号/
坏 tail/坏返回/fallible/ptr 返回/
extern/export 无冒号/@test 三形/
空格形、br 五形/br_null 两形/
return ^/panic 两形/panic_msg/
fence 两形/memcpy/memset+wipe/
memcpy 坏/transfer/va/#version/
@target）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u166/。

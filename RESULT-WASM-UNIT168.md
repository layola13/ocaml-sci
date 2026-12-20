# RESULT-WASM-UNIT168 — 自选热点（操作数 trim 门 + 字符串字面快路径 + build_layout 单查/partition/名字门控）

Muse 派 unit168 自选热点定价
（ack 72334）。基线远端 018439c8
（unit167 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1
（~/workspace/toolchain142/ 解包版）。

## 168a 定价（远端 65723bc6，DM 72352）

新增 tools/wasm_pricing168.py。
plain 墙中位21：963_check 42.3 /
si_check 46.9 / si_build 83.3 /
963_build 42.6ms。profile 中位15：
963 collect_file 11.6、
collect_macros 11.6、check_forbidden
6.5；si classify 22.8（assign_call
10.5 profile 膨胀、process 9.5
referee）；si_build whole 10.1、
analyses 9.0、peephole 4.8、
returns_owning 4.2、verify 14.7。
自选 flattener 操作数路径 +
emit_wasm build_layout 面。

## 168b 操作数 trim 门 + 字符串快路径（远端 a8c1dd06，DM 72363）

trim_gate 端字节门（ws_tab 与
Util.trim 的 ws 集逐字同；非 ws 端
的操作数——常见形——免 trim_lo/
trim_hi 扫描，空/全 ws 走 Util.trim
原路，结果逐字同）替换
parse_value / parse_value_atom /
parse_base_offset / is_int_pattern
的 Util.trim。decode_string_literal
无转义快路径：末内字节前无反斜杠
时 dsl_scan 逐字复制内 span（n-2 处
反斜杠为字面），跳 Buffer 与逐字节
扫描，内 span substring 直返。

A/B 交错中位21：963_check -0.3%/
反序基线快 0.5%、si_check -1.4%/
反序基线快 4.4%、si_build -0.8%/
反序基线慢 1.0%、963_build -2.9%/
反序基线慢 2.9%——漂移盖过收益
如实披露，结构性消除。

## 168c build_layout 面（远端 87bfa5ea，DM 72372）

sig_of 单查（was mem + add）；
extern/defined 单趟 List.partition
（was 两趟 filter，两半序逐字同）；
is_intrinsic_sig 名字先门控（门控集
= 形状 match 名逐字同，非 intrinsic
extern 免 params map）；register_type
计数器（was List.length 每新类型）；
sig_type 改 param_wty 顶层化（was
map 闭包每 sig）。

累计 A/B vs 基线中位21：si_build
-2.1%/反序基线慢 0.3%、963_build
-1.3%/反序基线慢 1.6% 方向一致；
963_check +0.1%/反序 -0.1%、
si_check 平/反序基线快 0.8%
漂移披露。

## 验证

探针 252 例（unit167 的 232 +
操作数 ws 端/cast/float/&*/hex/
坏 int/空操作数/字符串纯/转义/
尾反斜杠/空串/load-take offset
15 + intrinsic 精确/错形/fallible/
普通 extern/重复 sig 5）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u168/。

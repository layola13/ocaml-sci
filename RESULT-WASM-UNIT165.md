# RESULT-WASM-UNIT165 — 自选热点（flattener 逐行门控 + load/take 清洁 span 面）

Muse DM 72212 派 unit165 自选热点
定价（ack 72213）。基线远端 e5d73fb5
（unit164 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 165a 定价（远端 cbfcf56a，DM 72230）

新增 tools/wasm_pricing165.py。
plain 墙中位21：963_check 42.6 /
si_check 44.4 / si_build 83.0 /
963_build 43.6ms。profile 中位15：
963 collect_file 11.8、
collect_macros 11.7、
check_forbidden 6.9；si classify
17.3（assign_call 5.3、process 9.2
referee）；si_build whole 9.9、
analyses 9.2、peephole 4.8、
returns_owning 4.1、verify 15.1。
自选 flattener 剩余逐行门控面 +
load/take split_ws 面。

## 165b 逐行门控（远端 77b9cc93，DM 72234）

tm_tab/def_tab 首字节门表
（materialize target_marker_of 原
is_ws_c match、collect_defs 原
first_non_ws 缩进扫描逐行，集逐字
同）；is_label_line 尾字节门（尾
字节非 ':' 非 ws 即修剪端本身，
tt_lo/tt_hi 扫描免）；classify_direct
!/^/?/panic(/panic_msg( 前缀改
字节检（原跨模块 Util.starts_with
逐 direct 行）；emit_lines 未匹配
括号四串比较加 '[' 门。A/B 漂移
盖过收益如实披露（si_check 新快、
963_check/si_build 基线快约 1%、
963_build 方向不一致），结构性
消除。

## 165c load/take + rhs 前缀（远端 fc13f81d，DM 72242）

load/take 清洁 span as/to 分割
（原 split_ws + concat 逐 load 行；
清洁条件与索引逻辑同 op 路径
unit101，split_ws+concat 在清洁
rest 上恒等，尾 as/to 为最后两
空格分隔 tok）；rhs &mut/&/*/^/?
前缀改字节检（原 Util.starts_with
逐 assignment 行，rhs 已修剪可空
加长度守卫）。累计 A/B vs 基线：
963_check -1.9%、si_check -2.4%、
963_build -0.6%（反序基线慢，
方向一致），si_build 平。

## 验证

探针 165 例（unit164 的 119 例 +
165b 门控形 29：target 标记
裸/注释/异 variant/缩进/FF/孤
斜杠/未终止、#def 缩进/FF/注释/
无 def、label 尾 ws/tab/冒号中/
数字尾/裸冒号、direct !/^/?/
panic 括号/词/panic_msg/panicx、
未匹配 ELSE/END_IF/END_REP +
165c 形 17：load plain/as/to/
offset+as/tab/双空格/as-only/空/
take/bad-ty、rhs &/&mut/&mutx/
*/^/?/空）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u165/。

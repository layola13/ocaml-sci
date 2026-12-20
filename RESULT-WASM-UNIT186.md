# RESULT-WASM-UNIT186 — 自选热点（collect walk/read-scan + 宏展开闭包顶层化）

Muse 派 unit186 自选热点定价
（DM 73303，ack 73305；用户令
72911 禁止偷工减料）。基线远端
421bd04e（unit185 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 186a 定价（远端 25eef9b1，DM 73310）

新增 tools/wasm_pricing186.py。
plain 墙中位21：963_check 41.7 /
si_check 44.6 / si_build 82.3 /
963_build 43.1ms。profile 中位15：
963 collect_file 12.0、
collect_macros 10.9、
check_forbidden 6.5；si classify
16.8（assign_call 5.3）；si_build
whole 9.2、analyses 9.7、
returns_owning 4.8、peephole 4.4、
verify 14.3。自选 collect_file
walk_line + read split scan 闭包面
+ emit_lines 宏展开闭包面。

## 186b collect（远端 8064a90c，DM 73316）

cf_walk_line/rf_scan/
read_collect_lines 顶层化（去每
文件 walk_line 闭包逐行间接调用
+ read_file_lines_into scan 闭包，
import 递归点/行序/profile 计时
逐字同；read_file_lines_into 唯一
调用方即 collect，故特化合并）。
A/B 中位21 漂移披露：963_check
-1.2%/反序基线慢 1.2% 方向一致，
si_check +3.2%/反序基线快 0.5%
方向不一致，si_build -4.6%、
963_build -1.1%，结构性消除。

## 186c 宏展开（远端 d28b09b4，DM 73318）

me_bind/me_sorted_cmp/
me_subst_walk/me_exclude_walk/
me_pct_walk+me_pct_filter/
me_pct_subst_walk/me_lines_walk
顶层化（去每 EXPAND bind/sort-cmp/
subst/exclude/pct/new-lines 闭包，
绑定/替换/exclude 序逐字同，
pct concat_map 序经 cons+rev
等价核对）。累计 A/B 中位21
漂移披露：963_check -4.6%/反序
基线快 0.6% 方向不一致幅度勿
全信，963_build -2.8%，si_check
+1.4%/反序基线慢 1.0%，si_build
0.0%，结构性消除。

## 验证

探针 590 例（unit185 的 573 +
collect import/CRLF/空行形与
EXPAND 绑定/pct-lhs/嵌套/hygiene
形 17）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同
（0 diffs）；examples186 705,535B
聚合 sha256 d9d811a37bc04a0f
全程不变；test_wasm 76/76；
缺口 missing 0（1347/1347）；
普查复跑 1942/1942（rc=0）。
契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u186/。

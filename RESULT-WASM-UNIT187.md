# RESULT-WASM-UNIT187 — 自选热点（import 解析 + materialize/def-expr 闭包顶层化）

Muse 派 unit187 自选热点定价
（DM 73336，ack 73337；用户令
72911 禁止偷工减料）。基线远端
55f390e9（unit186 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 187a 定价（远端 90c12d2d，DM 73341）

新增 tools/wasm_pricing187.py。
plain 墙中位21：963_check 41.7 /
si_check 45.0 / si_build 83.9 /
963_build 42.8ms。profile 中位15：
963 collect_file 11.4、
collect_macros 11.2、
check_forbidden 6.7、
materialize 1.1；si classify
16.9（assign_call 5.1）；si_build
verify 14.7、analyses 9.7、
returns_owning 4.8、peephole 4.6。
自选 resolve_import +
parse_import_path 闭包面
+ materialize_target_native
walk/close + eval_def_expr
解析闭包面。

## 187b import 解析（远端 901b7bba，DM 73344）

ri_has_known_ext/ri_probe_ext/
ri_find_stripping/ri_first_bases/
ri_first_sibling/
ri_first_sibling_names/ri_first_std
+ pip_scan 顶层化（去每 import
has_known_ext/probe_ext/
find_with_stripping/first_hit
与三段 attempt 闭包、quoted-path
go 闭包，尝试序/raise 逐字同）。

## 187c materialize/def-expr（远端 27c2ec85，DM 73346）

mt_walk/mt_close 顶层化（去每
materialize_target_native 调用
close/walk 闭包，每文件全行走查，
段共享/depth/variant 状态转移/
trap 点逐字同）+ eval_def_expr
解析闭包顶层化（de_* 状态记录，
优先级/深度上限 32/pos 推进/
raise 逐字同）。累计 A/B 交错
中位21 漂移披露：963_check
+3.3%/反序基线快 0.8%、si_build
+3.0%/反序基线快 1.5% 方向
不一致，si_check -0.1%、
963_build -0.8%，结构性消除。

## 验证

探针 617 例（unit186 的 590 +
import 解析/materialize/def-expr
形 27）基线/新 check+build-wasm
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
~/workspace/u187/。

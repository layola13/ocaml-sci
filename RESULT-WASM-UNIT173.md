# RESULT-WASM-UNIT173 — 自选热点（collect import 检查融合 + site_count/indirect 走查顶层化）

Muse 派 unit173 自选热点定价
（DM 72642，ack 72643）。基线远端
f0c3e51c（unit172 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 173a 定价（远端 f939b60f，DM 72654）

新增 tools/wasm_pricing173.py。
plain 墙中位21：963_check 60.6
（漂移偏高）/ si_check 43.2 /
si_build 83.6 / 963_build 43.2ms。
profile 中位15：963 collect_file
11.1、collect_macros 10.7、
check_forbidden 6.8；si classify
24.0（assign_call 11.7、process
9.9 referee）；si_build whole 10.6、
analyses 7.7、returns_owning 6.5、
peephole 4.4、owning_scan 3.4、
site_count 2.9、verify 15.3。
自选 collect @行 import 检查融合 +
emit site_count/indirect_types
走查闭包顶层化。

## 173b collect import 检查融合（远端 40b4e9c0，DM 72662）

collect walk 门已验首非 ws '@' 后
又调 is_import_line 重跑 tt_lo +
'@' + 6 字 span 检查；改 line_fnw
缓存（unit171）原地 span 检，
ws 集（ws_tab）逐字同，prof
import_scan 计时保留。

A/B 交错中位21 漂移盖过收益如实
披露（963_check +0.9%/反序基线
快 1.7%、si_check +2.7%/反序
+0.3%、si_build -0.6%、
963_build +0.4%），结构性消除。

## 173c site_count/indirect 走查顶层化（远端 d0d4b276，DM 72680）

sc_cand_walk / sc_seg_walk /
sc_count_fresh / it_register_walk
顶层状态传递（原每可达函数
List.iter/fold_left 闭包 + 段
segs/cur refs；候选 cons 序、段
切分点、fresh 计数、类型注册序
逐字同）。

累计 A/B vs 基线中位21 机器漂移
大如实披露（si_build -3.0%/反序
基线慢 0.9%、963_build -1.4%/
反序基线慢 1.9%、963_check/
si_check 漂移不一致，墙整体
上漂）。

## 验证

探针 332 例（unit172 的 310 +
import 形 12 + site_count/indirect
形 10）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同。
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u173/。

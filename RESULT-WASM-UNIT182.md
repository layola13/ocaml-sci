# RESULT-WASM-UNIT182 — 自选热点（devirt guard-hit zip + emit_range/target_info 顶层化）

Muse 派 unit182 自选热点定价
（DM 73167，ack 73168；用户令
72911 禁止偷工减料）。基线远端
1b1f0071（unit181 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1
（toolchain142 解包版恢复）。

## 182a 定价（远端 0b38a37b，DM 73178）

新增 tools/wasm_pricing182.py。
机器速度恢复，plain 墙中位21：
963_check 42.1 / si_check 44.0 /
si_build 87.1 / 963_build 43.4ms。
profile 中位15：963 collect_file
12.7、collect_macros 10.9、
check_forbidden 7.0；si classify
17.4（assign_call 5.4）；si_build
whole 9.6、analyses 9.3、
returns_owning 4.9、peephole 4.6、
site_count 3.0。自选 devirt
guard-hit 参数 zip 顶层化 +
emit_range/target_info 闭包顶层化。

## 182b devirt guard-hit zip（远端 aa03da03，DM 73184）

dvi_params 顶层 zip 走查替换
devirt_hit_emitter 的 List.iteri
闭包与三处调用点的 args_get 闭包
+ 每参 List.nth；consumer-slot
spill 改传 dst option，spill arg
读 tmp local、未注册 dvi local
drop，逐字同。A/B 噪声内披露
（si_build -0.4%/963_build +0.3%/
si_check -0.5%，反序基线慢
0.1%），结构性消除。

## 182c emit_range/target_info（远端 f56a2d43，DM 73188）

ti_fill/ti_fill_ts、er_fwds、
er_fwd_check、er_max、er_join_scan/
er_join_targets、er_wrap 顶层化，
替换 target_info_of 的 Array.iteri/
List.iter 闭包与 emit_range 的
List.filter/fold_left/iter 闭包、
cur/p refs、本地 wrap 递归；
fwd max 只算一次（原两遍相同
fold）。最小不动点、raise、claim
与 handler push/pop 序逐字同。
累计 A/B vs 基线：si_build
-1.0%/反序基线慢 1.9% 方向一致，
963_build -0.4%，si_check +0.8%/
963_check +1.1% 漂移披露。

## 验证

探针 515 例（unit181 的 501 +
devirt 形 9 + emit_range 形 5）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import
名缩短与 memory64 未动等裁决；
ococ 未动；未登 24。未跟踪
pycache/probe 未提交。基线二进制
与探针在 ~/workspace/u182/。

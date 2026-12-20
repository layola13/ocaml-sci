# RESULT-WASM-UNIT179 — 自选热点（emit 分析/expand 残余闭包顶层化）

Muse 派 unit179 自选热点定价
（DM 73054，ack 73055；用户令
72911 禁止偷工减料）。基线远端
5621cbfc（unit178 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 179a 定价（远端 83b4f2f0，DM 73061）

新增 tools/wasm_pricing179.py。
plain 墙中位21：963_check 76.6 /
si_check 82.0 / si_build 161.5 /
963_build 77.9ms。profile 中位15：
963 collect_file 22.4、collect_macros
20.4、check_forbidden 13.3；si
classify 28.6（assign_call 10.5）；
si_build whole 21.6、analyses 18.9、
owning 10.7、returns_owning 10.3、
peephole 9.0、owning_scan 7.2、
site_count 6.2。自选 emit 分析面
残余闭包 + expand_inline_calls
闭包面。

## 179b 分析面顶层化（远端 1dbf1d33，DM 73074）

collect_texts 走查顶层化
（ct_state/ct_add/ct_add_opt/ct_args/
ct_walk，原 add/add_opt 闭包 +
Array.iter/List.iter 闭包/模块，
first-seen 序逐字同）；intern_add_regs
递归化；leaf_shape_ok/leaf_straightline_ok
扫描顶层化（lso_params/lso_scan/
lsl_scan，原 List.for_all 闭包 + for
循环 ok ref）；inline_candidates
sites 走查顶层化（ic_sites_walk，
原 Array.iter 闭包）。

A/B 交错中位21：si_build -5.5% /
963_build -11.5% / si_check -4.9% /
963_check -1.9%，反序基线慢
0.2%/3.0% 方向一致（机器漂移大，
幅度勿全信）。

## 179c expand 顶层化（远端 a527d023，DM 73076）

expand_inline_calls 闭包顶层化
（ei_state/ei_no_float/ei_binds/
ei_straight/ei_body/ei_expand/ei_walk，
原 expand 闭包 + List.for_all/map2/
concat_map 闭包 + straight go 递归 +
counter/expanded_any refs/函数；
站点序、计数器编号、binds/body 序、
straight 形、profile 计数逐字同）。

累计 A/B vs 基线：si_build -3.6% /
反序基线慢 3.1%，963_build -0.8% /
反序基线慢 1.6%，方向一致。

## 验证

探针 453 例（unit178 的 441 +
text/leaf/expand 形 12：const text/
dup text/no text/leaf void/双参/
branch/float 参/多站点/alloc 不内联/
label 中段/多寄存器/text call）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同。examples186
705,535B 聚合 sha256 d9d811a37bc04a0f
全程不变。test_wasm 76/76；缺口
missing 0（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u179/。

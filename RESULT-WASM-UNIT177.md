# RESULT-WASM-UNIT177 — 自选热点（referee verify + emit 闭包顶层化）

Muse 派 unit177 自选热点定价
（DM 72942，ack 72943；用户令
72911 禁止偷工减料）。基线远端
336637db（unit176 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 177a 定价（远端 34a27b37，DM 72953）

新增 tools/wasm_pricing177.py。
机器约 2× 慢，plain 墙中位21：
963_check 75.3 / si_check 81.2 /
si_build 166.3 / 963_build 77.4ms，
相对值可读。profile 中位15：
963 collect_file 21.0、collect_macros
20.4、check_forbidden 13.2；si
classify 28.0（assign_call 10.1）；
si_build whole 23.5、verify 33.0
（process 18.9）、analyses 16.3、
returns_owning 13.6、peephole 8.5、
owning_scan 8.2。自选 referee verify
面 + emit_function/analyses 残余
闭包面。

## 177b referee verify 闭包顶层化（远端 58ff6115，DM 72976）

do_call + precheck_calls 参/形 zip
走查（call_args_walk/call_arg_check/
precheck_args，原 List.iteri 闭包 +
每参 List.length params + List.nth
params；interior_walk 顶层化）；
collect_reg_names 顶层状态走查
（crn_*，add 序逐字同，seen 单查）；
verify_func 前置面顶层化
（set_released/released_args/
region_note/in_regions/check_label/
entry_params/pred_note，原 target/
label list 分配与闭包）；
block_of_idx 二分（sorted starts
最大 b 使 starts.(b) <= idx，与原
线性扫同块）。pass/trap 序、idx
消息、超参分支逐字同。

A/B 漂移披露：si_build -1.9% /
反序基线快 2.2% 方向不一致，
963_check +2.8% / 反序基线快 1.1%，
结构性消除。

## 177c emit 残余闭包顶层化（远端 554f792e，DM 72979）

owning 双 fixpoint pass 顶层化
（ow_fix_pass，原 Array.iter 闭包 +
added ref/趟）；devirt extra-reg
走查（dv_*，Hashtbl.iter 序不变，
callee 切片复用 ro_insts_slice）；
has_inline_release 顶层化
（release_inline_any）；locals runs
直排 + runs_emit；segment targets
填充（targets_fill）；unit_of_seg
填充（unit_segs_fill）；cud/ie
params 顶层化。序逐字同。

累计 A/B vs 基线：si_build -0.9% /
反序基线慢 1.8% 方向一致，963
漂移披露。

## 验证

探针 421 例（unit176 的 391 +
referee 形 24：参个数/前缀/未知
callee/sys_/const 参/dup label/
未知 label/fallthrough/多块/loop
alloc/leak/phi join/interior
extern/variadic 等 + emit 形 6：
release inline/多 locals/indirect/
dispatch/loop dispatch）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186 705,535B
聚合 sha256 d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u177/。

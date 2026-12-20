# RESULT-WASM-UNIT175 — 自选热点（op 操作数 span 化 + owning 闭包顶层化）

Muse 派 unit175 自选热点定价
（DM 72779，ack 72783）。基线远端
8ab14448（unit174 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1
（~/workspace/toolchain142/ 解包版恢复）。

## 175a 定价（远端 bd4a5a7a，DM 72806）

新增 tools/wasm_pricing175.py。
机器约 2× 慢，plain 墙中位21：
963_check 76.6 / si_check 88.3 /
si_build 171.3 / 963_build 82.0ms，
相对值可读。profile 中位15：
963 collect_file 21.2、collect_macros
20.2、check_forbidden 13.3；si
classify 38.4（assign_call 10.0、
assign_op 3.2、process 19.9 referee）；
si_build whole 22.7、analyses 16.2、
returns_owning 9.9、site_count 8.7、
peephole 8.5、owning_scan 7.7、
collect 6.7。自选 op 操作数 span 化
+ emit owning/escaped/fresh 闭包面。

## 175b op 操作数 span（远端 8a147dcb，DM 72819）

ca_scan_spans（同 ca_scan 状态机与
ca_part trim 界，空 part 为空 span）
+ value_of_span（parse_value 分支序：
digit/sign 纯 int、纯 ident、&/* ident
直建，其余物化回退 parse_value）。
操作数保持 span，target_ty 仍先于
操作数求值，trap 序保留；多余操作数
仍不求值。

A/B 机器漂移大如实披露：si_check
-2.5% / 反序基线快 2.2% 方向不一致，
963_check -2.2%、si_build -0.2%、
963_build +0.8%，结构性消除。

## 175c owning 闭包顶层化（远端 31a25f40，DM 72826）

mark_params / ow_candidates /
clear_ids / alias_pass 顶层化
（owning_regs_of_raw 与
owning_fresh_of 共用，候选序为
sorted seen-id 序、alias 标记序与
过滤序逐字同）；owning_fresh_of
fresh 段扫描复用 fr_segs_walk
（原内联 Array.iteri + List.iter
闭包同形扫描）。

累计 A/B vs 基线：si_check -2.6%、
si_build -2.5% / 反序基线慢 1.1%
方向一致，963_check -0.2%、
963_build -0.5%。

## 验证

探针 380 例（unit174 的 352 +
opv 形 18 + owning/fresh 形 10）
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
~/workspace/u175/。

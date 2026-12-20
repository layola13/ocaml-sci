# RESULT-WASM-UNIT180 — 自选热点（peephole mid/emit + referee 残余闭包顶层化）

Muse 派 unit180 自选热点定价
（DM 73089，ack 73095；用户令
72911 禁止偷工减料）。基线远端
93d0de9b（unit179 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 180a 定价（远端 2d2e6d54，DM 73098）

新增 tools/wasm_pricing180.py。
plain 墙中位21：963_check 74.2 /
si_check 83.5 / si_build 161.3 /
963_build 76.6ms。profile 中位15：
963 collect_file 21.7、collect_macros
20.0、check_forbidden 13.3；si
classify 28.4（assign_call 10.5）；
si_build whole 21.6、analyses 17.2、
returns_owning 10.1、peephole 8.2
（decode 2.7/mid 3.5/emit 2.4）、
owning_scan 7.2、site_count 6.1、
verify 28.9。自选 peephole_once
mid/emit 闭包面 + referee 残余
闭包面（decode 状态传递 unit118
已证更慢，不动）。

## 180b peephole 顶层化（远端 fdb5d39a，DM 73102）

peephole_once mid/emit 闭包顶层化
（pe_state/pe_flush/pe_verbatim/
pe_emit_local/pe_const_fold/
pe_uleb_len/pe_runs+pe_runs_emit，
原 flush_run/verbatim/emit_local_op/
const_fold/uleb_len 闭包 + run refs +
kept-runs fold/iter 闭包/函数；
kept 长度只算一次。run 合并、
折叠值、发射序逐字同）。

A/B 交错中位21 漂移披露：
si_build 新慢 0.8% / 反序基线慢
0.8% 方向不一致，963_build -0.4% /
反序 +0.8%，结构性消除。

## 180c referee 顶层化（远端 00fd489e，DM 73108）

referee 残余闭包顶层化
（unlock_kids/root_walk/leak_ids_walk+
leak_walk/early_roots_walk/sys_params/
indirect_args_walk/join_get+join_locks/
children/atomics/const_fill/
regions_fill/leaders_fill/
succ_blocks_walk/chain_walk/heap_state+
heap_enqueue/dequeue/down/propagate+
succs_walk/propagate_walk/verify_sigs，
原 List/Array/Hashtbl iter + Util.map/
List.iteri 闭包 + refs/函数；遍历、
cons、trap 序逐字同，Hashtbl.iter
序不变）。

累计 A/B vs 基线：si_build -0.5% /
反序基线慢 1.5% 方向一致，
963 漂移不一致披露。

## 验证

探针 479 例（unit179 的 453 +
peephole 形 12 + referee 形 14：
const fold/cmp/big/const0/dead local/
tee/identity/eqz/float/many locals/
dead code/shift fold、leak/early leak/
borrow unlock/indirect args+move/join/
loop join/sys call/const index/chain）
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
~/workspace/u180/。

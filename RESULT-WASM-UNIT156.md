# RESULT-WASM-UNIT156 — 自选热点（intern_ensure 门控 + owning/escaped/fresh 扫描顶层化）

Muse DM 71500 派 unit156 自选热点
定价（ack 71502）。基线远端 6f1f39ff
（unit155 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 156a 定价（远端 db681dd8，DM 71548）

新增 tools/wasm_pricing156.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 84.6 / si_check
91.6 / si_build 175.2 / 963_build
84.5ms。profile 中位15：si classify
41.1（assign_call 21.0 最大单项、
process 19.2 referee 核不动）；963
collect_macros 23.2、check_forbidden
13.8；si_build code 61.8（whole 22.2、
analyses 18.6、returns_owning 9.1、
expand 8.7、peephole 8.0、
rewrite_copies 7.5、owning_scan 7.1、
collect 6.3、site_count 6.2、
owning 6.0、layout 4.3）、verify
31.2。自选 intern_ensure 门控 +
owning/escaped/fresh 扫描闭包
顶层化。

## 156b intern_ensure 门控（远端 9d89de9c，DM 71599）

expand_inline_calls 报告是否真有
站点展开；无展开时 expanded 即
raw 指令、名字全已在 raw intern，
rewrite_copies 跳过 intern_ensure
每函数全量重走（每寄存器出现一次
哈希 add）。展开时照旧全走，id
分配序不变。A/B 交错中位21：
si_build -2.3%/反序基线慢 3.6%
方向一致、963_build +0.1% 平。
注：首版元组求值序 bug
（!expanded_any 在 concat_map 前
被读，OCaml 元组右到左求值）被
examples186 hash 探针当场抓住
（time_format.sa 失败），修为先
绑定结果再读并复验。

## 156c owning/escaped/fresh 顶层化（远端 7d38b7d3，DM 71615）

owning_regs_of_raw / escaped_regs_of /
fresh_regs_of / owning_fresh_of
四扫描闭包顶层化（ow/es/fr/of
状态记录 + 递归 walk，原每调用
classify/mark/taint/note_def/def2
等多闭包 + List.iter 闭包；owning
扫描在 returns_owning、site_count、
rewrite_copies、emit_function 每
函数都跑）。arm 顺序与副作用
逐字同。累计 A/B 交错中位21 vs
基线：si_build -2.1%/反序基线慢
1.8% 方向一致、963_build +1.0%、
si_check -0.5%（漂移披露）。

## 验证

探针 18 例（inline 直线/多站/分支/
void/imm 未用/非叶/tier2 单双站 +
owning escape store/call/transfer、
fresh 同段/跨段、arena/borrow、
cmpxchg、copy 形、多 reg 序）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

# RESULT-WASM-UNIT153 — 自选热点（analyses 面：prims/collect + owning scan）

Muse DM 71312 派 unit153 自选热点
定价（ack 71314）。基线远端 b95f2b1b
（unit152 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 153a 定价（远端 7da1f840，DM 71321）

新增 tools/wasm_pricing153.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 80.5 / si_check
87.3 / si_build 174.8 / 963_build
83.9ms。profile 中位15：si classify
42.4（assign_call 21.8 最大单项、
process 19.8 referee 核不动）；963
collect_macros 23.4、check_forbidden
14.1；si_build code 60.8（whole 21.9、
analyses 16.2、returns_owning 9.5、
expand 9.4、owning_scan 8.1、
rewrite_copies 7.9、site_count 6.5、
collect 5.1、prims 2.5）、verify
33.5。自选 analyses 面：
collect_uses_defined / infer_reg_prims
分配与重复查找 + owning scan call
sig 查找缓存。

## 153b prims/collect（远端 4de4773f，DM 71324）

infer_reg_prims 的 set/get/value_t 与
usage/arg-float 走顶层化（原每函数
闭包）；usage call 参并行走 params
（原每参 List.length + List.nth，
O(参²)）；单趟 pass<1 循环残留
（added/pass/continue）去除，裸跑
一趟与原逐字等价；collect_uses_defined
双列表（names/ids）免 (r,i) tuple +
rev + 双 map。A/B 交错中位21：
si_build -1.5%/反序基线快 0.7%
方向不一致、si_check +0.3%、
963_check +0.6%——漂移披露。

## 153c owning scan（远端 5b2fa7d8，DM 71332）

def_owning 内联进两处 owning
classify（dep 模式先行，其后仅
alloc 非 arena / imm0 assign / call /
call_indirect 可 owning，其余 false，
与原逐字等价）；call_result_owning
按扫描 memo（returns_owning 在一次
owning 扫描内固定，原每 call 指令
sig_of 哈希查找）；fresh 段戳数组
免 per-segment alloc list +
List.mem（fresh_regs_of 与
owning_fresh_of 两处）。累计 A/B vs
基线交错中位21：si_build -0.2%/
反序基线慢 1.7% 方向一致、
si_check -3.1%、963_check -1.4%、
963_build +1.3%（漂移披露）。

## 验证

探针 35 例（prims float/f32/多参
重复 reg/超参/indirect float 参/
usage store/carried/return usage/
borrow 链/op target + owning
alloc/arena/stack/imm0/imm 非零/
load/ptr_add/borrow/defined call/
extern call/borrow 返回/indirect
无 carried/混合 def/坏 def/try 链 +
fresh 同段/异段/双 release/污染
store/alias/段间 alloc/双 alloc +
collect 多 reg/cmpxchg/memcpy）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

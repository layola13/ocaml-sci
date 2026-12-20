# RESULT-WASM-UNIT154 — 自选热点（emit 前置扫描门控）

Muse DM 71347 派 unit154 自选热点
定价（ack 71353）。基线远端 2623c9bc
（unit153 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 154a 定价（远端 c12e4d91，DM 71371）

新增 tools/wasm_pricing154.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 83.2 / si_check
98.9 / si_build 192.1 / 963_build
86.2ms。profile 中位15：si classify
43.3（assign_call 22.4 最大单项、
process 20.1 referee 核不动）；963
collect_macros 23.4、check_forbidden
14.0；si_build code 59.8（whole 22.7、
analyses 15.7、expand 9.1、
returns_owning 8.9、peephole 8.2、
site_count 6.4、layout 4.5、
indirect_types 4.1）、verify 32.8。
自选 emit 前置扫描门控面：
site_count / indirect_types 对每
reachable 函数无条件建 insts list
（indirect 还 infer reg_prim），
layout has_table 全区间重扫。

## 154b 门控（远端 eb2f8d09，DM 71378）

site_count 改数组区间直数
alloc/release，仅有 Release 才建
insts list（原每 reachable 函数
List.init，多数不 release）；
indirect_types 先数组区间门控
Call_indirect，无则免 insts list +
raw reg_prim 推断，类型注册序
（defined 序、inst 序）不变。
A/B 交错中位21：si_build -0.8%/
反序基线快 1.2% 方向不一致、
963_build +0.6%——漂移盖过收益，
结构性消除如实披露。

## 154c has_table 融合（远端 f700e3df，DM 71389）

has_table 的 call_indirect 判定并入
compute_reachable 扫描（原第三趟
全 reachable 区间重扫；判定集
同为 reachable defined 函数）；
sig_of/sites/set/reach/func_index/
const_addr 按 sig/const 数预尺寸
（原 64/32，sa_std 规模反复 rehash）。
累计 A/B vs 基线交错中位21：
si_build -1.6%/反序基线慢 1.2%
方向一致、963_build -0.5%、
si_check +1.3%、963_check -0.3%
（漂移披露）。

## 验证

探针 20 例（alloc 1/2 站、fresh 双
release、validated 双 release、
nonowning/float release、多函数
alloc/release 混合 + indirect
plain/float/无 dst/carried+vtable、
vtable 无 indirect、无 table、
callback extern 可达/不可达、
indirect 不可达函数、rdtsc、
80 sig 预尺寸、inline leaf、
intrinsic extern）基线/新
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

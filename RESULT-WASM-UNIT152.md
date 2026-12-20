# RESULT-WASM-UNIT152 — 自选热点（rewrite_copies/use_counts 闭包消除 + check_forbidden 链缓存）

Muse DM 71241 派 unit152 自选热点
定价（ack 71242）。基线远端 1e590410
（unit151 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune/ocaml 不在 PATH，以
~/workspace/toolchain142 解包版
（PATH+OCAMLLIB）恢复 dune 3.14.0 /
ocamlc 4.14.1。

## 152a 定价（远端 934b0add，DM 71264）

新增 tools/wasm_pricing152.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 85.4 / si_check
92.6 / si_build 181.0 / 963_build
85.4ms。profile 中位15：si classify
42.9（assign_call 22.2 最大单项、
find_assign 4.5、assign_op 4.0、
direct 2.7、process 20.2 referee
核不动）；963 collect_macros 24.4、
check_forbidden 15.0、materialize
2.9；si_build code 59.9（whole 21.3、
analyses 16.1、expand 9.3、
returns_owning 9.3、peephole 8.2、
owning_scan 8.1、rewrite_copies
7.7）、verify 31.0。自选
rewrite_copies/use_counts 分配面 +
check_forbidden 链式重扫。

## 152b rewrite_copies/use_counts（远端 b3350c26，DM 71276）

use_counts 顶层化（uc_walk/uc_args/
uc_add/uc_add_value，原每 rewrite
pass 分配 add/add_value/args 闭包）；
rewrite_copies 的 copy_of/
dead_copy_dst 内联 match（原每 inst
每 pass 一次 option+tuple 分配）；
producer 查找 find 闭包顶层化
rc_find + producer_dst_is 免 option
（owning lazy 强制点不变：仅
Release dst 本身时）。分支结果与
原逐字等价。A/B 交错中位21：
si_build -2.2%/反序基线慢 0.2%
方向一致、si_check +0.5%、
963_check +0.9%（漂移披露）。

## 152c check_forbidden（远端 208aee3f，DM 71283）

扫描自首个非 ws 字节起（缩进全
class0，原 clean 循环只清已假的
prev_ident，状态等价）；链式 a.b
查找算出的第二 ident 的 ident_end
缓存于 fb_state（fb_pend_start/
fb_pend_end），扫描到达该 ident 时
复用（原每链节 fb_ident_end 两次，
clean/全机两分支同接；缓存为纯
函数值，fb_i 单调前进不误命中，
入口重置 -1）。累计 A/B vs 基线
交错中位21：963_check -0.2%/
反序基线快 0.8% 方向不一致、
si_build -1.3%、si_check +1.1%
——本机漂移盖过收益，结构性消除
如实披露。

## 验证

探针 31 例（copy 相邻/自拷/死拷/
多用/release·move 后生产者/
release dst·src/链/call·load
生产者/死 borrow/float/混合 wty +
forbidden 链/链数字/长链/双链/
关键字/缩进关键字/括号/串内链/
串后链/注释链/tab·formfeed 缩进/
点后关键字/数字后缀 ident/转义
引号链）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

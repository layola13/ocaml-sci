# RESULT-WASM-UNIT160 — 自选热点（branch targets cons 累积 + fallible 单趟 + peephole mid 三趟融合）

Muse DM 71798 派 unit160 自选热点
定价（ack 71801）。基线远端 390b669c
（unit159 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 160a 定价（远端 ac08bde5，DM 71803）

新增 tools/wasm_pricing160.py。
plain 墙中位21：963_check 43.9 /
si_check 45.8 / si_build 86.6 /
963_build 46.3ms。profile 中位15：
si classify 18.8（assign_call 6.0、
process 9.3 referee 核不动）；963
collect_macros 12.5、collect_file
11.3、check_forbidden 7.2；si_build
code 28.5（whole 10.3、analyses
9.1、peephole 4.3、returns_owning
4.1）、verify 15.5。自选 analyses/
emit 扫描面与 peephole 面。

## 160b targets cons 累积 + fallible 单趟（远端 20ac8bcb，DM 71807）

branch_targets 原每分支指令建
fresh list + @（List.concat_map 下），
且每调用分配 seg 闭包；改顶层
branch_targets_acc cons 累积，
目标逆序压栈、段末 List.rev 后与
concat_map 逐字同序（重复含）。
fallible 种子测试原先 List.exists
全扫一趟（每 call 重做 sig_of
查找），再第二趟收集事件；改单趟
融合：事件无条件缓冲、无种子时
丢弃，重放顺序不变。A/B 交错
中位21：si_build +1.7%/反序基线
慢 0.6% 方向不一致、963_build
-1.0%——漂移盖过收益，结构性消除
如实披露（fallible 阶段同 0.7ms）。

## 160c peephole mid 三趟融合（远端 3c934fe2，DM 71811）

peephole_once 中段三趟全扫解码
数组：local 分类（gets/sets/tees）、
innermost 构造、const0 资格，后两
趟各 cons 一条 list 构造栈。融合
为单趟 + 数组构造栈，每指令读序
逐字保留（innermost 与 const0 资格
见更新前的栈/seen 状态）。累计
A/B vs 基线：si_build -0.6%/反序
基线慢 0.1% 方向一致、963_build
-0.3%。

## 验证

探针 42 例（unit159 CFG/owning/
label/inline 34 例 + fallible 链/
种子在边之后/无种子 assign 串/
br 同标双目标/const0 set·tee/
const0 循环内/死 local/嵌套 br
8 例）基线/新 check+build-wasm rc
与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

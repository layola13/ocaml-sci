# RESULT-WASM-UNIT167 — 自选热点（util 字节表扫描 + collect_defs 段共享装配）

Muse DM 72291 派 unit167 自选热点
定价（ack 72293）。基线远端 85734610
（unit166 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1（服务重启
后以 ~/workspace/toolchain142/ 解包版
恢复）。

## 167a 定价（远端 6277be8b，DM 72297）

新增 tools/wasm_pricing167.py。
plain 墙中位21：963_check 40.8 /
si_check 43.3 / si_build 79.7 /
963_build 43.2ms。profile 中位15：
963 collect_macros 11.5、
collect_file 11.1、check_forbidden
6.8；si classify 22.3（assign_call
10.1 profile 膨胀、process 9.3
referee）；si_build whole 9.7、
analyses 8.8、peephole 4.7、
returns_owning 4.1、verify 14.5。
自选 util 跨模块逐字节扫描面 +
collect_defs 全表复制面。

## 167b util 字节表扫描（远端 b32de9ca，DM 72304）

trim ws 字节表（trim_is_ws 集逐字
同：space/FF/LF/CR/tab，原跨模块
match 调用+界检逐端字节，trim 每
分类行数次）；fw sep 表（space/tab/
CR，split_ws/first_word 原三比较逐
字节）；ident start/char 表（集逐字
同，ident_rest/is_ident/cross-module
调用者）；prefix/suffix/contains/
split_on_char/soq/stl/sc 改 unsafe
读（索引均有界守卫）。探针 222 例
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同；examples186
705,535B 哈希 d9d811a37bc04a0f 不变。
A/B 交错中位21 漂移盖过收益如实
披露（963_check +0.4%/反序基线快
1.4%、si_build -0.6%/反序平），
结构性消除。

## 167c collect_defs 段共享（远端 d680247e，DM 72314）

段共享装配（原 maybe_def 预扫全表
+ 任一 '#'-led 行存在即 cons+rev
复制全表；现 kept run 为 (cell,len)
段经 cm_assemble 装配，unit151 形，
无 #def 时单 run 即输入表恒等共享；
注册序/trap 逐字同：maybe_def +
starts_word "#def" 逐 '#'-led 行、
表序）+ fd_scan/fd_dot_end unsafe
读。探针 232 例（167b 的 222 +
#def 基本/表达式/同值重定义/异值
重定义/坏名/无等号/# 其他行/末尾
#def/字符串内不折/缩进 #def 10）
逐字同、wasm 逐字节同；examples186
哈希不变。累计 A/B 漂移盖过收益
如实披露（si_check +3.2%/反序基线
慢 1.6% 方向不一致、963_build
+3.1%/反序基线快 4.1%），结构性
消除。

## 收官验证

探针 232 例逐字同；examples186
705,535B 聚合 sha256 d9d811a37bc04a0f
全程不变；test_wasm 76/76；缺口
missing 0（1347/1347）；普查复跑
1942/1942（rc=0；首跑被服务重启
打断于 457，重跑全过）。契约项
export/import 名缩短与 memory64
未动等裁决；ococ 未动；未登 24。
未跟踪 pycache/probe 未提交。
基线二进制与探针在 ~/workspace/u167/。

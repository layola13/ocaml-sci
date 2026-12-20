# RESULT-WASM-UNIT157 — 自选热点（注册表 add + prim walk 顶层化）

Muse DM 71657 派 unit157 自选热点
定价（ack 71697）。基线远端 bb245926
（unit156 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1
（~/workspace/toolchain142 解包版）。

## 157a 定价（远端 10d8b888，DM 71704）

新增 tools/wasm_pricing157.py。本机
速度恢复（约为 unit147–156 两倍）：
plain 墙中位21 963_check 43.4 /
si_check 45.2 / si_build 84.8 /
963_build 46.8ms。profile 中位15：
si classify 23.7（assign_call 11.2
最大单项、process 9.4 referee
核不动）；963 collect_macros 12.0
（4725 宏/body 32608 行）、
collect_file 11.0、check_forbidden
7.2；si_build code 28.2（whole
10.4、analyses 9.0、returns_owning
4.5、peephole 4.3、owning_scan
3.4、collect/site_count 3.0、
prims/owning 2.9）、verify 14.9。
自选注册表双重哈希消除 +
analyses/emit 剩余扫描面。

## 157b 注册表 add（远端 7cfd1bc1，DM 71708）

已证缺席的注册表写入由
Hashtbl.replace 改 Hashtbl.add，
免第二次哈希查找：宏（find_opt
None 分支）、const（非 duplicate）、
sig（None 分支；extern 被 body
遮蔽，sig_tbl 无 remove/iterate）、
seen/visiting（入口 mem 已查）、
hygiene defined/rename_map（mem
已查，两表同键）。#def 同值重定义
改保留旧值（原 replace 同值；
add 遮蔽会改 Hashtbl.length，
故不走 add）。A/B 交错中位21
漂移 ±1.5% 盖过收益（963_check
正反序方向不一致），结构性消除
如实披露：963 每轮省约 4725 次
宏注册二次哈希及 defs/sigs/consts
同类查找。

## 157c prim walk 顶层化（远端 1dde6288，DM 71710）

infer_reg_prims 三趟（params、
usage、主 pass）由每函数三个
List.iter 闭包 + set/get/value_t
部分应用改为顶层递归 walk +
状态记录；usage 表仍懒计算
（首次 indirect dst 未定型时），
arm 顺序与 first-set-wins 语义
逐字同。owning deps all-owning
判定顶层化（两 fixpoint 原每
候选每 pass 一闭包）。累计 A/B
交错中位21 vs 基线：si_build
-2.5%/反序基线慢 0.7% 方向一致、
963_check +1.5%、si_check +1.3%
（漂移披露）。

## 验证

探针 23 例（宏/#def/const 重复
同异、extern/body 序、import
两次/环、hygiene + prim indirect
float/carried/形状、owning deps
链/escape）基线/新 check+
build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。

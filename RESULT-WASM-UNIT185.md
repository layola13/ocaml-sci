# RESULT-WASM-UNIT185 — 自选热点（flattener hygiene/normalize + emit slice/indirect/vtable 顶层化）

Muse 派 unit185 自选热点定价
（DM 73265，ack 73266；用户令
72911 禁止偷工减料）。基线远端
a5b4217c（unit184 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 185a 定价（远端 4e174610，DM 73270）

新增 tools/wasm_pricing185.py。
plain 墙中位21：963_check 44.7 /
si_check 52.1 / si_build 90.4 /
963_build 46.6ms。profile 中位15：
963 collect_file 12.6、
collect_macros 11.8、
check_forbidden 6.8；si classify
17.0（assign_call 5.2）；si_build
whole 10.4、analyses 8.8、
returns_owning 5.3、peephole 4.6、
verify 16.7。自选 flattener
hygiene_rename/normalize_path/
sidecar 闭包面 + emit List.init
切片/indirect_type/const_bytes
vtable 闭包面。

## 185b flattener（远端 18cf546e，DM 73275）

hr_add_def/hr_lhs_walk/hr_def_walk
顶层化（去 add_def + 两 List.iter
闭包每宏展开，首 def 序/exclude
判定逐字同）；np_clean_scan/
np_parts_walk 顶层化（去 go 闭包
+ List.iter 闭包 + stack ref，
判定/栈序逐字同）；env_cache_find
顶层化；collect sidecar 显式
.sai/.sal 双调用（去 List.iter
闭包 + 列表字面量每文件）。
A/B 中位21：963_check -2.3%，
si_build +0.9%/反序基线 -0.1%
漂移披露。

## 185c emit（远端 144eaa64，DM 73283）

pw_params_walk 顶层化（去
List.map param_wty 每类型注册/
sig type）；cb_vtable_walk/
cb_vtable_bytes 顶层化（去
List.iter 闭包 + for 循环每
vtable const，字节序/未知函数
错误逐字同）；it_prim_of/
it_params_walk 顶层化（去
prim_of/arg_wty 闭包 + List.map
每 indirect 点）；4 处 List.init
insts 切片复用 ro_insts_slice
（inline/site_count/indirect 扫描/
code 发射）。累计 A/B 中位21
漂移披露：si_build +0.8%/反序
基线慢 0.3%、963_check -1.1%、
963_build +3.7%/反序基线慢 0.8%
方向不一致，结构性消除。

## 验证

探针 573 例（unit184 的 559 +
hygiene/normalize/vtable/indirect/
inline 形 14）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同（0 diffs）；
examples186 705,535B 聚合
sha256 d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。契约项
export/import 名缩短与 memory64
未动等裁决；ococ 未动；未登 24。
未跟踪 pycache/probe 未提交。
基线二进制与探针在 ~/workspace/u185/。

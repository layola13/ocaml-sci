# RESULT-WASM-UNIT161 — 自选热点（宏展开缓存 + collect 首字节门 + store-load/segment 顶层化）

Muse DM 71912 派 unit161 自选热点
定价（ack 71917）。基线远端 92efb058
（unit160 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1
（~/workspace/toolchain142 解包版恢复）。

## 161a 定价（远端 7c2eab18，DM 71975）

新增 tools/wasm_pricing161.py。
plain 墙中位21：963_check 42.8 /
si_check 45.5 / si_build 82.8 /
963_build 44.3ms。profile 中位15：
963 collect_macros 12.0、
collect_file 11.2、check_forbidden
7.3；si classify 18.5（assign_call
5.9、process 9.3 referee 核不动）；
si_build whole 10.4、analyses 8.9、
peephole 4.4、returns_owning 4.1、
verify 14.4。自选宏展开缓存 +
collect 首字节门、emit 扫描面。

## 161b 宏展开缓存 + 首字节门（远端 1ac52e2a，DM 71988）

宏展开原每调用点重排参数
（sorted_names）并重算每 body 行的
raw lhs 名（trimmed_text +
raw_lhs_names 全扫）；改 macro 记录
msorted/mlhs_pct 首展填充缓存
（纯函数于定义：参数降序长、
body 内 %-lhs 名按 body/lhs 序）。
exclude 的 %-名替换改用缓存
sorted_names（bindings 键恰为
mparams，等长异名不可能同时前缀
命中，与 subst_params_map 逐名重排
等价）。collect_file walk_line 原
每行 tt_lo 扫缩进再判 '@'；加首字节
门：首字节非 ws 非 '@' 直接非
import（ws 集与 tt_lo 逐字同）。
A/B 交错中位21：963_check +0.3%/
反序基线快 0.3% 方向不一致、
si_build +0.7%——漂移盖过收益，
结构性消除如实披露。

## 161c store-load + segment 顶层化（远端 9c52ad12，DM 71992）

rewrite_store_load 原 last_store ref
+ clear 闭包 + List.map 闭包每函数，
且无转发也整表拷贝；改顶层
rsl_walk 状态传递，无转发返回原
list。状态转移逐字转录（含转发
load 的 clear-then-recheck 序）。
segment split 原
segments/current/seg_count refs +
flush/iter 闭包每函数；改顶层
seg_split，flush 序相同。累计
A/B vs 基线：si_build +2.4%/反序
基线慢 1.0% 方向不一致、
963_check +1.5%——漂移披露。

## 验证

探针 59 例（unit160 CFG/owning/
label/inline/fallible 42 例 + 宏
基本两次/%-lhs/前缀参/label
hygiene/末参逗号/参数不足/未定义/
同体重复/@const/缩进 @const 10 例
+ store-load 转发/imm/call 杀/
dst=base/重定义 + 多 label/无首
label 7 例）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u161/。

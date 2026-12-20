# RESULT-WASM-UNIT169 — 自选热点（宏 subst/hygiene plain-run + cm_assemble/collect_regs 顶层状态化）

Muse 派 unit169 自选热点定价
（DM 72390，ack 72392）。基线远端
05fa07fb（unit168 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 169a 定价（远端 6041b9d9，DM 72422）

新增 tools/wasm_pricing169.py。
plain 墙中位21：963_check 52.2 /
si_check 45.0 / si_build 82.2 /
963_build 43.5ms。profile 中位15：
963 collect_macros 11.9、
collect_file 11.8、check_forbidden
6.6；si classify 22.7（assign_call
10.6 profile 膨胀、process 11.1
referee）；si_build whole 9.7、
analyses 8.7、peephole 4.6、
returns_owning 4.1、verify 14.5。
自选宏 subst/hygiene 逐字扫描面 +
cm_assemble/collect_regs 闭包面。

## 169b subst/hygiene plain-run（远端 0e4f6051，DM 72432）

subst_params_sorted 改 plain-run：
[%] 前整段 substring 拷贝（原逐字
Buffer.add_char + ref 循环），
最长前缀匹配改 span 比较（原每
候选名 String.sub 拷贝），无匹配
ident 整段拷贝；[%] 后非
ident_start 逐字同。hygiene_rename
第二趟改顶层 plain-run 扫描
（hr_run_out/hr_run_in/hr_scan/
hr_line；原逐字 + in_q/esc/i refs +
逐行闭包）：引号内反斜杠转义、
词界判定、ident run 词界失败整段
plain 拷贝，语义逐字同。

A/B 交错中位21 漂移盖过收益如实
披露（963_check +0.7%/反序基线快
1.9%、si_build -1.0%/反序基线慢
2.3%），结构性消除。

## 169c cm_assemble/collect_regs（远端 e1dff156，DM 72443）

cm_assemble 顶层状态传递
（cm_seg_total/cm_fill/cm_fill_segs/
cm_cons_rev，unsafe 读写；原
fold/iter 闭包 + pos/acc refs）。
collect_regs 顶层状态 walk
（cr_state/cr_add/cr_args/cr_params/
cr_walk；原 add/add_value 闭包 +
order ref + List.iter 闭包），
collect/add 序逐字同。

累计 A/B vs 基线中位21：
963_check -3.7%/si_check -4.2%/
963_build -3.4%（反序基线慢，
方向一致）；si_build +2.6%/反序
新快 0.7% 漂移披露。

## 验证

探针 264 例（unit168 的 252 +
宏 % 字符串/未知 %/注释 %/hygiene
引号/反斜杠/数字词界/长 plain 8 +
多段宏装配/宏在尾/仅宏/indirect
双候选 4）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同。
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u169/。

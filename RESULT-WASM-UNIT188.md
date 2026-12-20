# RESULT-WASM-UNIT188 — 自选热点（flattener #loc/@const/parse_string + emit 闭包面顶层化）

Muse 派 unit188 立即自选热点定价、
先报小节名（DM 73406/73408，
ack 73413 报「unit188a 自选定价
首小节」；用户令 72911 禁止
偷工减料）。基线远端 28f7d6eb
（unit187 收官，examples186
705,535B 聚合 sha256
d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import
名缩短、memory64 仍等裁决，
未动。ococ 未动。不登 24 机器，
本地做。工具链 dune 3.14.0 /
ocamlc 4.14.1。

## 188a 定价（远端 518b64c7，DM 73417）

新增 tools/wasm_pricing188.py。
plain 墙中位21：963_check 47.0 /
si_check 45.6 / si_build 87.2 /
963_build 45.5ms。profile 中位15：
963 collect_file 12.2、
collect_macros 11.3、
check_forbidden 6.5；si classify
16.9（assign_call 5.2）；si_build
verify 14.9、analyses 9.7、
returns_owning 4.8、peephole 4.6。
自选剩余闭包面：flattener
#loc/@const/parse_string +
emit collect_reg_ids/
rewrite_copies pass/List.*
闭包面。

## 188b flattener（远端 704e2a71，DM 73419）

loc_find_colon / const_decode_hex /
fl_sigs_walk / ps_scan / ps_expand
顶层化（去每 #loc/@const/flatten/
parse_string 的 find_colon、
decode_hex_literal、rev_map、
scan、concat_map 闭包；扫描序、
CR 剥离、import 递归、raise 点
逐字同）。A/B 交错中位21：
963_check -3.0%、si_check -2.7%、
si_build -0.4%、963_build -1.7%。

## 188c emit（远端 1bf90c38，DM 73422）

pw_wtys/pw_ptys、sig_fname_exists/
sig_fname_find、sig_filter_not_
num_checked/sig_filter_num_checked、
active_aliases/intrinsics 过滤
走查、ei_guard/ei_blocktype/
ei_indirect（devirt guard）、
cd_find（claim_depth）、cri_*
状态记录（collect_reg_ids——
现无调用方，顶层化未删除，
结构性）、ap_args、clear_ids、
rc_pass/rc_wty（rewrite_copies
pass 递归 + wty_id）、
ti_back_scan、peep_fix 顶层化；
序/first-hit/raise/字节序/
lazy 强制点逐字同。累计 A/B
交错中位21：963_check -3.0%、
963_build -1.8%、si_check +0.3%、
si_build -0.9%（反序基线快
0.7% 方向不一致）漂移披露。

## 验证

探针 637 例（unit187 的 617 +
#loc/@const hex 引号与裸形/
utf8/repeat/坏名、num_checked
panic 合成与已定义、b64 alias
同形与异形、devirt guard
indirect、copy 链/release 间隔、
peephole eqz/dead 形 20）
基线/新 check+build-wasm rc 与
输出逐字同、wasm 逐字节同
（0 diffs）；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。契约项
export/import 名缩短与
memory64 未动等裁决；ococ
未动；未登 24。未跟踪
pycache/probe 未提交。基线
二进制与探针在 ~/workspace/u188/。

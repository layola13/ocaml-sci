# RESULT-WASM-UNIT151 — 自选热点（fallible 事件记录 + collect_macros 段共享装配）

Muse DM 71152 派 unit151 自选热点
定价（ack 71155）。基线远端 b1f643af
（unit150 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 151a 定价（远端 6fbdab6b，DM 71164）

新增 tools/wasm_pricing151.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 76.6 / si_check
93.1 / si_build 180.7 / 963_build
81.7ms。profile 中位15：si classify
43.1（assign_call 22.1 最大单项、
find_assign 4.4、assign_op 4.0、
direct 2.8、process 19.9 referee
核不动）；963 collect_macros 19.2、
check_forbidden 14.1、materialize
2.9；si_build code 64.8（whole
22.1、analyses 17.3、expand 10.1、
returns_owning 9.7、owning_scan
8.6、peephole 8.5、rewrite_copies
8.3）、verify 33.8。自选 emit
fallible 事件记录 + collect_macros
段共享装配。

## 151b fallible 事件记录（远端 ca5f0591，DM 71185）

emit_function 的 fallible 传播原为
至多 4 趟全表 fixpoint，每趟重做
sig_of 查表（每 call）与 id_of
（每 assign/borrow/raw_cast/assume）。
改：先种子存在门（exists 扫描只查
call 签名），无 fallible 种子则集合
为空、免 id 解析与事件记录；有种子
时一趟记录 seed/edge 事件（inst
序），id 每事件只解析一次，轮次按
原事件序重放——in-pass 可见性、
早退、4 趟上限与原 fixpoint 标记
序列逐字等价。A/B si_build +0.7%/
反序基线慢 0.6%——漂移同量级，
结构性消除如实披露。

## 151c collect_macros 段共享装配（远端 9257837c，DM 71207）

保留行原 cons 入累加器后整表
List.rev，前缀 cm_take_rev 再复制
一次（kept 全体复制两次）。改：
kept run 记 (cell, len) 段，前缀
即首段不拷贝；装配数组填充每 kept
cell 只复制一次；末尾保留 run 是
输入后缀直接共享，宏结尾无后缀则
全拷贝。scan/trap/注册序不变，
cm_take_rev 删除。累计 A/B vs
基线：963_check +6.0%/反序基线慢
7.1%、si_build +0.3%——本机漂移
盖过收益，结构性消除如实披露。

## 验证

探针 18 例（fallible 前向链/后向
链 2 级与 5 级超 4 趟上限/borrow
传播/store-load fallible 与 plain/
无 dst 种子 + 宏 dup 同异/嵌套/
未终止/无名/缩进 CRLF/宏结尾/
宏间段/后缀段/仅宏/展开）基线/新
check+build-wasm rc 与输出逐字
同、wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76。缺口 missing 0
（1347/1347）。普查复跑 1942/1942
（rc=0）。契约项 export/import
名缩短与 memory64 未动，等裁决。
未跟踪 pycache/probe 未提交。

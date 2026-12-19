# RESULT-WASM-UNIT150 — 自选热点（classify trim/fw 去重 + emit_lines/site_count 门控）

Muse DM 71076 派 unit150 自选热点
定价（ack 71078）。基线远端 a7ed322f
（unit149 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 150a 定价（远端 1077f4f2，DM 71105）

新增 tools/wasm_pricing150.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 77.2 / si_check
92.9 / si_build 190.7 / 963_build
85.0ms。profile 中位15：si classify
44.9（assign_call 23.8 最大单项、
find_assign 4.4、assign_op 4.3、
direct 2.9、process 20.1 referee
核不动）；963 collect_macros 22.8、
check_forbidden 14.5、materialize
3.0、read_io 4.4；si_build code
64.4（whole 21.9、analyses 16.8、
site_count 10.7、expand 9.5、
peephole 8.0、owning_scan 8.7、
rewrite_copies 8.1）、verify 35.0。
自选 classify_assignment 冗余
trim/fw 去重 + emit_lines 长度/
site_count fresh 门控。

## 150b classify trim/fw 去重（远端 b9f25ad3，DM 71115）

find_assignment 的 fa_bounds 已 trim
lhs/rhs 两 span（ws 集与 Util.trim
同），classify_assignment 每赋值行
的 Util.trim lhs/rhs 只重扫两端并
返回原串——消除。is_call/is_indirect
一次计算复用（原 is_special_fw、
分支条件、known_indirect、body
构造共四次 fw_eq_span；fw_eq_span
长度门控，非 call 行只付长度
比较）。parse_call_rhs 引号扫描
界定 [start,n)（kw+ws 区无引号）。
A/B 交错中位21：si_check -0.1%/
反序基线慢 7.0%、963_check
+0.8%、si_build +3.3%——本机漂移
±7% 盖过收益，结构性消除如实
披露。

## 150c emit_lines/site_count 门控（远端 426a6560，DM 71128）

emit_lines 数组先行、预算计数取
Array.length（原 List.length +
Array.of_list 两趟遍历，含每次宏
展开；预算 trap 仍先于深度 trap）。
site_count 先收集 owning 非 float
release 候选，无候选（含 owning
空）免 segments 构建（cons+rev
每段）与 fresh_regs_of（原
segments 无条件构建）；候选非空
必 owning 非空，fresh 输入与原
owning-空守卫路径等价。累计 A/B
交错中位21 vs 基线：si_check
-0.4%/反序基线慢 1.0% 方向一致、
963_check -1.0%、si_build +0.3%、
963_build +2.7%（漂移披露）。

## 验证

探针 38 例（call 形态/ws 变体/
tab/call_indirect/签名/串参/尾
引号/裸 call/无括号/不平衡/坏
callee/空参/op/cmpxchg 单双 dst/
多 dst op/alloc/load/CRLF/嵌套
call + REP 基本/零/嵌套/IF/宏
展开 + release owning/双站/
nonowning/escaped/无 release/
alloc 无 release）基线/新
check+build-wasm rc 与输出逐字
同、wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76。缺口 missing 0
（1347/1347）。普查复跑 1942/1942
（rc=0）。契约项 export/import
名缩短与 memory64 未动，等裁决。
未跟踪 pycache/probe 未提交。

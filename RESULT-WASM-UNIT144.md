# RESULT-WASM-UNIT144 — 自选热点（assign_call + 缩进门）

Muse DM 70537 派 unit144 自选热点，
DM 70628 催立即开工定价（ack 70631，
小节名 unit144a pricing）。基线远端
4d304660（unit143 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 144a 定价（远端 1f2ee140，DM 70634）

新增 tools/wasm_pricing144.py。plain 墙
中位21：963_check 46.5 / si_check 47.0 /
si_build 91.2 / 963_build 46.5ms。
profile 中位15：si classify 25.0
（assign_call 12.3 最大单项、
find_assign 2.3、assign_op 2.2、
direct 1.4）；963 collect_file 20.6
（read_split 6.4、check_forbidden 6.8、
collect_macros 3.9、import_scan 2.6、
read_io 2.5）；si_build code 29.2
（whole 10.0、analyses 8.1、
site_count 5.0、returns_owning 4.6、
peephole 4.3）、verify 15.4
（process 9.3 referee 核不动）。
自选 assign_call 路径 + 缩进门。

## 144b parse_call_rhs（远端 80c43294，DM 70646）

赋值路径免 Util.trim（pretrimmed，
classify_assignment 的 rhs 已 trim）；
callee span 原地 ident 校验（strip '@'
+ is_ident/引号判定与旧形等价，
callee_text 仅 indirect/trap 路径物化，
直接路径一次 sub）；nested+no_quote 时
has_paren 免 '(' 存在性重扫（调用方已
证明 args span 内有 '('，ca_scan 路径
不变）。探针 30 例（@callee/串 callee/
@串/数字/空/@only/dot/嵌套/引号参/
indirect sig/cap 参/尾 junk/早闭括号
等）基线/新 check+build-wasm rc 与
输出逐字同、wasm 逐字节同。交错 A/B
中位21：si_check -1.5%、si_build
-2.2%、963_check -0.9%、反序 si_check
基线慢 0.3% 方向一致。

## 144c 融合缩进门（远端 ba3675b3，DM 70652）

collect_file walk 只在首个非 ws 字节
为 '@' 时才调 is_import_line（原每
缩进行付调用 + 缩进重扫）；
cm_maybe_bracket 改首个非 ws 字节须
为 '['（原 ws-led 行全过门，再由
bracket_kind 重扫缩进返 0）。ws 集与
原判定等价。探针扩至 38 例（宏普通/
缩进、括号体行、纯 ws 行、tab 缩进、
缩进 @const、嵌套宏 trap、未终止宏
等）逐字同、wasm 逐字节同。累计 A/B
中位21 vs 基线：si_check -1.0%、
963_check +2.2%/反序基线慢 1.5%
方向不一致（噪声披露，结构上每缩进
行少一次调用）。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

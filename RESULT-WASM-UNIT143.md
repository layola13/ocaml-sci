# RESULT-WASM-UNIT143 — 自选热点（逐行扫描 run-skip）

Muse DM 70491 派 unit143 自选热点
（ack 70494）。基线远端 39a88e69（unit142
收官，examples186 705,535B 聚合 sha256
d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，
未动。ococ 未动。不登 24 机器，本地做。

## 143a 定价（远端 8c8255cc，DM 70513）

新增 tools/wasm_pricing143.py。plain 墙中位21：
963_check 46.4 / si_check 48.3 / si_build
91.0 / 963_build 47.2ms。profile 中位15：
si classify 24.4（assign_call 12.0、
find_assign 2.3、assign_op 2.2、direct 1.4）；
963 collect_file 21.7（read_split 7.3、
check_forbidden 7.0、collect_macros 3.8、
import_scan 2.6）；si_build code 29.7
（whole 10.3、analyses 8.2、site_count 4.7、
returns_owning 4.6、peephole 4.3）、
verify 14.6（process 9.3 referee 核不动）。
自选逐行扫描 run-skip：trimmed_text 评论切
+ check_forbidden clean 段。

## 143b tt_cut plain-run 跳过（远端 e49073be，DM 70524）

trimmed_text 的 tt_cut 改 plain-run 跳过：
非 '/'、'"'、'\\' 字节在两种引号态都不改
状态（esc 只在引号外置位且先被消费），
整段一扫（tt_plain 表 + tt_skip_plain）；
特殊字节落末分支（引号内 '\\'、孤 '/'）
先行一字节再跳段。状态迁移逐字等价。
探针 30 例（注释尾/整行/串内 //、转义、
串外反斜杠、除法、未终止串、花括号/
关键字/链、@const、长名、数字、宏注释、
@target、#def）基线/新 check+build-wasm
rc 与输出逐字同、wasm 逐字节同。
交错 A/B 中位21：si_check -4.3%/反序
基线慢 1.7% 方向一致、si_build -3.5%、
963_check -0.5%/反序基线慢 0.9%。

## 143c check_forbidden run-skip（远端 f15ed1be，DM 70528）

clean 段 class0/数字 run-skip
（fb_skip_other/fb_digit_end）：class0 字节
只清 prev_ident、数字只置 prev_ident，
都不触 kw/chain/brace/注释状态，整段
一扫终态同；数字段停在首个非数字，
后续 ident 仍走 class-1 分支
prev_ident=true，与逐字节同；孤 '/' 后接
class0 段同理，注释判定不跳过。
探针 30 例逐字同、wasm 逐字节同。
累计 A/B 中位21 vs 基线：963_check
-6.1%/反序基线慢 1.1% 方向一致、
si_check -2.3%、si_build -1.7%。

## 验证

examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。未跟踪 pycache/probe 未提交。

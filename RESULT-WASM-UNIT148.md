# RESULT-WASM-UNIT148 — 自选热点（forbidden 全机 run-skip + ca_scan plain-run）

Muse DM 70966 派 unit148 自选热点
定价（ack 70967）。基线远端 6544612e
（unit147 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 148a 定价（远端 c5af46db，DM 70971）

新增 tools/wasm_pricing148.py。plain 墙
中位21（本机仍偏慢，约为 unit146
两倍）：963_check 78.3 / si_check
91.4 / si_build 181.0 / 963_build
79.7ms。profile 中位15：si classify
43.2（assign_call 22.4 最大单项、
find_assign 4.4、assign_op 4.3、
direct 2.7）；963 collect_macros 18.7
（4725 宏/body 32608 行、kept 7709
行）、check_forbidden 14.1
（scan_bytes 2068834）、materialize
2.9；si_build code 60.8（whole 21.6、
analyses 16.7、site_count 9.9、
returns_owning 9.1、peephole 8.2、
owning_scan 8.7、rewrite_copies
7.6）、verify 31.4（process 19.4
referee 核不动）。自选
collect_macros 段共享 +
check_forbidden 全机 run-skip。

## 148b check_forbidden 全机 run-skip（远端 8e775832，DM 70984）

原定 collect_macros 段共享试形实测
更慢已撤回：kept+body 段共享
collect_macros 阶段 18.6→22.5ms，
body-only 变体 18.9–20.3ms——
cons+rev 尾循环胜直接递归拷贝
（分配减半不抵调用帧），未落地。
改落地 check_forbidden 全机
（quote/backslash 后）run-skip：
串内段（非引号/反斜杠/斜杠）与
串外 class0/数字段整段跳过；
strip 状态只消费 sesc、sq 不变，
prev_ident 末态（串内清、串外取
末字节 digit 与否）与逐字节等价，
注释判定不跳过（斜杠不在段内）。
A/B 交错中位21：963_check -2.7%/
反序基线慢 1.1% 方向一致、
si_check -0.6%/反序基线慢 0.5%。

## 148c ca_scan/ca_scan_build plain-run（远端 145c63c1，DM 70991）

ca_skip_qrun/ca_skip_plain：串内段
（非引号/反斜杠）与串外 plain 段
（非引号/括号/逗号）整段跳过，
depth/in_q/esc 末态等价；ca_scan
（op 操作数，每 op 行）与
ca_scan_build（嵌套/引号 call 参）
共用。累计 A/B 交错中位21 vs
基线：963_check -3.1%/反序平坦、
si_check -1.1%/反序基线快 2.0%
方向不一致（漂移披露）、
si_build -1.1%。

## 验证

探针 53 例（宏基本/前缀 kept/后缀
kept/空 body/相邻双宏/交错/大
body 9000 行/大前缀/大后缀/大间隔/
dup 同/dup 异/dup 异长/嵌套/未终止/
无名/无 opener 的 END/缩进/CRLF +
forbidden 串内斜杠/花括号/关键字/
转义引号/转义反斜杠/未终止串/串后
注释/关键字行/数字前置/链/串内链/
代码花括号/除法尾注释/代码反斜杠/
转义后注释/双串/数字 ident/长 plain
串/混合行 + op plain/串操作数/括号
操作数/转义串/不平衡/多余右括号 +
call 嵌套参/长 plain 参/串转义）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同。examples186
705,535B 聚合 sha256 d9d811a37bc04a0f
全程不变。test_wasm 76/76。缺口
missing 0（1347/1347）。普查复跑
1942/1942（rc=0）。契约项
export/import 名缩短与 memory64
未动，等裁决。未跟踪 pycache/probe
未提交。

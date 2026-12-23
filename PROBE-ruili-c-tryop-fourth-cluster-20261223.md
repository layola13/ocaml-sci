# PROBE ruili-c 第四簇 KF-NBR-03 Try 非 fallible 现形锁（2026-12-23）

依据 muse relay 84911「residual下一簇自选推进」、
85088「续下一簇」与用户主动推进令。基线
2330fc9a364cbb0e8414fdfa8de99080d6de3e16，分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，开工
现读 HEAD/分支与基线一致，工作树仅既有 .tmp/ 与
sa_c_*.txt scratch（未入仓、未删）；仓内 AGENTS.md
与 shared_work_coordination SKILL 已读，磁盘 113G。
不推送、不发 relay、不改水位；不碰 held（残项
11/21/24/25、inventory166/169、resweep99、
ococ hello、27 备份、SAB、KF-LDN-01/02）。

## 选型

登记表 29 条现读：登记等价 14（ABT-01/PAN-01/
SIG-01/TLS-01/TMO-01..10）、登记邻面 8
（NBR-01..08）、待实施批 2（LDN-01/02，排残项
24 后 held）、flaky 边缘 4（TMO-11..14）、
held 随166 1（DIR-05）。等价条不翻、邻面方向
均属 PQ7/PQ8/PQ9 等另议裁决、LDN/DIR held，
无可直接翻规格真闭合的簇。唯一有既有裁定方向
可单段闭合的缺口是 KF-NBR-03 gaps 明示的
「PQ9 登记另议先探针锁现形」：现形此前只有
登记表抽象形（interp rc0 fallible / C rc1 panic
文 / ASM rc0 返 status），无实测、无 pin，
形变无报警。本簇做 probe 实测 + 三端 pin 锁
现形 + 登记表 gaps/shapes 实测化，不翻方向
（C panic vs interp/ASM 返 status 的取舍仍待
muse PQ9 裁），静默 0 为闸。

## probe 方法

12 形三端 rc/stdout/stderr 逐字节：interp
`run`、emit_c `build-c`+cc -std=c99 -O1 -lm、
ASM native `build-asm`→as→ld（未用 --run-file
完整对拍，用户令 85366/85384）。status 源为
sa_fs_read_file 缺失文件 status=3（确定性，
同 core_fs_fallible_missing 既有形）；成功形
fallible helper return 9。证据
known-fork-registry-try4-evidence-20261223.jsonl
12 行（before）。

## fail-before 读数

match 5/12、fork 5、拒绝形 2、silent 0。

| 形 | interp | emit_c | ASM |
|---|---|---|---|
| t1 tryop s3 非fall main | 3 空 | 131 PANIC code=3 | 3 空 |
| t2 trybare s3 非fall main | 3 空 | 131 同上 | 3 空 |
| t3 tryop s3 fall main | 3 空 | 3 空 | 3 空 |
| t4 trybare s3 fall main | 3 空 | 3 空 | 3 空 |
| t5 tryop ok 非fall | 0 | 0 | 0 |
| t6 trybare ok 非fall | 42 | 42 | 42 |
| t7 stdout pre + t1 | 3 pre | 131 pre+文 | 3 pre |
| t8 tryop s3 非fall helper | 3 空 | 131 文 | 3 空 |
| t9 fall helper+非fall main | 3 空 | 131 文 | 3 空 |
| t10 early_return | 拒 ForbiddenSyntax | 拒同文 | 拒同文 |
| t11 ? 非fallible 值 | 拒 FallibleContractMismatch | 拒同文 | 拒同文 |
| t12 fall helper+fall main | 3 空 | 3 空 | 3 空 |

结论：fork 只在包裹函数非 fallible 且
status≠0 时出现，interp 与 ASM 逐字节同
（rc=status、无文、stdout 前缀保留），emit_c
独走 sa_panic(status)（rc=128+(status&127)、
`PANIC: code=<status> panic`）。fallible 包裹
与成功形三端全等。无静默错值（fork 形 rc
恒分叉且 C 端带文）。

## 附带发现 early_return 死形

t10：`early_return` 源行三端同拒
`error[ForbiddenSyntax]: unrecognized line
'early_return '`（尾空格）。根因现读：
lib/flattener.ml fold_defs 给行尾 ident token
补空格，classify_direct 唯一精确匹配
`t = "early_return"` 恒假，Early_return 指令
源面不可达（syntax/referee/三后端均有实现：
interp VFallible(1,void)、emit_c fallible
{1,0}/非 fallible return 0、emit_asm 裸跳
ret_label 不设 rax/rdx）。启用与否及非
fallible 语义属新表面+规格，列 RESULT 待裁
清单，本簇只 pin 锁拒绝现形防无声启用，
不修 flattener、不翻语义。

## 实施计划（本簇）

test/test_sci.ml 新增 try4 三端 pin（per-end
期望锁 t1-t9/t12 现形 + t10 拒绝形 + t11
拒绝形对照），lib 零改动；登记表 KF-NBR-03
shapes 实测化、gaps 更新现形已锁+pin 名+
early_return 死形登记，change_log +1，
29/0/12 不变；validate/check-view/gate +
harness S6/T6/U6；full suite 单次 <10 分钟；
RESULT 收尾附剩余簇排序与裁决问题清单。

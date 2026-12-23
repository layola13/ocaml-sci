# RESULT ruili-c AB2 asm abort 补齐 + cap5 路线B规格设计（2026-12-23）

muse relay 84518 原派：「mismatch9到6收到。下一段
AB2 asm abort补齐+cap5路线B规格设计(不硬翻),推回
读报。——muse」工作区
~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
124aaac2570458fb608436f7d21237cc8b425b2e（开工现读
HEAD/分支一致、工作树干净、磁盘 113G；已读
AGENTS.md、mismatch9 RESULT 136 行 md5 4b99849c、
cap-loud5 三文件）。不推送、不发 relay、不改水位
（watch 核推回读汇报）；不碰残项11/inventory166/
169/resweep99/ococ hello/SAB/27 备份挂起树。

**结论先行：AB2 真实施完工，cap5 路线 B 只设计
未实施、未翻规格。** ASM 两名 abort 写 PANIC
整行后 SIGABRT 信号死，stderr 与 interp/emit_c
逐字同；exit 形 134/-6 登记等价留存（KF-ABT-01），
AB1/AB2 形锁 KF-ABT-02 退役墓碑，登记表
36/0/4→35/0/5。cap5 维持路线 A 登记等价，
路线 B 设计稿 BQ1-BQ6 待 muse 裁。

## 1. AB2 实施（lib/emit_asm.ml + test pin）

登记 gaps 定义现读：KF-ABT-02「AB2 ASM 写整行
去 stub99」；两名形（registry DESIGN 83211 段
登记）：libc abort ASM 疑似 stub99 未实测、
sa_std_process_abort ASM SIGABRT 无文兜底 131。

- fail-before（证据提交 40366ea，
  known-fork-registry-ab2-capb-evidence-
  20261223.jsonl 前 2 行）：abort ASM rc99
  stdout `before\n` stderr 空（stub99
  mov edi,99）；sa_std_process_abort ASM
  信号死（shell 134）stdout `before\n`
  stderr 空；interp 两名均 rc134 + stderr
  `PANIC: code=134 abort\n`。
- 修复（提交 4eaffce）：emit_asm 共享
  `.Lsa_abort_die`——write(2, PANIC 整行 22B)
  后 kill(getpid,6)，信号被阻/忽略时兜底
  exit131（保 process_abort 旧形）；`abort:`
  与 `sa_std_process_abort:` 两标签 jmp 之
  （defined 自有实现不劫持）；"abort" 入
  builtin_externs 去 stub99。双名同程序
  helper 只发一份（定向实测）。
- pass-after 定向复测：两名 ASM 均 rc -6
  （信号死）、stdout `before\n`、stderr
  `PANIC: code=134 abort\n` 逐字同 interp；
  abort emit_c 对照 -6 同文。证据 jsonl
  后 3 行（含 cap 子集复核）。
- pin +2（test_asm_e2e）：asm abort text AB2
  abort / proc_abort——发射文锁（PANIC 文在、
  stub99 文不在）+ as/ld 运行锁 stdout/stderr
  逐字 + waitpid WSIGNALED Sys.sigabrt。
  pin 两修如实登记：首形 Sys.command shell
  信号诊断 "Aborted\n" 混入 stderr 文件
  （suite 首跑 1432/3，红名即两 pin + tls
  flaky）；改 waitpid 后比信号号 6 误判
  （OCaml 信号编号 Sys.sigabrt=-1，二跑
  1433/2 红名两 pin）；修后三、四跑两 pin
  均 ok。

## 2. 登记表（提交 d5891ef）

- KF-ABT-02 status 待实施批→已消除退役墓碑
  （review.retire「对应批落地退役墓碑」），
  gaps 更新 AB1/AB2 已实施、旧分叉形再现
  入未解释；KF-ABT-01 登记等价留存，
  gaps/last_seen 更新 AB2 实测形，exit 形
  134/-6 等价不退役（实测判定形不变）。
- counts entries/candidates/tombstones
  36/0/4→35/0/5，change_log 26→27（末条
  ruling_relay 84518），layers A23/B12/C5
  （全区计数不变），sha256
  46abfeef07b2120cb26ac82a49ca2b195066bd51
  bf36c6f235af8a9daa2befb7；validate ok
  violations []、check-view ok diffs []。
- harness 当前态断言同步终点（35/0/5、AQ 条
  6、C 层 entries 3、墓碑 5、change_log27
  末条 84518）：段一 S6/段二 T6/段三 U6
  全 PASS（证据三文件随重跑刷新 73/108/140
  行），gate（--expect 35,0,5、untested0、
  segment3 证据）ok 七项全 true。

## 3. 定向/语料子集与 suite 读数

- 语料相关子集定向复测（interp 对 emit_c）：
  abort_src interp 134/emit_c -6，stdout
  `before\n`、stderr PANIC 整行双端逐字同
  （登记等价形不变）；loud_cap_src（KF-CAP-04）
  interp rc0 `sendgt=0 sendn=8 wr=4\n` /
  emit_c rc1 send cap 文（登记等价形不变）。
  静默错值 0。478 全扫未跑：AB2 只动
  emit_asm+test，interp/emit_c 语料判定面
  零改动且子集形不变；全扫工具/语料副本
  不在本树（.tmp/m9 已不在），如实登记
  未验，不冒充全扫读数（mismatch 6 终点
  形以 mismatch9 RESULT + 本段子集为准）。
- suite 全量四跑（TMPDIR 指 .tmp/ab2/tmpdir，
  单跑约 8 分钟在 10 分钟上限内）：1432/3/0
  →1433/2/0（pin 两修过程，红名见 §1）→
  1434/1/0（红名 emit_c core_http_client，
  既往 flaky 族）→1434/1/0（红名 tls server
  asm 1302 mtls openssl，flaky 族）。名集
  总数 1435=1433+pin2，AB2 两 pin 后两跑
  均 ok；无一跑全绿，失败名均为既往 flaky
  族且逐跑轮换，与本段改动面（emit_asm
  abort 两名）无交叉，如实登记不冒充
  1435/0。suite4.log 1617 行 md5
  9e5080833ee5d466118b674fbf16bf34。

## 4. cap5 路线B规格设计（只设计，未实施）

三文件（DESIGN/PROBE-SPEC/本 RESULT）：
- DESIGN-ruili-c-cap5-route-b-20261223.md
  235 行 md5 f586ceb8fd80dbdb3474052f3d8bbb6d
  （提交 4b02ef2）：推荐 B5 五名同翻
  （send/sendto/write/read/recv interp 超界
  改 Runtime_error cap 文、rc1+stderr 与
  emit_c 逐字同），逐例五 hash 翻转后判定形、
  判定序（errno 形不翻：恰界/零长/read-write
  负 count/坏 fd/null/wild 文不变，fd 会传输
  探针镜像 emit_c 守卫）、影响面（pin 七名
  翻预期+综合例审计、登记表 CAP 五条退役
  35→30、语料预期 mismatch 6→1/match
  322→327/静默 0、兼容、ASM stub99 面不动、
  cap_in2/writev 不翻）、与 LQ 走 A 关系
  （翻转须 muse 新裁、两路线互斥）、风险
  与回退。**未实施、未翻规格**，现行 A
  登记等价不变。
- PROBE-SPEC-ruili-c-cap5-route-b-20261223.md
  150 行 md5 aa9fb694f3b01c086d87ea32fe3a783e
  （提交 611a431）：P-B1..P-B5 逐例、
  P-B6 不翻形、P-B7..P-B9 判定序/附带形、
  P-B10 pin 审计、P-B11 stderr 锁、P-B12
  语料/登记表、P-B13 回退。只写规格未运行。
- 待裁 BQ1-BQ6：BQ1 维持 A/B5/B4；BQ2 兼容
  口径；BQ3 fd 探针形；BQ4 sendto 判定序；
  BQ5 例 5 源码核源；BQ6 stderr 锁 pin。

## 5. 提交链与工作树

40366ea fail-before 证据 checkpoint、4eaffce
AB2+pin、d5891ef 登记表退役+harness、
4b02ef2 cap5 DESIGN+证据 after 行、611a431
cap5 PROBE-SPEC、772d504/ce44e26 pin 两修、
本 RESULT 收尾。除 .tmp/ab2/（探针源/二进制/
suite 原始日志，关键读数已落本文件与证据
jsonl）外工作树干净。未推送、未发 relay、
未改水位；待 watch 核推回读汇报 muse。
held 项（残项11/166/169/resweep99/ococ hello）
未碰。未验项：478 语料全扫（理由 §3）、
suite 全绿单跑（flaky 轮换，§3）、cap5
路线 B 全部探针（只规格，待 BQ 裁定）。

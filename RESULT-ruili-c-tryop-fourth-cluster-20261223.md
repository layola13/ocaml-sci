# RESULT ruili-c 第四簇 KF-NBR-03 Try 非 fallible 现形锁（2026-12-23）

依据 muse relay 84911「residual下一簇自选推进」、
85088「续下一簇」与用户主动推进令。基线
2330fc9a364cbb0e8414fdfa8de99080d6de3e16，分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design，开工
现读 HEAD/分支与基线一致，工作树仅既有 .tmp/ 与
sa_c_*.txt scratch（未入仓、未删）；仓内 AGENTS.md
与 shared_work_coordination SKILL 已读，磁盘 113G。
不推送、不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB、KF-LDN-01/02）。未用 --run-file 完整对拍；
ASM 面一律 native build-asm→as→ld。

**结论先行：KF-NBR-03「先探针锁现形」缺口闭合，
静默 0，闸过。**12 形三端实测 match 5/fork 5/
拒绝 2；fork 只在包裹函数非 fallible 且
status≠0 时出现（interp/ASM rc=status 无文，
emit_c 独走 sa_panic(status)），try4 pin 12 名
per-end 锁现形，full suite 1513/0。方向未翻：
C panic 与 interp/ASM 返 status 的取舍仍待 muse
PQ9 裁，登记邻面地位不变。附带发现 early_return
源行死形（fold_defs 尾空格致精确匹配恒假），
已 pin 锁拒绝现形并登记 gaps，启用待裁。

## 选型理由（登记表 29 条现读）

登记等价 14（ABT-01/PAN-01/SIG-01/TLS-01/
TMO-01..10）不翻；登记邻面 8（NBR-01..08）
方向均属 PQ7/PQ8/PQ9/信号邻面另议；待实施批
LDN-01/02 排残项24 后 held；flaky 边缘
TMO-11..14 只待复测触发；DIR-05 held 随166。
无可直接翻规格真闭合的簇；唯一有既有裁定方向
（PQ9 荐「先探针锁现形」，gaps 明示）且可单段
闭合的缺口是 NBR-03 现形无实测无 pin——登记表
原 shapes 为抽象形（interp rc0 fallible / C rc1
panic 文 / ASM rc0 返 status），与实测不符且
形变无报警。本簇闭合该缺口，剩余簇排序与裁决
问题清单见 §4。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2330fc9 | 478 全扫回归（match327/mismatch1 静默0） |
| probe | 7050181 | PROBE + 证据 before 12 行 |
| pin checkpoint | bb2dae8 | try4 12 名（suite 重启中断，未验标记） |
| pin+登记 | 0ffd729 | 登记表/harness 锚/证据 after 12 行，suite1513/0 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

lib 零改动；test/test_sci.ml +144 行；
known-fork-registry.json/.md、segment1/2/3 证据
（harness 重跑刷新）、try4 证据 24 行、
tools/known_fork_registry_harness.py 锚
change_log 32→33。

## 读数

- probe（12 形三端 rc/stdout/stderr 逐字节，
  status 源 sa_fs_read_file 缺失 status3）：
  match 5（fallible 包裹 tryop/trybare、成功
  tryop/trybare、fall helper+fall main）、
  fork 5（非 fallible 包裹 tryop/trybare、
  stdout 前缀形、非 fallible helper、fall
  helper+非 fallible main；interp=ASM rc3 无文
  stdout 前缀保留，emit_c rc131
  `PANIC: code=3 panic`）、拒绝 2
  （early_return ForbiddenSyntax、? 非
  fallible 值 FallibleContractMismatch，三端
  同文），silent 0。证据
  known-fork-registry-try4-evidence-20261223.jsonl
  24 行（before 12 + after-pin-lock 12，lib
  零改故形同）。详见
  PROBE-ruili-c-tryop-fourth-cluster-20261223.md。
- pin：try4 12 名全 ok（fork 5、match 5、
  拒绝 2），per-end 期望锁形，任一端漂移即红。
- full suite：日志 .tmp/try4/suite.log
  （1694 行，md5 2c0f124da00f7c689f24f284d6bc68f1）
  尾行原文 `1513 passed; 0 failed; 0 skipped`，
  单次 8m9.7s <10 分钟。基线 1500/1（tls flaky）
  +12 try4 =1512 名次、1513 全过（本跑 tls
  同名转绿，不冒认修复）。首跑因 /tmp 满
  （512M tmpfs suite scratch 堆积）中途
  Sys_error 终止、次跑服务重启中断（日志 502
  行无 FAIL），清自有 scratch 后第三跑得上
  读数；pin diff 先 checkpoint（bb2dae8）后
  重跑，符合家规。
- 登记表：KF-NBR-03 shapes 实测化（status3
  形）、gaps 更新现形已锁+early_return 死形、
  last_seen/ruling files 更新；entries/
  candidates/tombstones 29/0/12 不变，
  change_log 32→33（末条 tryop-fourth-cluster，
  85088），layers A24/B12/C5，registry_sha256
  62e0a43034b17f64024e032f549c9331a4c49e37b55
  0b8b57c9de1a27d5bbba4。validate（--probes）
  violations []、check-view diffs []、gate
  --expect 29,0,12 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/108/140，
  V-FAIL 0；U6 锚 change_log 32→33 同步）。
- 478 全扫未跑：lib 零改动，478 口径构造上
  不变，基线 match327/mismatch1/静默0 不冒认
  新扫读数。

## §4 剩余簇候选排序 + 裁决问题清单（待 muse 裁）

按「静默风险×可闭合性」排序，每簇一问带荐：

1. **PQ9 Try 非 fallible 方向**（NBR-03，
   现形已锁）：A emit_c 对齐 interp/ASM 返
   status（荐，二对一且 interp 为 oracle，
   改动仅 emit_c 两处 sa_panic→return status
   形，pin 期望同翻、条目退役）/ B interp+ASM
   对齐 C panic（改 oracle 语义面大）/ C 维持
   登记邻面。附带 early_return：启用与否
   （修 flattener 精确匹配一字）+ 非 fallible
   语义（interp VFallible(1)/C return 0/ASM
   裸跳不设 rax 三形须先统一，荐随 PQ9-A
   一并定：fallible status1、非 fallible 返 1）。
2. **PQ7 ASM 守卫面**（NBR-01 + KF-ASM-01
   墓碑 gaps）：heap 16MiB arena 帽、unicode
   len 帽、growvec new OOM 1217 无文、null/OOB
   SIGSEGV、malloc 负。问：另立段逐点对齐
   （荐先 heap 帽扩容评估+1217 补文两小点，
   SIGSEGV 守卫面维持登记）/ 全维持登记。
3. **KF-TLS-01 G5 emit_c 无 pin + tls flaky
   FQ1-FQ6**（DESIGN tls-flaky 已备）：问收口序
   A 登记+retry 双计数→B test 加固→C 代码竞态
   凭探针（荐同设计稿）；emit_c 端观测形随 B
   一并补。
4. **KF-PAN-01 SQ5 applicability 类级覆盖**：
   问 panic101 等价类是否明示类级覆盖
   （荐明示，consumer 判定面随之扩，须负形
   探针同段）。
5. **KF-TMO-06/07/08 G2 server 三例源码差异
   + TMO-14 例名未登记**：纯证据定位可自选
   小段闭合 gaps（无规格面），排 PQ 裁后或
   空档自取。
6. **abort/信号邻面**（NBR-02/04..08，PQ8）：
   维持登记（荐）/ 入段统一三端形。
7. held 不排：LDN-01/02 随残项24、DIR-05
   随166、残项11/21/24/25、inventory166/169、
   resweep99、ococ hello、27 备份、SAB。

## 未做 / 未验

- PQ9 方向未翻、early_return 未启用（待裁，
  §4.1）；478 全扫未跑（lib 零改，口径见上）。
- 未推送、未发 relay、未改水位；待 watch
  核推回读并汇报 muse。自有 scratch
  .tmp/try4/（probe 脚本/suite 日志/harness
  日志）保留未清，关键读数已落本文件与证据；
  既有 .tmp/ 与 sa_c_*.txt scratch 未动。

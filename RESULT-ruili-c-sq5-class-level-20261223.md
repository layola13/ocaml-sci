# RESULT ruili-c SQ5 类级覆盖（2026-12-23）

依据 muse relay 85892「裁:PQ7 heap帽评估先行;TLS FQ
按序;SQ5类级覆盖;PQ8维持登记。——muse」。PQ7/TLS FQ
已落地（基线 66f5a0455d8d7d8c44a4a4d06a97a22350369b18，
已推回读，suite1541/0，登记 28/0/13，change_log38），
本段 SQ5，PQ8 维持登记不动。分支
ruili-c-panic-residual-design，开工现读 HEAD/分支与
派单一致。前一 worker 超时中断于 harness 修复中途，
本段接管收尾，未重做已完成部分。不碰 held（残项
11/21/24/25、inventory166/169、resweep99、ococ
hello、27 备份、SAB）；全本机，不用 25027。

**结论：KF-PAN-01 panic101 明示类级覆盖落地。
applicability 仅检索→类级，ruling.class_level_
coverage=true、class_level_ruling_relay=85892；
类级归一只许落类形（查形门），class-shape 盲吞面
关闭，consumer hash 真实形自动类识别同门。probe
17 形 before 正形5 全 V-NONORM、N11 盲吞归一 →
after 正形5 归一、负形12 不归一，静默 0；pin
17/17；suite 1541/0；登记 28/0/13，change_log
38→39。lib 零改。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 66f5a04 | PQ7 heap 帽实施 RESULT（已推回读） |
| probe | d4833d1 | PROBE + 证据 before 18 行，正形5 fail-before、N11 盲吞现形、N12 V2-4 在位 |
| 实施1 | f1743ad | 类级查形门 _class_shape_diffs + consumer 自动类识别 + validate 机检 |
| 实施2 | 3a53d5d | 登记类级明示、shapes 真实形、gaps 残差三条、change_log39、视图重生成、证据 after 追加至 36 行 |
| 收尾 | 本 RESULT 提交 | harness 类级双面补完 + S6/T6/U6 证据锚同步 + 本文件 |

## 实施面

- 查形门（tools/known_fork_registry.py）：
  _class_shape_diffs 逐登记端核 rc/wait exact、
  stderr 规范前缀（登记文 + 前段）整行或带登记
  后缀形正则（interp 只许 ` (block <int> @ <int>
  + <int>)`，emit_c 只许规范文整行）；stdout 不比
  登记占位值，须各在场端逐字同，分叉即 diff。
  class-shape 兜底与 consumer 自动类识别同走此门，
  不落类形 V-NONORM 未解释并报警，不盲吞。
- consumer 判定面扩：hash 键新例双端落 panic101
  类形时自动按类级规则判定（corpus_runner 不设
  via/class）；已登记 hash 形变不被类规则兜底，
  键命中路径优先不变。
- validate 机检：applicability=类级只许登记等价
  条且须 ruling.class_level_coverage=true
  （V2-4），后缀形正则须可编译。
- 登记表：KF-PAN-01 shapes 占位文改真实形
  rc229、`PANIC: code=101 memory access out of
  bounds` 规范前缀 + interp block 后缀形正则；
  gaps 去 SG2 换残差三条（ASM SIGSEGV 面归
  KF-NBR-01 邻面不入本类、后缀数值不核真实
  block/off/width、stdout 只核各端同不核内容）；
  change_log 追加 sq5-class-level（85892），
  视图重生成。
- harness 收尾（本提交）：仅检索定版断言随 SQ5
  更新为类级双面——P-S3 类级明示锚、P-S5 面三
  新 hash 落类形归一、N-E1 落类形归一 + N-E1-负形
  不落类形不盲吞、P-T4 类级、P-T4-负形2 类级无
  coverage 拒、N-D2/N-D6 真实文正例、U4 新增
  N-E1-consumer 自动类识别正/负双面、U6 锚
  change_log39/85892。接管时 S5 面一 27/28 红：
  类级条 shapes.stderr 为规范前缀+可选后缀描述文，
  逐字喂回被查形门冻结；harness 新增
  materialize_eps 把类级描述文物化为真实形
  （有后缀正则端带 block 后缀、其余端规范文整行）
  后再喂，step5 面一与 entry_shape 同口径；
  lib/登记表未因此改动。

## 读数

- probe 17 形（正形 P1-P5、负形 N1-N12），证据
  known-fork-registry-sq5-evidence-20261223.jsonl
  36 行（before18+after18）13478 字节 md5
  fe92115281273d1038ea2925803edc9b。before：
  normalized1（仅 N11 类级副本盲吞）、
  expect_after_match11、silent_total0，正形5 全
  V-NONORM（仅检索不归一/consumer 未命中）。
  after：normalized5、expect_after_match17、
  silent_total0——正形5 归一-登记等价，负形12
  （前缀异/code102/一端 rc0/stdout 分叉/后缀
  垃圾/emit_c 带后缀/rc228/双端 rc0/consumer
  code105/consumer stdout 分叉/N11 全垃圾盲吞
  探针/N12 类级无 coverage V-REJECT）全不归一。
- pin 单独跑：probe after 17 形重跑，summary
  cases17/normalized5/expect_after_match17/
  silent_total0，rc0（日志 .tmp/sq5/logs/
  pin-after.log）。SQ5 无 suite pin 名新增
  （判定面在 tools/，suite 名集不变）。
- full suite：TMPDIR 指工作区 .tmp/sq5/tmp，
  日志 .tmp/sq5/logs/suite.log 尾行原文
  `1541 passed; 0 failed; 0 skipped`，rc0，
  7m45s <10 分钟；FAIL 逐名 0（grep FAIL 命中
  均为 ok 名含 fails loudly）。名集与基线
  1541 同（lib 零改、pin 名集不变），逐名合。
- 登记表：entries/candidates/tombstones
  28/0/13 不变，change_log 38→39（末条
  sq5-class-level，85892），registry_sha256
  cb2a7b0a23c37ad3afeedfe9bfe36ba90f24d6566aaf348bc32698280cb0db99。
  validate（--probes）ok violations []、
  check-view ok diffs []、gate --expect
  28,0,13 --untested 0 ok（默认口径与终点
  segment3 证据口径均 ok；segment1/2 证据含
  未跑归属行，untested0 口径不适用，未冒认）。
  harness S6/T6/U6 全 PASS（S1-S5、T1-T5、
  U1-U5 逐名 PASS），证据行 73/108/142，
  actual≠expected 逐行核 0（未跑归属行除外），
  md5 cc2f780cd56b0ef984341e7030f40720 /
  55bb23a65b5d4a0bb506a819eeea807d /
  cf2042ecd6aecb5bd5343eb9cddb3170。
- 478 全扫未跑，口径：478 是 interp 对 emit_c
  语料口径；本段 lib 零改，语料双端形不变，
  只扩 consumer/lookup 判定面——语料若含
  panic101 类形 mismatch，读数只会由未解释移
  入登记等价列，不产生新 mismatch 或静默；
  等价性由 probe 17 形 exact + harness 双面锁。
  未跑不冒认读数；语料定向亦未跑。

## 安全 / 性能 / 体积

- 安全：类级归一由盲吞改查形门——新 hash 须
  双端 rc229、stderr 规范前缀+block 后缀形、
  stdout 各端同才归一；stdout 分叉、rc 错位、
  前缀异、后缀垃圾全 V-NONORM 未解释，静默
  错值 0 为闸已守。残差明列 gaps 三条（见上）。
- 性能/体积：判定面 tools/ Python，逐例常数级
  正则核对；lib/产物零改，体积不变。

## 未做 / 未验

- PQ8 维持登记未动；478 全扫与语料定向未跑
  （口径见上）；ASM bounds SIGSEGV 面不入本类
  归一（KF-NBR-01 邻面登记）；后缀数值真实性、
  双端同错 stdout 不在本类判定面（gaps 明列）。
- 未推送、未发 relay、未改水位，待 watch 核推
  回读并汇报 muse。自有 scratch .tmp/sq5/
  （probe 脚本/logs/tmp）保留未清，关键读数已
  落本文件与仓内证据；既有 .tmp/ 与 sa_*.txt
  scratch 未动、未入仓。

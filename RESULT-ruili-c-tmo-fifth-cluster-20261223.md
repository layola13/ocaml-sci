# RESULT ruili-c 第五簇 KF-TMO G2/例名纯证据（2026-12-23）

依据 muse relay 84911「residual下一簇自选推进」、
85088「续下一簇」与第四簇 RESULT §4 排序第 5 项
「KF-TMO-06/07/08 G2 server 三例源码差异 +
TMO-14 例名未登记」。基线
772a2bcb700d4754800ba03b79e8eb02e542dda7，分支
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

**结论先行：G2 与例名两缺口闭合，静默 0，闸过。**
server 三例源码差异逐名定位（06 纯 auth
serve_pw/serve_pk、07 auth+channel serve×2、
08 单程无 supported），同名第四例 d5811000a8
match_stub 实证不继承登记；KF-TMO-14 例名定位
为语料 idx28 name 字面 `?` 的 cmpxchg 原例，
pin tmo5 1 名三端 rc0 锁现形，full suite
1514/0。方向未翻：timeout 登记等价/flaky 边缘
地位不变，ASM native rc235 PANIC107 为登记
shapes 外观测只记不翻。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 772a2bc | 第四簇 closure（suite1513/0，change_log33） |
| probe | d44d2eb | PROBE + 证据 before 5 行 |
| pin checkpoint | cc84bdd | tmo5 1 名（suite 待跑标记） |
| pin+登记 | 34176ad | 登记表/harness 锚/证据 after 5 行，suite1514/0 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

lib 零改动；test/test_sci.ml +14 行；
known-fork-registry.json/.md、segment1/2/3 证据
（harness 重跑刷新）、tmo5 证据 10 行、
tools/known_fork_registry_harness.py 锚
change_log 33→34。

## 读数

- probe（冻结语料 corpus.json md5
  41a2200a1f1a43a4c86ab19973bdd8d9，5 例三端
  2s 上限，详见
  PROBE-ruili-c-tmo-fifth-cluster-20261223.md）：
  06/07/08 interp timeout 双空、emit_c timeout
  weak-stub 刷屏（before 539677/522540/556983
  行/2s，after 563572/546100/552114 行，计数
  漂移不判量），C 端首行序与登记 canon_prefix
  逐字合，consumer 判定三例「归一-登记等价/
  timeout」silent_delta 0；ASM native 三例
  rc235 `PANIC: code=107 allocation size out
  of range` 一行响亮终止。第四例 d5811000a8
  三端 rc1 stdout `err\n`（match_stub）。
  KF-TMO-14 三端 rc0 双空（0.016/0.002/0.001s）。
  silent 0。证据
  known-fork-registry-tmo5-evidence-20261223.jsonl
  10 行（before 5 + after-pin-lock 5，lib 零改
  形同、刷屏行数漂移如实双记）。
- pin：tmo5 1 名 ok（suite 日志 975 行
  `ok   tmo5 cmpxchg 9167 three-end rc0`），
  原例源码三端逐字锁；server timeout 形不可
  入 suite，静态差异/前缀序以 PROBE/证据/
  登记 gaps 锁，形变由 478 全扫+consumer
  判定报警（形变即 V-NONORM+V-FREEZE）。
- full suite：日志 .tmp/tmo5/suite.log（1695 行，
  md5 b3145b0ebe18a50231ebc567242a6524）尾行
  原文 `1514 passed; 0 failed; 0 skipped`，
  单次 7m59.875s <10 分钟（基线 1513/0 +1 tmo5）。
- 登记表：KF-TMO-06/07/08 gaps G2 改已定位
  逐名差异+ASM 观测注，KF-TMO-14 gaps 例名改
  已定位（idx28 name=`?`、cmpxchg 原例、pin
  名），last_seen/ruling files 更新；entries/
  candidates/tombstones 29/0/12 不变，
  change_log 33→34（末条 tmo-fifth-cluster，
  85088），layers A24/B12/C5，registry_sha256
  3814cf08f2690682dc6da8c3d28e9ea65499f754d18
  48196c9e57e1ab0c3cd07。validate（--probes）
  violations []、check-view diffs []、gate
  --expect 29,0,12 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/108/140，
  V-FAIL 0；U6 锚 change_log 33→34 同步）。
- 478 全扫未跑：lib 零改动，478 口径构造上
  不变（match327/mismatch1/静默0 基线不冒认
  新扫读数）；本段 5 例定向对拍即其 timeout
  面子集实测。

## §4 剩余簇候选排序 + 裁决问题清单（待 muse 裁）

第四簇 §4 第 5 项（本簇）已闭合，其余不变，
按「静默风险×可闭合性」排序，每簇一问带荐：

1. **PQ9 Try 非 fallible 方向**（NBR-03，
   现形已锁）：A emit_c 对齐 interp/ASM 返
   status（荐）/ B interp+ASM 对齐 C panic /
   C 维持登记邻面。附带 early_return 启用与
   非 fallible 语义（荐随 PQ9-A 一并定）。
2. **PQ7 ASM 守卫面**（NBR-01 + KF-ASM-01
   墓碑 gaps）：heap 16MiB arena 帽、unicode
   len 帽、growvec new OOM 1217 无文、null/OOB
   SIGSEGV、malloc 负。问另立段逐点对齐
   （荐先 heap 帽扩容评估+1217 补文两小点）/
   全维持登记。本簇 ASM server rc235 PANIC107
   观测可入此面一并议（weak-stub 返值致 alloc
   越界响亮终止，非静默）。
3. **KF-TLS-01 G5 emit_c 无 pin + tls flaky
   FQ1-FQ6**：问收口序 A 登记+retry 双计数→
   B test 加固→C 代码竞态凭探针（荐同设计稿）。
4. **KF-PAN-01 SQ5 applicability 类级覆盖**：
   问 panic101 等价类是否明示类级覆盖
   （荐明示，须负形探针同段）。
5. **abort/信号邻面**（NBR-02/04..08，PQ8）：
   维持登记（荐）/ 入段统一三端形。
6. held 不排：LDN-01/02 随残项24、DIR-05
   随166、残项11/21/24/25、inventory166/169、
   resweep99、ococ hello、27 备份、SAB。

## 未做 / 未验

- PQ9/PQ7/TLS/PAN-01/abort 邻面未翻（待裁，
  §4）；478 全扫未跑（lib 零改，口径见上）；
  ASM server PANIC107 根因未深挖（登记面外
  观测，入 §4.2 议）。
- 未推送、未发 relay、未改水位；待 watch
  核推回读并汇报 muse。自有 scratch .tmp/tmo5/
  （probe 脚本/suite 日志/harness 日志/5 例
  构建产物，刷屏 stderr 已删）保留未清，关键
  读数已落本文件与证据；既有 .tmp/ 与
  sa_c_*.txt scratch 未动。

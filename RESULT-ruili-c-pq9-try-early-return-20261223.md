# RESULT ruili-c PQ9 Try 非 fallible + early_return 实施（2026-12-23）

依据 muse relay 85701「PQ9裁决:emit_c对齐
interp/ASM返status,early_return一并定」与第四簇
RESULT §4.1 荐案 A（一致）。基线
9ee9b9424c9a8becaacd6ae56d2da61cf844b3f2
（第五簇头，已推回读），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
前一 worker 超时停在实施 checkpoint d37650d
（probe after 已落、suite 未跑、pin 草稿未提交），
本段接管收尾：审 pin、复跑 probe、pin 单独跑
后 checkpoint、full suite、登记表退役、478 全扫。
仓内 AGENTS.md 已读，磁盘 113G。不推送、不发
relay、不改水位（待 watch 核推回读汇报 muse）；
不碰 held（残项11/21/24/25、inventory166/169、
resweep99、ococ hello、27 备份、SAB、LDN）。
禁用 --run-file；ASM 面 native build-asm→as→ld。

**结论先行：PQ9 实施闭合，静默错值 0，闸过。**
emit_c 非 fallible Try 由 sa_panic(status) 改
frame_pop 后 return status，与 interp/ASM 对齐
（rc=status、无 panic 文、stdout 前缀保留）；
interp 非 fallible 包裹返 plain VInt status，
消 VFallible 泄漏（t13 调用方算术 41→44 三端同）；
early_return 启用（flattener classify_direct
trim 后匹配，`early_return <arg>` 仍拒）：
fallible status 1、非 fallible plain 返 1 三端同
（emit_c return 1、interp VInt 1、ASM rax=1/rdx=0
后跳 ret，旧裸跳不设 rax 已修）。probe 21 形
fail-before match15/fork6/静默0 → after 21/21
match 静默0；pin 21 名；full suite 1523/0；
KF-NBR-03 退役墓碑，登记 28/0/13；478 全扫
已跑 match327/mismatch1 静默0。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9ee9b94 | 第五簇 closure（已推回读） |
| probe | 8fca3a8 | PROBE + 证据 before 21 行，match15/fork6/静默0 |
| 实施 checkpoint | d37650d | emit_c/interp/ASM/flattener 四处 + 证据 after 21 行（未跑 suite） |
| pin checkpoint | 74b8407 | try4/pq9 pin 21 名，单独跑 21/21、probe 复跑 21/21 后提交，suite 待跑标记 |
| pin+登记 | b9d3df9 | suite1523/0、KF-NBR-03 退役 28/0/13、change_log35、478 证据 gz、harness 锚 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

lib 改动（d37650d）：lib/emit_c.ml Try_op/
Try_bare 非 fallible 分支 return status、
Early_return 非 fallible return 0→1；
lib/interp.ml Try_op/Try_bare/Early_return
非 fallible 返 plain VInt；lib/emit_asm.ml
Early_return rax=1/rdx=0；lib/flattener.ml
early_return trim 匹配。test/test_sci.ml pin
+65/-29 行（74b8407）。

## 读数

- probe（21 形三端 rc/stdout/stderr 逐字节，
  status 源 sa_fs_read_file 缺失 status3）：
  fail-before match 15/fork 6/静默 0（t1/t2/
  t7/t8/t9 emit_c rc131 PANIC、t13 interp41/
  ASM44/emit_c131、early 死形三端同拒）；
  after 21/21 match、静默 0。本段接管复跑
  （.tmp/pq9/probe.py verify）SUMMARY
  match=21 fork=0 silent=0，与仓内证据
  known-fork-registry-pq9-evidence-20261223.jsonl
  after 21 行逐行一致。证据共 42 行
  （before 21 + after 21）。
- pin：try4 原 12 名中 fork 5 名改 pq9 match
  期望、early_return 死形拒改启用形，新增
  t13 算术形 + early 8 形 + arg 拒形，共
  21 名（19 try4_all 三端 + 2 expect_trap）。
  先抽块单独编译跑（.tmp/pq9/pin_only，
  不入仓）21 passed/0 failed 逐字核名，
  checkpoint 提交（74b8407）后再进 full suite；
  suite 日志内 21 名全 ok。
- full suite：日志 .tmp/pq9/suite.log
  （1704 行，md5 7e890dcc8314f48ae34a55d8944d2389）
  尾行原文 `1523 passed; 0 failed; 0 skipped`，
  rc0，单次 489s（8m9s）<10 分钟，FAIL 逐名
  0（tls mtls flaky 族 KF-TLS-01 本跑未现红，
  不冒认修复）。基线 1514/0 + pin 净增 9
  （21-12）=1523，逐名合。
- 登记表：KF-NBR-03 退役墓碑（status 已消除、
  closure_relay 85701、shapes emit_c 实测化
  rc3、gaps 记旧 fork/死形再现入未解释、
  墓碑区 id 排序位），entries/candidates/
  tombstones 29/0/12→28/0/13，change_log
  34→35（末条 pq9-try-early-return，85701），
  layers A24/B12/C5 不变（B 层 entries 12→11），
  registry_sha256 5507f0c3e1560207eefe5036332
  d95e5d57116600dc3290e43c68615286f3eb6。
  状态分布：登记等价 14/登记邻面 7
  （NBR-01/02/04..08）/待实施批 2/flaky 边缘 4/
  held 随166 1。validate（--probes）
  violations []、check-view diffs []、gate
  --expect 28,0,13 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/107/139，
  V-FAIL 0；锚同步 28/0/13、change_log35、
  B 层 entries11、tombstones13）。
- 478 全扫**已跑**（lib Try/early 语义变，
  按 probe 计划跑全扫）：同 pan3 口径
  corpus.json 475（md5 41a2200a…）+examples 3，
  interp run 对 build-c+cc，单例 5s、4 并发，
  92.4s。match 327/mismatch 1/emit_reject 115/
  match_stub 18/stub_surface 7/timeout 10，
  静默 0；唯一 mismatch KF-ABT-01 登记等价，
  consumer 判定 mismatch 面登记等价1/未解释0、
  timeout 面登记等价10/未解释0。逐名对照
  pan3 全扫（2330fc9）：cat/rc/stdout 差 0，
  stderr 差 3 例均为 timeout server_src
  stub 刷屏量（aa9be8cd9b/561a74df1f/
  ca81c6fbd7），非 PQ9 面。证据
  known-fork-registry-corpus478-pq9-evidence-
  20261223.jsonl.gz 入仓（12 行，gz 811,491
  字节 md5 5f5a9cb5f57d2ea7be4d9f6efc4d0009，
  解压与原文 208,652,781 字节 md5
  8ede5b9c2bf41475c4a7f00116fd17fd 一致）；
  原始 sweep.jsonl 在 .tmp/corpus478-pq9/
  （209,025,239 字节，scratch 保留未清）。

## §4 剩余簇候选排序 + 裁决问题清单（待 muse 裁）

第四簇 §4 第 1 项 PQ9 已闭合（85701），
其余按「静默风险×可闭合性」排序，每簇一问带荐：

1. **PQ7 ASM 守卫面**（NBR-01 + KF-ASM-01
   墓碑 gaps）：heap 16MiB arena 帽、unicode
   len 帽、growvec new OOM 1217 无文、null/OOB
   SIGSEGV、malloc 负。问另立段逐点对齐
   （荐先 heap 帽扩容评估+1217 补文两小点，
   SIGSEGV 守卫面维持登记）/ 全维持登记。
2. **KF-TLS-01 G5 emit_c 无 pin + tls flaky
   FQ1-FQ6**：问收口序 A 登记+retry 双计数→
   B test 加固→C 代码竞态凭探针（荐同设计稿）；
   emit_c 端观测形随 B 一并补。
3. **KF-PAN-01 SQ5 applicability 类级覆盖**：
   问 panic101 等价类是否明示类级覆盖
   （荐明示，consumer 判定面随之扩，须负形
   探针同段）。
4. **abort/信号邻面**（NBR-02/04..08，PQ8）：
   维持登记（荐）/ 入段统一三端形。
5. held 不排：LDN-01/02 随残项24、DIR-05
   随166、残项11/21/24/25、inventory166/169、
   resweep99、ococ hello、27 备份、SAB。

## 未做 / 未验

- 未推送、未发 relay、未改水位；待 watch
  核推回读并汇报 muse。478 全扫已跑（读数
  见上），ASM 面不在 478 口径内（interp 对
  emit_c），ASM 形由 probe/pin 三端锁。
- 自有 scratch .tmp/pq9/（probe 脚本/verify、
  pin_only、suite/harness 日志）与
  .tmp/corpus478-pq9/ 保留未清，关键读数已落
  本文件与仓内证据；既有 .tmp/ 与 sa_c_*.txt
  scratch 未动、未入仓。

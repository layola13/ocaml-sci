# RESULT ruili-c 478 语料全扫回归复核（2026-12-23）

muse relay 84841 原派：「cap5完工收到。下一段:478
语料全扫回归复核match327/mismatch1预期,静默0为闸,
完工报读数。——muse」工作区
~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
d3707e32ce8b11b8aac58d83ac21d3b9e7ea361e（开工现读
HEAD/分支一致、工作树除 .tmp/ 外干净、磁盘 113G；
已读 shared_work_coordination SKILL 与仓内
AGENTS.md）。不推送、不发 relay、不改水位（watch
核推回读汇报）；不碰残项11/inventory166/169/
resweep99/ococ hello/SAB/27 备份；lib/test 零改动。

**结论先行：预期成立，静默错值 0，闸过。**第二跑
478 全扫 match 327/mismatch 1/timeout 10，与预期
327/1 逐项合；唯一 mismatch 为 abort 登记等价形，
判定未解释 0（mismatch 面与 timeout 面均 0）。
第一跑 match 325/timeout 12，差 2 例均为 timeout
面负载 flaky（逐名见 §3），非真缺陷、非静默；
两跑读数全列，不取舍凑数。

## 1. 方法与口径

同 P-K6/mismatch9 锚口径：冻结语料 corpus.json
475 例（md5 41a2200a1f1a43a4c86ab19973bdd8d9，
本树副本取自残项23 树 .tmp/r23 同 md5 文件，
cap5 段登记的「语料不在本树」由此补齐）+examples
3 例（hello/fib/vtable）=478；interp run 对
build-c+cc（-std=c99 -O1 -lm），exit/stdout 逐字
分类（match/match_stub/stub_surface/mismatch/
emit_reject/cc_fail/timeout，stub 以 C 端
unimplemented extern 诊断判定，同 r23 sweep.py），
单例 5s 超时、4 并发。开跑前 dune build 无-op
（二进制与基线头一致）。mismatch/timeout 例经
known_fork_consumer 正式判定（stderr 全文入形、
信号死 rc null/wait "-6"、timeout wait
"timeout"）。静默口径：双端 rc0 且 stdout 分叉。
证据 known-fork-registry-corpus478-evidence-
20261223.jsonl.gz 入仓（35 行：1 汇总+两跑逐例；
原文 411,898,964 字节 md5
7d9ee9873b5ec0e5158dd60564e72bf8、sha256
49ee977ab9c87d050ab2662146ccaa774d791e28216af
63ac7f15474e826bf7c；gz 1,600,644 字节 md5
80751ec98454f1533c89779dac7d9864，gzip -dc 解压
md5 与原文一致、gzip -t 过，校验口径见 §5）；
原始
sweep.jsonl 在 .tmp/corpus478/（scratch，关键
读数落本文件与证据）。

## 2. 全扫读数与对照

| 类 | mismatch9 锚 124aaac | 第一跑 102.2s | 第二跑 90.3s |
|---|---|---|---|
| 总数 | 478 | 478 | 478 |
| match | 322 | 325 | **327** |
| mismatch | 6 | 1 | **1** |
| emit_reject | 115 | 115 | 115 |
| match_stub | 18 | 18 | 18 |
| stub_surface | 7 | 7 | 7 |
| timeout | 10 | 12 | 10 |
| cc_fail/buildc_fail | 0/0 | 0/0 | 0/0 |
| 静默错值 | 0 | 0 | 0 |

判定对账（consumer count_export）：第二跑
mismatch 面登记等价 1/未解释 0/登记非等价 0/
held 0/flaky 边缘 0/静默 0；timeout 面登记等价
10/未解释 0/held 0/静默 0；suite 面全 0。
第一跑 timeout 面登记等价 10/未解释 2（§3 两例），
mismatch 面同第二跑。登记表 entries/candidates/
tombstones=30/0/10、change_log 28、layers
A23/B12/C5，validate ok violations []、
check-view ok diffs []、gate --expect 30,0,10
--untested 0 ok，sha256
00bebcb61dd070a06565da8d7a0e6c2b336d73aa42591e04
af4fe8cdcdba791a（与 cap5 段同，未改表）。
held 列现状：判定 held 列两面均 0；登记表状态
分布 登记等价 14/登记邻面 8/待实施批 4
（KF-ASM-01、KF-LDN-01/02、KF-PAN-02）/
flaky 边缘 3（KF-TMO-11/12/13）/held 随166 1
（KF-DIR-05），本段未动。

## 3. 逐名转化账与差因

- cap5 五名 mismatch→match（B5 五名同翻
  d3707e3 的转化，322→327 的全部增量）：
  KF-CAP-01 f043b8a771 send、KF-CAP-02
  0a2362ff5e sendto、KF-CAP-03 a33df6abe4
  write、KF-CAP-04 20b9cc63b3 loud_cap_src
  (send)、KF-CAP-05 9d8c7d5e5b recv 负 len，
  两跑均双端 rc1、stdout 空、stderr
  `error[Runtime]: <名>: length past buffer
  bound` 逐字同。墓碑 KF-CAP-01..05 未被触发
  （旧分叉形未再现）。
- AB2（c41273f，ASM abort 两名真补齐）对本语料
  面（interp 对 emit_c）无类转化：KF-ABT-02 已
  退役墓碑，语料 mismatch 构成不变；其效果在
  ASM 面，不在本扫口径内冒认。
- 唯一 mismatch：KF-ABT-01 d49c0efa46
  abort_src，interp rc134/C 信号死 -6，stdout
  `before`、stderr `PANIC: code=134 abort`
  双端逐字同，exit 形分叉为登记等价（判定
  登记等价/mismatch），非 held、非真缺陷。
- 第一跑 timeout +2 差因（第二跑均 match）：
  29755ec96b（@const repeat:1073741824，
  KF-TMO-11 flaky 边缘登记）与 9167d8f1f9
  （cmpxchg 小例，未登记）均为 interp 单端
  5s 超时、C 端 rc0。单例复跑定性：9167 三跑
  0.01–0.02s rc0，29755 三跑 0.5–1.5s rc0，
  均为负载下 4 并发超时（当跑 load avg ~2），
  非挂死、非静默（stdout 双空）。判定第一跑
  两例入未解释列（29755 命中 flaky 边缘条目
  V-NONORM+V-FREEZE 不归一、9167 无登记
  V-NONORM），如实登记不改表对齐；9167 是否
  登记 flaky 边缘待 muse 裁，本段不自登
  （后续 muse 84911 已裁登记，见 §5；本节为
  全扫时点记录，不回改）。

## 4. 提交与工作树

本 RESULT+证据一提交收尾（lib/test 零改；登记表
改动为 §5 的 84911 登记）。自有 scratch
.tmp/corpus478/（语料副本/sweep 原始读数/脚本）
保留未清，关键读数已落本文件与证据；.tmp/ab2/
为既有 scratch 未动。未推送、未发 relay、未改
水位；待 watch 核推回读汇报 muse。
未验项：suite 全量（本段只派语料全扫，cap5 段
suite 1441/1 tls flaky 读数未复跑）、ASM 面
语料（不在 478 口径内）。

## 5. 落地修复：证据 gzip + 9167 flaky 登记（muse 84911）

muse relay 84911：「裁决9167登记flaky边缘。478
全扫match327/mismatch1静默0收到,推送重试回读
报落地。下一段:residual下一簇自选推进。——muse」
478 读数不变（match327/mismatch1/静默0）。

推送失败根源与修复：本地头 30ee3da 含证据原文
jsonl 411,898,964 字节（35 行含逐例全文），超
GitHub blob 上限，Git Data API POST 反复 write
timeout（四次+重试一次）。修复：原文 jsonl 移出
提交（本地保留 .tmp/ 未删），改
known-fork-registry-corpus478-evidence-
20261223.jsonl.gz（1,600,644 字节，md5
80751ec98454f1533c89779dac7d9864）入仓；解压
校验 gzip -t 过、gzip -dc md5
7d9ee9873b5ec0e5158dd60564e72bf8 与原文 md5
一致，原文 sha256
49ee977ab9c87d050ab2662146ccaa774d791e28216af
63ac7f15474e826bf7c。amend 后相对远端 d3707e3
的 diff 不含 412MB blob。

9167 登记：新增 KF-TMO-14（layer A、class
timeout、hash 9167d8f1f9、name flaky边缘4、
status flaky 边缘、cause flaky 测试形、review
stale=2/consecutive_red=3 同 KF-TMO-11..13、
ruling dispatch 84841/ruling 84911、证据锚本
RESULT 与证据 .gz）。登记形为实测形 interp
单端 timeout/C 端 rc0 双空（证据第一跑逐例、
§3 单例复跑三跑 0.01–0.02s rc0、第二跑
match；cmpxchg 小例，证据名 ? 未登记例名），
与 KF-TMO-11..13 双端 timeout 形不同，如实
标 gaps 不冒充。change_log 增一条
corpus478-flaky/增/KF-TMO-14/84911。

计数变化：entries/candidates/tombstones
30/0/10→31/0/10，change_log 28→29，layers
A23/B12/C5→A24/B12/C5，flaky 边缘 3→4
（KF-TMO-11/12/13/14），登记表 sha256
00bebcb6…→f0db92a127b3ea814c032b349049bd5da
8d4dfe6376003143c4238b2aa9868ce。视图
known-fork-registry.md 已重生成。harness
当前态锚同步（31/0/10、A24、VQ7 条 5、
change_log29 末条 84911），segment1/2/3 证据
随跑刷新。

验证全 PASS：validate（--probes）violations
[]、generate、check-view diffs []、gate
--expect 31,0,10 --untested 0 ok；harness
S6/T6/U6 全 PASS（证据行 73/108/140）；
KF-TMO-14 定向判定：实测形归一-flaky 边缘/
timeout、retry 转绿归一-flaky 边缘、形变
（emit_c 响亮）V-NONORM+V-FREEZE 未解释、
静默构造硬门 V-NONORM silent_delta 1 不放行；
登记前同形 V-NONORM 未解释（§3 第一跑判定
与此一致，不回改历史读数）。lib/test 零改。

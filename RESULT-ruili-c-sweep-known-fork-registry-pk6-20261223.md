# RESULT ruili-c P-K6 重锚全扫+suite/语料实测（2026-12-23）

muse relay 84088 派单原文：「派P-K6重锚全扫+suite/语料实测,叠042eaa9,推回读报结果。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
042eaa9f6c548ded81abefbc9bdbbf6471cda727
（开工现读 HEAD/分支一致、工作树干净、磁盘
113G 可用）。重锚先行落盘提交 6f3be02
（REANCHOR-...-pk6-20261223.md，GM-K6③/
YQ6 必备字段齐：当时 mismatch 构成/timeout
构成/suite 锚/静默数/开关状态/对账口径，
旧锚 mismatch9/suite1428 只作时点对照）。
全扫证据提交 9979c41。本 RESULT 为收尾提交。
不推送、不发 relay、不改水位（watch 核推
回读汇报）；不碰残项11/166/169/resweep99/
ococ hello/SAB；lib/test/bin 零改动。

**结论先行：语料/suite 实测读数与重锚预期
一致（mismatch 9 同集、suite 1428/0 同名集、
静默错值 0），但 P-K6 登记表判定对账不过**
——mode=on 判定 mismatch 面未解释 9/9、
timeout 面未解释 6/10（登记等价仅 4），
与 P-K6 原文预期（未解释 0、等价列
cap5+abort1、timeout 基集10/边缘3 分列）
差 15 例。按 XQ8/GM-RB：回退开关不移除、
保持默认 off（已确认切回态，见 §4），
不调表、不改期望，停报 muse 定性。
差因逐项可解释（§3），非新静默缺陷：
登记形为抽象占位文、timeout 登记形为
双端 timeout 而实测多为单端 timeout。

## 1. suite 实测

dune build 后 test_sci.exe 全量（473.98s，
上限 10 分钟内）：**1428 passed / 0 failed /
0 skipped**，exit 0。名集对残项23 suite.log
逐行 diff（ok/FAIL/SKIP 行排序）：**+0/-0
完全同集**（含 tls mtls 名本跑 ok，与旧锚
同，不冒认修复）。suite.log 1609 行 md5
a00514828ec1475860059e633bc33d8a（.tmp/pk6/，
关键读数落本文件）。与重锚预期差 0：
lib/test/bin 对 fb4ecee 零 diff 之推论成立。

## 2. 语料全扫实测（478 例）

口径同 r18/r20/r22/r23 sweep：corpus.json
475 例（md5 41a2200a1f1a43a4c86ab19973bdd8d9，
与残项23 树同文件）+examples 3 例=478；
interp run 对 build-c+cc（-std=c99 -O1），
exit/stdout 逐字，单例 5s 超时，4 并发，
elapsed 90.4s。读数：**match 319、
mismatch 9、emit_reject 115、match_stub 18、
stub_surface 7、timeout 10、cc_fail/
buildc_fail 0、静默错值 0**（双端 rc0 且
stdout 分叉例数=0，硬门过）。

对旧锚逐项差（可解释）：
- mismatch 9 逐名/hash 与旧锚**同集**
  （abort d49c0efa46、cap f043b8a771/
  0a2362ff5e/a33df6abe4/20b9cc63b3/
  9d8c7d5e5b、DIR 0222a233a8/ede20be5ee/
  aa9973f338），双端 rc 形逐例同旧锚。
- timeout 12→10、match 317→319：边缘
  29755ec96b、9127ab8fd9 本跑双端 rc0
  输出同转 match（flaky 边缘面跑间漂移，
  重锚已预登记此形）；基集 10 例本跑
  全部 timeout，边缘 3 例本跑 0 例 timeout
  （2f386f544b 亦 match）。timeout 面
  当跑构成=基集 10/边缘 0。
- 其余类计数与旧锚逐项同。

## 3. 登记表判定对账（mode=on/shadow/off）

mismatch/timeout 19 例逐例经 consumer
judge（stderr 全文入形、wait 信号形双记）：
count_export mismatch 面未解释 9/登记等价 0/
非等价+held 0/flaky 0/静默 0；timeout 面
未解释 6/登记等价 4/flaky 0/静默 0；suite 面
全 0。shadow 面 19 例全「影子面-不入计数」、
off 面 19 例全「未判定-回退开关off」，三面
行为与 XQ8 口径同。证据
known-fork-registry-pk6-evidence-20261223.jsonl
20 行（1 汇总+19 逐例）md5
47e0b05ab66f89a991c572831bb2d643。

逐例判定与差因：
- 登记等价 4（timeout 双端同超时且 stderr
  双空，登记形逐字合）：KF-TMO-01
  45cf214bd6、KF-TMO-02 b379df7654、
  KF-TMO-03 e4bc24474d、KF-TMO-09
  856b063763。
- V-FREEZE stderr_text 7：KF-ABT-01
  d49c0efa46（登记 interp stderr「abort文」
  vs 实测「PANIC: code=134 abort\n」）；
  KF-DIR-01/02/03（登记「响亮」vs 实测
  closedir/readdir 响亮全文，DIR-01 emit_c
  另有 munmap_chunk 文）；KF-TMO-06/07/08
  server_src（登记 stderr 空 vs 实测
  weak-stub 诊断文）。rc/wait/stdout 形均合，
  仅 stderr 登记文为抽象占位不合实测全文。
- V-FREEZE stderr_text+stdout 4：KF-CAP-01..04
  （登记 interp stdout「截余界短传输」、
  emit_c stderr「<名> cap: length past buffer
  bound」vs 实测 stdout 逐例原文、stderr
  「error[Runtime]: <名>: length past buffer
  bound\n」）。响亮形本身同旧锚，无静默。
- V-NONORM 候选 1：KF-CAP-05 9d8c7d5e5b
  候选命中不归一（VQ8 既定，P-K6 原文
  等价列含 cap5 与此口径差重锚已登记）。
- V-FREEZE rc/wait(+stdout) 3：KF-TMO-04
  acfa451075、KF-TMO-05 ad9bab9cfa、
  KF-TMO-10 b035b476ae 均为 interp 单端
  timeout、emit_c 正常返回（rc0/0/8），
  登记形为双端 timeout（rc null/wait
  timeout 双端），单端形无登记覆盖。

即对账差 15=抽象登记文不合实测全文 11
（stderr 7+cap 双字段 4）+候选不归一 1+
timeout 单端形未登记 3。判定逻辑按盘上
口径执行无误放行（未解释宁严勿松），
但 P-K6 预期列（未解释 0/等价 cap5+abort1/
held 分列）未达成，**对账不过**。修法属
新面（登记形实测文化/单端 timeout 形/
候选转正/DIR held 列呈现）须 muse 裁，
本段不现场改表、不改期望冒充通过。

## 4. 回退开关处置（XQ8）

对账不过 → 开关不移除。现状确认：
tools/corpus_runner.py --known-fork-mode
off/shadow/on 在位、默认 off；consumer
mode=off 不判定。本段判定仅在全扫脚本内
以 on/shadow 产证据，未改任何默认态，
即已处切回（off）态，无需回滚动作。
移除条件（对账通过证据+muse 确认双签
YQ7）未满足，开关保留。

## 5. 条数与工作树

entries/candidates/tombstones 全程 39/1/0
不变（validate ok、violations 空、sha256
2ed58d8ec4e6ff6125af9208c8af148ebbe150da
8ddd3bd7f6a9da9e5f65cbc5，change_log 20
未追加——对账不过不写移除/定版记录）。
提交链：6f3be02 重锚、9979c41 全扫证据、
本提交 RESULT。除 .tmp/pk6/（suite.log/
sweep.jsonl/sweep.log/脚本/语料副本，
关键读数已落盘）外工作树干净。未推送、
未发 relay、未改水位；待 watch 核推回读
汇报 muse。held 项未碰。

## 6. 待 muse 定性

P-K6 对账不过定性请裁：登记形抽象文
（abort文/响亮/截余界短传输/cap 文形）
是否以实测全文回填登记表（带裁定号
change_log）、timeout 单端形是否补登记
组合、KF-CAP-05 候选与 DIR held 列呈现
口径是否按 P-K6 原文修正；裁后重跑
P-K6 对账，开关移除仍待对账通过+muse
确认。静默错值 0、suite/语料读数本身
无新缺陷信号。

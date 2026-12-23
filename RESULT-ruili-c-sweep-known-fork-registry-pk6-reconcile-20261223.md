# RESULT ruili-c P-K6 对账四法（2026-12-23）

muse relay 84169 裁定原文：「裁定:四法全做登记形实测
文化+单端补登记+KF-CAP-05转正+held列呈现,叠471b0fe,
重跑对账至未解释0,推回读报。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
471b0fe4ec4b80a75f1f29208a425b9b1dd77a5a（开工现读
HEAD/分支一致、磁盘 113G 可用；未跟踪 .tmp/ 查清为
P-K6 scratch（suite.log/sweep.jsonl/语料副本/脚本/
sweep 产物），关键读数已落 P-K6 RESULT，本段对账
复用其 sweep 产物后清理，不提交）。
不推送、不发 relay、不改水位（watch 核推回读汇报）；
不碰残项11/166/169/resweep99/ococ hello/SAB；
lib/test/bin 对 471b0fe 零 diff（git diff 实测空）。

**结论先行：四法全做，对账重跑未解释 15→0。**
mismatch 面：登记等价 6（cap5+abort1）/登记非等价 1
（DIR-03 aa997）/held 2（DIR-01/02）/未解释 0/静默 0；
timeout 面：登记等价 10/未解释 0/静默 0。列构成与
P-K6 原文预期逐项合。回退开关仍保留默认 off
（移除待对账证据+muse 确认双签 YQ7，本段不自判移除）。

## 1. 法一 登记形实测文化（提交 d2bdd66）

11 例抽象登记文回填 P-K6 实测全文，不改期望、
不放宽判定（形变仍 V-NONORM+V-FREEZE，负向核验 §5）：
- KF-ABT-01：interp stderr「abort文」→
  「PANIC: code=134 abort\n」。
- KF-CAP-01..04：interp stdout「截余界短传输」→逐例
  实测原文（send/sendto 同形 n=8,8…、write
  abcdr=4…、loud_cap sendgt=0…）；emit_c stderr
  「<名> cap: length past buffer bound」→实测全文
  「error[Runtime]: <send/sendto/write>: length past
  buffer bound\n」（含尾换行）。G5 缺口随文锁消除。
- KF-DIR-01..03：interp stderr「响亮」→实测全文
  （closedir/readdir no DIR source…\n）；DIR-01
  emit_c stderr 空→「munmap_chunk(): invalid
  pointer\n」。
- KF-TMO-06/07/08 server_src：emit_c stderr 登记空，
  实测为 weak-stub 诊断文时序相关重复（本机复测
  5s 约 239MB，重复计数随时长漂移），全文不可登记
  ——此为例外登记说明：按既有 C3-3 前缀形登记实测
  确定性前缀原文（TMO-06/07 前 6 行、TMO-08 前 3 行，
  逐字）+ allow_fields 增 stderr_prefix；前缀变仍
  冻结（§5 负向核验），非新放宽口径。

## 2. 法二 单端 timeout 补登记（提交 72c6d8d）

KF-TMO-04 cpu_ns / KF-TMO-05 asm_mirror /
KF-TMO-10 thr_sig：登记形双端 timeout 修订为 P-K6
实测单端形（interp timeout、emit_c 正常返回
rc0/0/8，stdout 逐字：cpu_ns pos=1…\n、asm_mirror
空、thr_sig 双端「R」）。同 hash 主键唯一，不另增
条、条数不变；旧双端形再现按形变冻结入未解释
（§5 负向核验），不双形放行。

## 3. 法三 KF-CAP-05 转正（提交 ece75dd）

candidates 1→0、entries 39→40、tombstones 0。
登记形同步回填实测全文（interp stdout recv
fails=0 e=42,…原文、emit_c stderr「error[Runtime]:
recv: length past buffer bound\n」），去 ruling_gap
与 G1 缺口（语料副本出处仍未定位，change_log 转正
记录如实注明，转正依据 84169 裁定+P-K6 实测形合）。
change_log 20→23（法一改/法二改/法三转正各一，
均带 ruling_relay 84169）。

## 4. 法四 held 列呈现（提交 c510535）

口径：held 缺口例单列 held 列，不计入未解释、
不冒充登记等价已解释；登记非等价自成一列
（原「登记非等价+held」合并列拆分）。
- tools/known_fork_registry.py：column_of()——
  cause=held 缺口且 status=登记等价→held
  （KF-DIR-01/02）；status held 随166→held
  （KF-DIR-05）；登记非等价→登记非等价（KF-DIR-03）。
- tools/known_fork_consumer.py：COLUMNS 增 held、
  「登记非等价+held」改「登记非等价」。
- harness 当前态断言更新至四法终点（40/0/0、cap5
  已转正、held 单列、构造候选副本验候选面），
  构造负例不动；段一/二/三证据随 gate 重跑刷新。

## 5. 对账重跑与 gate/校验（提交 6495214）

19 例（mismatch9+timeout10）定向复测，口径同 P-K6
全扫（interp run 对 emit_c、单例 5s、4 并发、stderr
全文入形、consumer mode=on/shadow/off 三面），
elapsed 64.7s。count_export：
mismatch{未解释0,登记等价6,登记非等价1,held2,
flaky0,形锁0,邻面0,静默错值0}；
timeout{未解释0,登记等价10,其余0,静默0}；
suite 面全 0。shadow 19 例全影子面不入计数、
off 19 例全未判定-回退开关off。证据
known-fork-registry-pk6-reconcile-evidence-20261223.jsonl
20 行（1 汇总+19 逐例）md5
81ed9fc5050be92354d9dec39902ae2f。
未解释 15→0 逐例归属：抽象文 11（ABT-01/CAP-01..04/
DIR-01..03→held2+非等价1/TMO-06..08）+候选转正 1
（CAP-05）+单端补登记 3（TMO-04/05/10）=15；
原等价 4（TMO-01/02/03/09）仍等价。
负向核验（判定未放宽）：cap stderr 差一词、server
前缀变、TMO-04 旧双端形再现、DIR-01 形变四形
均 V-NONORM+V-FREEZE（DIR-01 形变入未解释不冒充
held）。
gate/校验全量：validate（含负例集）ok、violations
空、counts entries40/candidates0/tombstones0/
change_log23、sha256 b9b58f2e388dfda9968b5b3abf7e6d
8b0d290db586ad09c2b6e1a1d15c346235；check-view ok
diffs 空；harness 段三 U6 PASS（含段一 S1-S5/段二
T1-T5/U1-U5 全量重跑）、段二 T6 PASS、段一 S6 PASS。
suite/语料全扫不重跑理由：本段只改登记表/tools/
文档，lib/test/bin 对 471b0fe 零 diff，引用 P-K6
实测（suite 1428/0/0、语料 478 mismatch9 同集/
timeout10/静默 0）；判定代码路径改动（column_of/
COLUMNS）已由 harness 全量+19 例三面判定覆盖。

## 6. 提交链与工作树

d2bdd66 法一、72c6d8d 法二、ece75dd 法三、c510535
法四、6495214 对账证据、本提交 RESULT。.tmp/
（P-K6 scratch+本段脚本）已清理，工作树干净。
未推送、未发 relay、未改水位；待 watch 核推回读
汇报 muse。held 项（残项11/166/169/resweep99/
ococ hello）未碰。
未验项：语料全扫/suite 未重跑（理由 §5）；server
三例 stderr 后缀重复计数时序相关，只验前缀形；
单端 timeout 三例旧双端形再现将冻结未解释，
属登记形口径内预期，待后续全扫观察；回退开关
移除待 muse 确认（YQ7 双签）。

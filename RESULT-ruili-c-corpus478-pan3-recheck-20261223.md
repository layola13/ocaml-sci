# RESULT ruili-c 478 语料全扫回归（panic 第三簇后，2026-12-23）

依据 muse relay 84911「residual下一簇自选推进」、
85088「续下一簇」与用户主动推进令。panic 第三簇
已落地头 5bdf9a8badd359a17397bf40e9bcc4f9490f562f
（分支 ruili-c-panic-residual-design，478 未跑明列）；
待实施批剩 KF-LDN-01/02 排残项24 后 held 不碰，
故本段做 478 全扫回归复核。工作区
~/workspace/ocaml-sci-panic-residual-design，开工现读
HEAD/分支与基线一致，工作树仅既有 .tmp/ 与
sa_c_*.txt 等 scratch 未入仓（未删）；仓内 AGENTS.md
与 shared_work_coordination SKILL 已读，磁盘 113G。
不推送、不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB、KF-LDN-01/02）；lib/test/登记表零改动。
未用 --run-file 完整对拍（用户令 85366/85384）；
本扫为既有口径 interp 对 emit_c，不涉 ASM 完整
对拍，ASM 面不在本口径内冒认。

**结论先行：预期成立，静默错值 0，闸过。**单跑
478 全扫 match 327/mismatch 1/timeout 10，与预期
327/1 逐项合；唯一 mismatch 为 KF-ABT-01 登记
等价形，判定对账未解释 0（mismatch 面与 timeout
面均 0）。逐名对照上次全扫第二跑（05ef091）：478 例
cat/rc/stdout 三面零差，本段无读数变化、无新
flaky、无需登记新规则。

## 1. 方法与口径

同 05ef091 段口径：冻结语料 corpus.json 475 例
（md5 41a2200a1f1a43a4c86ab19973bdd8d9，本跑副本
取自 .tmp/corpus478/ 同 md5 文件，置于新 scratch
.tmp/corpus478-pan3/，旧证据未动）+examples 3 例
（hello/fib/vtable）=478；interp run 对
build-c+cc（-std=c99 -O1 -lm），exit/stdout 逐字
分类（match/match_stub/stub_surface/mismatch/
emit_reject/cc_fail/timeout，stub 以 C 端
unimplemented extern 诊断判定，同 r23 sweep.py），
单例 5s 超时、4 并发，脚本为上次 sweep478.py
仅改 scratch 路径。开跑前 dune build 无-op
（二进制与基线 lib 一致，HEAD 仅 RESULT 提交）。
mismatch/timeout 例经 known_fork_consumer 正式
判定（stderr 全文入形、信号死 rc null/wait "-6"、
timeout wait "timeout"）。静默口径：双端 rc0 且
stdout 分叉。全扫单次 92.2s，<10 分钟上限。

证据 known-fork-registry-corpus478-pan3-evidence-
20261223.jsonl.gz 入仓（12 行：1 汇总+11 例
mismatch/timeout 逐例全文含 judge；原文
209,056,763 字节 md5 ceeb68ad93379d9613370e7de5cdb7f8、
sha256 a9352089bf519e8138495db0ecba932786e7fd597c
d4489d532c5d750056a83d；gz 813,093 字节 md5
e08f1e40bf4ac559955b6d45076192a0、sha256
5f45978f75d50d6ca1c210f6c938b207cfb78e0f7c10d815e
dc854c4eb86ae75，gzip -t 过、解压 md5 与原文一致；
逐例全文不以原文 jsonl 入仓，避 05ef091 段
412MB 超限教训）。原始 sweep.jsonl 在
.tmp/corpus478-pan3/（209,429,537 字节 md5
6f7d3e9711fa089747c153344e9017b8，scratch 保留
未清，关键读数落本文件与证据）。

## 2. 全扫读数与对照

| 类 | 上次第二跑 05ef091（90.3s） | 本跑（92.2s） |
|---|---|---|
| 总数 | 478 | 478 |
| match | 327 | **327** |
| mismatch | 1 | **1** |
| emit_reject | 115 | 115 |
| match_stub | 18 | 18 |
| stub_surface | 7 | 7 |
| timeout | 10 | 10 |
| cc_fail/buildc_fail | 0/0 | 0/0 |
| 静默错值 | 0 | 0 |

判定对账（consumer count_export）：mismatch 面
登记等价 1/未解释 0/登记非等价 0/held 0/flaky
边缘 0/形锁 0/登记邻面 0/静默 0；timeout 面
登记等价 10/未解释 0/held 0/静默 0；suite 面
全 0。登记表 entries/candidates/tombstones=
29/0/12、change_log 32、layers A24/B12/C5，
validate（--probes）violations []、check-view
diffs []、gate --expect 29,0,12 --untested 0 ok，
registry_sha256 d215b7f175689f38352bee2782e18bb64c
0b52005cc31379e7e1a6eaa25792b8（与第三簇段同，
未改表）。状态分布登记等价 14/登记邻面 8/
待实施批 2（KF-LDN-01/02）/flaky 边缘 4
（KF-TMO-11/12/13/14）/held 随166 1（KF-DIR-05），
本段未动。

## 3. 逐名归因

- 与上次第二跑逐名对照（478 例 hash 集相同）：
  cat 差 0、双端 rc 差 0、双端 stdout 差 0。
  panic 第三簇（B2 固定码文/借码文/heap107）
  对本语料 exit/stdout 面无类转化，478 读数
  不变即预期结果，不冒认 ASM 面效果。
- stderr 面（非 478 分类口径，仅观察）：双端
  stderr 逐字同 318/353（match/match_stub/
  mismatch/stub_surface 人群），与上次同数；
  逐例 stderr 与上次差 3 例，均为 timeout
  server_src（aa9be8cd9b KF-TMO-07、561a74df1f
  KF-TMO-06、ca81c6fbd7 KF-TMO-08）C 端
  unimplemented extern stub 刷屏量在 5s 超时
  内随负载变化（本跑 c_err 长 70,894,372/
  68,416,492/67,730,216 字节，上次
  66,556,630/65,936,252/70,894,274），判定
  仍归一登记等价/timeout，非 panic 面变化、
  非静默。
- 唯一 mismatch：KF-ABT-01 d49c0efa46
  abort_src，interp rc134/C 信号死 -6，stdout
  `before`、stderr `PANIC: code=134 abort`
  双端逐字同，exit 形分叉为登记等价（判定
  登记等价/mismatch），非 held、非真缺陷。
- timeout 10 例逐名判定全登记等价：KF-TMO-01
  45cf214bd6 httpfetch_src、KF-TMO-02 b379df7654
  httpasync_src、KF-TMO-03 e4bc24474d
  rsakeygen_src、KF-TMO-04 acfa451075 cpu_ns_src
  （interp 单端超时/C rc0）、KF-TMO-05 ad9bab9cfa
  asm_mirror_src（同）、KF-TMO-06/07/08 三例
  server_src（见上）、KF-TMO-09 856b063763 m、
  KF-TMO-10 b035b476ae thr_sig_src（interp 单端
  超时/C rc8）。
- flaky 边缘逐名：KF-TMO-11 29755ec96b、
  KF-TMO-12 2f386f544b、KF-TMO-13 9127ab8fd9
  rsaoaep_src、KF-TMO-14 9167d8f1f9 本跑均
  match（双端 rc0），未触发 timeout 形。
  本跑无新 flaky，无登记动作。

## 4. 提交与工作树

本 RESULT+证据 gz 一提交收尾（lib/test/登记表
零改）。自有 scratch .tmp/corpus478-pan3/
（语料副本/sweep 原始读数/脚本/判定/证据原文）
保留未清，关键读数已落本文件与证据 gz；
既有 .tmp/ 与 sa_c_*.txt scratch 未动。
未推送、未发 relay、未改水位；待 watch 核推
回读汇报 muse。未验项：suite 全量（本段只派
语料全扫，第三簇段 suite 1500/1 tls flaky 读数
未复跑）、ASM 面语料（不在 478 口径内）。

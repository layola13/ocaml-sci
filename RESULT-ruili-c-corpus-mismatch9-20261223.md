# RESULT ruili-c corpus mismatch9 逐名归因修复（2026-12-23）

muse relay 84320 原派：「收到ddb7282。下一段:corpus
mismatch9逐名归因修复,定向复测推回读。——muse」；
84382 改序先做本段不等 27 备份。工作区
~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
ddb728275f43010a8cad6c8051ea81f27010ad43（开工现读
HEAD/分支一致、工作树干净、已读 AGENTS.md 与
P-K6 471b0fe/四法 7781702/开关移除 ddb7282 RESULT）。
不推送、不发 relay、不改水位（watch 核推回读汇报）；
不碰残项11/inventory166/169/resweep99/ococ
hello/SAB/25027。

**结论先行：mismatch 9→6，静默错值 0。** DIR held3
经已裁 D1 窄守卫真修复转 match（双端 rc1、stderr
逐字同）；abort 经已裁 AB1 补 PANIC 整行，stderr
双端逐字同，仅 exit 形 134/-6 登记等价留存；cap5
为 loud-safe 登记等价（路线 A，83402），消除须
interp 改响亮的规格翻转裁定（路线 B），本段不硬修。
语料 478：match 319→322、mismatch 9→6、
timeout 10、其余类不变，判定未解释 0。
登记表 entries/candidates/tombstones 40/0/0→36/0/4。

## 1. 逐名归因与处置（基线复现证据提交 7cb19f2）

口径同 P-K6：冻结语料 corpus.json 475 例（md5
41a2200a1f1a43a4c86ab19973bdd8d9）+examples 3=478，
interp run 对 build-c+cc（-std=c99 -O1 -lm），
exit/stdout 逐字、单例 5s。基线 9 名逐名复现与
登记形逐字合（证据
known-fork-registry-mismatch9-evidence-20261223.jsonl
20 行，前 10 行基线、后 10 行修复后）。

| id/hash | 名 | 基线双端形 | 归因 | 处置/修复后 |
|---|---|---|---|---|
| KF-ABT-01 d49c0efa46 | abort_src | interp 134+PANIC 文 / C -6 无文，stdout 同 before | 等价形分叉，AB1 待实施批（AQ 裁定 83243） | AB1 实施：C 先写 PANIC 整行再真 abort，stderr 双端逐字同、信号死保留；exit 形分叉登记等价留存，仍 mismatch 类 |
| KF-CAP-01 f043b8a771 | send cap | interp 截余界短传输 rc0 / C 响亮拒 rc1 | loud-safe 已登记等价，规格端响亮拒（82119/83402 路线 A） | 未修留存：消除须路线 B 规格翻转裁定；判定登记等价 |
| KF-CAP-02 0a2362ff5e | sendto cap | 同上形 | 同 CAP-01 | 同 CAP-01 |
| KF-CAP-03 a33df6abe4 | write short | interp abcdr=4 rc0 / C 响亮拒 rc1 | 同 CAP-01 | 同 CAP-01 |
| KF-CAP-04 20b9cc63b3 | loud_cap_src | interp sendgt=0 sendn=8 wr=4 rc0 / C 响亮拒 rc1 | 同 CAP-01 | 同 CAP-01 |
| KF-CAP-05 9d8c7d5e5b | recv 负 len | interp fails=0… rc0 / C 响亮拒 rc1 | 同 CAP-01（84169 转正） | 同 CAP-01 |
| KF-DIR-01 0222a233a8 | closedir stack buf | interp rc1 响亮文 / C -6 munmap_chunk 文 | held 缺口，D1 窄守卫已裁未实施（DQ 83278） | D1 实施：双端 rc1、stderr 逐字同，match；条目退役墓碑 |
| KF-DIR-02 ede20be5ee | readdir(0) | interp rc1 响亮文 / C -11 | 同 DIR-01 | 同 DIR-01，match、退役 |
| KF-DIR-03 aa9973f338 | readdir stack buf | interp rc1 响亮文 / C rc0 静默续行形 | held 缺口登记非等价，D1 已裁 | 同 DIR-01，match、退役（非等价列随之清零） |

静默错值基线/修复后均 0（双端 rc0 且 stdout
分叉例数=0；DIR-03 的 C rc0 形已由 D1 响亮化）。

## 2. 修复（提交 0c6814e，lib/emit_c.ml+test pin）

- D1 窄守卫：guard chunk `dir`+调用点守卫
  closedir/readdir。只拒可证非 DIR 形——
  readdir(NULL)、allocation registry 可解析指针
  （stack_alloc/alloc 缓冲及 derived 溯源），响亮文
  与 interp 逐字同（error[Runtime]: <名>: no DIR
  source in the interpreter yet (opendir
  unimplemented)），exit 1。closedir(NULL) 保
  -1/EINVAL 真形（定向探针双端 r=-1 e=22）；
  外来 DIR（rt/FFI 供给、不在 SA registry）放行
  真 libc（suite readdir 真枚举 pin 覆盖）；野指针
  仍为登记守卫洞。不实施 opendir、不建 DIR
  注册表（D2 随 inventory166，未碰）。
- AB1：guard chunk `abort_text`+调用点守卫，
  abort() 前 fprintf PANIC 整行，随后真 libc
  abort 信号死（缓冲丢弃/atexit 不跑形保留）。
  ASM 两名 AB2 未做（排 P-B2，登记 gaps 明示）。
- pin +5：emit_c abort text AB1（发射文锁）、
  dir_d1_closedir_stack/readdir_null/
  readdir_stack（语料三形原文，C 端 rc1）/
  closedir_alloc。fail-before 为基线复现证据
  （C rc -6/-11/0、abort stderr 空）。

## 3. 登记表（提交 bfd1559）

- KF-DIR-01..03 与 D1 形锁 KF-DIR-04 退役墓碑
  （status 已消除、原形保留），entries 40→36、
  tombstones 0→4；KF-DIR-05（D2 随 166）不变。
  旧分叉形再现命中墓碑入未解释（harness 实测）。
- KF-ABT-01/02 登记形 emit_c stderr 回填实测
  PANIC 整行；ABT-02 gaps 更新 AB1 已实施/AB2 待。
- change_log 24→26（改 ABT、退役 DIR，均带
  ruling_relay 84320）；validate ok violations []、
  counts 36/0/4、layers A23/B12/C5（全区计数）、
  sha256 1e3f3a0eb92ff0fd527281346da5d7e7fe5512dc
  83de7691e1eede5047a4b7df；check-view ok diffs []。
- validator 一处修正：历史转正记录对
  entries+tombstones 核对（转正后再退役合法），
  不放宽其他判定。harness 当前态断言同步终点
  （36/0/4、DQ 条 1、C 层 entries 4、aa997 墓碑
  未解释列），段一 S6/段二 T6/段三 U6 全 PASS，
  gate（--expect 36,0,4、untested0）ok 七项全 true；
  三段证据随重跑刷新。

## 4. 定向复测与回归读数

- 9 名定向复测：mismatch 6（abort1+cap5，全
  登记等价）、match 3（DIR3）、静默 0（§1 表）。
- 语料 478 全扫（91.1s，口径 §1）：match 322、
  mismatch 6、emit_reject 115、match_stub 18、
  stub_surface 7、timeout 10、cc_fail/buildc_fail 0、
  静默错值 0。对 P-K6 逐项差仅 match +3/
  mismatch -3（DIR3），timeout 10 同集。
- known-fork 判定（consumer 正式判定）：mismatch
  面未解释 0/登记等价 6/held 0/登记非等价 0/
  静默 0；timeout 面未解释 0/登记等价 10/静默 0。
- suite 全量（478s，上限 10 分钟内，TMPDIR 指
  .tmp/m9/tmpdir 避 /tmp tmpfs 512M 满盘——第二跑
  曾因此 Sys_error 中断，如实登记不冒充）：
  **1433 passed / 0 failed / 0 skipped**（1428+pin5，
  名集增量即 §2 五名；r22 guard 表 pin 同步
  86→89 名提交 bb055f0），suite3.log 1614 行
  md5 d91ee47c846cde31f2f158a31b9f00cf。

## 5. 未修名与卡点

- cap5：路线 A 登记等价为现行裁定（83402）；
  归零须 muse 裁路线 B（interp 截断改响亮，
  规格端翻转+pin 审计），或维持登记。C 端
  stderr 文由登记形判定逐字锁（本段判定实测），
  suite pin 只锁 rc/stdout，如实登记。
- abort1：exit 形 134/-6 为登记等价（PQ8 两向
  对齐已拒）；ASM AB2 待 P-B2 序。
- DIR 野指针/已释放缓冲形：守卫洞登记不变；
  真 DIR 注册表 D2 随 inventory166 held。

## 6. 提交链与工作树

7cb19f2 基线证据 checkpoint、0c6814e D1+AB1+
pin、bfd1559 登记表退役+harness、bb055f0
r22 pin 同步、证据后半+本 RESULT 收尾。除 .tmp/m9/（语料副本/sweep/
suite 原始读数，关键读数已落本文件与证据
jsonl）外工作树干净。未推送、未发 relay、
未改水位；待 watch 核推回读汇报 muse。
held 项（残项11/166/169/resweep99/ococ hello）
未碰。

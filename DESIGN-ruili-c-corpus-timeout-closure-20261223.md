# DESIGN ruili-c corpus timeout 类收口（2026-12-23）

muse relay 83402 派单：「裁定：LQ1-LQ7按荐走A登记
等价类，不翻规格。下一段同分支续：corpus timeout
类收口设计加探针规格，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
a6ac2e5aa0ade4119d4caf5b40e0b1d93d699e31（cap loud5
收口设计头，开工现读核对 HEAD/分支一致、工作树
干净、磁盘 113G 可用；已读该树 AGENTS.md）。
本稿纯静态设计：只读既有 RESULT/DESIGN 文档静态
盘点，不改 lib/ 与 test/、不构建、不跑 suite、
不运行探针或树内脚本、不推送、不发 relay、不改
水位；挂起树（residual21/24/25、cap-loud5-design、
corpus-timeout-design、tls-flaky-design、guard-
registry-design、emitc-guard-cc-design 等）只读引用
未动，残项11/inventory166/169/resweep99/ococ
hello/SAB 未碰。行号/读数均为既有文档登记值，
本段无新实测；估算处明标非实测。

## 结论先行（推荐）

corpus timeout 类与 cap loud5 不同形：cap 是双端
都有确定观测值、只差形；timeout 是「5s 扫帽内
未终止」这一观测本身，成因异质——慢、语料构造
性不终止、等外部事件、负载 flaky 都进同一桶，
且真挂死也进同一桶（thr_mt_src 曾在此桶内，
残项17 真 pthread_create 后转 match，见下）。
故收口不能只登记了事：**登记必须带逐例成因形
与复测口径，新 hash 默认未解释**，否则登记名单
会掩盖下一个 thr_mt。

推荐收口路线 **A+E**：

1. **A 登记已知 timeout 名单分列**（照 cap loud5
   A 路线与 abort 登记先例，83402 已裁 LQ 走 A
   不翻规格）：基集 10 例逐 hash 登记成因类，
   sweep 计数分「未解释 timeout / 登记 timeout /
   flaky 边缘」三列；名单外新 timeout 一眼可见，
   默认未解释、须逐例定性后才可入名单。
2. **E sweep 口径细化**：timeout 判定双端分开记
   （interp 超时 / C 超时 / 双端超时），flaky
   边缘例 retry-once 后仍超时才记 timeout
   （retry 结果单列登记，不吞读数）；扫帽维持
   5s 不放宽全扫（放宽只用于登记例的定向复测
   探针，见 PROBE-SPEC）。
3. 不改双端语义、不改语料构成、不动既有 pin；
   语料形三例（server stub / m 自跳 / thr_sig）
   是否移出语料或标 expected-nonterminate，
   列 TQ 待裁，不在本路线内顺带做。

备选：B 全扫放宽扫帽（治标且拖慢全扫，不荐）；
C 语料构成改造（须明裁语料定义，可与 A 叠加
另段）；D 定点性能修（interp 慢/重试退避，
非缺陷，另行定价）。详见路线节。

## 现状逐例（基集 10 + flaky 边缘 3）

语料口径：478 例，sweep.py 抽 test_sci.ml 内嵌
@main/@ffi_wrapper main 程序 + examples/ 3 例，
interp sa run 对 sa build-c + cc -std=c99 -O1
-lm，exit/stdout 逐字比对，**5s 超时帽、4 线程**
（RESULT-ruili-c-residual16-flaky-timeout-
20261222.md 语料现扫节）；hash 为源码 md5 前
10 位（DESIGN 残项18 分类全表节）。

名单演进（出处链）：resweep98 形 timeout 9
（网络/慢 7 + 结构性 2）→ 残项15 入集 thr 2
成 11（RESULT 残项15 :40/:93）→ 残项16 逐例
分类全表（RESULT 残项16 timeout 11 逐例分类节，
含放宽超时手工复跑实测）→ 残项17 thr_mt_src
0c5c771cc3 转 match，timeout 11→10，余 10 逐
hash 与残项16 登记相同（RESULT 残项17 :129-132）
→ 残项18 基线 10、复跑 11/12 多出 flaky 2
（RESULT 残项18 :120-127）→ 残项20/22 timeout
11（基集 10 + 29755ec96b flaky，RESULT 残项20
:132-134、残项22 语料复扫节）→ 残项23 timeout
12（再 +9127ab8fd9 rsaoaep_src 慢 flaky，单例
复跑双端 rc0 输出逐字同，RESULT 残项23
:104-112）。静默错值全程 0。

### 基集 10（登记候选，逐例）

| # | hash / 名 | 成因类 | 双端形（残项16 放宽复跑实测） | 证据级 |
|---|---|---|---|---|
| 1 | 45cf214bd6 httpfetch_src | 网络/慢 | 双端各 31.0s rc0 ok（闭口 127.0.0.1:9 重试退避），超 5s 扫帽 | 实测（双端同值） |
| 2 | b379df7654 httpasync_src | 网络/慢 | 双端各 31.0s rc0 ok，同上 | 实测（双端同值） |
| 3 | e4bc24474d rsakeygen_src | 慢（密码学） | interp 5.8s / C 7.1s rc0 ok，超扫帽 | 实测（双端同值） |
| 4 | 561a74df1f server_src | 语料形（stub） | ssh server 弱桩诊断后 accept 等待，双端 6s 仍 timeout | 实测+静态（弱桩形） |
| 5 | aa9be8cd9b server_src | 语料形（stub） | 同上 | 同上 |
| 6 | ca81c6fbd7 server_src | 语料形（stub） | 同上 | 同上 |
| 7 | 856b063763 m | 语料形（构造） | 3 行 `jmp L_E` 无限自跳，双端构造性不终止 | 静态可证 |
| 8 | acfa451075 cpu_ns_src | 结构性（interp 慢） | interp 9.6s rc0 / C 0.04s rc0，stdout 逐字同（2000 万循环） | 实测（双端同值） |
| 9 | ad9bab9cfa asm_mirror_src | 结构性（interp 慢） | interp 9.6s rc0 / C 0.01s rc0，同上 | 实测（双端同值） |
| 10 | b035b476ae thr_sig_src | 语料形（等外部信号） | 写就绪字节 R 后轮询 sa_signal_pending 等 SIGUSR1，2 亿次上限返 8；sweep 无信号发送者：C 1.7s 返 8，interp signal_pending 恒 0（残项5 登记分叉：interp 不建模异步信号）+ 轮询慢，60s 仍 timeout | 实测+登记分叉 |

补充登记：thr_sig 带 harness 外杀 SIGUSR1 的
asm+c 双面已有 suite pin `thr signal drain
asm+c` ok（残项16 登记）；server 三例为同名
不同 hash（语料副本三形），确切三份源码差异
未在本树逐份定位，登记时以 hash 为准、不编造
差异（同 cap 例 5 口径，TQ5）。

### flaky 边缘 3（不入基集，单列观察）

| hash / 名 | 观测史 | 定性 |
|---|---|---|
| 29755ec96b repeat count at cap | resweep25 起反复 match↔timeout 翻转（多份 resweep RESULT 登记）；手工单跑 interp 1.317-1.344s / C 0.512-0.685s 双端 stdout 一致（resweep33/34）；残项18/20/22 扫中 interp 超时 C rc0 | 负载 flaky（interp 侧临界慢），非挂死、非错值 |
| 2f386f544b def arithmetic | resweep28 起 match/timeout/buildc_fail 间翻转（resweep28-43 多处登记）；残项18 复跑 interp 超时 C rc0，其后残项20/22/23 未再显形 | 负载 flaky，同上 |
| 9127ab8fd9 rsaoaep_src | 残项23 首显形 timeout 12 之 +1，单例复跑 interp/C 双端 rc0 输出逐字同 | 慢 flaky（密码学形，与 rsakeygen 同族但临界） |

三例共同形：单跑/复跑双端同值、扫中（4 线程
+ suite 长跑后负载）interp 侧超帽。入基集会把
「临界慢」误登为「恒超时」，故单列 flaky 边缘
列，retry-once 口径（E）即为此设。

### 已出桶先例（真挂死形，登记纪律的理由）

thr_mt_src 0c5c771cc3：残项15 入集、残项16
定性 emit_c 面确定性挂死（10/10 timeout，
interp/asm 正常；根因 emit_c pthread_spawn 同步
内联 + 真 futex mutex 自死锁），停报后残项17
真 pthread_create 修复转 match，suite 补
emit_c 面 pin。证明 timeout 桶可藏真缺陷：
**凡新 hash 入桶、或登记例双端形变化（尤其
单端超时变双端、stdout 前缀变化），必须逐例
定性，不得以「timeout 类已登记」吞掉。**
pty_src 6178197065 为 mismatch↔match flaky
（残项16），不在 timeout 桶，仅登记对照。

## 成因分类汇总（证据分级）

- **慢但终止、双端同值（5 例）**：http 两例
  （重试退避 31s）、rsakeygen（5.8/7.1s）、
  cpu_ns/asm_mirror（interp 9.6s vs C ~0s）。
  静态+实测双证，非缺陷；扫帽形。
- **构造/语料形不终止（4 例）**：server stub
  三例（accept 等待）、m 自跳。静态可证
  （m）/ 实测+弱桩登记（server）。双端同形
  不终止，无分叉、无错值。
- **等外部事件 + 登记分叉（1 例）**：thr_sig，
  C 侧靠轮询上限自返 8、interp 侧信号模型
  分叉 + 慢。双端形不同但均为登记形。
- **负载 flaky 临界慢（边缘 3 例）**：单跑
  同值、扫中翻转。须实测复核（探针 P-T6），
  静态不可证其临界点。
- **真挂死（现基集 0 例）**：thr_mt 已出桶；
  收口后靠「新 hash 默认未解释 + 登记例形
  变化报警」守此门。

## 收口路线选项

### A 登记已知名单分列（推荐，含 E）

- 规格/登记文档明记基集 10 逐 hash 成因类与
  双端形（上表），sweep known-timeout 名单
  分列：未解释 / 登记 / flaky 边缘；新 hash
  默认未解释，入名单须逐例定性记录（成因类
  + 放宽复跑双端形）。
- E 口径细化随 A 一并：timeout 双端分开记
  （interp/C/双端），flaky 边缘 retry-once；
  扫帽维持 5s。
- 收益：timeout 读数解释闭环（基集 10 登记 +
  边缘 flaky 单列 + 未解释 0），与 cap loud5
  A 路线同形（83402 裁定方向一致）；lib 语义
  零改动、零回归面；真挂死守门靠未解释列。
- 代价：timeout 数字不降（分列后未解释为 0）；
  登记例须周期性定向复测防形变（探针规格
  P-T1..T5 为复测形，建议每 N 段或语料扩形
  时跑一轮，TQ4）。

### B 全扫放宽扫帽

- 扫帽 5s→如 35s：http 两例（31s）转 match，
  rsakeygen/cpu_ns/asm_mirror 转 match，基集
  10→5（server 三例 + m + thr_sig 仍 timeout）。
- 代价：全扫墙钟大涨（4 线程下长尾例占槽；
  估算非实测：单扫增时以长尾并发计，量级
  分钟级），且 flaky 边缘临界点随帽移、
  不消解；真挂死发现延迟同涨。不荐全扫
  放宽；放宽只作登记例定向复测（探针口径）。

### C 语料构成改造

- server stub 三例 / m 自跳 / thr_sig 移出
  语料，或标 expected-nonterminate 使 sweep
  以「双端皆超时且 stdout 前缀同」记 match。
- 收益：timeout 基集 10→5（余慢 5 例），
  语料只比对可终止程序。
- 代价/风险：改语料定义（478 例口径、历次
  读数可比性断裂），且移出即失去「双端同形
  不终止」的回归观测（server 弱桩形将来
  变真实现时无语料守门）。须 muse 明裁，
  可与 A 叠加另段，不混段。expected-
  nonterminate 标记形优于直接移出（保观测、
  改判定），若取 C 荐标记形（TQ2）。

### D 定点性能修

- interp 循环慢（cpu_ns 9.6s vs C 0.04s，
  约 240x，登记值比）、http 重试退避 31s、
  rsakeygen 双端 6-7s：逐项定价优化或改
  程序形（减循环量/退避参数）。
- 非缺陷修复：改程序形即改语料（hash 变、
  读数断裂，同 C 代价）；interp 性能为独立
  课题。不荐为 timeout 收口路线，仅登记
  为可选后续（TQ6）。

### E 只改 sweep 口径、不登记名单

- 双端分开记 + retry-once，但不建 known-
  timeout 名单。读数仍每扫逐例解释，基集
  10 与新挂死同列不可分。A 含 E 且多名单
  分列，推荐 A 不取 E 单独（同 cap LQ2
  先例）。

## 与既有裁定的衔接

- cap loud5 LQ1-LQ7 按荐走 A 登记等价类、
  不翻规格（83402）：本稿 A 路线同方向；
  区别在 timeout 登记须带成因类与复测形
  （观测本身异质），已在 A 内明记。
- 残项16 关账口径「timeout 全为时序/网络/
  语料形、无合法程序静默错值，thr_mt 例外
  停报」：本稿基集即该口径在 thr_mt 出桶
  后的现形，登记不翻案。
- 残项17 真 pthread_create：thr_mt 出桶
  先例即本稿守门纪律依据（上节）。
- tls/pty/ssh/sse suite flaky 名集（残项16
  登记五名）为 suite 面，与语料 timeout
  桶不同面，本稿不并表；flaky 边缘 retry
  口径可与 suite flaky 判读（判失败看名字）
  对照，不互改。

## 静默错值 0 硬门

- 收口任一路线实施段硬门：语料复扫静默
  错值 0；基集 10 逐 hash 双端形与本稿
  逐例表一致（A）或按裁定转类（C）；
  未解释 timeout 0（新 hash 出现即停段
  定性，不先入名单再解释）。
- A 路线 lib 零改动，硬门退化为：名单只含
  基集 10 且逐例形复核一致，flaky 边缘
  retry 读数单列不吞，名单外 timeout 不得
  被归一吞掉。
- 登记例形变报警形：单端超时↔双端超时
  互变、stdout 前缀变化、放宽复跑双端值
  不一致——任一出现按新缺陷定性（thr_mt
  先例），不以登记形解释。

## 实施分段与回滚（裁后执行，本段不实施）

- 段 T-A1（A+E 路线）：登记文档落盘 + sweep
  known-timeout 名单分列 + 双端分开记 +
  flaky retry-once + 定向复测探针一轮
  （PROBE-SPEC P-T1..T7 先行核形）。
  checkpoint + RESULT，语料复扫读数随报。
  回滚：名单与 sweep 口径单提交可整段
  revert，lib 无改动。
- 段 T-C1（仅 C 裁定后）：expected-
  nonterminate 标记形入 sweep + 读数口径
  变更登记（478 例可比性说明）。与 T-A1
  可叠加但不混段。回滚：标记与判定 revert，
  五例回登记 timeout 列。
- 序：先裁 TQ1 路线；A 则 T-A1 一段收口。
  不与 cap loud5 L-A1 实施段混段（同 sweep
  名单文件时两名单分节提交，避免计数变
  同轮不可分）。

## 待 muse 裁的问题（TQ，每问给荐）

- TQ1 收口路线：A+E 登记分列+口径细化
  （荐）/ B 全扫放宽扫帽（不荐）/ C 语料
  构成改造 / D 定点性能修（不荐为收口）。
- TQ2 若取 C：expected-nonterminate 标记形
  （荐）/ 直接移出语料；标记五例范围
  server 三例+m+thr_sig（荐）/ 仅 m+server。
- TQ3 flaky 边缘口径：retry-once 后记类 +
  retry 读数单列（荐）/ 维持单扫记 timeout
  逐扫解释 / 边缘三例直接入基集登记。
- TQ4 登记例定向复测节奏：语料扩形或每
  N 段跑 P-T1..T5 一轮（荐，N 由 muse 定）
  / 只在形变报警时复测。
- TQ5 server 三例同名异 hash 源码差异：
  实施段按 sweep 抽取口径复现名单核源
  （荐，同 cap LQ5）/ 以残项16 登记为准
  不复核。
- TQ6 interp 慢结构性 2 例（cpu_ns/
  asm_mirror）：维持登记不修（荐）/ 另开
  interp 性能段定价。
- TQ7 timeout 双端分开记的读数呈现：
  三列（interp/C/双端）随 RESULT 报（荐）
  / 只在未解释列出现时展开。

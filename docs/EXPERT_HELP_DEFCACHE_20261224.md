# 专家求助清单：定义级增量编译（SA → x86-64 ASM/ELF .o）v2

日期：2026-12-24 晚。咨询方：BEAR（ocaml-sci 后端）。
上一版 brief 后已采纳三位专家意见并落地一轮：正确性门已过
（all100 100/100 逐字节一致），但速度目标仍未达。本清单只列
**当前真实困难**，请专家按「问题 → 建议方案 → 预期收益量级 →
验证方法 → 风险」回复，数字标明实测/引用/估算。验收口径：
真实、变快、正确，缺一不可；不接受只报速度不证正确的方案。

## 1. 仓库与分支

- 主仓库：https://github.com/layola13/ocaml-sci.git
  （OCaml 实现的 SA 后端：SA 文本 IR → x86-64 汇编 / 直出 ELF
  relocatable .o，另有解释器。OCaml 4.14.1，dune 3.14.0，
  `dune build -j 1`，全量测试 `./_build/default/test/test_sci.exe`。）
- 最新线（均为 BEAR 自有 bear-* 分支，未 merge、未动 main）：
  - `bear-defcache-slope3-20261224` = ce0fcf5（上下文 key ctx4 + 语义门，
    all100 81/100，k=100 3.60–4.14s）
  - `bear-defcache-expert-20261224` = 5e298a3（B0 冲突探测器抓到 29 个
    真实冲突；duck 损坏根因=fork 共享文件偏移抢读，损坏率 3/6→0/8）
  - `bear-defcache-p01-20261224` = 5ce1e00（P0 归因+P1 锁/损坏隔离/
    原子发布，all100 100/100 两轮，冲突 29→0，k=100 退到 5.01s）
  - `bear-defcache-slope4-20261224` = a72840f（压原子 patch 成本，
    k=100 回到 4.10–4.40s，抽样 10/10）
  - `bear-defcache-saversion-20261224` = 963fbc2（SA 版本号+epoch 入
    缓存键与数据库，防升降级假绿，def_cache_test 180/0）
  - `bear-ci-actions-20261224` = 47e4436（最新：GitHub Actions 6 路
    并发 matrix 跑绿，run 51594153885，约 4 分钟）
  - 并行未整合：`bear-defcache-lock-20261224` = 215c9e0（flock(2) 语义
    与小猫 SLA 层共享目录互斥、超时降级、meta-corrupt 计数；
    基于 expert 线，all100 仍 81/100，待把 flock 语义并入 p01 线）
- 后端主线 `bear-ocaml-asm` = 43233c5，def-cache 尚未移植进去
  （opt-in 子命令，默认 build-asm 不变；验收过门后选择性移植，不 merge）。
- 关键代码：`lib/def_cache.ml`、`lib/emit_asm.ml`（含 inline 判定）、
  `lib/obj_encode.ml` / `lib/obj_parse.ml`、`lib/sa_version.ml`、
  `bin/main.ml`（`def-cache-obj-batch`）、`docs/DEF_CACHE.md`、
  `test/def_cache_test.ml`（180/0）、`test/test_sci.ml`（817/0；
  CI 分片并集 901/0，多 85 为每进程 dtls setup 重复）。
- 存储 duck-db：同团队丑小鸭 OCaml 库 vendored（phase41 a1a98fb 起，
  其 phase83 c7480e2 已修 fork 共享偏移：pid 归属缓存 fd 自动
  after-fork 重开，导出 drop_snap_fd/after_fork）。表/行/格、
  append-only journal + checksum、旁车锁。存储接口可替换
  （另有 File_store 对照实现）。

## 2. 目标与当前数字

目标：定义级增量——只重编被改定义及失效闭包，未变定义复用编码
产物。用户验收曲线（梯度法）：模拟 N 模块工程，每次恰改 k 个定义
（每模块 1 个），重编全部 N 到 .o 计时；**全曲线 3 秒内（含 k=100）**，
且产物与全新全编逐字节一致。对标 bun 近无感编译。

最新梯度（slope4 两轮，100 模块=22 个真实 SLA 单元轮转构造、
唯一常量区分；本机 1.5-CPU cgroup、带负载，jobs=2）：

| k | 1 | 2 | 5 | 10 | 20 | 30 | 50 | 60 | 70 | 80 | 90 | 100 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 秒 | 0.12–0.13 | 0.13–0.14 | 0.24–0.28 | 0.32–0.38 | 0.71–0.79 | 1.09–1.27 | 1.73–1.84 | 1.99–2.17 | 3.23–3.58 | 3.08–3.42 | 3.78–3.92 | **4.10–4.40** |

hot（无改动）0.062–0.064s；seed（首次建热包）18.1–18.2s。
k≤60 已进 3 秒，k=70 起未进，k=100 还差约 1.1–1.4s。
边际斜率约 0.04s/改动模块。规模曲线（slope2 轮）：耗时只由 k
决定不由 N 决定（N=100→1000，k=1 恒 0.15–0.16s，k=50 约 1.9–3.0s，
seed 14.1→86.5s 随 N 线性）。

正确性现状（如实分开报）：
- p01 线 all100 **100/100 逐字节一致**（两轮），B0 冲突 29→0。
  根因已定位修复：捕获的 exact est_cost 是状态相关 emit 输入、
  不在 key 里，翻转 inline 判定；修为 emit 纯文本函数
  （est 文本推导，ctx5 key 记录 dep pure/est/stack_bytes）。
- slope4/saversion/ci 线只抽样 10/10，**all100 全量未在最新线重跑**，
  不报通过。这是当前欠账第一项。
- 真实单元 tool_updates（290 定义/135 函数）改一函数 0.237s
  vs 模块缓存 2.201s，闭包 2/135，逐字节一致。

成本构成（slope4 profile-k100-final，每 100 改动，计数器嵌套
不可直接求和）：job-assemble 2.70、split-defs 0.77、fetch 0.30、
job-write 0.25（另一轮 clean profile 曾 3.16，fsync 方差大）、
skeleton-load 0.22、obj-render 0.19、job-read 0.17、
fingerprint 0.14、obj-store 0.12、emit-closure 0.12、
manifest 0.11、frag-decode 0.07。jobs=4 实测不优于 jobs=2
（1.5 CPU cgroup）。

## 3. 已实现架构（摘要）

1. 定义切分+规范化哈希（生成名归一）；引用图 call/inline/const_ref，
   逆闭包算失效集；per-def ASM section 内容寻址存 duck-db，
   std 预编热包跨单元复用（首编复用 63/101）。
2. 骨架 splice：只 parse+verify 失效闭包+小 inline callee，
   未变凭哈希跳过（存 section 时已验）；dummy 带真实 stack_bytes；
   存疑回退整模块。@import/INCLUDE 单元永不缓存。
3. splice 直出 .o + 增量 patch：fragment 结构相同则内存 patch
   （字节 ranges+rela addend），**原子发布**（唯一临时文件+fsync+
   rename，不再原地改已发布 .o）；结构漂移等存疑回退全 merge；
   `SA_DEFCACHE_PATCH_VERIFY=1` 逐字节证明 patch==全 merge。
4. batch 单进程：store 懒开共享；未改且 .o 存活按 batch_state
   stat 记录跳过（不读源不开库）；fork jobs=2，COW 快照+
   mutation 回放，worker 死亡串行重做。
5. 事务安全：工程单写者锁（p01 用 lockf，lock 分支用 flock(2)
   待整合）；损坏隔离降级全量重编（*.corrupt-<pid> 保留不明吞）；
   SA 版本 `sa=0.1.0+epoch1` 入 envtag+数据库 per-unit stamp+
   batch_state 头，不符全量重编（防升降级假绿；SLA 层同理已通知
   小猫带 SLA 版本号）。
6. CI：GitHub Actions 6 路 matrix（test_sci 4 分片+def_cache+
   obj_encode），push bear-** 触发。路上真问题：apt 装 ocaml/dune
   在 runner 挂、opam 无 dune.3.14.0、runner 有 sshd 破坏探针假设。

## 4. 当前困难（请专家重点看，按优先级）

### 困难 1：k=100 斜率还差约 1.1–1.4s（最优先）
原子发布把 k=100 从 4.06 推到 5.01，slope4 收回至 4.10–4.40。
剩余大头 split-defs 0.77（全源扫描/哈希地板）、fetch/skeleton-load/
obj-render 合计约 0.7、job-write fsync 方差。已知候选：split
manifest/块哈希、skeleton emit 路径，但每项 0.2–0.8s 且 jobs=2
墙钟打折。
问：(a) 有无结构性大刀？前端（SLA→SA，小猫负责）输出定义级
manifest+内容摘要+变更集、后端只处理真改动定义，能砍掉
split-defs 多少？接口怎么定才不耦合两层缓存键？
(b) daemon/watch 常驻进程能省多少（store 常驻、skeleton/fetch
内存化）？失效/一致性/多工程共享/崩溃恢复怎么设计不引入陈旧产物？
(c) 原子发布成本怎么压而不破原子性：fsync 是否可降级
（fdatasync/目录 fsync 批量/延迟）？copy_file_range/reflink/
mmap 写？patch 只写差分子范围+rename 的可行性？
(d) 1.5 CPU 下 jobs=2 已顶，流水线化（fetch/emit/write 重叠）
或 work-stealing 有无收益？

### 困难 2：正确性门在最新线未闭环 + 两条锁线未整合
all100 100/100 只在 p01 证明；slope4 改了 patch 路径后只抽样。
lock 分支（flock）与 p01 线（lockf+ctx5）重叠不等价。
问：(a) 增量编译的持续正确性门怎么设才不靠抽样：每轮梯度
all100 全量对照成本、冲突探测器（同 key 不同字节即报）常开
的开销与采样策略？(b) emit 纯函数化后，还有哪些状态相关输入
可能漏入 key（生成名计数器、Hashtbl 迭代序、环境开关、
macro-tainted 事实）？自动发现漏键的方法（依赖追踪/污点/
差分 fuzz）？(c) flock vs lockf 在共享目录两层缓存（SLA+SA）
下的正确选择与锁粒度（整批 vs per-unit）？

### 困难 3：真实工程未接入
模拟工程是 22 单元轮转；整机 274 crate 未跑 def-cache；
seed 18s/100 模块、86.5s/1000 模块；冷编目标 ≤99s→≤60s 另账。
小猫 SLA 层缓存 layer2b-71（其报数 probe 707/0，未亲核）：
LRU 淘汰+per-root whole-SA 保留 2 版+.sai 指纹；其 dep 编辑仍
整编 re-mint、duck textual 无淘汰。
问：(a) 两层定义级缓存叠加的失效放大/键对齐典型坑？
(b) seed 摊薄：预编热包分发、共享/远程缓存（内容寻址不可变
blob）的取舍与信任模型？(c) 274 crate 接入的验证顺序与
回退策略（opt-in→默认的过门条件）？

### 困难 4：存储规模与淘汰
duck 文件曾 248–282MB；损坏根因已修（fork 偏移），但压实阈值
64MiB journal、淘汰策略未定；全 stat-skip 批次不开 store，
潜在损坏延迟到下一处理单元才暴露（产物是已发布 .o）。
问：缓存型存储淘汰（LRU/按工程分片/大小上限）、压实触发、
损坏早检（打开时校验深度 vs 成本）的业界做法
（ccache/bazel/sccache/rustc incremental/Zig cache）？

### 困难 5：边角取舍
- stat 跳过 vs digest 证明（时钟回拨/同秒同大小改写）；
  CI/严格模式应否强制内容校验？
- @import/INCLUDE 永不缓存，真实工程占比未知，替代方案？
- hot 轮偶有 4/100 单元 .o stat 不符被重处理（自愈）根因未定位。
- fork worker COW 快照+mutation 回放的正确性边界
  （同 key 并发写、回放顺序、worker 崩溃半写）。
- SA/SLA 版本 epoch 的 bump 纪律：哪些变更必须 bump、
  如何自动检测漏 bump（金标产物对照）？

## 5. 约束（不可谈判）

- 只做 ASM 后端（+直出 ELF .o）；不做 JS/LLVM/WASM/C 后端，不做 SAB。
- 默认 build-asm 不变，def-cache opt-in；密度模式挂 --strip 仅 release。
- 能力契约 FS/NET 检查默认全开、存量也要过，增量不得绕 verify
  （未变凭「存时已验」跳过的信任链请一并审查）。
- 本机 1.5-CPU cgroup、7.8GiB RAM；方案不能假设大内存/多核。
  GitHub Actions 可用（6 路并发已跑绿，公开仓库免费 runner）。
- 每单元提交推送自有 bear-* 分支，不 merge、不动他人分支/main；
  验收/奖励由用户/muse 裁定，不自报通过。

## 6. 提问汇总

1. k=100 再砍 30% 的结构性大刀：前端 manifest/变更集、daemon、
   原子发布降本、流水线化，各预期收益与风险？
2. 最新线正确性门闭环与漏键自动发现；flock/lockf 与锁粒度？
3. 两层缓存对齐、seed 摊薄、274 crate 接入与 opt-in→默认过门条件？
4. 存储淘汰/压实/损坏早检的业界做法？
5. stat vs digest、@import、回放边界、epoch bump 纪律？

请按「问题 → 建议方案 → 预期收益量级 → 验证方法 → 风险」回复。

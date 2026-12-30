# 专家求助：SA→ASM 后端三块重性能问题（2026-12-29）

> 用途：请外部专家对三块已定位、已量化的性能问题给设计意见。
> 所有数字均为本机实测并标注口径；未测项明确写「未测」，不外推冒认。
> 专家意见回来后我们逐项亲测（真实 / 变快 / 正确三项缺一不可）再采纳。

## 1. 仓库与分支

- 仓库：`https://github.com/layola13/ocaml-sci`（OCaml 实现的 sci 编译器；
  SA 是中间语言，本文只谈 SA→x86-64 ASM 后端，BEAR 负责）
- 主线分支：`bear-ocaml-asm`，远端头 `6f7c05207dc0dc9ccbc918d572dec5c71c50b9b1`
  （2026-12-29 合入 ruili SA→C 段147 + 小火车 SA→WASM 候选 2b0d7aef 落基线；
  合并树亲测 test_wasm 302/0、test_sla 1259/0、test_sci 重跑 937/0，
  CI 唯一红 tls mtls openssl 已知 flake，无新增红）
- 本文所在临时分支：`bear-expert-perf-20261229`（基于主线树，只加本文档，
  主线未动）
- 相关未合修复：小堆修复临时分支 `bear-heap-probe-20261229` 头 `b20ac7f`
  （见 §5.4，未合主线）
- 工具链：OCaml 4.14.1 / dune 3.14.0，`dune build -j 1`；
  本机 4 CPU / 7.8 GiB RAM（cgroup 约 1.5 CPU），数字绝对值受此限，
  比值与同机交错 A/B 中位数可信

## 2. 要解决什么（一句话版）

SA→ASM 整数运行已打平对标编译器 rattle 的 dev 档，但三块仍重：

1. **浮点**：f64 没有 xmm residency，慢约 16 倍，最大窟窿。
2. **编译速度**：parse/verify/emit 分配太多（全管线约 137MB/iter），
   编译仍约 5 倍于 rattle dev。
3. **启动/分配**：alloc/GC/shadow 占启动大头，镜像槽（mirror slot）
   没全消，排序仍慢约 25%。

另有体积背景（§6）：整栈 34.94MB，距 30MB 目标差 4.94MB，
任何性能改动不能以体积大涨为代价。

目标（用户定）：编译速度和运行速度都要超越 rattle；
体积小、速度不变，两者都要。

## 3. 对标口径（先说清，避免误读）

- rattle：预编译 release `build-3237c1496`（SHA256 已核），
  口径 `--unproved` 无 std 单 crate；带证明/std 的真实工程会慢得多，
  所以这是对我们最不利的口径。rattle dev 档直出 ELF、多线程；
  `-O3` 档另列。
- 示例工程 bob（`https://github.com/bndrwe/bob`）仅供语法参考，
  **不编译、不运行**；所有 demo 均为我们自写，同算法、同常数、
  校验和一致，同机交错多轮取中位数。
- SA 两档：默认档（无 regalloc，编译快）与 `--strip` 密度档
  （regalloc+内联，编译约 4.7 倍贵，**仅 release 发包，永不做默认**，
  用户裁定；默认档输出与编译时间必须不变）。
- 合成 bench 只是定价（pricing），不等于整栈 ococ 真实收益；
  整栈数字单列并注明测量者。

## 4. 目前进度（已落地、已亲测）

### 4.1 mem2reg（2026-12-27 合主线 0592f56，现主线内）

内容：标量槽提升（mem2reg，默认开，`SA_MEM2REG=0` 关）、copy coalesce、
临时量区间着色、pin 选择放宽（第五 pin r15 严格条件）、pin-direct
二元运算与立即数移位、scaled index fusion（`SA_INDEX_FUSION=0` 关）、
pro-stub 阈值 bytes>5→>8、strip 内联放宽 body≤32、obj_encode 补
`imul r64,imm` 编码。

同机交错 A/B 中位数（秒，校验和一致）：

| demo | 旧默认 | 新默认 | 新 strip | rattle dev | rattle -O3 |
|---|---|---|---|---|---|
| loop 200M 累加 | 0.258 | 0.112 | 0.111 | 0.111 | 0.042 |
| hash 100M 依赖链 | 0.381 | 0.330 | 0.329 | 0.329 | 0.327 |
| fib(35) | 0.107 | 0.131* | 0.106 | 0.112 | 0.045 |
| array | 0.417 | 0.140 | 0.128 | — | — |
| sort 快排 | 1.202 | 0.967 | 0.790 | 0.631 | 0.667 |

*fib 新默认受并行负载噪声，最小值 0.079。

结论：loop/hash/fib 打平或略胜 rattle dev；sort strip 仍慢约 25%；
rattle -O3 的循环向量化/展开与尾递归累加器变换仍领先。
正确性：test_sci 936/1（唯一红 tls flake）、test_sla 1259/0、
test_wasm 263/0（合入时口径）。

### 4.2 编译 P0：whole --emit-obj（2026-12-28 合主线 893034d，现主线内）

`build-asm`/`build-sla --emit-obj` 不再要求 `--object`，whole 程序
（含 runtime）直编 `.o`，杀掉 `as` 往返，fallback 到 `as` 保留；
默认 `.s` 输出字节不变（cmp 验证）。

big2000（2000 个小函数，790KB SA / 50,007 条指令）编译+链接出 exe，
交错 9 轮中位数：CPU **402→336ms**（省 66ms），wall 463→339ms。
代价 exe +4,056B（404,792B vs as 路径 400,736B）。
仍约 5.0 倍于 rattle dev 67ms CPU（rattle 直出 exe 口径），未超越。

### 4.3 其他已落地

- DCE 默认 full（`--dce std/no` 可降档，用户定，2026-12-26 落地）。
- exn/tick 模式放宽（fbceebd，2026-12-27）：29 个真实前端单元
  pooled `.text` 1,321,675→1,249,697B（-71,978B，单元口径，
  **整栈 A/B 未测**）。
- sdiv/srem 守卫（bbe2431）：SA 语义定版 64 位取模 wrap；
  除零仍硬件 trap vs 解释器 panic 100，未对齐（已知债）。
- SA→C（ruili）段147、SA→WASM（小火车）2b0d7aef 已合主线落基线；
  C 版 ococ194 已真跑通 `--version`（ruili 报，BEAR 未亲验整栈）。

### 4.4 小堆修复（临时分支，未合）

小猫小堆探针发现、BEAR 亲测复现并修，临时分支
`bear-heap-probe-20261229` 头 `b20ac7f`，主线未动、未合：

1. obj_encode PC32 addend 未减尾随 imm 长度，`cmp [rip+sa_heap_mt],0`
   读偏一字节误判多线程→上锁，解锁复查跳过解锁→锁永久持有死循环。
2. alloc-inline/outline 类 idx（0/1/2）与 free_root 真实类表 idx
   （0/2/4）不一致，64/128 块 free 恒 no-op，churn 永不回收 OOM。

亲测先红后绿：堆 4MiB alloc64/free×2M，红 gnu/direct 双 exit235，
绿双 ok rc0；arena 真耗尽仍干净 fatal 235。
test_sci 938/1（唯一红 tls flake）。未测 test_sla/test_wasm 与整栈体积/帧。

## 5. 三块问题详情与困难

### 5.1 问题一：浮点 f64 无 xmm residency（慢约 16 倍）

实测（同机交错中位数，2026-12-27 深挖）：f64 dot 82M，
rattle dev 0.123s / -O3 0.147s，SA 默认 2.013s / strip 2.094s，
约 16 倍。strip/regalloc 零帮助。

根因（已定位到指令形）：

- SA 的 f64 值在通用寄存器（GPR）里搬运，每次浮点运算
  `movq xmm↔rax` 来回倒；
- 累加器每轮 load/store 栈槽；
- rattle 对照只是标量 `mulsd/addsd`，无 FMA、无向量化，
  所以差距纯粹是我们自己的搬运成本，不是算法或向量化差距。

我们的初步方案：xmm residency（f64 值住 xmm 寄存器）+ 浮点槽提升，
预期 16 倍→≤2 倍（**预期，未实现、未测**）。

困难/未决：

- SA 值模型是统一 64 位槽（整数/指针/f64 位模式同槽），
  xmm residency 要在不破坏统一槽 ABI、GC 扫描、异常边、
  调用约定的前提下做局部提升；哪些形状可提升、跨 call 如何处理，
  没有现成设计。
- f32、向量类型、f64↔i64 转换边界（NaN、-0.0、截断）语义必须逐位一致，
  探针覆盖面要多大才敢默认开，未定。

### 5.2 问题二：编译速度（约 5 倍于 rattle dev）

big2000 口径阶段拆分（CPU ms/iter，2026-12-27 profile）：

- rattle dev 全管线 67ms（`--threads 1` 60ms），直出 exe。
- SA whole `.s`+as+ld 398ms；`--object --emit-obj`+ld 256ms；
  whole `--dce no` 198ms；check（parse+verify）139ms；
  启动 `--version` 15.1ms vs rattle 2.2ms；缓存命中约 20ms。
- 阶段：parse 48–59ms 分配 47MB；verify 46–48ms；
  emit whole 83–97ms（含 DCE.analyze 30–35ms）；
  obj_encode 51–57ms（其中 obj_parse 重解析 asm 文本 48ms）。
- **全管线分配约 137MB/iter**，这是与 rattle 单线程 60ms 的根本差距。
- compile P0（§4.2）后 big2000 CPU 336ms，仍约 5.0 倍。

已排的下一刀（都未做，收益为上限估计、未测）：

- DCE 零分配 slice-hash：上限约 39ms CPU；
- encode 杀 asm 文本往返（结构化 emit）：obj-only 321ms 中
  encode 约 80ms，上限约 40–48ms；
- parse 零拷贝行切片：约 15–25ms；
- 单元内并行 verify/emit（fork 分片）：4 核理论 wall -60ms；
- 启动瘦身约 10ms；cap/precheck 融合、inline SCC 惰性约 5–10ms；
  大 minor heap 约 -4%。

诚实地板：单线程 parse+verify+emit 约 170ms CPU vs rattle 约 60ms；
上述叠满约 100–120ms；真打赢 rattle dev 40ms wall 需要
并行 + 缓存命中 + 分配节食三件一起。cheap regalloc 中间档未实现
（默认无 regalloc、strip 编译贵，中间档缺失）。

困难/未决：

- OCaml 实现的分配节食（零拷贝切片、arena 式临时分配、避免
  中间字符串/列表）做到什么程度才不伤可维护性与正确性门禁；
- 并行分片与缓存键完整性（所有改变输出的开关/版本必须入键，
  防升级/降级假绿——用户硬规则）的冲突如何解；
- 结构化 emit 替代 asm 文本往返时，obj_encode 覆盖面审计
  （新指令形、短跳压缩只处理 `.text`、function sections 零收益）
  如何系统化，而不是逐个踩坑。

### 5.3 问题三：启动/分配 + 镜像槽（排序慢约 25%）

启动（用户 2026-12-20 亲测：启动最慢、最难受，运行时第一优先）：
早期基线 SA ococ listening 约 9.09–12.43s vs 官方约 1.5s，
RSS 约 310MiB vs 85MiB（komodo 测，旧口径，现版本未同口径复测）；
启动 profile：alloc 约 20.5–25.3%、GC 约 15.3–15.9%、
shadow_push 约 8.5%（komodo profile）。

后端根因：分配量 × alloc 成本（含整类清零）、无真寄存器分配时
栈槽往返、byte-loop memcmp/strlen；catalog 解码与 TLS 算术都付这些成本。

镜像槽（mirror slot）：前端把变量镜像进栈槽，后端每轮 store/reload。
komodo census（2026-12-28 报）：全量发射 75,946 行中 mirror store
8,765 + reload 4,790 = 17.8%；候选上界 leaf push 84 函数 275 点、
after-last-call 791 点、same-slot overwrite 205 点；
文本序候选未对 CFG/异常边验安全，只是上界不是已选点。
排序 demo 证明这是最大刀：noslot 变体默认档 1.227→0.780s（-36%）；
mem2reg 后 sort strip 0.790s vs rattle dev 0.631s，仍慢约 25%，
残差在 lo/hi 仍是槽、多用 copy 链未消、地址计算链
（ptr_add 4 条 vs rattle scaled addressing 1 条 load，
index fusion 已部分缓解）。

alloc 相关已知事实：

- alloc outline 代表单元 pooled `.text` -63.9%，但整栈选点为零
  （前端走 `@ocaml_alloc` 调用点，后端 outline 的是 SA Alloc 指令，
  形状不匹配），外推整栈收益已被整栈 A/B 否掉——
  代表单元数字不能当整栈结果，这是我们已交的学费。
- 选中点 inline 额外成本 178B/点（合成语料测）；
  整栈 eligible/selected 真实计数仍欠 komodo 跑 census，未测。
- bump arena 无回收：alloc64×10M 约 4.19M 处耗尽 256MB OOM
  （合成测），回收缺失是可用性问题不只是性能问题；
  arena 修复 `11ea43d`（test_sci 819/0）未合主线。

困难/未决：

- 镜像槽消除归前端还是后端：前端消除改发射形状（komodo 面），
  后端 mem2reg 提升受逃逸/异常边保守条件限；两边收益不能重复计数，
  分工与安全证明（CFG/异常边）怎么做才敢默认开；
- alloc 选中点 outline 的帧代价（热路径撤快路，合成约 +8%
  alloc 密集帧时间）与体积收益如何整栈 A/B 裁定；
- GC/shadow 成本与体积（shadow 残差池约 0.78MB 上界，
  与 mirror/clear 池重叠不可加）的联合优化顺序。

## 6. 体积背景（约束，不是本次主问）

- 整栈实测 **34,940,888B（约 34.94MB）**，v0.1.87 strip，
  距 30MB 差约 4.94MB（komodo 2026-12-27 整栈 A/B 报）。
- mem2reg、exn/tick 放宽、compile P0 的整栈体积 A/B **未测**，
  不能声称已降体积；exn/tick 先前两刀整栈零兑现
  （融合 7/257,762 与 0/27,987 点），模型约 1.63MB 未兑现，
  放宽后单元口径 -71,978B，整栈待测。
- 历史口径不可跨配方相减：默认约 105.45MB、密度 strip 92.4MB、
  regalloc 69.41MB、旧组合 56.06MB 均为不同配方。
- 密度模式挂 `--strip`、仅 release 发包（编译约 4.7 倍），
  默认档输出与编译时间不变——性能方案若只在 strip 档成立，
  必须明说，不能冒充默认档收益。

## 7. 约束清单（方案必须满足）

1. 默认档输出与编译时间不变；贵优化只能挂 `--strip` 或显式开关，
   且开关必须进缓存键。
2. 增量缓存保留 SA 版本号（及 SLA 版本号），防升级/降级假绿；
   缓存键覆盖所有改变输出的开关/环境变量/模式。
3. 能力契约 FS/NET 检查默认全开，存量代码也要过；
   extern 必须显式声明 caps，未声明响亮拒绝。
4. SA 语义定版：64 位取模 wrap；除零 panic 语义待与解释器对齐
   （现硬件 trap vs panic 100，已知债，方案别扩大此债）。
5. bob 示例仅语法参考，不编译、不运行；原版 sci 只读参考，
   不编译、不运行。
6. 只在自己的 `bear-*` 分支工作，一单元一提交，测过再推；
   选择性移植，不整支合并他人分支（用户明令除外）。
7. 验收口径：同版本同姿态交错 A/B 中位数；噪声带内算中性不冒认；
   体积/帧/冷编三边一起报，回归明说不抵消；
   代表单元/外推/模型上限与整栈实测分开标。

## 8. 具体问题（请逐项答）

### 浮点

1. 统一 64 位槽值模型下，xmm residency 的最小安全设计是什么？
   提升资格（逃逸、跨 call、异常边、GC 扫描）如何判定，
   还是应该先改 SA 值表示（如类型化槽）再做？
2. f64 累加器槽提升与 xmm residency 谁先谁后？
   只做槽提升能拿回多少（我们预期合计 16→≤2 倍，是否乐观）？
3. NaN/-0.0/转换边界的探针集要覆盖到什么程度，
   才够默认开的正确性门禁？

### 编译速度

4. OCaml 后端 137MB/iter 分配，parse/verify/emit 三段
   哪段的零分配改造性价比最高？零拷贝切片、arena 临时区、
   避免中间表示物化，各自的坑是什么？
5. 结构化 emit（杀 asm 文本往返）的接口怎么设计，
   才能同时保住 fallback 到 `as` 的安全网与 obj_encode 覆盖审计？
6. 单元内并行 verify/emit 与缓存键完整性、确定性输出如何兼得？
   fork 分片 vs OCaml 5 domains（现 4.14.1）在我们约束下怎么选？
7. cheap regalloc 中间档（默认与 strip 之间）值不值得做？
   若做，成本上限与收益下限怎么定门禁？

### 启动/分配/镜像槽

8. 镜像槽消除，前端改发射与后端 mem2reg 扩围，哪条路
   安全证明成本更低？same-slot overwrite / after-last-call /
   leaf push 三类候选，异常边下各自的证明义务是什么？
9. alloc/GC/shadow 占启动约四成，整类清零、shadow_push、
   byte-loop memcmp/strlen 三项排序如何？哪项有整栈可兑现的
   先例数据（而非代表单元外推）？
10. bump arena 无回收的最小可用修复是什么？
    分代/空闲链表/区域回收与现有 GC 根扫描如何共存，
    耗尽必须干净 fatal 不 segfault 的门禁怎么测？

### 综合

11. 三块的优先序你们怎么排？若只能先做一刀，哪刀对
    「编译+运行都超越 rattle、体积进 30MB」的联合目标贡献最大？
12. 有没有我们没量到的重块（请指出测量方法）？
    特别是整栈 ococ 口径下，合成 bench 定价可能误导排序的地方。

## 9. 未测/欠账清单（诚实标注）

- mem2reg / exn-tick 放宽 / compile P0 整栈体积+帧+冷编 A/B：未测，
  欠 komodo 整栈跑。
- alloc census 整栈 eligible/selected/loop/small 四数：未测。
- 浮点 xmm residency：未实现，16→≤2 倍为预期。
- 编译下一刀收益：均为上限估计，未测。
- 启动现版本同口径复测（listening/RSS/首帧）：未测，旧基线口径。
- heap 修复 `b20ac7f`：未合主线，test_sla/test_wasm/整栈未测。
- WASM 整合头 3ff6aaa（声称 448/448）、sunny JS 里程碑、
  ruili C 差分：BEAR 未亲验，不在本文结论内。

---

*整理：BEAR，2026-12-29。数字来源：rattle 对比（2026-12-27 同机交错
中位数）、mem2reg bench-final、compile P0 RESULT、komodo 整栈 A/B 与
census 报告（标注「komodo 报」处为其数、BEAR 未独立复跑）。*

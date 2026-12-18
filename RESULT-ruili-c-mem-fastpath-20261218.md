# RESULT ruili-c 访存快路径优化 2026-12-18

基线：ruili-c 头 edab3388bc1ab2baadab2310a705ac63ce9b3ffe（已推送远程），
全量基线 751 passed; 0 failed。muse 64206 同意顺序第一（性能基线评估
RESULT-ruili-c-perf-baseline-eval-20261218.md 建议 1）；用户 2026-12-18
强调安全/性能/速度。语义不变：动态精确检查，不依赖 referee 证明，
slack/over-bound/const 语义全保留慢路径。脚本与读数
~/workspace/ocaml-sci-tmp/perf-fastpath/{bench.py,probe.sa,suite-*.log}。

## 1. 实现

- `sa_reg_lookup_ex` memo 前置：exact base 与严格 interior 命中免 exact
  hash 探查；end 指针（d==size>0）仍先查 exact，相邻块 base 优先语义
  不变（live 区间互不重叠除同 base，严格 interior 内无 exact base）。
- 新增 `sa_reg_memo_const` 标记（exact/interior 填充时定，invalidate/
  remove 清除）：const 块永不裸访存，shadow 路由不变。
- 内联快路径 `sa_cx_inbound_fast` 谓词（memo 命中 + 非 const + 全界内）
  + `sa_cx_load_fast/store_fast/atomic_load_fast/atomic_store_fast`
  （SA_INLINE always_inline，packed struct 裸访存，asm barrier 隐藏
  provenance 免 gcc array-bounds 警告/fortify 误报）：命中即裸
  load/store/__atomic，位级等同慢路径（非 const 界内真实内存权威，
  shadow 字节只在 >= 注册大小处）；miss/straddle/slack/const/负偏移/
  past-cap/未知/null 全回落原 checked helper 并回填 memo。
- rmw/cmpxchg 代码生成加 inbound 谓词跳过 slack helper 调用；
  memcpy/memmove/memset dst 界内命中走 sa_raw_memmove/memset
  （源仍先 staging，overlap 由 memmove 语义覆盖）。
- 代码生成 load/store/atomic 改发 _fast 名；保留名 +9
  （memo_const/inbound/load/store/atomic fast/packed 三形）。
- 未动：funnel staging/out/slot、recv sentinel（63269 不变）、
  alloc/free 注册、prelude 发射量。

## 2. 性能前后（同机同口径，bench.py 中位 5 轮，-O2）

| 程序 | gcc 前 | gcc 后 | clang 前 | clang 后 |
|---|---|---|---|---|
| loadstore 2e7 | 23.1 ns | 1.7 ns | 13.0 ns | 2.4 ns |
| interior 2e7 | 23.2 ns | 2.3 ns | 17.1 ns | 2.9 ns |
| slack 2e7 | 32.3 ns | 30.5 ns | 15.7 ns | 15.4 ns |
| allocfree 2e6 | 113 ns | 113 ns | 61 ns | 56 ns |
| memset4k 2e5 | 86 ns | 73 ns | 83 ns | 75 ns |

loadstore gcc 约 14x、clang 约 5x，落入评估预期 2–4 ns 区间
（裸 C 0.7 ns，asm 2.3 ns：C 路逐字访存已与 asm 同量级）。
slack 形仍走 shadow 慢路径（语义必需），基本不变，符合预期。
allocfree 未动（建议 3 另段）。本机 1.5 CPU 配额，绝对值含噪声，
倍数口径优先；后值取三轮 bench 中位轮。

## 3. 探针与全量

- 新增 `core_mem_fastpath` 31 检查（exact/interior/宽度 1-4-8/
  straddle/slack/双块交替 memo thrash/const 别名写读/atomic
  load-store-rmw-cmpxchg 界内+slack/memcpy/memset 界内+straddle），
  期望先手工核解释器 ok exit 0（初版 const 直写被 referee
  ConstMutation 拒、const 期望值误算，双端同 err 后修正登记）。
- emit-text 检查 `emit_c mem fastpath memo inline`。
- fail-before 全量：751 passed; 2 failed; 0 skipped，恰 emit-text
  新检查 + `tls server asm 1302 mtls openssl` 预存 flaky；
  语义探针基线即 pass（性能段，登记）。
- 手工 pass-after：build-c cc/clang `-std=c99 -pedantic-errors
  -Wall -Wextra -O2` 零警告 ok exit 0；ASan/UBSan
  （detect_leaks=0）ok。
- pass-after 首轮 751/2（cut4a/cut4b emit-text pin 旧调用点名，
  改 pin _fast 名）；复跑 752/1（`core_http_client_sse` flaky）；
  再复跑 **752 passed; 1 failed; 0 skipped**，唯一
  `tls server asm 1302 mtls openssl` 预存 flaky，sse 复跑 ok，
  无新失败名（总例 753 = 基线 751 + 探针 + emit-text）。
  中间一轮全量被 runtime 重启打断（93 ok 处），重跑取数登记。

## 4. 残差

- slack/over-bound 访存仍 shadow 慢路径（~30/15 ns），语义必需；
  referee 证明裸访存开关未做（动态检查已达同量级，无需新裁定）。
- 双块交替访存 memo thrash：每次 miss 回落慢路径回填，正确性
  探针钉住，性能未测（多块工作集另行定价）。
- alloc/free 快路径、prelude 按需发射、staging 拆分未动
  （评估建议 2/3/4 顺序待 muse）。
- recv/read cap sentinel 待裁不变（63269）；未知指针洞、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁强符号/不镜像集。

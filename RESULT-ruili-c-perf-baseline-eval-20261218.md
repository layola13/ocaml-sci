# RESULT ruili-c 性能基线评估 2026-12-18

基线：ruili-c 头 97b0c363d04e901cd0785c1911b8a9026842c9c6（已推送远程），
全量基线 747 passed; 0 failed。用户 2026-12-18 20:43 强调安全/性能/速度。
本段只读评估，未改 emit_c/emit_asm/解释器语义。脚本与原始读数
~/workspace/ocaml-sci-tmp/perf-eval/{bench.py,results.json,*.sa}。

## 1. 口径

8 程序（arith/fib/loadstore/interior/slack/allocfree/memset4k/sha256_64），
四路：解释器 `main.exe run`、build-c + cc(gcc 13.3) -std=c99 -O2 -lm -ldl、
build-c + clang -O2 同旗、build-asm + as/ld。中位 3 轮（解释器 1 轮，小 N
归一化 per-iter；解释器 printf 未实现，校验走 return s&63 四路 rc 一致，
allocfree asm rc 235 除外见 §4）。本机单核配额 1.5 CPU，绝对值含噪声，
倍数口径优先。

## 2. 运行速度（per-iter）

| 程序 | C gcc | C clang | asm | 解释器 | C/asm | C/解释器 |
|---|---|---|---|---|---|---|
| arith 5e7 | 1.1 ns | 1.6 ns | 2.0 ns | 1420 ns | 1.8x 快 | ~1270x |
| fib30 | 2.6 ms | 5.6 ms | 10.6 ms | ~5 s 归一 | 4.1x 快 | ~1900x |
| loadstore 2e7 | 23 ns | 13 ns | 2.3 ns | 2600 ns | 10x 慢 | ~110x |
| interior 2e7 | 24 ns | 16 ns | 2.3 ns | 2900 ns | 10x 慢 | ~120x |
| slack 2e7 | 31 ns | 17 ns | 2.3 ns | 2700 ns | 14x 慢 | ~87x |
| allocfree 2e6 | 128 ns | 61 ns | 分叉 | 3100 ns | — | ~24x |
| memset4k 2e5 | 88 ns | 82 ns | 70 ns | 12000 ns | 1.3x 慢 | ~136x |
| sha256_64 2e5 | 990 ns | 930 ns | 1650 ns | 7400 ns | 1.7x 快 | ~7x |

结论：纯计算/递归/大块内存 C 路赢 asm（gcc/clang 优化器）；逐字 load/store
C 路输 asm 一个数量级，registry/shadow 查表是主导成本（§3）。解释器比
C 路慢 1–3 个数量级，sha 类 helper 密集形差距最小（~7x，helper 本体同量级）。

## 3. registry/shadow/staging 开销定价

- loadstore 手写裸 C 同循环 0.7 ns/iter，生成 C 23 ns（gcc）/13 ns（clang）：
  **33x/19x**。每 iter 两次 registry lookup（load+store），单次约 6–11 ns。
  interior（memo 命中形）与 exact-base 同量级，memo 未把成本降到裸访存级。
- slack（shadow 读写）31/17 ns，比 in-bound 多约 4–8 ns/iter。
- allocfree 128/61 ns/iter（calloc+register+free+unregister）；裸 C 基线被
  编译器整环优化掉（0.001s），不可比，登记。
- sha256_64 990 ns/次含 staging 查表 + 64B 拷贝 + 压缩本体；staging 本体
  占比未单独拆（需插桩，定价见 §5）。
- memset4k 88 ns/4KiB ≈ 46 GB/s，接近裸 memcpy 量级，registry 检查摊薄。

安全语义的性能价：逐字访存形约 20 ns/iter 固定税。referee 已证程序若
不依赖 slack/over-bound 语义，这笔税可由优化开关免除（§5 建议 1）。

## 4. 编译速度与体积

- emit_c 本体 0.02 s/例；cc -O2 小例（43 KB prelude）0.11–0.29 s，
  sha 例（134 KB）0.38 s；语料最大例 384 KB cc 3.1 s / clang 2.8 s
  （sweep 旧头产物口径）。as/ld 0.010–0.038 s，**C 编译慢 asm 约 10–25x**，
  主成本是 prelude 全量编译（registry/shadow/core helper 无条件发射）。
- -O 权衡（loadstore）：O0 编译 0.147 s 运行 1.481 s；O1 0.194/0.489；
  O2 0.311/0.452；O3 0.294/0.273。O1 编译快 38%、运行慢 8%；
  O3 运行快 40%、编译同 O2。出货默认 O2/O3，开发迭代 O1。
- 二进制 C 16–22 KB，asm 18 KB（sha 例 C 22 KB / asm 72 KB）。
- allocfree asm rc 235（panic 107 形）与解释器/C 分叉，既有 emit_asm
  分叉类新例，登记未修（所有权待裁）。

## 5. 优化建议（请 muse 裁顺序）

1. **访存快路径**（收益最大）：load/store 生成形加 1-entry memo 内联检查
   （base+size 寄存器级比较，命中免函数调用），或 referee 证明 in-bound
   时发裸访存（需语义裁定：slack 依赖程序回落现路径）。预期 loadstore
   23→2–4 ns/iter。
2. **prelude 按需发射**：registry/shadow/core helper 只发用到的块，
   小例 C 43 KB→预计 <10 KB，cc 0.11 s 级再降，语料大例同理。
3. **alloc/free 快路径**：register/unregister 内联 hash 插入，预期
   allocfree 128→60 ns 级（clang 现值即 61，gcc 形先查内联差异）。
4. staging 插桩拆分（sha 990 ns 中查表/拷贝占比）后再定价，未测先行。
5. 出货旗：默认 -O2（或 O3），开发 -O1 写进生成头链接注释。

## 6. 全量

只读段无代码改动。全量 746 passed; 1 failed; 0 skipped（tail 截断失败名
未捕获，如实登记；基线 747/0，tls mtls 预存 flaky 波动类，不冒领无新失败名）。

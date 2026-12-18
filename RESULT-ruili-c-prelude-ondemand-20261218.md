# RESULT ruili-c prelude 按需发射优化 2026-12-18

基线：ruili-c 头 5f52d947f82a3b09d325e4fe4267ada718fbb700（已推送远程），
全量基线 752 passed; 1 failed（tls mtls 预存 flaky）。muse 64206 同意
顺序第二（性能基线评估 RESULT-ruili-c-perf-baseline-eval-20261218.md
建议 2）；用户 2026-12-18 强调安全/性能/速度。语义不变：只省略
可证无引用的内部 static 块。脚本与读数
~/workspace/ocaml-sci-tmp/prelude-ondemand/{bench.py,bench.json,
bench-o01.json,suite-before.log,suite-after.log,probe.sa}。

## 1. 实现

无条件 prelude（~47 KB）拆六块按需发射，flag 由指令面 + 声明
extern 面计算（lib/emit_c.ml +77/-8）：

- registry/shadow/const 表（22.8 KB）：内存指令、alloc、声明 core
  extern、builtin stage 用户（print/write_file/read_file）、mem/
  libc-malloc 声明任一触发。Release 单独不触发（只 free 已证
  alloc 根，标量 release 无代码）。
- frame 栈注册（1.5 KB）：stack_alloc 指令或 mem 声明
  （sa_cx_libc_is_stack 读 frame 表）。
- stage staging（1.3 KB）：core/builtin-stage/mem 声明或
  memcpy/memmove 指令（源 staging）。
- out/slot funnel（6.7 KB）：core 或 builtin-stage 声明
  （slot 经 out_copy，sys_read_file 用 slot64）。
- checked load/store/atomic/rmw/cmpxchg/memcpy_dst/memset_dst
  （9.0 KB）：内存指令或 mem 声明（sa_cx_mem_copy 用 memcpy_dst）。
- fast 内联访存（4.5 KB）：内存指令。

声明 core extern 保留全部 funnel 块：弱定义按声明发射，链接的
runtime 可调用 SA 代码未调用的名字，语义面不变。family helper
块原有声明门控未动。sa_reg_init 定义随 registry 块门控（无
registry 时无处查 const）。保留名表不变（保守防撞名）。

## 2. 体积与编译速度（同机，before=基线 5f52d94 生成）

| 程序 | C 体积 before→after | gcc -O0 | gcc -O1 | gcc -O2 | clang -O2 |
|---|---|---|---|---|---|
| arith 纯计算 | 48542→2700 B | 0.150→0.061 s | 0.067→0.061 | 0.069→0.062 | 0.112→0.104 |
| fib 纯计算 | 48893→3051 B | 0.152→0.061 | 0.068→0.060 | 0.102→0.096 | 0.113→0.103 |
| probe printf+const | 48687→2759 B | 0.149→0.060 | 0.069→0.062 | 0.069→0.063 | 0.113→0.101 |
| loadstore alloc+访存 | 48817→39295 B | 0.152→0.133 | 0.196→0.195 | 0.278→0.284 | 0.331→0.316 |
| sha256_64 core | 140355→138869 B | 0.396→0.393 | 0.256→0.258 | 0.371→0.381 | 0.355→0.363 |

中位 7 轮。纯计算体积约 18x 降、-O0 编译约 2.5x；-O1/-O2
未用 static 函数本就被快速消除，收益约 10%，地板是 cc 启动 +
系统头（空文件同头 0.053-0.056 s）。loadstore 只省 funnel+
frame，checked/fast/registry 语义必需；sha 类 core 程序成本在
family helper 块（声明粒度），本段基本不动，如实登记——评估
「prelude 全量编译是主成本」对 -O0/小例成立，对 -O2 core 例
不成立，主成本是 family 块与实际用到的 checked/fast 优化。

## 3. 探针与全量

- emit-text 检查 `emit_c prelude on-demand`：pure 无
  reg/shadow/stage/fast 且 <10 KB；loadstore 有 reg/fast 无
  out_copy/frame；print 有 stage 无 fast；stack_alloc 有
  frame；core 声明有 out_copy/stage。
- run_case `core_prelude_ondemand`：const+libc printf 求和
  1..100 输出 v=5050（解释器不实现 printf，手算核期望，
  登记；基线即 pass）。
- fail-before 全量：754 passed; 1 failed; 0 skipped，恰新
  emit-text 检查，无 flaky。
- 手工 pass-after：arith/loadstore/sha/fib build-c
  cc `-std=c99 -pedantic-errors -Wall -Wextra -O2` 零警告；
  probe printf 格式警告为既有（基线同）；ASan/UBSan
  （detect_leaks=0）四例 ok。
- pass-after 全量：**755 passed; 0 failed; 0 skipped**，
  无失败名（总例 755 = 基线 753 + 探针 + emit-text；
  tls mtls 本轮绿）。

## 4. 残差

- family helper 块仍声明粒度全量发射（1 个 fs 名拖入整个
  fs 块）；per-name helper 发射是下一量级重构，未动。
- 系统头（stdint/stddef/stdlib/string/stdio）无条件包含，
  cc 启动+头约 0.05 s 地板；printf 等 libc extern 靠
  stdio 原型，未做头按需。
- 小 helper（sa_f64/sa_bits/sa_sext/sa_panic）无条件发射，
  合计不足 0.5 KB，未拆。
- alloc/free 快路径、staging 拆分未动（评估建议 3/4）；
  recv/read cap sentinel 待裁不变（63269）；未知指针洞、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁强符号/不镜像集。

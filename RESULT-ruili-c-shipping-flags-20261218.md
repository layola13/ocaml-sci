# RESULT ruili-c 出货旗注释 2026-12-18

基线：ruili-c 头 f96f6b029618eba5cee1ffde510238e8f56f88d1
（已推送远程，全量 759 passed; 0 failed）。muse 64206 优化顺序第五
（性能基线评估建议 5）。本机 ~/workspace/ocaml-sci，OCaml 5.3.0/
dune 3.25.0，TMPDIR 指 workspace，未连 25027，未碰 SAB/仓
AGENTS.md（已读，C deferred 与派工冲突按派工走）/emit_asm/解释器。
先读 RESULT-ruili-c-perf-baseline-eval-20261218.md 全文。

## 实现

生成 C 头部无条件注释（紧随既有 link 注释，lib/emit_c.ml +7 行）：

    /* build: shipping -O2 (or -O3: same compile time, faster
    run); development -O1 (faster compile, slightly slower
    run). */

依据性能基线 §4 loadstore 实测：-O1 编译快 38%、运行慢 8%（对 -O2）；
-O3 运行快 40%、编译同 -O2。注释只写结论，数字口径留 emit_c.ml
源码注释与基线 RESULT。语义零改动，纯注释发射；纯计算与 core
程序同带（无条件发射，与 link 注释同体例）。

## 探针与全量

- emit-text 检查 `emit_c shipping flags header note`：pure_c 与
  core_c 均含 shipping -O2 / -O3 / development -O1。
- fail-before 全量 **759 passed; 1 failed; 0 skipped**，恰新检查
  （FAIL emit_c shipping flags header note），无 flaky。
- 手工 pass-after：build-c 探针头三行注释如上；cc/clang
  `-std=c99 -pedantic-errors -O2` 编译运行 rc 0（cc 加
  -Wall -Wextra 零警告；clang -Wall -Wextra 两条既有 unused
  fast 函数警告，非本段引入）。
- pass-after 全量 **760 passed; 0 failed; 0 skipped**，无失败名
  （总数 760 = 基线 759 + 1 新检查）。
- scratch ~/workspace/ocaml-sci-tmp/shipping-flags/
  {probe.sa,probe.c,suite-before.log,suite-after.log}。

## 提交链

- checkpoint c73af30c9cb506e4bf7cd5968d2f4fd3176d237f（探针）
- 实现 2cdd86c6ee3e849e438615659e3a569df999fbf5（emit_c.ml +7）
- 本 RESULT 提交（新头，待主会话推送远程并回读）

## 残差

- 优化顺序五项（访存快路径/prelude 按需/alloc 内联/staging
  拆分/出货旗）至此全完。
- recv/read cap sentinel 待裁不变（63269）；未知指针洞、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁强符号/不镜像集。

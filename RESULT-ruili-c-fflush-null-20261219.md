# RESULT ruili-c printf fflush NULL shape (2026-12-19)

基线：`ruili-c` 头 `b319373ab3e566c25e4f49614242ae30ee99736b`
（已推送远程，全量 850 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。
先读 resweep22 RESULT。

## 问题

resweep22 新增 mismatch 定性：interp printf subset 探针
`fflush(&STR)` 假指针形，解释器 fflush 忽略参数返 0，
glibc fflush(非 FILE*) 为 UB，build-c 段错误。探针形
分叉，非 emit_c 缺陷；本段按建议改空指针形。

## 实现

只动 `test/test_sci.ml`，无 lib 改动：

- 新增 emit_c 双端探针 `printf_fflush_null`（run_case，
  prelude 形不入 sweep 集）：printf 后 fflush 再打印 ok，
  期望 `v=5050 s=hi\nok\n` exit 0，钉住 C 端不段错误。
- 两处探针（新 run_case + 既有 expect_run interp printf
  subset）`fflush(&STR)` 改 `fflush(0)`（NULL 刷全部流，
  libc 合法形）；声明同步 `@extern fflush(&f: ptr)` 改
  `(f: ptr)`——`&` 借用参数拒字面 0（CapabilityMismatch，
  手工实证），值形 ptr 与既有 asm 探针声明一致。
- 解释器 fflush 忽略参数语义不变；emit_c 直连 libc
  fflush(NULL) 合法。合法程序语义无变化。

## 探针与全量

scratch `~/workspace/ocaml-sci-tmp/fflush-shape/`：

- 手工 fail-before：假指针形解释器 exit 0 全输出，
  build-c 段错误 rc139；空指针形（声明未改）双端
  CapabilityMismatch rc1；声明改 `(f: ptr)` 后双端
  `v=5050 s=hi` exit 0。既有 printf subset 全程序抽取
  双端逐字节一致 exit 0（sweep 该 mismatch 预期转
  match，下轮 resweep 实证）。
- fail-before 全量 **850 passed; 1 failed; 0 skipped**，
  恰新探针 `emit_c printf_fflush_null (code=139
  out=[])`，无 flaky。
- pass-after 全量 **851 passed; 0 failed; 0 skipped**，
  无失败名（851 = 基线 850 + 新探针；tls/pty flaky
  本轮绿；suite 残留已删未提交）。

提交链：checkpoint（双端探针入 test_sci，假指针形）
-> 实现（两探针改 NULL 形）-> 本 RESULT。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变）。
- %n/unknown loud 碎片 2 例安全侧分叉登记不变；
  fprintf/snprintf 子集、asm stub 三端一致另段定价。
- 剩余 stub 209 名全已裁强符号/不镜像集（语料
  distinct 57），待镜像 0。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

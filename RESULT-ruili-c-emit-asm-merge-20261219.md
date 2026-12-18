# RESULT ruili-c emit_asm merge A 修复段 2026-12-19

基线 ruili-c 头 `a372c607b410b8410c1e2f34d2ec9b1e19dfec90`
（已推送远程，全量 825/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
走）。先读 merge-unknown 评估与 residual-overview RESULT。
scratch `~/workspace/ocaml-sci-tmp/emit-asm-merge/`
（merge_fi/merge_zext2 .sa + suite-before/after.log）。

## 实现

`lib/emit_asm.ml` +242/-74：单趟文本序 reg_ty 扫描换
emit_c 同款流敏感 may-分析（env_in/payload_in/successors/
updates_of/join_into 工作表，join=并集、定义=强更新，
ordinary-op widen、fallible payload、Rdtsc u64 均镜像
emit_c）。ctx.cur_tys 逐指令置 env_in，消费者改收 may-set：

- 通用 div/rem/shr/lt/gt：符号类冲突响亮 Emit_error
  （文案镜像 emit_c，emit_asm 前缀）。
- zext/lshr/逻辑 shr：掩宽冲突响亮。
- variadic extra：float/int 冲突响亮；同类（int 宽度、
  float 宽度）照常 GP/xmm。
- bitcast：f32/f64/非 float 混型响亮（转换形依赖 lhs 类，
  emit_c 按 target 发码无此面，asm 独有守卫）。
- 直行重定型按点位类型（printf float->int、zext i8->u64
  均逐点正确，旧形取文本末态静默错）。

## 探针与全量

新探针 12 例入 test_asm_e2e：冲突响亮六形（printf
float/int、int/float、loop 回边、zext 宽、div 符号、
shr 宽）、同类 merge 对照四形（printf int/float 宽度、
zext 同宽、div 同符号类）、重定型两形（printf、zext）。
期望先核评估读数与 emit_c run_case 期望。

- fail-before：**829 passed; 8 failed; 0 skipped**，恰
  六冲突形（静默发码）+ printf_redefine（f=0.000000）
  + zext_redefine（err），同类对照全绿，无 flaky。
- 手工 pass-after：merge_fi/merge_zext2 build-asm 均
  rc1 响亮冲突文案。
- pass-after：**837 passed; 0 failed; 0 skipped**，
  无失败名（837 = 基线 825 + 12 新探针）。

## 残差

- merge A 关闭；unknown B、repeat count 上限/C 展开、
  AGENTS B 待 muse 裁。
- recv sentinel 待裁不变（63269）；剩余 stub 209 名
  全已裁集。
- fadd 等 float op 的 int/float merge 仍按 float 形发码
  （解释器值类不符属程序面，emit_c 同口径，未扩）。

# RESULT ruili-c emit_asm 镜像 A 实施段 2026-12-19

muse 68491 裁 A 三面打包。基线 ruili-c 头
`3b6a380cbd4a894ec81df2334e71ea7e8b4a11d4`（已推送远程，
全量 917/1 tls flaky），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。先读
RESULT-ruili-c-emit-asm-mirror-eval 与收件箱 68491 原文。

## 提交链

- checkpoint `26dc3ed` 探针入 test_sci
- 实现 `02dd9d8` lib/emit_asm.ml（+23/-4）
- 本 RESULT 单提交收尾

## 实现（三面）

- plain modstate：`sa_modstate_get/set` 别名入 `_u64`
  实现块——声明条件放宽为 plain/_u64 任一声明、
  两名皆未被程序定义时发块，plain 标签与 `_u64`
  标签同体，共表（sa_modstate_tab）自动成立，
  与 emit_c/interp plain 镜像 _u64（komodo 67800）
  同形。两名入 builtin_externs，响亮 stub 不再发。
- cpu_ns：`sa_time_cpu_ns` 克隆 instant_ns 块，
  clock_gettime syscall 228、clock id 换 2
  （CLOCK_PROCESS_CPUTIME_ID，linux x86-64 asm 面
  无 BSD 分叉）；块条件加名，单独声明可达；
  入 builtin_externs。hello GC collect 无条件调用
  （komodo 68258）在 asm 面不再死于此名（thr 族
  仍首死，邻接登记不变）。
- descriptor：零代码，只入探针钉子。asm env buffer
  本就是 [len@+0][bytes@+16] 形，探针钉 env_get
  命中 len/首字节、缺失返 0、set-empty len=0 真块、
  current_exe/current_dir len>0，与 komodo 68020
  定版逐项合。失败返 0 保定版形（评估两问之一，
  muse 68491 只裁 A 未另裁，本段保现形登记）。

## 探针与全量

新探针两例同源（asm_mirror_src：plain/_u64 共表
互读 + 缺键 0、cpu 正且忙循环 20000000 后前进、
descriptor 五检查，exit 0  iff 全过）：

- 文本钉 `asm mirror no stub plain/cpu`：三名
  stub 注释不存、plain/cpu 标签在。
- 实跑钉 `asm mirror plain/cpu/descriptor`：
  emit_asm + as/ld 运行 exit 0。

fail-before **918 passed; 2 failed; 0 skipped**，
恰两新探针（文本钉 condition false、实跑
code=99 stub exit），无 flaky。
pass-after **920 passed; 0 failed; 0 skipped**，
rc0，无失败名（917 基线 + 两新探针 + tls flaky
本跑未现）。

## 残差

- AGENTS B/unknown B/demos 待 muse 裁；
  descriptor 其余 env 族跟随待 komodo/muse 裁
  （68211 未裁不实施 A）；thr 族 + 三缺口
  emit_asm 缺席邻接登记（asm hello 线是否开，
  评估两问之一，未裁）；descriptor 失败返 0
  保定版形登记；recv/epoll sentinel 已裁保
  不变（63269）；tmpnam/tempnam 保登记；
  cpu_ns_src 语料 timeout 常驻形登记；剩余
  stub 209 名全已裁集，待镜像 0；ococ hello
  段待用户放行（线外）。

代推请求：请主会话自 `3b6a380` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。

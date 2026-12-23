# PROBE ruili-c PQ8 abort 三端形（2026-12-23）

依据 muse relay 86547「下一段PQ8开工,完工推回读报」。
基线 4a982a42b1a8a86e5d2e34651813a90b3b5e1dfe
（SQ5 头，已推回读），分支
ruili-c-panic-residual-design，开工现读
HEAD/分支一致、tracked 干净（既有 untracked
scratch 不入仓不删）。不推送、不发 relay、
不改水位；不碰 SAB/残项11/166/169/
resweep99/ococ hello/27 备份。

## 现读枚举（abort 全入口）

仓内 abort 族名只有两名（grep 字面现读）：
libc `abort` 与 `sa_std_process_abort`；
`connection_aborted` 是 errno 名非入口，
无 raise/sa_std_process_raise 入口。

- interp：两名均 `raise (Panic_exn (134,
  "abort"))`（lib/interp.ml:22389/32556），
  run_module 打印 PANIC 整行后返
  128+(134 land 0x7F)=134 exited；
  fork 子同经 run_module `_exit 134`
  （wait st=34304=134<<8）。
- emit_c：`abort` 写 PANIC 整行后真 libc
  abort（AB1，wait -6）；但
  `sa_std_process_abort` 走
  `sa_cx_proc_abort(){ sa_panic(134); }`
  （lib/emit_c.ml:37410），sa_panic_user
  打印整行后 `exit(134)` exited——与
  ASM/interp 文同、死形异，是本段同族
  异形，一并真修复。
- ASM：两名均写整行后 kill SIGABRT
  （AB2，wait -6），exit131 兜底。
- 用户 `panic 134` 三端均 exited134 +
  `PANIC: code=134 panic`，与 abort
  入口文/死形均不同，统一时不得误伤
  （故 interp 须独立 Abort_exn，不按
  Panic_exn code=134 匹配；interp
  Panic_exn(134,"abort") 只有上述两点，
  但用户 panic c 任意，15587）。
- 82713 只裁 101 细节保 interp 形；
  83243 AQ 裁 AB1/AB2 并留 exit 形登记
  等价——86547 派 PQ8 入段统一即新裁
  取代留存，无明示保 134 冲突。

## probe before（17 形三端逐字节）

脚本 .tmp/pq8/probe.py（不入仓），证据
known-fork-registry-pq8-evidence-20261223.jsonl
before 17 行。形：a1-a6 两名×前缀/无前缀/
helper、t1/t2 try_op 邻面、e1/e2
early_return 邻面、f1/f2 fork 子、
d1/d2 SA 自定义同名、b1/b2 双声明单调用、
p1 用户 panic134。

读数：match4 / fork13 / 静默0。
match=e1(early 先行 rc1 三端)、d1/d2
（自定义 42/43 三端）、p1（panic134
exited 三端）。fork13 全为死形分叉、
stdout/stderr 逐字同（f 除外见下）：
interp 两名 exited134（10 形）、emit_c
proc 名 exited134（a2/a4/a6/t1/b1）、
ASM 两名 -6、emit_c abort 名 -6。
f1/f2：interp 子 st=34304、emit_c
abort 子 st=6、proc 子 st=34304；
ASM fork 未实现 stub99（rc99、stdout
仅 before、无文，响亮非静默，KF-NBR-08
邻面既有登记，非 abort 族缺口）。

## 实施方向

1. interp：新增 `Abort_exn`，两名 raise
   之；run_module 捕获后 stderr 写 PANIC
   整行、flush stdout/stderr、SIGABRT
   复位默认+解阻塞、自发信号死（wait
   -6），兜底 _exit 134。bin/main 顶层
   同捕获（call_named/test 路径）。
   宿主内嵌面：run_module 调用方进程随
   abort 死（与 C/ASM 同语义）；套件内
   进程内调用面现读仅 test_sci.ml:26105
   expect_run "interp abort" 一处
   （core_proc_abort 是 emit_c 子进程形、
   asm_abort_case 是 ASM 子进程形），
   pin 改子进程形（fork 子进程内
   run_module，父 waitpid 验 WSIGNALED
   sigabrt+stdout/stderr 文件逐字）。
   call_named/call_function 宿主可捕获
   Abort_exn（不经 run_module 边界时
   宿主存活，明列 RESULT）。
2. emit_c：sa_cx_proc_abort 改写整行后
   真 abort()（内联 fprintf，不依赖
   abort_text chunk 的 abort 名触发面）。
3. ASM 不动（已 -6+整行）。
4. 登记：KF-ABT-01/KF-NBR-02 退役墓碑；
   KF-NBR-08 gaps 记 fork 子 st 现形。
5. 语料 abort1 定向复测 + 478 全扫
   （interp 死形变，全扫口径同 PQ9）。

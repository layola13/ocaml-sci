# RESULT residual5 thr 族+三缺口 emit_asm（2026-12-22）

裁定：muse relay 80509「残项4入账，残余15。回读暂停不挡，派残项5。」
基线：残项4头 88b6b924a0719ab09ffd7df0c1ffbb74a9d418ee（suite 1264/0），
隔离 worktree ~/workspace/ocaml-sci-residual5、分支 ruili-c-residual5。
主树与远程 ruili-c 不动；本段不推送、不发 relay，完工回报父级核推。

## 结论

残项表 #5（thr 族+三缺口 emit_asm 缺席）九名全部真实现落地，
无保 loud 名。残余 15 -> 14（#5 关闭；下述登记分叉不新增残项）。

九名：sa_thr_tls_get/set、sa_thr_mutex_lock/unlock、
sa_thr_cond_wait/broadcast、sa_fd_write、sa_last_errno、
sa_signal_pending。此前 emit_c/interp 已真实现，emit_asm 零命中、
走 loud stub exit 99。

## 探针 fail-before / pass-after

同源小程序（18 项内检：errno 初值 0、tls 未设 0/设后读回/覆写、
mutex lock、cond_wait 0ms 与 30ms 均 110 且 mutex 重持、broadcast、
fd_write 成功 3 / 坏 fd -1 errno 9 / len<0 -1 errno 22、
signal_pending 两次 0；成功打印 fdwok 退 0）：

- fail-before：interp `fdwok` rc0；build-c+cc `fdwok` rc0；
  build-asm 九名 loud stub 注释齐全，as/ld 后运行 rc99。
- pass-after：asm `fdwok` rc0，三面逐字节一致；stub 注释 0。
  cond_wait 30ms 实测整程 real 0.030s（真等，非即答）。

多线程与真信号探针（pin 化前先行验证）：

- clone worker 持 mutex broadcast 唤醒主线程 cond_wait(-1)，
  连跑 5 次 ok rc0。
- 双线程各在 mutex 下自增共享计数 100000 次，总和 200000，ok。
- 信号：程序装 handler 后写就绪字节 R，外部 kill SIGUSR1，
  asm 与 C 两面均读到 bit10（1024）且二次 drain 为 0，ok rc0。

## 实现（lib/emit_asm.ml，+278 行）

- tls：单槽 sa_thr_tls_slot（.bss），未设读 0、set 返 0。
  登记分叉：interp 同为单槽；emit_c 为 _Thread_local，
  asm clone 线程共享此槽（真 per-thread TLS 需改
  pthread_spawn 的 CLONE_SETTLS 面，本段不扩）。
- mutex/cond：零化 32 字节槽首字 futex，与 emit_c 同形。
  mutex 0/1/2（lock cmpxchg 快路、xchg 2 + FUTEX_WAIT 慢路；
  unlock xchg 0、旧值 2 才 FUTEX_WAKE 1）；cond 序列计数
  （broadcast lock add 1 + WAKE INT_MAX）；cond_wait 先读
  序列、放 mutex，-1 无界 FUTEX_WAIT 循环（虚假唤醒允许、
  调用方复查），定时以 CLOCK_MONOTONIC 截止时刻算剩余
  毫秒、到期答 ETIMEDOUT 110，两路均重持 mutex 后返回。
- sa_fd_write：raw write syscall；len<0 答 -1 置 errno 槽
  EINVAL 22；失败答 -1、errno 槽置 -rax；成功答字节数。
- sa_last_errno：读 sa_thr_errno_slot。核过既有面：asm 无
  libc errno，sa_std_last_error_state 是 sa_std 错误码
  （0/1/2/6/9）非 POSIX errno，故新设槽、仅本族写。
  登记分叉：emit_c 的 errno 还会被其他 libc 调用改写、
  interp 模型槽亦有其他写者；asm 槽只随 sa_fd_write 变。
- sa_signal_pending：真实现，未恒 0。首次调用懒装
  rt_sigaction（syscall 13，SA_RESTORER + rt_sigreturn
  restorer，kernel sigaction 32 字节、sigsetsize 8）于
  emit_c 同一精选异步集 17 个信号（1,2,3,10,12,13,14,15,
  16,17,23,26,27,28,29,30,31；致命同步与停止信号保默认
  处置）；handler lock or 置 mask bit=signo；pending 以
  xchg 原子 drain。登记分叉：interp 不建模异步信号恒 0
  （既有），asm 与 emit_c 一致。
- 九名入 builtin_externs 防 loud stub 重复标签；.bss 加
  tls/errno/mask/installed 四槽。用户自有同名定义
  （has_body）时不发本实现，与既有 builtin 同规。

## Pin（test/test_sci.ml，+432 行，suite +7）

- emit_c thr_gaps / interp thr gaps / asm thr gaps：同源
  18 项内检程序三面同答 `fdwok\n` rc0。
- asm thr gaps no stub：九名无 stub 注释且标签齐全（文本 pin）。
- thr signal drain asm+c：两原生面就绪字节后外杀 SIGUSR1，
  bit10 一次 drain、二次 0。
- asm thr cond wake mt：cond_wait(-1) 被 worker broadcast 唤醒。
- asm thr mutex contention mt：双线程 2x100000 计数 = 200000。

## Suite

全量 ./_build/default/test/test_sci.exe：1271 passed; 0 failed;
0 skipped（基线 1264/0，+7 新 pin；判失败看名字，无 FAIL）。
suite/probe 残留已清理，工作树干净。

## 提交

- checkpoint(unproven) 143313c：lib/emit_asm.ml + test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- 未推送（父级核推）；166/169/resweep99/ococ hello 等用户
  本人放行维持不碰；未碰 SAB。

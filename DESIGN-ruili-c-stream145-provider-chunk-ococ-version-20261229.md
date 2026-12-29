# DESIGN ruili-c 段145 sa_std runtime provider chunk（2026-12-29）

依据 muse relay 105207：「段144入账。裁定:做
sa_std runtime provider chunk段145,目标
--version真跑通,真实现带测试推报号,不切
默认。」基线段144头
c4ed7e2ab7824ffa932beba6bee35423c4c2e21f。
流式仍 shadow/env 门控，不切默认；held
（resweep99、inventory166/169、
residual11/21/24/25）、SAB、47 类型差不碰；
不合并 ruili-c。

## probe（盘上亲核）

- 段144 产物 .tmp/stream144/out/runtime.c
  （carrier）亲核：extern130 中 82 名已有
  SA_CORE_LINK core 真定义（emit_c core
  镜像）、sa_math_* 8 名 libm 转发、
  sys_argc/argv/exit 3 名 builtin 强定义、
  memcmp/memmove/memset/mmap/mprotect
  5 名 libc；真缺口恰 31 名 weak stub：
  sa_access/sa_alarm/sa_chmod/sa_dup2/
  sa_fchmod/sa_fcntl/sa_fd_close/
  sa_fd_read/sa_fstat/sa_ioctl/sa_lstat/
  sa_pipe/sa_pty_master_fd/
  sa_pty_spawn_cwd/sa_signal_default/
  sa_signal_ignore/sa_signal_watch/sa_stat/
  sa_term_restore_install/
  sa_term_restore_set_active/sa_thr_detach/
  sa_thr_exit/sa_unix_execve/sa_unix_fork/
  sa_unix_getpgid/sa_unix_getsid/
  sa_unix_kill/sa_unix_lockf/
  sa_unix_setpgid/sa_unix_setsid/
  sa_unix_waitpid。启动先撞 sa_fd_read
  （--version/--help rc1 原文段144 登记）。
- 31 名语义面在 komodo runtime.sa 调用点
  注释（bear 后端 exits 形）：stat 家族填
  raw 144B kernel struct stat、0 或负 errno；
  pipe/dup2/fcntl/access/chmod/fchmod
  0 或负 errno，pipe out 两 i32；
  unix 家族负 errno，waitpid out i32 raw
  status、execve argv/envp pair 向量
  (ptr,len) 对、空 envp 向量=继承；
  signal_watch/ignore/default 0 或负 errno，
  watch 装 handler 置 pending mask
  （bit=signo，与 core sa_signal_pending
  同 mask）；alarm(ms)；ioctl 原始
  result 或负 errno，第三字 buffer/值；
  pty_spawn_cwd forkpty 形（cwd 空继承、
  坏 cwd 子进程 127、status 码+out handle，
  与 core sa_pty_* 同 handle 表）；
  pty_master_fd status+out fd，坏 handle
  非零；term_restore_install 复制 seq
  （255B cap）、存 stdin termios+owner pid，
  handler 仅 active 且 owner 进程写 seq
  到 stdout+恢复 termios 再 re-raise，
  两 exit 恒答 0；thr_detach/exit pthread
  形，exit 不返回；fd_read/fd_close raw
  read/close，-1+errno（与 core sa_fd_write
  同形）。
- 状态共享约束：pty handle 表
  （sa_cx_ptys）、signal pending mask
  （sa_cx_sig_mask）、thr spawn 表都在
  carrier union 的 static 面；provider
  定义必须与 core helper 同 TU（carrier），
  独立 TU 拿不到 static 状态，pty/signal
  会与 core 面分裂。故 provider chunk
  落 carrier union：stream131 多 chunk
  发射时 31 名不再发 weak stub，改发真
  定义 piece，union 按名去重进 carrier
  （carrier 即 provider chunk），
  link_order/manifest 字段集/carrier 规则
  （段135-141）全不变，不加新文件。

## 设计

- lib/emit_c.ml 新增 stream145_provider
  开关（ref，默认 false）+ provider31 名单
  + emit_provider 真定义发射（签名由声明
  生成，与 weak stub 同签名形；arity 不符
  回落 weak stub 响亮，同 core 形）。
  定义强符号（非 weak）：多 chunk 内每
  chunk 发射文本相同，union 去重一份；
  未知 extern 仍 weak stub（段143 裁定
  守：no-provider 响亮）。
- 开关仅 stream131_emit_dir_staged 多
  chunk 分支在逐 chunk 发射期间置 true，
  发射后复位（含异常路径）；单 chunk
  fallback、stream130、默认路径永不置，
  字节不变（478 diffs0 + hello md5 证明）。
- helper 触发：provider 名按族并入既有
  helper 发射条件（thr/signal 面、
  pty 面），仅 provider 开关下生效，
  默认触发集不变。
- 真实现口径：POSIX 直达（read/close/
  stat/lstat/fstat/access/chmod/fchmod/
  pipe2/dup2/fcntl/ioctl/fork/execve/
  waitpid/kill/setsid/setpgid/getpgid/
  getsid/lockf/alarm/setitimer 形/
  sigaction 形/pthread_detach/exit/
  forkpty 形复用 core sa_cx_pty_spawn
  并加 cwd），失败形逐名按调用点注释
  （负 errno / status / -1+errno / 恒 0），
  不发明新语义；Windows 降级形同既有
  core（-38/恒 0 登记）。

## pin / 验真计划

- pin 紧随 stream144 5 名新增：provider
  chunk 形（多 chunk carrier 含真定义、
  无 weak stub 原文）、--version 路径
  synthetic 等价形（fd_read 读 stdin
  EOF 形真跑语义面在 gate synthetic）、
  no-provider 仍响亮（未知 extern 多
  chunk 仍 weak stub；单 chunk provider
  名仍 weak stub 默认形）。
- ococ194 全量重验复用段144 gate
  （tools/stream145_ococ_gate.py 派生，
  staging .tmp/stream145/）：emit 重跑，
  只重编受影响面说清口径（carrier 变、
  其余文件 md5 对照段144 不变者复用
  .o），全量链接，--version/--help
  timeout stdin /dev/null 记录 rc/
  stdout/stderr 原文与墙钟。
- suite 分段（2716 基线+新增，A 分四次
  各 <10 分钟，stdin</dev/null，TMPDIR
  落 .tmp/ 下）；478 mismatch0、
  uncovered218、registry change_log
  183->184、evidence 同步、
  validate/check-view/gate 全过。
- 提交链：DESIGN checkpoint -> 实现+pin
  -> registry/evidence -> RESULT，每提交
  带 relay 105207。冻结面 bin/main.ml、
  lib/compile.ml 尽量 diff0。

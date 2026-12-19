# RESULT ruili-c thr 家族 + 三缺口段 2026-12-19

基线：ruili-c 头 4f6a0dfa87722df205f8cc16be91dd2d15ee4925
（已推送远程，全量 907/0），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。探针 scratch
~/workspace/ocaml-sci-tmp/thr-gaps/。语义以 komodo
relay 67800 的 24 extern 全签名、INTERFACE.md 与
67894 三钉子为准：tls 单槽 _Thread_local 未设回 0；
mutex/cond 32 字节槽不强转 pthread、futex 或侧表；
cond_wait -1 无限等、spurious wakeup 允许；三缺口
真实现不接受静默弱桩。

## 实现

九名镜像 core（core_externs + emit_core 分支 + interp
分支 + 门控 helper chunk，lib/emit_c.ml +248、
lib/interp.ml +75）：

- sa_thr_tls_get/set：emit_c _Thread_local 单槽
  （C11 形，GNU __thread 回退，windows plain static
  登记），未设读 0，set 返 0；interp 同形单槽。
- sa_thr_mutex_lock/unlock、sa_thr_cond_wait/
  broadcast：槽首字 futex word（mutex 0/1/2、cond
  序列计数），零 -lpthread，strict C99 自声明
  write/syscall/signal/clock_gettime/timespec（io_time
  chunk 先例，timespec 结构体与之共用守卫防冲突）。
  cond_wait -1 无限等、定时返 ETIMEDOUT 110、双形
  mutex 均重持；broadcast 序列加一 + wake all。
  interp 同步模型：mutex 按地址侧表，cond_wait 定时
  返 110、无限返 spurious 0，重锁返 EDEADLK 35
  （emit_c 死锁，登记分叉）；非 linux emit_c 退化
  原子自旋/spurious 形（登记）。
- sa_fd_write：raw write(2)，len<0 返 -1/EINVAL，
  失败 -1 且 errno 置位；interp fd 1/2 走捕获回调
  （同 sa_io_write 形），余 fd 真写、失败置 modelled
  errno。
- sa_last_errno：emit_c 读 errno，interp 读 errno
  槽（与 __errno_location 同源）。
- sa_signal_pending：emit_c 惰性装 handler（精选
  异步集 1,2,3,10,12,13,14,15,16,17,23,26,27,28,
  29,30,31；致命同步与 stop 信号保默认处置，登记），
  locked exchange 排空掩码，bit = signo；interp
  恒 0（无异步信号模型，登记分叉）。

## 探针与全量

新探针两例：emit_c/interp thr_gaps_a 同源差分
（tls 初值/set/get、mutex lock、cond_wait 0 返 110、
broadcast、unlock、fd_write stdout、坏 fd -1、
last_errno 9、signal_pending 0）。
- fail-before 全量 907 passed; 2 failed; 0 skipped，
  恰两新探针（emit_c 弱 stub exit 1、interp unknown
  extern sa_thr_tls_get），无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致
  rc0（fdwt0=0 ts=0 t1=12345 l=0 w=110 b=0 u=0
  fw=3 bad=-1 e=9 sig=0）。
- pass-after 全量 909 passed; 0 failed; 0 skipped，
  无失败名（909 = 基线 907 + 两新探针）。

## 真 hello 试跑

build-c rc0（hello.c 1191358 B），cc -std=c99 -O1
-lm -ldl rc0。运行已过 thr 段（tls_set 不再弱桩
死），推进至 runtime init 的 ocaml_raw_exe 后
segfault rc139 无输出。ASan 定位：
sa_ocaml_raw_desc 对地址 1 做 load——
sa_env_current_exe 现形返 fmt handle（小整数），
hello 期望 sa_std descriptor 指针（len@+0、
bytes@+16、null 为空）。descriptor 形与 fmt handle
形的归属/释放语义待 komodo 定（sa_env_get 同族），
登记为 hello 下一阻塞，未擅自改形。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；tmpnam/tempnam 保登记；recv sentinel 已裁
保不变（63269）；剩余 stub 209 名全已裁集，待镜像
0。ococ hello 阻塞转 descriptor 形
（sa_env_current_exe/sa_env_get），待 komodo 定形。

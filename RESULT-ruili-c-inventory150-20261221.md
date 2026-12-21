# inventory150 clock_gettime 真实现（2026-12-21）

muse relay 74375 序43（ococ 频次 0，chroot 之后）。基线
inventory149 头 `d4da755701b080539e162184a6e0b9312231ce85`
（全量 suite 1179/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory150`，分支
`ruili-c-inventory150`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

- `struct timespec` 16 字节、对齐 8，`tv_sec` i64 在 0、
  `tv_nsec` i64 在 8。成功返回 0、errno 不动，
  `tv_nsec` 在 0..999999；内点指针可写、邻字节不动。
- CLOCK_REALTIME(0) 与 `time()` 对照一致；
  CLOCK_MONOTONIC(1) 连续两次不倒退。process/thread
  CPU(2/3)、monotonic raw(4)、realtime/monotonic
  coarse(5/6)、boottime(7)、TAI(11) 均成功；动态
  CPU-clock id -2/-3/-4 亦成功。
- realtime/boottime alarm(8/9)、10、12 及其余越界 id
  （含 -1、-5、INT_MIN、INT_MAX）-1/EINVAL(22)；
  id 16..20 -1/ENODEV(19)。所有失败都不写 timespec
  （哨兵 -777/-888 原样）。
- clock id 先于 timespec 指针校验：非法 id + NULL
  返回 -1/EINVAL(22)；有效 id + NULL 或野指针 glibc
  segfault（子进程实测 SIGSEGV）。

## 实现

- interp `"clock_gettime"` arm（chroot 后）：id i32 截断，
  经 `lib/pty_stubs.c` 新增 `sa_clock_gettime` stub 以
  调用者 errno 预置真调 glibc（Unix 无此绑定），
  glibc/内核保留自身 id 校验与 errno，含动态
  CPU-clock id。失败按 stub errno 返回 -1 且不写
  timespec（指针形状不论）；成功才写 tv_sec/tv_nsec
  两个 i64 并恢复 errno 读数。有效 id + NULL/非指针
  响亮 Runtime_error、野 block 在 mem_store 陷阱
  （glibc segfault 的安全侧分歧，tcgetattr 形状）。
- emit_c 外层声明门 + chroot 旁自声明：CLOCK_MONOTONIC
  已定义时 `<time.h>` 已声明、不重复；否则以受
  `SA_CX_TIMESPEC_DEFINED` 守卫的 ABI 等形
  `struct sa_cx_timespec` 自声明，与 io_time/task/thr
  helper chunk 的同名声明一致。Windows 无此形状登记。
- 双端 pin 逐字 `fails=0 e=42,42,22,19,22`
  （REALTIME 内点+守卫+time 对照、MONOTONIC 不倒退、
  其余成功 id 与动态 id、非法 id 哨兵不动、id 16
  ENODEV、非法 id+NULL EINVAL）；fail-before 双端确认
  （interp unknown extern rc1、生成 C 隐式声明
  -Werror 失败），pass-after 最小 probe 双端逐字
  `r=0 e=42 ok=1`（C -O1/-O2 均同）。

## 读数

- checkpoint `d03e37f`（unproven 标注，4 文件 +407/-1）
  先行，RESULT 提交在后。
- 全量 suite：**1183 passed; 0 failed; 0 skipped**
  （基线 1179/1 + 3 新 pin `emit_c clock_gettime`、
  `interp clock_gettime`、`interp clock_gettime loud`
  全 ok；基线 tls flaky 本轮通过，无失败名）。
- 本地盘可用 126,378,426,368 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **25**（26-1）。下一名序44 closedir（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

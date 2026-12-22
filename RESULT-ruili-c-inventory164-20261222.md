# inventory164 nanosleep 真实现（2026-12-22）

muse relay 74375 序57（ococ 频次 0，inet_ntop 之后）。
授权：用户 2026-12-17 主动令 + 2026-12-20「非必要不要
弹出授权/你自己决定」+ 2026-12-22 09:49「继续做你的
工作」。基线 inventory163 头
`752129659cd2389a32d66a3aa17167b3f6ff482b`（全量 suite
1218/0），隔离 worktree
`~/workspace/ocaml-sci-inventory164`，分支
`ruili-c-inventory164`。主树与远程 `ruili-c f7ae4a0`
未动；合入等 resweep99 放行后一起（muse 72303）。
repo AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。纸面侦察
（prep-inventory164-20261222-0600）已参考，语义以
实测为准（侦察预判 NULL 段错误，实测为 EFAULT，
见下）。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 三轮（rem 哨兵 777,888 逐项读回
返回值/errno/rem，NULL/野指针形 fork 子进程，
SIGALRM 打断形）：

- struct timespec 16 字节，tv_sec i64 在 0、
  tv_nsec i64 在 8。成功返回 0 且真睡（20ms
  实测 0.0201s），errno 不动，rem 不动（哨兵
  保持）；{0,0} 零睡同形；rem=NULL 成功同形。
- tv_nsec 负、tv_nsec >= 1e9、tv_sec 负均
  -1/EINVAL(22)，rem 不动；请求检查在先：
  坏请求 + NULL rem、坏请求 + 野 rem 均 22。
- NULL 请求、野请求（0x12345）均 -1/EFAULT(14)，
  rem 不动，不段错误（内核拷入请求失败）；
  NULL 请求 + NULL rem 同为 -1/14。
- 信号打断（SIGALRM 1s 打断 5s 睡，handler
  无 SA_RESTART）-1/EINTR(4)，rem 写回剩余
  （实测 4s 余）；SA_RESTART 形同样 -1/EINTR
  写 rem（nanosleep 不重启）；rem=NULL 打断
  同为 -1/4；野 rem 打断形变为 -1/EFAULT(14)
  （内核拷出失败）。野 rem + 正常请求成功
  返回 0、errno 不动（成功不写 rem）。

## 实现

- interp `"nanosleep"` arm（inet_ntop 后）：请求
  非指针/NULL 直接镜像 glibc -1/EFAULT(14)
  （不走响亮陷阱，实测不崩）；合法请求读
  16 字节两 i64，经 `lib/pty_stubs.c` 新增
  `sa_nanosleep_errno` stub 以建模 errno 预置
  真调 glibc 睡眠，返回 (rc, errno_after,
  rem_sec, rem_nsec) 写回 errno 槽；rem 仅在
  EINTR 形写回（成功/EINVAL 不动，与实测
  一致），EINTR + 非指针 rem 镜像 -1/EFAULT。
  borrow 形参数先解包。校验、EINTR 与 rem
  数值均为 glibc 自身。
- emit_c 外层声明门 + clock_gettime 旁自声明
  （CLOCK_MONOTONIC 未定义时才发，
  `extern int nanosleep(const struct sa_cx_timespec *, struct sa_cx_timespec *);`），
  与 io_time/task helper chunk 同形声明并存
  兼容。Windows 无 nanosleep（Sleep 形），登记。
- 双端 pin（emit_c + interp 各一）：1ms 成功、
  零睡 rem=NULL、tv_nsec -1、tv_nsec 1e9、
  tv_sec -1、NULL 请求、野请求 4660 共七项
  errno 预置 42 逐项读回，rem 哨兵终读；
  另 30ms 睡以 clock_gettime(CLOCK_MONOTONIC)
  前后夹测，只断言 10ms..5s 宽容带。双端逐字
  `fails=0 e=42,42,22,22,22,14,14 r=0,0,-1,-1,-1,-1,-1 rem=777,888`。
  EINTR 形不入 pin（信号时序），实现经 stub
  真调 glibc 自然镜像，登记。

## 验证

- fail-before：interp rc1 `unknown extern 'nanosleep'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'nanosleep'`。
- pass-after：同最小 probe 双端 rc0 逐字
  `r=0 e=42 rem=777,888`（C -O1/-O2 同）；pin
  双端逐字见上。
- checkpoint `dc7d2fd`（unproven 标注，3 文件）
  先行，pin 与 RESULT 提交在后。
- 全量 suite **1220 passed; 0 failed; 0 skipped**
  （基线 1218/0 + 2 新 pin `emit_c nanosleep`、
  `interp nanosleep` 全 ok）；失败名无。
  suite 残留已清，工作树干净。
- 本地盘可用 125,136,850,944 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **11**（12-1）。下一名序58 ntohs（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

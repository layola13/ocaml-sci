# RESULT inventory143 ioctl（2026-12-21）

段：ocaml-sci inventory143 `ioctl`（muse relay 74375 序36，
ococ 实际调用频次 1；前一名 inventory142 fcntl 已完）。
基线：inventory142 头 `cf26c5047a60504c1e417f5873df8ca4a898bc37`
（隔离分支 `ruili-c-inventory142` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1160/1 tls flaky）。
隔离：worktree `~/workspace/ocaml-sci-inventory143`，分支
`ruili-c-inventory143`，自基线 cf26c50 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（pipe/普通文件/socketpair/pty）：

- request 值：TCGETS 21505、TCSETS 21506、TCSETSW 21507、
  TCSETSF 21508、TIOCEXCL 21516、TIOCNXCL 21517、TIOCGPGRP 21519、
  TIOCSPGRP 21520、TIOCOUTQ 21521、TIOCSTI 21522、TIOCGWINSZ 21523、
  TIOCSWINSZ 21524、FIONREAD 21531、FIONBIO 21537、TIOCNOTTY 21538、
  FIONCLEX 21584、FIOCLEX 21585、FIOASYNC 21586、SIOCATMARK 35077、
  SIOCGIFCONF 35090。struct winsize 8 字节，struct termios 60 字节。
- 成功 errno 不动。FIONREAD 经 int 指针报可读字节（pipe 空 0、
  写 5 后 5，socketpair 3，普通文件 0）；FIONBIO int 指针置/清
  O_NONBLOCK 往返（fcntl F_GETFL 核对）；TIOCGWINSZ/TIOCSWINSZ
  pty 上 winsize 往返（24x80 置 40x120 读回）；TCGETS/TCSETS
  pty 上 termios 往返（清 ECHO 读回）；FIOCLEX/FIONCLEX 无参
  置/清 FD_CLOEXEC；FIOASYNC 置 O_ASYNC；SIOCATMARK socket 报 0。
- 失败：未知 request -1/ENOTTY(25)，pipe/普通文件/pty 同形，
  指针形与整数形参数同形，request=-1 亦 25；TIOCGWINSZ/TCGETS/
  TIOCOUTQ 在 pipe 上 -1/ENOTTY，镜像不动；NULL 指针参数
  （FIONREAD/FIONBIO/TIOCGWINSZ/TCSETS）-1/EFAULT(14)；
  坏/负 fd -1/EBADF(9)，先于未知 request 的 ENOTTY
  （坏 fd + 坏 request 得 9）。
- request 高 32 位被内核忽略（FIONREAD|2^32 仍成功报 5；
  字面量须为 4294988827，首轮 pin 误写 4294989827 双端同得
  ENOTTY/响亮，修正后双端逐字）。

## 实现

- `lib/pty_stubs.c`：新增 `sa_ioctl` stub（+ bytecode 入口，
  参数 >5）。OCaml Unix 无 ioctl 绑定，variadic 调用经 stub 以
  调用者 errno 预置调真 ioctl，内核自持校验序与 errno
  （fcntl/recv 先例）。第三参数按形状传入：mode 0 整数
  （long）、mode 1 指针镜像（宽度即镜像长，至多 60 字节）、
  mode 2 NULL 指针；指针镜像拷入拷出。返回
  (rc, errno_after, image_out)。
- `lib/interp.ml`：`ioctl_c` external + `"ioctl"` arm（fcntl 后）。
  fd i32 截断，request u64 原样传 stub；variadic 第三参数缺省
  读 0（C 中对需参 request 为 UB，定义形默认登记，open/fcntl
  先例；FIOCLEX 等无参 request 精确）。参数形状由 request
  低 32 位决定：int 指针 request（FIONREAD/FIONBIO/TIOCOUTQ/
  TIOCGPGRP/TIOCSPGRP/FIOASYNC/SIOCATMARK）4 字节镜像、
  TIOCSTI 1 字节、winsize request 8 字节、termios request
  60 字节、其余整数 long。指针镜像只在目标块内拷入拷出：
  短块入参零填充、出参只写块内字节（C 越界读写 UB 处，
  登记）；NULL 指针原样传 NULL，内核 EFAULT 精确浮现；
  野/越界指针响亮 Runtime_error。未知 request 带指针参数
  响亮陷阱，不猜内核拷贝宽度（SIOCGIFCONF 一类，登记）；
  未知 request 带整数参数原样传整数，内核 ENOTTY/EFAULT
  精确浮现。errno 按 stub 回报设置（成功即预置原样）。
- `lib/emit_c.ml`：`ioctl` 入外层声明门，fcntl 旁自声明
  `extern int ioctl(int, unsigned long, ...);`；terminal
  helper chunk 的 `<sys/ioctl.h>` 声明兼容。Windows ioctl
  仅 winsock，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ 两个 interp
  loud 检查，14 项 errno 预置 42 逐项读回：FIONREAD 报 5、
  request 高位形同报 5、FIONBIO 置/清 O_NONBLOCK、NULL
  EFAULT 14、未知 request ENOTTY 25、坏 fd 9、坏 fd+坏
  request 9、TIOCGWINSZ/TCGETS/TIOCOUTQ 在 pipe 上 25 且
  winsize 镜像不动、FIOCLEX/FIONCLEX 两参形往返、普通文件
  FIONREAD 报 0。双端逐字
  `fails=0 e=42,42,42,42,14,25,9,9,25,25,42,42,42,25`；
  野指针 loud 与未知 request 带指针 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'ioctl'`；生成 C
  无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'ioctl'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=-1`；pin 双端
  （interp/C -O1）逐字一致（上行）。首轮全量 pin 字面量
  误写（见语义节）双端同形失败，修正后重跑。
- 全量 suite：**1165 passed; 0 failed; 0 skipped**（基线
  1160/1 + 4 新 pin `emit_c ioctl`、`interp ioctl`、
  `interp ioctl loud`、`interp ioctl unknown-ptr loud`
  均 ok；基线 tls flaky 本轮通过，无失败名）。
- checkpoint `83fa6dd`（unproven 标注，4 文件）；pin 字面量
  修正随 RESULT 提交。RESULT 提交见头号回报。
- 本地盘可用 126,911,922,176 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **32**
  （33-1）。
- 登记限制：第三参数缺省读 0（C UB 处）；指针镜像短块
  零填充/只写块内（C 越界 UB 处）；未知 request 带指针
  参数响亮陷阱（SIOCGIFCONF 一类变宽镜像不建模）；已知
  无参 request 带指针参数亦响亮（C 忽略该参处）；野指针
  响亮陷阱（glibc 对野指针 EFAULT，形状随 request）；
  Windows ioctl 仅 winsock。
- 下一名按 74375 序表续派（序37 mkfifo 起，读 inventory108
  RESULT 序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

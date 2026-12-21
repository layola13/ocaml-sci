# RESULT inventory142 fcntl（2026-12-21）

段：ocaml-sci inventory142 `fcntl`（muse relay 74375 序35，
ococ 实际调用频次 1；前一名 inventory141 recv 已完）。
基线：inventory141 头 `3726f45bd506c8e916769f77983e747354b194ab`
（隔离分支 `ruili-c-inventory141` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1158/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory142`，分支
`ruili-c-inventory142`，自基线 3726f45 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（普通文件/目录/pipe、fork 子进程锁冲突）：

- cmd 值：F_DUPFD 0、F_GETFD 1、F_SETFD 2、F_GETFL 3、F_SETFL 4、
  F_GETLK 5、F_SETLK 6、F_SETLKW 7、F_SETOWN 8、F_GETOWN 9、
  F_SETSIG 10、F_GETSIG 11、F_SETOWN_EX 15、F_GETOWN_EX 16、
  F_OFD_GETLK 36、F_OFD_SETLK 37、F_OFD_SETLKW 38、
  F_SETLEASE 1024、F_GETLEASE 1025、F_NOTIFY 1026、
  F_DUPFD_CLOEXEC 1030、F_SETPIPE_SZ 1031、F_GETPIPE_SZ 1032、
  F_ADD_SEALS 1033、F_GET_SEALS 1034、F_GET_RW_HINT 1035、
  F_SET_RW_HINT 1036、F_GET_FILE_RW_HINT 1037、
  F_SET_FILE_RW_HINT 1038。struct flock 32 字节：l_type i16 +0、
  l_whence i16 +2、l_start i64 +8、l_len i64 +16、l_pid i32 +24；
  struct f_owner_ex 8 字节（type i32 +0、pid i32 +4）。
- 成功 errno 不动。F_GETFD/F_SETFD 往返 FD_CLOEXEC，F_SETFD 只保留
  该位（0x7fffffff 写入读回 1）。F_GETFL 报状态标志（本机含
  O_LARGEFILE 位，rdwr 读回 0100002）；F_SETFL 置/清 O_NONBLOCK
  往返，改访问模式无效（写 O_RDONLY 后仍 rdwr）。
- F_DUPFD/F_DUPFD_CLOEXEC 返回 >= 参数的最低空闲 fd（参数 10 得
  10、再得 11），cloexec 形新 fd 带 FD_CLOEXEC、普通形不带；
  参数为负或 >= fd 上限 -1/EINVAL(22)；参数按 long 传入、内核
  截断 int（0x10000000a 得 10）。
- 锁：F_SETLK 写锁成功；fork 子进程同文件 F_SETLK -1/EAGAIN(11)，
  子进程 F_GETLK/F_OFD_GETLK 填冲突 type=F_WRLCK 与持有者 pid；
  持有者自身 F_GETLK 填 F_UNLCK(2)，其余字段保持调用者原值；
  F_UNLCK 解锁成功。坏 l_type/l_whence -1/EINVAL；只读 fd 写锁、
  目录 fd 写锁 -1/EBADF(9)，目录读锁成功；pipe 上 F_SETLK 成功；
  NULL flock -1/EFAULT(14)（不段错误）。
- F_GETOWN 初值 0，F_SETOWN(self) 后读回 pid；F_SETOWN_EX/
  F_GETOWN_EX 往返 type=F_OWNER_PID(1)+pid。F_GETPIPE_SZ pipe
  得 65536，普通文件 -1/EBADF。F_GET_SEALS 普通文件得 1，
  F_GETLEASE 得 2（F_UNLCK），F_GETSIG 得 0。F_GET_RW_HINT 成功
  写 0，F_GET_FILE_RW_HINT 本机 -1/EINVAL。
- 校验序：坏/负/已关闭 fd -1/EBADF(9)，先于未知 cmd 的
  -1/EINVAL(22)（坏 fd + 坏 cmd 得 9；坏 fd + 锁 cmd + NULL
  得 9）；未知/负 cmd -1/EINVAL，带指针形参数亦然。

## 实现

- `lib/pty_stubs.c`：新增 `sa_fcntl` stub（+ bytecode 入口，
  参数 >5）。OCaml Unix 无 fcntl 绑定，variadic 调用经 stub 以
  调用者 errno 预置调真 fcntl，内核自持校验序与 errno
  （realpath/recv 先例）。第三参数按形状传入：mode 0 整数
  （long，内核按 cmd 截断）、mode 1 32 字节 flock 镜像、
  mode 2 NULL 指针、mode 3 8 字节 f_owner_ex 镜像、mode 4
  8 字节 rw-hint 镜像；指针镜像拷入拷出。返回
  (rc, errno_after, image_out)。
- `lib/interp.ml`：`fcntl_c` external + `"fcntl"` arm（recv 后）。
  fd/cmd i32 截断；variadic 第三参数缺省读 0（C 中对需参 cmd
  为 UB，定义形默认登记，open 先例；F_GETFD 等无参 cmd 精确）。
  参数形状由 cmd 决定：锁 cmd（5/6/7/36/37/38）flock 镜像、
  owner-ex（15/16）与 rw-hint（1035-1038）8 字节镜像、其余
  整数 long。指针镜像只在目标块内拷入拷出：短块入参零填充、
  出参只写块内字节（C 越界读写 UB 处，登记）；NULL 指针原样
  传 NULL，内核 EFAULT 精确浮现；野/越界指针响亮
  Runtime_error。dup 出的 fd 为 raw fd，不登记任何表，与 C 同形。
  errno 按 stub 回报设置（成功即预置原样）。
- `lib/emit_c.ml`：`fcntl` 入外层声明门，recv 旁自声明
  `extern int fcntl(int, int, ...);`；proc helper chunk 的
  同形声明兼容。Windows 无 fcntl，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp
  loud 检查，16 项 errno 预置 42 逐项读回：两参形 F_GETFD、
  SETFD 往返与大值截断、GETFL/SETFL O_NONBLOCK 往返与访问
  模式不变、DUPFD/DUPFD_CLOEXEC 最低 fd 与 cloexec 位、负参
  EINVAL、写锁 + fork 子进程冲突（退出状态核对）、自身
  GETLK F_UNLCK、解锁、坏 fd 9、坏 cmd 22、坏 fd+坏 cmd 9、
  NULL flock 14、GETOWN/SETOWN/GETOWN_EX 往返、pipe
  GETPIPE_SZ 正值与文件形 -1。双端逐字
  `fails=0 e=42,42,42,42,42,42,22,42,42,42,9,22,9,14,42,42`；
  野 flock 指针 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'fcntl'`；生成 C
  无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'fcntl'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`；pin 三端
  （interp/C -O1/C -O2）逐字一致（上行）。
- 全量 suite：**1160 passed; 1 failed; 0 skipped**（基线
  1158/0 + 3 新 pin `emit_c fcntl`、`interp fcntl`、
  `interp fcntl loud` 均 ok；唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky，与本段无关）。
- checkpoint `8972c67`（unproven 标注，4 文件 +589/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 127,045,320,704 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **33**
  （34-1）。
- 登记限制：第三参数缺省读 0（C UB 处）；指针镜像短块
  零填充/只写块内（C 越界 UB 处）；野指针响亮陷阱（glibc
  对野 flock 指针 EFAULT，形状随 cmd）；未知 cmd 一律整数
  形传参（内核不解引用，实测 EINVAL）；阻塞 F_SETLKW 在
  stub 内持运行时锁（Unix 先例同形）；Windows 无 fcntl。
- 下一名按 74375 序表续派（序36 ioctl 起，读 inventory108
  RESULT 序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

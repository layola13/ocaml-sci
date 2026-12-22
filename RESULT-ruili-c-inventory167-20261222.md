# inventory167 poll 真实现（2026-12-22）

muse relay 79672 序60（ococ 频次 0，opendir 之后；
inventory166 opendir 等用户本人放行维持不碰，本段
跳过 166 自 inventory165 头续）。授权：用户
2026-12-17 主动令 + 2026-12-20「非必要不要弹出
授权/你自己决定」+ 2026-12-22 09:49「继续做你的
工作」+ muse 79672 即刻开工令。基线 inventory165 头
`bc13a2bd5417b04030dccbd209fedbdaef689206`（全量
suite 1220/2，ssh/tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory167`，分支
`ruili-c-inventory167`。主树与远程 `ruili-c f7ae4a0`
未动，未推送、未发 relay，完工回报父级核推；合入
等 resweep99 放行后一起（muse 72303）。repo
AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。纸面侦察
（prep-inventory167-20261222-1100）已参考，语义以
实测为准；select 段（inventory83）同形对照。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 四轮（pipe 形状为主）：

- struct pollfd 8 字节：fd i32@0、events i16@4、
  revents i16@6；POLLIN 1、POLLOUT 4、POLLERR 8、
  POLLHUP 16、POLLNVAL 32。就绪计数逐项（重复 fd
  两项计 2），revents 先清后置，errno 不动；空管
  timeout 0 与 50ms 均返回 0、revents 0、errno
  不动（50ms 实测 0.0501s，真等待）。
- 负 fd（-1/-5）忽略、revents 清 0，旁有就绪项
  照常计数；未打开 fd 9999 报 POLLNVAL，events=0
  亦报；POLLHUP 不受掩码（写端关闭：events=0 报
  16，POLLIN 无数据报 16，有数据报 17，events=0
  有数据报 16）；POLLERR 不受掩码（读端关闭：
  events=0 报 8，POLLOUT 报 12）；请求位受掩码
  （events=0x8000 就绪管返回 0、revents 0）。
- nfds=0：NULL/野指针均返回 0、errno 不动，
  timeout 50 为纯睡眠（0.0501s），预置 revents
  不写（0x7fff 保持）；负 timeout 均无限等（-1/
  -100 就绪立即返回）；timeout INT_MAX 就绪立即
  返回。
- 失败形：NULL fds + nfds=1 返回 -1/EFAULT(14)
  不段错误；信号中断 -1/EINTR(4)、revents 清 0；
  nfds 超 RLIMIT_NOFILE（本机 4096：4096 可等、
  4097 与 65536/1<<20/-1 均 -1/EINVAL(22)、数组
  不动）；缓冲区不足在 fortify 下 abort。

## 实现

- interp `"poll"` arm（ntohs 后）：nfds 按声明
  u64（nfds_t）读、timeout 截 i32；nfds=0 不读
  指针、纯睡眠形；其余读 nfds 项 8 字节 pollfd
  镜像经 pty_stubs.c 新增 `sa_poll_errno` stub
  真调 glibc poll（预置 errno 装入、回传 errno），
  整镜像写回——EINTR 清零与 EINVAL 不动两形都
  精确，ERR/HUP/NVAL 区分是 glibc 本身（Unix.
  select 分不清，侦察倾向实测采纳）。NULL/野
  指针（nfds>0）或缓冲区不足 nfds 项响亮
  Runtime_error（select loud 安全侧形，glibc 为
  EFAULT/邻内存读，登记分歧）。
- emit_c 外层声明门 + select 旁自声明门：guarded
  <poll.h> include +
  `extern int poll(struct pollfd *, unsigned long, int);`，
  与 term helper chunk 既有同名声明并存兼容。
  Windows 无 poll（WSAPoll 形不同），登记。
- 双端 pin（emit_c + interp 各一 + interp loud
  野指针一）：18 例 errno 预置 42 逐项读回（空/
  就绪/OUT/重复/负 fd/坏 fd 两形/30ms 超时/HUP
  两形/ERR 两形/nfds0 预置保持/nfds0 NULL 睡眠/
  timeout -1/0x8000 掩码/data+HUP 两形）。双端
  逐字 `fails=0 r=0,1,1,2,1,1,1,0,1,1,1,1,0,0,1,0,1,1
  v=0,1,4,1,1,0,1,32,32,0,16,16,8,12,32767,1,0,17,16
  e=42×18`。EINTR 与超 RLIMIT_NOFILE EINVAL
  probe 实测、stub 继承，未 pin（信号/rlimit 形）。

## 验证

- fail-before：interp rc1 `unknown extern 'poll'`；
  生成 C 无声明，`-Werror=implicit-function-
  declaration` 报错 `implicit declaration of
  function 'poll'`。
- pass-after：同 pin 源双端 rc0 逐字同上（C 端
  gcc -O1 -Werror=implicit-function-declaration
  零 implicit）；loud 双形实测 rc1
  `poll: bad fds pointer` / `poll: fds buffer too
  small for nfds`。
- checkpoint `e48425f`（unproven 标注，4 文件
  +705/-1）先行，RESULT 提交在后。
- 全量 suite **1225 passed; 0 failed; 0 skipped**
  （基线 1220/2 总数 1222 + 3 新 pin `emit_c
  poll`、`interp poll`、`interp poll loud` 全
  ok，总数 1225；基线两 flaky `ssh server
  openssh pubkey interop` 与 `tls server asm
  1302 mtls openssl` 本轮均过，无失败名）。
  suite 残留已清，工作树干净。
- 本地盘可用 124,832,346,112 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **9**（10-1：opendir, readdir,
  recvfrom, send, sendto, setgid, setgroups,
  setuid, truncate）。序59 opendir 仍等用户本人
  放行；其后序61 readdir（消费 166 DIR 注册表）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

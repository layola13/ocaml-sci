# RESULT inventory141 recv（2026-12-21）

段：ocaml-sci inventory141 `recv`（muse relay 74375 序34，
ococ 实际调用频次 2；前一名 inventory140 gethostname 已完）。
基线：inventory140 头 `b535c392f2f8356f319b9944aa98f37239247cf2`
（隔离分支 `ruili-c-inventory140` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1155/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory141`，分支
`ruili-c-inventory141`，自基线 b535c39 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。本段是 libc direct 名 `recv`，非 core
sa_std_net_* recv 表面；muse 63269 对 core recv/read cap 哨兵的
裁定不触碰，形状在此区分登记。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（socketpair stream/dgram、inet、/dev/null、
pipe；fortify 关闭，负 len 形首轮 fortify abort 后复测）：

- stream 收发往返 errno 不动；MSG_PEEK(2) 不消费，随后普通
  recv 读到同一数据；部分读后余量保留。MSG_DONTWAIT(64)
  空读 -1/EAGAIN(11)。MSG_WAITALL(256) 填满返回，EOF 前
  不足返回短读，EOF 返回 0 且 errno 不动。
- len=0：stream 返回 0 不消费（NULL 缓冲亦然，errno 不动）；
  dgram 返回 0 且消费掉待收数据报。len=0 仍校验：坏 fd
  EBADF(9)、/dev/null ENOTSOCK(88)、MSG_OOB EINVAL(22)。
- NULL 缓冲 len>0：有数据待收 -1/EFAULT(14) 且数据保留；
  空且 MSG_DONTWAIT -1/EAGAIN（不先查缓冲）。
- len=(size_t)-1（负 i64 形）：成功读到待收数据，errno 不动
  （与 read 的 EFAULT 形不同）。
- flags：未知位 0x80000000 与 MSG_MORE/MSG_NOSIGNAL/
  MSG_CONFIRM/MSG_CMSG_CLOEXEC 均被忽略成功；MSG_OOB(1)
  stream -1/EINVAL(22)（先于 ENOTCONN）、dgram
  -1/EOPNOTSUPP(95)；fd 先于 flags 校验（坏 fd/非 socket
  带坏 flags 仍 9/88）。MSG_ERRQUEUE|DONTWAIT 空读 EAGAIN。
- dgram 截断丢弃余量；MSG_TRUNC(32) 返回完整数据报长
  （大于缓冲）；stream MSG_TRUNC 为普通短读，余量保留；
  dgram MSG_PEEK 只窥前 len 字节、整报保留，MSG_WAITALL
  一报即返。
- 非 socket fd（/dev/null、pipe）-1/ENOTSOCK(88)；坏/负 fd
  -1/EBADF(9)；未连接 inet stream -1/ENOTCONN(107)、
  dgram -1/EAGAIN；listening socket -1/EINVAL(22)。

## 实现

- `lib/pty_stubs.c`：新增 `sa_recv` stub。OCaml `Unix.recv`
  只接受 MSG_OOB/MSG_PEEK/MSG_DONTROUTE，DONTWAIT/WAITALL/
  TRUNC 与 flags 精确校验序无法经它镜像（realpath/utimes/
  gethostbyname 先例）。stub 以调用者 errno 预置调真 recv，
  宿主缓冲长为 interp 已按目标块余量封顶的 len；NULL SA
  缓冲原样传 NULL，内核 EFAULT/EAGAIN/0 形状精确浮现。
  返回 (n, errno_after, data)，n 为 recv 原始返回（dgram
  MSG_TRUNC 全长含），data 为 min(n, len) 字节。
- `lib/interp.ml`：`"recv"` arm（gethostname 后）。fd/flags
  i32 截断；NULL 缓冲走 stub 直通（len 不封顶）；有效缓冲
  传输封顶于块余量、永不越写（read 形）：len 超余量或为负
  （巨 size_t）时 want=余量，C 端越界写（UB）处返回合法
  短读，len 合身时精确；dgram MSG_TRUNC 仍报全长，封顶
  的 MSG_WAITALL 在封顶处返回而 C 等满 len，登记。野/越界
  缓冲响亮 Runtime_error（read 安全侧）。errno 按 stub
  回报设置（成功即预置原样）。
- `lib/emit_c.ml`：`recv` 入外层声明门，shutdown 旁自声明
  `extern long recv(int, void *, size_t, int);`；net helper
  chunk 的 <sys/socket.h> 声明（ssize_t，Linux 为 long）
  兼容。Windows 仅 winsock 有此名，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp
  loud 检查，26 项 errno 预置 42 逐项读回：peek/部分/余量/
  dontwait 空/waitall/waitall-EOF 短读/EOF 0、len0 stream
  与 NULL len0、NULL 缓冲 EFAULT 后数据保留、NULL 空
  dontwait EAGAIN、负 len 成功、OOB EINVAL 后数据保留、
  dgram 截断丢弃/TRUNC 全长/peek 整报/len0 消费、
  /dev/null 88、坏 fd 9、inet 未连接 107、inet OOB 22；
  缓冲内容逐字节核对。双端逐字
  `fails=0 e=42,42,42,11,42,42,42,42,42,14,42,11,42,22,42,42,11,42,42,42,42,11,88,9,107,22`；
  野缓冲 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'recv'`；生成 C
  无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'recv'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=2`；pin 三端
  （interp/C -O1/C -O2）逐字一致（上行）。
- 全量 suite：**1158 passed; 0 failed; 0 skipped**（基线
  1155/0 + 3 新 pin `emit_c recv`、`interp recv`、
  `interp recv loud` 均 ok，无失败名）。
- checkpoint `4ec249e`（unproven 标注，4 文件 +544/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 127,115,616,256 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **34**
  （35-1）。
- 登记限制：len 超目标块余量封顶短读（C 越界写 UB 处），
  含封顶 MSG_WAITALL 提前返回、余量为 0 且 len 为负时
  len0 形；野/越界缓冲响亮陷阱（glibc 对野指针 EFAULT
  或段错误随数据形状）；stub 宿主缓冲 malloc 失败
  -1/ENOMEM（块余量量级，实际不可达）；阻塞 recv 在 stub
  内持运行时锁（Unix.read 先例同形）；Windows 仅 winsock。
- 下一名按 74375 序表续派（序35 fcntl 起，读 inventory108
  RESULT 序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

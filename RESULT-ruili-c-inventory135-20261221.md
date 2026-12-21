# RESULT inventory135 shutdown（2026-12-21）

段：ocaml-sci inventory135 `shutdown`（muse relay 74375 序28，ococ
实际调用频次 4；前一名 inventory134 utimes 已完）。
基线：inventory134 头 `2c5867058154feece27fb85300b92b30a762fc07`
（隔离分支 `ruili-c-inventory134` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1140/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory135`，分支
`ruili-c-inventory135`，自基线 2c58670 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（stream/dgram/seqpacket、未连接 unix/inet/inet6、
listening、非 socket、校验序；SIGPIPE 忽略后测 EPIPE 形）：

- SHUT_RD 0 / SHUT_WR 1 / SHUT_RDWR 2 成功 0、errno 不动，重复
  shutdown 亦成功。SHUT_WR 后对端读 0/EOF（errno 不动）、本端写
  -1/EPIPE(32)，反向仍通；SHUT_RD 后已缓冲数据仍可读、对端写
  -1/EPIPE(32)。
- 未连接 AF_UNIX（stream/dgram/listening）shutdown 成功 0；未连接
  AF_INET/AF_INET6（stream/dgram/listening）-1/ENOTCONN(107)。
- 校验序：fd 先——坏/负/已关闭 fd -1/EBADF(9)，非 socket fd
  （/dev/null、pipe）-1/ENOTSOCK(88)，均在 how 之前（坏 fd 或
  /dev/null 配 how 99 是 9/88 非 EINVAL）；how 不在 0..2 其次
  -1/EINVAL(22)（已连接对、未连接 unix、未连接 inet 皆然，
  EINVAL 先于 ENOTCONN）。

## 实现

- `lib/interp.ml`：`"shutdown"` arm（socketpair 后）；fd/how i32
  截断；合法 how 一次 `Unix.shutdown`，失败 errno 经
  unix_errno_code；非法 how 先以 `Unix.getsockname` 分类 fd
  （EBADF/ENOTSOCK 原样、是 socket 则 EINVAL），不改变 socket
  状态，校验序与实测一致。
- `lib/emit_c.ml`：`shutdown` 入外层声明门，socketpair 旁自声明
  `extern int shutdown(int, int);`（hijack 名单早已有 shutdown）；
  net helper chunk 同名声明兼容。Windows shutdown 在 winsock，
  登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）：SHUT_WR
  对端 EOF + 反向通 + 重复 + SHUT_RDWR、坏 how、已关闭/坏/负 fd、
  /dev/null 两形、未连接 unix/inet 两形、SHUT_RD 缓冲可读；
  pin 避开触发 SIGPIPE 的写（生成 C 不忽略 SIGPIPE，EPIPE 形
  已在 probe 实测登记）；errno 预置 42 逐项读回，双端逐字
  `fails=0 e=42,42,42,42,42,22,9,9,9,88,88,22,42,22,107,42,42`。

## 验证

- fail-before：interp rc1 `unknown extern 'shutdown'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'shutdown'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`，C 端 -O1/-O2
  均然，自声明就位。
- 全量 suite：**1142 passed; 0 failed; 0 skipped**（基线
  1140/0 + 2 新 pin `emit_c shutdown`、`interp shutdown` 均
  ok，无失败名；首轮 suite 被运行时重启打断于中途、两 pin 已
  ok，重跑全量得此读数）。
- checkpoint `cb93e21`（unproven 标注，3 文件 +292/-1）；RESULT
  提交见头号回报。
- 本地盘可用 127,609,032,704 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **40**
  （41-1）。
- 登记限制：EPIPE 写形未入 pin（生成 C 不忽略 SIGPIPE，probe
  实测 -1/32 双端语义同源）；Windows winsock shutdown 无声明。
- 下一名按 74375 序表续派（序29 execvpe，频次 3），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

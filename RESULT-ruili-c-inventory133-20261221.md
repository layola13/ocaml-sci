# RESULT inventory133 socketpair（2026-12-21）

段：ocaml-sci inventory133 `socketpair`（muse relay 74375 序26，ococ
实际调用频次 7；前一名 inventory132 tcgetattr 已完）。
基线：inventory132 头 `80b4239b89a0325b2cee2a50a5d5c091299e2f37`
（隔离分支 `ruili-c-inventory132` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1136/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory133`，分支
`ruili-c-inventory133`，自基线 80b4239 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 五轮（stream/dgram/seqpacket/raw、标志、domain/type/
protocol 矩阵、NULL 与校验序、失败时 sv 内容）：

- AF_UNIX stream/dgram/seqpacket/raw 均成功 0、errno 不动，两端
  i32 写入 sv（相异、最低空闲内核分配，interior 指针同形）；
  数据双向通，关一端对端读 0/EOF 且 errno 不动。
- FD_CLOEXEC/O_NONBLOCK 默认两端皆清；type 带
  SOCK_CLOEXEC|SOCK_NONBLOCK 时两端皆置，非阻塞空读 -1/EAGAIN(11)。
- 校验序：未知 type 标志位（0xf|CLOEXEC|NONBLOCK 之外）或 base
  type > SOCK_PACKET(10) 先 -1/EINVAL(22)，在 sv 指针之前（NULL
  配坏 type 是 EINVAL，数组逐字不动）；NULL sv 次之 -1/EFAULT(14)，
  在 domain 之前（NULL 配坏 domain 是 EFAULT）；domain <=0 或
  >=AF_MAX(46) -1/EAFNOSUPPORT(97)，在 base type 之前（坏 domain
  配 type 0 是 97）；protocol 在 base type 之前——AF_UNIX 只收
  0/1（2/-1/255 -1/EPROTONOSUPPORT(93)，type 0 配 protocol -1 是
  93），AF_INET/AF_INET6 protocol <0 -1/EINVAL(22)、>0 -1/93；
  base type 不在 stream/dgram/raw/seqpacket（0/4/6/7/8/9/10）
  -1/ESOCKTNOSUPPORT(94)，inet/inet6 上亦然（type 0 是 94 非
  95）；最后 inet/inet6 -1/EOPNOTSUPP(95)。
- 内核失败时 glibc 把本应分配的 fd 号留在 sv（实测 3,4，非有效
  fd、不泄漏，最低空闲号不变）；interp 失败数组不动（pipe 形状），
  号数随分配而变，登记为分歧，pin 只核双端一致的 EINVAL 不动形。
- 其余 real domain 3..45（除 10）glibc 按家族表返回（netlink 16
  为 94，packet 17/44 为 EPERM 随能力而变，其余 97/94）；interp
  无 Unix.socket_domain 变体，响亮 Runtime_error（socket 形状）。

## 实现

- `lib/interp.ml`：`"socketpair"` arm（socket 后）；参数 i32 截断；
  校验序按实测（type 标志 EINVAL → 指针响亮校验 → domain 范围
  97 → protocol 93/22 → base type 94 → inet/inet6 95 → 其余
  domain 响亮）；AF_UNIX 一次 `Unix.socketpair ~cloexec` 透传
  protocol，SOCK_NONBLOCK 创建后两端 `Unix.set_nonblock`
  （内核原子置位，并发 fork/exec 窗口分歧登记，socket 形状）；
  两端原始宿主 fd 不登记表（pipe 形状），失败 errno 经
  unix_errno_code（EMFILE/ENFILE 同形），数组不动。
- `lib/emit_c.ml`：`socketpair` 入声明门控名单，connect 旁自声明
  `extern int socketpair(int, int, int, int *);`；net helper
  chunk 的同名声明（int [2] 调整为指针）兼容。Windows 无
  socketpair，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）：stream
  往返双向 + 关一端 EOF、interior 指针 dgram 往返、
  NONBLOCK|CLOEXEC 空读 EAGAIN、十三失败形（dom9999 97、dom0
  97、inet 95、inet6 95、type0 94、type99 22 且数组不动、
  proto2 93、proto-1 93、inet proto-1 22、inet type0 94、
  坏 dom+type0 97 等）；errno 预置 42 逐项读回，双端逐字
  `fails=0 e=42,42,42,42,11,97,97,95,95,94,22,93,93,22,94,97`。

## 验证

- fail-before：interp rc1 `unknown extern 'socketpair'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'socketpair'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`，C 端 -O1/-O2
  均然，自声明就位。
- 全量 suite：**1138 passed; 0 failed; 0 skipped**（基线
  1136/0 + 2 新 pin `emit_c socketpair`、`interp socketpair` 均
  ok，无失败名）。
- checkpoint `b8c7a1e`（unproven 标注，3 文件 +394/-1）；RESULT
  提交见头号回报。
- 本地盘可用 127,811,944,448 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **42**
  （43-1）。
- 登记限制：内核失败 sv 留本应 fd 号 vs interp 数组不动；NULL/野
  sv 响亮陷阱（glibc NULL 返回 EFAULT）；其余 real domain 响亮
  Runtime_error；SOCK_NONBLOCK 非原子窗口；Windows 无
  socketpair 无声明。
- 下一名按 74375 序表续派（序27 utimes，频次 6），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

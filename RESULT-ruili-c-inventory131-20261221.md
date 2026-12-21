# RESULT inventory131 connect（2026-12-21）

段：ocaml-sci inventory131 `connect`（muse relay 74375 序24，ococ 实际
调用频次 13；前一名 inventory130 lseek 已完）。
基线：inventory130 头 `9679e8a7356ece98b27c6b3a9364df15af380159`
（隔离分支 `ruili-c-inventory130` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1131/1 tls flaky）。
隔离：worktree `~/workspace/ocaml-sci-inventory131`，分支
`ruili-c-inventory131`，自基线 9679e8a 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（unix/inet/inet6 监听端 + 客户端，抽象名、数据报、非阻塞）：

- 成功 0 且 errno 不动：unix stream（往返数据通）、unix 抽象名、
  inet/inet6 loopback、inet 数据报；addrlen 128 配 16 字节 inet
  地址成功。
- 校验序与 bind 不同（双实测）：坏/负 fd 先 -1/EBADF(9)（配 NULL
  地址、负长度亦然）；再 addrlen（i32 截断，负/<2/>128）-1/EINVAL
  (22)；再 NULL 地址 -1/EFAULT(14)；再普通文件 -1/ENOTSOCK(88)。
  即 file+NULL 是 EFAULT、file+负长度 EINVAL，bind 则先 ENOTSOCK。
- 家族解析同 bind 形状：unix(1) 路径名至首个 NUL 或长度、首字节
  NUL 为抽象名（恰 addrlen-2 字节），但 addrlen 2 单独 -1/EINVAL
  （无 autobind 对端，与 bind 不同）；inet(2) 需 addrlen>=16、
  inet6(10) 需 >=24（len23/15 均 EINVAL，len24 inet6 成功），
  scope 字节不恢复（bind 登记形状）。
- 家族 0 是 disconnect 形状：inet socket（stream 与数据报、非零
  字节亦然）返回 0，unix socket -1/EINVAL；未知家族 unix socket
  EINVAL、inet socket -1/EAFNOSUPPORT(97)。
- 家族错配 errno 随地址形状：unix socket + inet 地址 EINVAL；
  inet socket + 已绑定的 unix 路径名地址 EAFNOSUPPORT(97)，+
  不存在的抽象名地址 EINVAL(22)（pin 双端实测后者）。
- 内核 errno 原样：拒绝 -1/ECONNREFUSED(111)（inet 无监听、unix
  已绑定未监听、抽象名不存在）、unix 路径名不存在 -1/ENOENT(2)、
  已连接再 connect -1/EISCONN(106)、数据报再 connect -1/EPERM(1)、
  非阻塞 inet -1/EINPROGRESS(115)（unix 非阻塞当场完成）。
- unix 108 字节无 NUL 长名 glibc -1/ENOENT（内核截断后不存在）；
  OCaml `Unix.connect` 对 108+ 名抛 ENAMETOOLONG（OCaml probe
  实测），interp 走响亮 Runtime_error 安全侧（bind 形状），登记。
- OCaml probe 对照：非阻塞 connect 抛 EINPROGRESS、数据报再连
  EPERM、已连接 EISCONN、抽象名不存在 ECONNREFUSED、空名 EINVAL，
  与 glibc 逐项一致，经 unix_errno_code 映射。

## 实现

- `lib/interp.ml`：新增 `"connect"` arm（bind 后），sockaddr 解析
  复用 bind 形状（家族 u16 LE、unix 路径/抽象名、inet/inet6
  大端端口），校验序按实测（EBADF→EINVAL 长度→EFAULT NULL→
  ENOTSOCK→家族），野指针在长度/NULL 检查后响亮 Runtime_error
  （accept 形状）；家族 0 inet/inet6 返回 0、unix EINVAL；其余
  一次 `Unix.connect`，errno 经 unix_errno_code。fd 为原始宿主
  号（socket 形状），不登记表。
- `lib/emit_c.ml`：`connect` 入声明门控名单，bind 旁自声明
  `extern int connect(int, const struct sockaddr *, unsigned int);`
  带 guarded `<sys/socket.h>` include（bind 形状）；net helper
  chunk 的同名声明兼容。Windows connect 在 winsock，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一），15 项：
  inet loopback 连通、再连 EISCONN、监听关闭后拒绝 ECONNREFUSED、
  坏 fd+NULL EBADF、文件+NULL EFAULT、文件 ENOTSOCK、NULL 地址
  EFAULT、负长度/短长度 EINVAL、家族 99 EAFNOSUPPORT、家族 0
  成功、抽象名不存在 ECONNREFUSED、双向家族错配 EINVAL、unix
  addrlen 2 EINVAL；errno 预置 42 逐项读回，双端逐字
  `fails=0 e=42,106,111,9,14,88,14,22,22,97,42,111,22,22,22`。
  pin 初版两处自伤（未释放重赋值、末尾重复释放）与一处期望值
  （inet socket + 抽象名地址实测 EINVAL 非 EAFNOSUPPORT）已按
  双端实测修正，pin 单跑双端逐字一致后才跑全量。

## 验证

- fail-before：interp rc1 `unknown extern 'connect'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'connect'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=-1`（127.0.0.1:0
  拒绝），C 端 -O1/-O2 均然，自声明就位；pin 双端逐字一致
  （上）。
- 全量 suite：**1131 passed; 3 failed; 0 skipped**（基线
  1131/1 + 2 新 pin `emit_c connect`、`interp connect` 均 ok）。
  3 失败名逐个判，均为已知 flaky：`emit_c core_http_client`、
  `asm e2e pty`、`tls server asm 1302 mtls openssl`；无新失败名。
- checkpoint `767aed165ac0428135b73318b2d91b567acb7355`
  （unproven 标注，3 文件）；RESULT 提交见头号回报。
- 本地盘可用 127,863,484,416 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **44**
  （45-1）。
- 登记限制：unix 108+ 名响亮安全侧（glibc ENOENT 截断形状不
  镜像）；inet6 scope 不恢复；野 sockaddr 指针响亮（glibc
  EFAULT）；Windows winsock connect 无声明。
- 下一名按 74375 序表续派（序25 tcgetattr，频次 8），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

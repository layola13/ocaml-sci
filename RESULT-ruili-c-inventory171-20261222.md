# inventory171 sendto 真实现（2026-12-22）

muse 74375 序64（ococ 频次 0；前一名
inventory170 send 已完，muse 79893 派单链续行；
inventory166 opendir、169 recvfrom 停在执行风险
检查等用户本人放行，均维持不碰）。授权：muse
派单按用户指令 + 用户 2026-12-17 主动令 +
2026-12-22 09:49「继续做你的工作」。基线
inventory170 头
`63d393428f7c5e3da56d218f8bcb3be56e6c6aca`（全量
suite 1231/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory171`，分支
`ruili-c-inventory171`。主树与远程 `ruili-c
f7ae4a0` 未动，未推送、未发 relay，完工回报
父级核推；合入等 resweep99 放行后一起（muse
72303）。repo AGENTS.md C deferred 注与派工
冲突，按派工口径执行，本文件登记。send 段
（inventory170）与 recv 段（inventory141）同形
对照；muse 63269 cap sentinel 裁定只管 core
recv/read 站点，本段未动既有 recv 形状。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（unix dgram abstract、UDP 回环、
socketpair stream、/dev/null、pipe、子进程野指针
与 SIGPIPE）：

- 真发：unix dgram 与已连接 inet dgram 数据送达
  dest，返回字节数，errno 不动；已连接 dgram
  sendto 另一 dest 送达该 dest；len 0 送达空
  datagram（对端 recv 0）。MSG_NOSIGNAL 与未知
  flag 位 0x40000000 照常发送；MSG_OOB 在 dgram
  上 -1/EOPNOTSUPP(95)。
- 沙箱形：未连接 inet dgram sendto 回环 dest 在
  本机 -1/EPERM(1)（dtls 注释的 sandbox 形），
  连接后正常；stub 表面内核实际行为，pin 的
  inet 形用已连接式。
- dest/addrlen 校验：未连接 dgram dest NULL
  inet -1/EDESTADDRREQ(89)、unix
  -1/ENOTCONN(107)；addrlen 0 unix 同
  ENOTCONN，addrlen 2/8、负、>128
  -1/EINVAL(22)（128 本身按内容判：inet 填充
  地址可发、unix 填充名 EINVAL）；截断的 unix
  名到达更短 abstract 名（不存在
  -1/ECONNREFUSED(111)）；family 不符
  -1/EINVAL(22)（unix socket/inet 地址、inet
  socket/unix 地址、family 0 两侧），未知
  family inet -1/EAFNOSUPPORT(97)、unix EINVAL。
- stream 形：已连接 stream dest NULL 任意
  addrlen、dest 非空 addrlen 0 均忽略等价
  send；dest 非空 addrlen>=1 -1/EISCONN(106)，
  >128 或负先 -1/EINVAL(22)；未连接 inet
  stream 带不带 dest 均 -1/EPIPE(32)，监听
  socket 同；未连接 unix stream 带 dest
  -1/EOPNOTSUPP(95)；关对端 MSG_NOSIGNAL
  -1/EPIPE(32)，默认 SIGPIPE 处置 C 进程被杀
  （子进程实测 sig 13）。
- 校验序：坏 fd -1/EBADF(9) 先于 buffer 与
  dest；/dev/null 与 pipe -1/ENOTSOCK(88)；
  NULL buffer len>0 -1/EFAULT(14) 先于 dest
  判定，NULL len 0 发空 datagram；超大 unix
  dgram（300000）-1/EMSGSIZE(90)。野 dest
  addrlen 16 inet dgram -1/EFAULT(14) 不崩；
  野 dest addrlen 0 stream 照常发送。

## 实现

- interp `"sendto"` arm（send arm 后）：经
  `lib/pty_stubs.c` 新 stub `sa_sendto` 真调
  libc sendto，装调用方 errno 预置，内核自持
  校验序与 errno。源字节先按源块余量封顶复制
  （write 形）：C 过读分配是 UB，此处返回合法
  短发，len 适配时精确；封顶的 dgram 是更短的
  datagram，登记。NULL buffer 以 NULL + 未封顶
  len 直通，EFAULT/空 datagram 形制精确表面；
  野/越界 buffer 响亮 Runtime_error（write
  安全侧）。dest 形三态：addrlen 1..128 取指针
  处 addrlen 字节镜像，越块尾零生长（bind
  形）；dest NULL 以 NULL + addrlen 原样直通；
  addrlen 0/负/>128 以哑非空宿主指针 + addrlen
  原样直通，内核只判长度不读 dest（实测），
  野 dest 在此三长下形制精确；野 dest 在
  addrlen 1..128 响亮 Runtime_error，glibc 为
  -1/EFAULT——accept 安全侧，登记。SIGPIPE 为
  解释器进程处置（忽略），断对端表面
  -1/EPIPE，默认处置 C 会死——send 形，登记。
- emit_c 外层声明门 + send 旁自声明（守卫
  `<sys/socket.h>` include，bind 形）
  `extern long sendto(int, const void *, size_t,
  int, const struct sockaddr *, unsigned int);`，
  与 net helper chunk 的头文件声明兼容。C 端为
  真 libc sendto。Windows winsock 形登记。
- pin 四形：双端真值一（unix dgram 真发/空
  datagram/NULL buffer/dest NULL/addrlen
  0/2/负/129/OOB/未知 flag/family 不符、stream
  dest 忽略三形/EISCONN/129、坏 fd/devnull、
  未连接 inet stream/dgram、已连接 UDP、关
  对端，errno 预置 42 逐个），逐字
  `fails=0 e=42,42,14,107,107,22,22,22,95,42,
  22,42,42,42,106,22,9,88,32,89,42,32`；
  interp cap 一（len 100 与 -1 均封顶块余量
  8，`n=8,8 e=42,42 b=65,72`，C 端过读 UB
  不双端）；interp loud 一（野 buffer 与野
  dest addrlen 16 均响亮陷阱）。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'sendto'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'sendto'`。
- pass-after：同 probe 双端逐字 `n=2 e=42
  b=104,105`（interp、生成 C -O1/-O2）；pin
  源双端逐字同上真值串（interp、生成 C
  -O1/-O2）。
- checkpoint `47977aa`（实现）与 `b398733`
  （pin）unproven 标注先行，RESULT 提交在后。
- 全量 suite **1236 passed; 0 failed; 0 skipped**
  （基线 1231/1 总数 1232 + 4 新 pin `emit_c
  sendto`、`interp sendto`、`interp sendto
  cap`、`interp sendto loud` 全 ok，总数
  1236；基线唯一失败 tls flaky 本轮通过）。
  suite 残留已清，工作树干净。
- 本地盘可用 124,411,338,752 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **6**（7-1：opendir, recvfrom,
  setgid, setgroups, setuid, truncate）。下一名
  序65 setgid；opendir/recvfrom 等用户本人
  放行，落地后 opendir 须接 DIR 注册表、兑现
  closedir/readdir 响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

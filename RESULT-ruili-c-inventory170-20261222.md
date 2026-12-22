# inventory170 send 真实现（2026-12-22）

muse relay 79893 派单，序63（ococ 频次 0；
inventory169 recvfrom 停在执行风险检查、166
opendir 等用户本人放行，均维持不碰，本段跳过
自 inventory168 头续）。授权：muse 派单按用户
指令 + 用户 2026-12-17 主动令 + 2026-12-20
「非必要不要弹出授权/你自己决定」+ 2026-12-22
09:49「继续做你的工作」。基线 inventory168 头
`eaac7958f7e87ea942962b772bc8123c7604670e`（全量
suite 1227/1 ssh flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory170`，分支
`ruili-c-inventory170`。主树与远程 `ruili-c
f7ae4a0` 未动，未推送、未发 relay，完工回报
父级核推；合入等 resweep99 放行后一起（muse
72303）。repo AGENTS.md C deferred 注与派工
冲突，按派工口径执行，本文件登记。recv 段
（inventory141）同形对照；muse 63269 cap
sentinel 裁定只管 core recv/read 站点，本段
未动既有 recv 形状。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（socketpair stream/dgram、TCP
回环、/dev/null、pipe）：

- 真发：stream/dgram/TCP 数据过境，返回字节数，
  errno 不动。MSG_NOSIGNAL、MSG_DONTWAIT、
  MSG_MORE（后续 flush）正常发送；未知 flag 位
  0x40000000 与 MSG_PEEK/MSG_WAITALL/MSG_TRUNC/
  MSG_CONFIRM/MSG_EOR 在 stream 上被忽略照常
  发送，errno 不动。
- MSG_OOB：stream 上发送成功，末字节为 urgent
  （对端 MSG_OOB recv 取末字节、其余留队）；
  dgram 上 -1/EOPNOTSUPP(95)；unix stream len 0
  同 -1/EOPNOTSUPP(95)，TCP len 0 返回 0。
- 校验序：坏 fd（-1/9999）-1/EBADF(9)，先于
  flags 与 buffer 判定；/dev/null 与 pipe
  -1/ENOTSOCK(88)。NULL buffer len>0
  -1/EFAULT(14)，NULL len 0 返回 0；len 0 合法
  socket 返回 0、errno 不动、仍校验 fd。
- 大 len：负 len 与 >2^31 len 为巨大 size_t
  界，stream 返回 socket 缓冲填满后的部分
  计数（实测 73088），不报 EINVAL。
- 未连接/监听中 inet stream -1/EPIPE(32)；
  未连接 dgram -1/EDESTADDRREQ(89)；超大 unix
  dgram（300000）-1/EMSGSIZE(90)，65536 可发。
- EPIPE 形：对端关闭、自身 shutdown(SHUT_WR)、
  对端 shutdown(SHUT_RD) 均 -1/EPIPE(32)；
  TCP 对端关闭后首发仍成功、次发 EPIPE。
  默认 SIGPIPE 处置下 C 进程被杀（exit 141
  实测）；MSG_NOSIGNAL 或忽略处置时表面
  -1/EPIPE。满缓冲 MSG_DONTWAIT 部分填后
  -1/EAGAIN(11)。

## 实现

- interp `"send"` arm（recv arm 后）：Unix.send
  只收 MSG_OOB/MSG_DONTROUTE，故经
  `lib/pty_stubs.c` 新 stub `sa_send` 真调 libc
  send，装调用方 errno 预置，内核自持校验序
  与 errno。源字节先按源块余量封顶复制（write
  形）：C 过读分配是 UB，此处返回合法短发，
  len 适配时精确；封顶的 dgram 是更短的
  datagram，登记。NULL buffer 以 NULL + 未封顶
  len 直通，EFAULT/0/EOPNOTSUPP 形制精确表面；
  野/越界 buffer 响亮 Runtime_error（write
  安全侧），块尾 buffer len 0 仍经 stub 校验。
  SIGPIPE 为解释器进程处置（忽略），断对端
  表面 -1/EPIPE，默认处置 C 会死——write 形，
  登记。
- emit_c 外层声明门 + recv 旁自声明
  `extern long send(int, const void *, size_t,
  int);`，与 net helper chunk 的
  `<sys/socket.h>` 声明兼容。C 端为真 libc
  send。Windows winsock 形登记。
- pin 四形：双端真值一（stream 真发/flags/
  OOB urgent/零长/NULL/坏 fd/devnull/dgram/
  未连接/关对端，errno 预置 42 逐个），逐字
  `fails=0 e=42,42,42,42,42,42,42,42,42,14,9,
  95,9,88,42,95,32,89,32`；interp cap 一
  （len 100 与 -1 均封顶块余量 8，`n=8,8
  e=42,42 b=65,72`，C 端过读 UB 不双端）；
  interp loud 一（野 buffer 响亮陷阱）。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'send'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'send'`。
- pass-after：同 probe 双端逐字 `n=2 e=42
  b=104,105`（interp、生成 C -O1/-O2）。
- checkpoint `6d7e784`（unproven 标注，4 文件
  +542/-1）先行，RESULT 提交在后。
- 全量 suite **1231 passed; 1 failed; 0 skipped**
  （基线 1227/1 总数 1228 + 4 新 pin `emit_c
  send`、`interp send`、`interp send cap`、
  `interp send loud` 全 ok，总数 1232；唯一
  失败名 `tls server asm 1302 mtls openssl`，
  已知 flaky，与本段无关）。suite 残留已清，
  工作树干净。
- 本地盘可用 124,557,684,736 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **7**（8-1：opendir, recvfrom,
  sendto, setgid, setgroups, setuid, truncate）。
  下一名序64 sendto；opendir/recvfrom 等用户
  本人放行，落地后 opendir 须接 DIR 注册表、
  兑现 closedir/readdir 响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

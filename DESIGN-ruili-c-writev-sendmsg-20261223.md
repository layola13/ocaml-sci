# DESIGN ruili-c 独立设计段：writev/sendmsg 双端语义与守卫（2026-12-23）

muse relay 83112 派单原文：「残项25挂起不反复要放行。
改派独立设计段：writev/sendmsg双端语义与守卫设计稿
加探针规格，隔离分支推回读。——muse」
基线 a19e6c0bf589c099642f79898808b1b5418812e4
（readv/recvmsg 设计段头，含 DESIGN/PROBE-SPEC/RESULT；
Q1-Q10 已由 muse 83106 裁定全按荐，其中 Q9 为
writev/sendmsg 续响亮），分支
ruili-c-writev-sendmsg-design，新干净目录
~/workspace/ocaml-sci-writev-sendmsg-design，开工现读
HEAD/分支/工作树干净/磁盘 113G 可用核对一致，树内
AGENTS.md 已读（x86-64 ASM 与 C99 双后端、中文 UTF-8）。
纯静态设计：只读既有 DESIGN/PROBE-SPEC/RESULT（残项
24 设计、残项23 RESULT）与源码现形，未构建、未跑
suite、未运行任何探针/脚本/二进制，lib/test 零改动。
探针逐形规格见
PROBE-SPEC-ruili-c-writev-sendmsg-20261223.md。
本段不自行定版实施、不推翻 Q9：Q9「续响亮」是现行
裁定，本稿只把续响亮与真实现两条路线摆清并给推荐，
实施与否、何时实施待 muse 裁（WQ1）。

## 1. 现形（盘上现读，逐名证据）

### 1.1 writev/sendmsg 双端均无实现（响亮形）

- interp：dispatch 无 "writev"/"sendmsg" 臂（全文件
  grep 两名零命中；同族臂 write lib/interp.ml:22413、
  send 25574、sendto 25684、read 22326、recv 25473
  在列），落 dispatch 尾 unknown extern 响亮形
  （lib/interp.ml:42923 `unknown extern '%s' (not
  implemented by the ocaml-sci interpreter)` rc1）。
- emit_c：两名不在 libc_externs 名单（lib/emit_c.ml:
  2657 read/write 在列、2691-2699 net 段 recv/send/
  sendto/recvfrom 在列，writev/sendmsg 不在），声明即
  weak stub 响亮形（lib/emit_c.ml:7946 emit_weak_stub、
  49201 选入，`sa: unimplemented extern %s (weak stub;
  ...)` exit 1）。r18_guard_externs（lib/emit_c.ml:
  2735 起，现 86 名）与 r22_guard_direct（4279 起）
  亦无两名，无守卫、无自声明（自声明段 4847 起只有
  recv/send/sendto 等）。
- test pin：无 writev/sendmsg pin（test/test_sci.ml
  grep 两名仅 sa_io_writev_all/pairs 核心名命中，
  88611 起；r23 readv/recvmsg loud pin 在
  136385-136410，writev/sendmsg 无对应形——残项23
  只给 readv/recvmsg 锁了 loud pin，出站两名连 pin
  都没有，响亮形靠 unknown/stub 机制本身）。这是
  pin 影响与残项24 的一处不同：真实现时无旧 pin
  要翻，只有新增（第 6 节）。
- 结论：双端同响亮、无出站源缓冲面可守，是本项
  要新建的面；与 Q9 裁定现状一致。

### 1.2 同族兄弟名现形（设计须同族）

- interp write（lib/interp.ml:22413）：fd 截 i32、
  裸主机 fd 号、单次 Unix.write 保部分写；count=0
  验 fd 不验 buf（只读/目录/坏 fd -1/EBADF，fstat+
  /proc/self/fdinfo 访问模式判定）；负 count fd 校验
  后 -1/EFAULT；count>0 时 null/wild 响亮
  `write: expected buffer pointer`、at-end 响亮
  `write: buffer pointer out of bounds`；传输截于源
  块余界（合法短写）；fd 1/2 走 stdout/stderr 捕获
  回调返截后长（dup2 重定向/关 fd1 分叉登记）；
  SIGPIPE：C 默认处置进程死、interp Unix.write 抛
  EPIPE 返 -1/32 存活（登记分叉）；失败置 modelled
  errno、成功不动。
- interp send（lib/interp.ml:25574）：经 pty_stubs.c
  sa_send stub（lib/interp.ml:350 send_c、
  lib/pty_stubs.c:1022）单次真 send，errno 预置传入、
  内核自判校验序与 errno（坏 fd 先于 flags/buf、
  非 socket -1/ENOTSOCK）；len 截源块余界（合法短
  发送，dgram 截后是更短报文，登记）；null buf 直通
  内核（len>0 -1/EFAULT、len0 返 0、len0 MSG_OOB
  unix stream -1/EOPNOTSUPP）；wild/past-end 任意
  len 响亮；flags 直通（MSG_NOSIGNAL/DONTWAIT/MORE
  正常、未知位与 PEEK/WAITALL/TRUNC/CONFIRM/EOR
  stream 忽略、MSG_OOB stream 末字节紧急/dgram
  -1/EOPNOTSUPP）；SIGPIPE 同 write 登记形（C 默认
  死 exit 141、MSG_NOSIGNAL/忽略处置返 -1/EPIPE、
  interp 宿主处置忽略故 -1/EPIPE）。
- interp sendto（lib/interp.ml:25684）：sa_sendto
  stub（lib/interp.ml:367、lib/pty_stubs.c:1087），
  目的地 sockaddr 镜像 addrlen 1..128 字节（越块
  零增长，bind 形）、null 目的地直通、addrlen
  <=0/>128 哑指针直通内核自判、wild 目的地
  addrlen 1..128 响亮 `sendto: bad destination
  pointer`；源 buf 口径同 send（截余界、null 直通、
  wild 响亮）。sendmsg 的 msg_name 守卫须与此对齐
  或明示差异（3.5）。
- interp read/recv（22326/25473）：入站形，残项24
  DESIGN 1 节已记，此处只引结论：read 截余界+null
  响亮、recv stub 真调用+null 直通。
- emit_c 出站 cap 守卫：cap chunk（lib/emit_c.ml:
  2810 sa_cx_guard_cap）send/sendto/write stated
  len>注册余界响亮拒 rc1 `<名>: length past buffer
  bound`；null send/sendto 放行（内核 EFAULT 形
  双端同）、wild 任意 len 响亮、write null count>0
  响亮；cap 只在 fd 会传输时触发（write 查 fcntl
  F_GETFL 可写、fd1/2 豁免探针；send/sendto 查
  getsockopt SO_TYPE），坏 fd/只读/非 socket 保
  内核 EBADF/ENOTSOCK。interp 截余界短传输与 C
  响亮拒是既有响亮形分叉（残项18 muse 82119 路线
  乙），mismatch 登记类。
- emit_c 入站 cap 守卫：cap_in（2877）read/recv
  stated 响亮、cap_in2（2973，残项23）fgets 等
  条件形，残项24 DESIGN 1 节已记。守卫懒发射 G2：
  r18_guard_externs 86 名（结构 pin
  test/test_sci.ml:136447 断言 =86）、r22_guard_
  chunks 分块依赖闭包（2782 起）、r22_guard_direct
  名->chunk（4280 send/sendto/write->[cap]）、调用
  点 r18_guard match 逐名发守卫（50380 send、50386
  sendto、50399 write、50564 read、50570 recv）。
  指针三分类 known/derived/wild 响亮、unknown-
  foreign 直通（cap 族登记洞）。
- iov 解析先例：interp sa_io_writev_all
  （lib/interp.ml:36723）按 stride 16 读 {ptr,len}
  对（load_u64 off+8 取 len、mem_load Ptr 取 base，
  逐段 bytes_of_ptr 后走捕获回调——注意它逐段输出、
  无单次调用语义，writev 真实现不可照抄其传输形，
  只借解析形）；emit_c sa_cx_io_writev_all
  （lib/emit_c.ml:29422）。结构数组守卫先例：
  sa_cx_guard_poll（3495）nfds 对 fds 余界判定。
- 自声明先例：recv/send/sendto 无 ISO C 声明，
  emit_c 按名自声明（4847 起，send 4862 形
  `extern long send(int, const void *, size_t,
  int);`），Windows winsock 形登记。

## 2. 入参形与结构布局（LP64，x86-64 目标）

SA 侧拟声明形（沿 r23 readv/recvmsg pin 源形）：
`@extern writev(fd: i32, iov: ptr, iovcnt: i32) -> i64`、
`@extern sendmsg(fd: i32, msg: ptr, flags: i32) -> i64`。
fd/flags 截 i32（write/send 先例），返 i64 ssize_t。

struct iovec（16 B）：+0 iov_base ptr、+8 iov_len
u64。struct msghdr（56 B）：+0 msg_name ptr、
+8 msg_namelen u32（+4 填充）、+16 msg_iov ptr、
+24 msg_iovlen u64、+32 msg_control ptr、
+40 msg_controllen u64、+48 msg_flags i32
（+4 填充）。与残项24 DESIGN 2 节同一布局表，
实施探针以 offsetof 实测复核（探针规格 P0），
不凭记忆落码；32 位目标不在面内（AGENTS 定向）。

出站方向 msghdr 是只读入参（C 原型 const struct
msghdr *）：内核不回写 namelen/controllen/flags
（与 recvmsg 三字段回写相反，探针哨兵复核）。
故 sendmsg 写面为零——全部风险在读面：段数据、
msg_name、msg_control、msghdr/iov 本体被内核
越界读。守卫目标是 stated 读长不越注册余界。

## 3. 双端语义规格（真实现路线下；续响亮路线见 3.7）

### 3.1 总口径：新面双端同响亮（推荐，待裁 WQ2）

write/send 的 interp 截余界是既有语义未动、C 端
响亮拒，形成响亮形分叉（残项18 先例）。writev/
sendmsg 是全新面，无既有语义要保，且残项24 Q1
已裁 readv/recvmsg 双端同响亮：推荐出站两名同
口径——任一段 stated len>该段 base 注册余界
（interp 块余界 / C registry 余界），双端 rc1
同文 `<名>: length past buffer bound`，不截断、
不以短写/短报文冒充。收益：四名 iovec 族一表
判定、不新增 mismatch 类、静默错值 0 硬门最易
证。备选乙：interp 逐段截余界（write/send 形）+
C 响亮，分叉登记——代价除多一类 mismatch 外，
dgram sendmsg 截段改变报文内容与边界（更短报文
被对端当完整报文收下，是静默语义改变而非单纯
短传输），stream/pipe 截段则把本应响亮的程序
错误变成合法短写掩盖之。不推荐。

stated-cap 判定（非 cap_in2 条件形）：iov_len
是确切传输上界，同 write count；实际传输短于
stated 合法（部分写，3.4），但 stated 本身越
余界即程序声明了不存在的源容量，响亮拒——与
cap/cap_in 同口径。出站无 cap_in2 式「实际写量
小于 stated 即合法」的豁免语义：内核按 stated
读源，短传输只因 fd 侧容量（pipe/socket 缓冲、
文件系统限额），源越界读在传输前即已发生风险
（内核 import_iovec 先校验/拷贝），不套条件形。

### 3.2 iovec 逐段守卫（双端同一判定表）与出站差异

按序 walk i=0..iovcnt-1（sendmsg 为 msg_iov/
msg_iovlen），每段：

1. iov_len=0：跳过，base 不验（null/at-end/wild
   皆合法，内核同形；探针复核）。
2. iov_len>0 且 base null/wild/derived past-end：
   响亮 `<名>: expected buffer pointer`（null/
   wild）或 `<名>: buffer pointer out of bounds`
   （derived/at-end 余界 0），同 cap 文形。内核
   本形 -1/EFAULT，响亮化为安全侧（write null
   先例）；send null 直通是既有语义，本项不继承
   （与残项24 Q2 裁定同向，待裁 WQ3 确认）。
3. iov_len>base 余界：响亮
   `<名>: length past buffer bound`。
4. base unknown-foreign（C 端 registry 不识且非
   wild/derived）：直通真 libc（cap 族登记洞，
   不扩大不缩小）；interp 端 decode 失败即响亮
   ——此不对称是 cap 族既有形，登记。
5. 段间重叠/同段重复：合法，守卫逐段独立判，
   传输按序重复发送重叠字节（内核序），不特判。
6. iov 数组本身：iovcnt>0 时 iov 须 known 且
   余界>=iovcnt*16，否则响亮（null/wild 同 2
   文形、余界不足 `length past buffer bound`；
   poll 守卫先例放大到 rem/16）。C 端 unknown-
   foreign iov 直通（登记洞同 4）。msghdr 本体
   同理：余界>=56。

出站与入站的守卫差异（本段核心，须明示）：
- 入站越界是写穿：内核把数据写进不存在的容量，
  静默内存破坏，事后不可见。守卫防的是破坏。
- 出站越界是越界读（over-read）：内核从不存在的
  容量读字节并送出 fd 对端/文件/网络，静默信息
  泄露（相邻分配内容被发走）+ 返值含垃圾字节数。
  守卫防的是泄露与错值。两者 stated 判定形相同，
  但出站多一层：即使传输实际短于 stated（如
  pipe 只收一部分），stated 越界仍须拒——因为
  内核可能已拷贝/校验全段，且短传输量运行时
  不可预知，条件形无探针路（探针调用本身即
  泄露）。故出站 stated 形比入站 cap_in2 更无
  豁免余地。
- 出站源段在调用期间被并发修改：内核拷贝时机
  不定，内容竞态是程序自身数据竞态，双端同为
  未定义面，不守不登记新洞（cap 族既有形）。
- iov 数组/msghdr 本体出站亦只读，越界读同理
  守（6）；入站 recvmsg 本体还有回写面，出站
  无（2 节）。

walk 成本：iovcnt 上限 1024（3.3），每段一次
registry 查界；合法路径只在声明并调用两名时
付（懒发射）。

### 3.3 iovcnt 边界与总长溢出（errno 形放行）

- iovcnt=0 或全零长段（总长 0）：合法零长形。
  writev：fd 仍校验（坏 fd/只读 -1/EBADF、目录
  fd 形探针复核——write count0 目录 -1/EBADF
  先例），iov 不验（null 合法），返 0 不动
  errno。sendmsg 总长 0：stream 返 0；dgram
  送出空报文（sendto len0 先例，探针复核）；
  未连接 dgram 无目的地 -1/EDESTADDRREQ、带
  msg_name 送空报文等形由内核自判；msg_name/
  msg_control 在总长 0 时是否仍被内核读取处理
  （如 SCM_RIGHTS 带空数据）探针复核，双端同
  以真调用为准。守卫 walk 零段、name/control
  stated 守卫是否仍触发见 3.5（推荐仍守：
  stated 越界与总长无关，内核可能读之）。
- iovcnt<0 或 >IOV_MAX（1024）：-1/EINVAL errno
  形，双端不响亮、不 walk（防巨 iovcnt 遍历）。
  与坏 fd 先后探针复核后定序：C 端守卫见 iovcnt
  越界直接放行真 libc 自判；interp stub 真调用
  自产（WQ6），守卫校验只做响亮形且序按 3.4
  fd 探针口径。
- 总长 sum(iov_len) 溢出/超 SSIZE_MAX：各段单独
  合界时（重叠重复段可叠出巨总长）双端
  -1/EINVAL errno 形：C 守卫 walk 累加封顶，
  超界放行真 libc（内核 import_iovec 自判）；
  interp stub 真调用自产。单段巨 len 必先触发
  3.2-3 响亮，不入本形；unknown-foreign 段巨
  len 在 C 端直通内核 EINVAL，登记。
- msg_iovlen 为 size_t：>1024 同 iovcnt 越界形
  （u64 读，巨值不 walk）。

### 3.4 传输语义（合法形双端同值）

- 按段序发送，返总字节 n>=0；部分写/短写合法
  且必须原样上浮：pipe/socket 缓冲满、文件系统
  限额、信号中断（已传部分返 n、未传返 -1/EINTR）
  皆内核形，禁止循环补写冒充全量（write 单次
  Unix.write 先例、sa_io_writev_all 逐段全量形
  不可照抄）。调用方以 n 推进是 POSIX 契约。
- 单次系统调用形（硬要求）：pipe 总长<=PIPE_BUF
  原子性、dgram 报文原子性（全送或 -1/EMSGSIZE/
  EAGAIN，不拆报文）、stream 段间不被他写者
  插入的尽力形，皆单次 writev/sendmsg 才有；
  逐段 write/send 循环三者全破且部分失败形
  分叉。不取逐段路（决定 interp 路线，5.1）。
- 失败返 -1 置 errno（EBADF/ENOTSOCK/EAGAIN/
  EINTR/EPIPE/ENOSPC/EMSGSIZE/EDESTADDRREQ/
  ECONNREFUSED/EINVAL 等内核形）；失败不送任何
  字节（dgram/pipe 原子形；stream 失败前已送
  部分以 n>0 返，不以 -1 冒充）；errno 预置形
  双端同（成功保 42 探针口径，含返 0）。
- writev fd 面同 write：普通文件/pipe/socket/
  终端皆可，只读 fd -1/EBADF，目录 fd 形同
  write（探针复核）；fd 1/2 捕获形见 5.1。
  守卫 fd 不会传输时保内核错误：C 端沿 cap
  write 路（fcntl F_GETFL 可写判定，fd1/2 豁免）；
  双端同响亮口径下 interp 亦须同序：段越界+
  坏/只读 fd 时双端同 errno 形还是同响亮，须
  一并定（推荐 cap 镜像：fd 不会传输则 errno
  形双端同、会传输才响亮，与残项24 Q7 裁定
  同向。待裁 WQ4）。注意 EPIPE/ENOSPC/EMSGSIZE
  类「fd 会传输但本次失败」不豁免守卫：段越界
  先响亮、零字节送出，双端同（cap 既有形：
  send 守卫只查 socket 存在，越界+对端关闭
  C 响亮；新面双端同响亮无分叉）。
- sendmsg fd/flags 面同 send：flags 直通内核
  （MSG_NOSIGNAL 抑 SIGPIPE 返 -1/EPIPE、
  MSG_DONTWAIT 满缓冲 -1/EAGAIN、MSG_MORE
  攒包、MSG_OOB stream 末字节紧急/dgram
  -1/EOPNOTSUPP、MSG_CONFIRM/EOR/PEEK/
  WAITALL/TRUNC 未知位 stream 忽略、fd 先于
  flags 判定——send 臂实测口径 lib/interp.ml:
  25574 注释，sendmsg 探针逐形复核不默认全同，
  尤其 MSG_MORE 与 cmsg 同现、MSG_OOB 总长 0
  形）。dgram 总长超报文上限 -1/EMSGSIZE 整
  报文不送；stream 部分送返 n。

### 3.5 sendmsg 特有面：name/control/flags

- msg_name/msg_namelen（目的地，只读）：与
  sendto 目的地面对齐并明示差异。sendto 既有形：
  addrlen 1..128 镜像、>128/<=0 内核自判 EINVAL
  或忽略、wild 响亮。sendmsg 推荐 stated 形：
  msg_name 非 null 且 namelen>0 时 namelen>
  msg_name 余界响亮 `sendmsg: length past buffer
  bound`（内核按 namelen 读地址，越界读泄露；
  实际地址短于 stated 不豁免，Q4 同向）；
  msg_name null（namelen 任意）或 namelen=0：
  无目的地形直通内核自判（已连接送、未连接
  dgram EDESTADDRREQ、已连接 stream 带目的地
  EISCONN 等 sendto 实测形逐形复核）；msg_name
  wild/derived 且 namelen>0：响亮同 3.2-2 文形
  （sendto wild 目的地响亮先例）。与 sendto 的
  差异登记：sendto addrlen>128 放行内核 EINVAL、
  sendmsg namelen stated 越界先响亮——因 sendmsg
  namelen 是 u32 字段且守卫已 walk msghdr，
  stated 形可判；若 muse 要两名完全同形，备选
  namelen>128 放行自判、<=128 才 stated 守
  （待裁 WQ5 附带问）。
- msg_control/msg_controllen（辅助数据，只读
  源）：stated 形同 msg_name（controllen>余界
  响亮，内核按 controllen 读 cmsg，越界读泄露
  且 SCM_RIGHTS 形下垃圾 fd 号被当真 fd 传递
  是能力面风险，比普通泄露重）。语义取舍
  （待裁 WQ5）：推荐原始直通——cmsg 字节原样
  交内核，SCM_RIGHTS 内 fd 号是真主机 fd，与
  interp 裸 fd 模型自洽；畸形 cmsg（截断头、
  cmsg_len 越 controllen、未知 level/type）
  内核 -1/EINVAL 自判双端同；controllen=0/
  msg_control null：无辅助数据直通。备选：
  msg_control 非 null 一律响亮拒（拟文
  `sendmsg: control not supported`），面小但与
  真 libc 分叉、堵死合法 SCM 形，且与残项24
  Q3 recvmsg control 直通裁定不对称（能收
  不能发）。不推荐备选。
- msg_flags 字段（入参侧）：Linux sendmsg 忽略
  入参 msg_flags（flags 走参数），探针哨兵复核
  不回写；守卫不判其值。
- msg 本体 null/wild/余界<56：响亮
  `sendmsg: expected buffer pointer` /
  `length past buffer bound`（内核 -1/EFAULT
  响亮化，WQ3）。
- 与 sendto 边界：sendmsg+msg_name 功能覆盖
  sendto（已真实现），无 held 名冲突；与
  recvfrom/inventory169 无关，本项不动 169。
  writev 与 sa_io_writev_all 核心名并存：核心
  名是 sa_std 内部面（h 1..3 捕获形），libc
  writev 是 fd 面，不合并、不改核心名语义。

### 3.6 EPIPE/SIGPIPE（双端登记分叉，非静默）

- writev 无 flags：破裂 pipe/socket 写触发
  SIGPIPE。C 默认处置进程死（exit 141 形）；
  interp 宿主处置忽略，stub/Unix 路返 -1/EPIPE
  存活——write/send 既有登记分叉原样继承，
  不是本项新洞。pin 不可双端同值锁此形：
  以忽略处置形 pin 双端同 -1/EPIPE（程序先
  signal(SIGPIPE,SIG_IGN) 或探针子进程隔离记
  C 141/interp -1 分叉读数），设计明示。
- sendmsg MSG_NOSIGNAL：双端同 -1/EPIPE 不死，
  可 pin 同值；无 NOSIGNAL 时同 writev 登记形。
- 段越界+破裂对端：守卫先响亮（3.4），不触发
  SIGPIPE，双端同 rc1——响亮形优先于信号形，
  探针复核 C 端不死于信号而死于守卫 rc1。

### 3.7 两条路线对比与推荐（Q9 衔接）

路线甲（现行 Q9）：writev/sendmsg 续双端响亮。
- 成本零、风险零、无新面；与 readv/recvmsg 若
  实施则成入站有、出站无的不对称（Q9 裁定时
  已知情登记）。
- 代价：合法程序用两名即 rc1；语料/ococ 频率
  若出现两名只能登记 stub_surface；pin 连 loud
  形都未锁（1.1），响亮形无回归网。
路线乙（真实现）：双端同响亮 stated 守卫+
单次真调用（本稿 3.1-3.6、5 节）。
- 成本：interp 两臂+两 stub、emit_c 名单/自声明/
  新守卫 chunk/调用点、pin 新增、探针全形；
  与残项24 实施共用 iov/msghdr 解析与 walk
  判定表（若残项24 先实施，边际成本显著降；
  若本项先行，解析/walk 为四名共建）。
- 风险：control 直通的 SCM 能力面、SIGPIPE
  登记分叉、unknown-foreign 登记洞，皆既有
  形继承或 Q3 同向裁定已覆盖；静默错值面
  全枚举可守（第 4 节）。
推荐：路线乙为终局、路线甲为现行——即维持
Q9 直到 muse 另派实施段（建议排在残项24
实施之后或同段四名共建 walk，避免两套 iov
判定表），本设计段不自行开工。理由：出站
over-read 守卫形与入站已裁口径完全同构，
无新裁量面需要长期挂起；但实施序与树状态
（残项24/25 挂起）是 muse 的排期裁量，
不在本段。待裁 WQ1。

### 3.8 与 Q1-Q10 裁定的衔接表

Q1 双端同响亮->3.1 同口径（WQ2 确认）；
Q2 null/wild 响亮化->3.2-2/3.5（WQ3）；
Q3 control 直通->3.5 出站直通（WQ5）；
Q4 name/control stated 响亮->3.5（WQ5）；
Q5 stub 单次真调用->5.1（WQ6）；
Q6 recvmsg 名面不越 169->本项无 held 名冲突，
sendto 已实现、169 不动（3.5）；
Q7 越界+坏 fd errno 形优先->3.4（WQ4）；
Q8 Windows 登记->5.2（WQ7）；
Q9 writev/sendmsg 续响亮->3.7 路线甲现行、
乙终局推荐（WQ1）；
Q10 EINVAL 真调用自产->3.3（WQ6）。
即：Q1-Q8、Q10 的裁定形全部可平移出站，
只有 Q9 是排期裁定而非语义裁定，本稿不推翻、
只给终局推荐与实施序建议。

## 4. 静默错值 0 硬门如何保证（真实现路线）

- 读面全枚举：段数据（3.2 逐段）、msg_name
  （3.5 stated）、msg_control（3.5 stated）、
  iov 数组与 msghdr 本体（3.2-6）；写面为零
  （2 节）。无第六面；每读面 stated 上界<=
  注册余界或响亮。
- 判定在传输前全 walk 完成：任一面不合界整
  调用响亮、零字节送出（对端/文件无半成品
  报文或半段数据），无部分送后才拒形。
- unknown-foreign 直通是唯一未守面，cap 族
  既有登记洞原样继承、不因本项扩大；interp
  端无此洞，分叉为响亮形非静默。
- errno 形与响亮形不重叠：errno 形（iovcnt
  越界、总长超 SSIZE_MAX、fd/flags/name/cmsg
  内核形、部分写/EAGAIN/EPIPE）双端同值
  （SIGPIPE 默认处置形除外，3.6 登记分叉）；
  响亮形双端同文 rc1；任一形不落「一端返值
  一端泄露」。
- pin 双端锁每类形（第 6 节），语料复扫
  mismatch 基线（残项23 读数 9）不新增，
  实施段实测（语料含两名与否实施时先 grep
  登记）。

## 5. 双端实现落点（实施段照此施工，本段不做）

### 5.1 interp（lib/interp.ml + lib/pty_stubs.c）

- dispatch 新增两臂：writev 邻 write 臂
  （lib/interp.ml:22413 后）、sendmsg 邻 sendto
  臂（25684 后），unknown 尾（42923）不动。
- 共用 iov 解析 helper：与残项24 实施共建
  （读 iov 数组、逐段 decode_ptr/block_bytes
  余界判定、总长累加封顶）；msghdr 解析 helper
  按 2 节偏移 load 字段（出站只读不回写）。
- 传输经新 stub（推荐，待裁 WQ6）：pty_stubs.c
  新增 sa_writev/sa_sendmsg，仿 sa_send
  （lib/pty_stubs.c:1022）：errno 预置传入、
  主机 iovec 数组指向各段字节拷贝（段界保留，
  保 dgram/pipe 原子与 MSG_OOB 末字节形）、
  sendmsg 另构造主机 msghdr（name/control
  字节拷贝或 null 形）、真 writev/sendmsg 单次
  调用、返 (n, errno_after)。理由：OCaml Unix
  无 writev/sendmsg；单次调用保原子性/部分写/
  flags/校验序全内核形；errno 序不自合成。
  备选纯 OCaml 拼接单缓冲 Unix.write/send：
  原子性大体保（单次调用）但 MSG_OOB/cmsg/
  name 无路、目录/EISDIR 等序自合成——不推荐。
- writev fd1/2 捕获：stub 真写会绕过捕获
  （write 臂登记形）。推荐捕获路镜像 write：
  fd1/2 时 interp 按段序拼接字节交捕获回调、
  返总长（无部分写，dup2/关 fd1 分叉同 write
  登记）；非 1/2 走 stub。sendmsg 无捕获面。
- stub 主机缓冲上限：总长已受各段余界与
  SSIZE_MAX 双限，实际分配总长+iovcnt*16；
  巨总长合法形 malloc 失败返 -1/ENOMEM
  （sa_recv 先例形），登记。

### 5.2 emit_c（lib/emit_c.ml）

- 两名入 libc_externs（writev 邻 read/write
  2657 段、sendmsg 邻 net 段 2691-2699）：真
  libc 解析、不发 weak stub；自声明
  `extern long writev(int, void *, int);` /
  `extern long sendmsg(int, void *, int);`
  仿 send 自声明（4862），Windows 无 writev、
  sendmsg 为 winsock WSASendMsg 异形，登记
  （WQ7）。
- 守卫新 chunk（拟名 `cap_out_iov`，与残项24
  拟 cap_in3 区分入/出站；r22_guard_chunks
  追加，依赖 [base]、needs_registry=true）：
  helper sa_cx_guard_writev(fd,iov,iovcnt) /
  sa_cx_guard_sendmsg(fd,msg,flags)，共用
  static walk 函数（读段 base/len 用 memcpy
  避对齐假设；与 cap_in3 walk 若同段实施可
  合并为一 walk 两入口，判定表 3.2 同）；
  fd 不会传输探针复用 cap 两路（fcntl 可写 /
  getsockopt，base chunk 已声明）。iovcnt
  越界/总长超界放行真 libc 自判 EINVAL（3.3）。
- 名单三处同步：r18_guard_externs +2（现 86，
  若残项24 先实施则 88->90，计数以实施时
  盘上为准）、r22_guard_direct
  +("writev",["cap_out_iov"])/
  ("sendmsg",["cap_out_iov"])、调用点
  r18_guard match +两臂发守卫语句（仿 write/
  send 臂 50399/50380，参数序 fd/iov/iovcnt
  与 fd/msg/flags）。
- fortify 面：glibc 是否有 __writev_chk/
  __sendmsg_chk 类 fortify 实施探针先查
  （探针规格 P0）；若有且合形 abort，守卫改
  包装调用形（cap_in2 fgets/realpath noinline
  先例），设计预留此分支。
- 懒发射：chunk 只在两名实际调用时选入，
  registry 随 chunk 依赖拉入（G2 既有机制），
  无调用程序产物零增。

## 6. pin 影响清单

无旧 pin 要翻（1.1：writev/sendmsg 无 pin；
r23 readv/recvmsg loud pin 不受本项影响）。
新增拟表（双端成对，实施时先单独核对输出
再进全量，残项23 方法；名数实施定稿）：
- writev fit c/interp（tmpfile/pipe 三段含零长
  段、返总长、errno 保 42、内容回读）
- writev over c/interp（第二段越界双端 rc1、
  零字节送出以文件/pipe 空验证）
- writev zero c/interp（iovcnt 0 null iov 返 0、
  坏 fd e9）
- writev einval c/interp（iovcnt -1/1025
  -1 e22、零送出）
- writev partial c/interp（非阻塞 pipe 填满后
  短写 n<总长、再写 e11；或忽略 SIGPIPE 后
  破裂 pipe e32 二合一或拆二）
- sendmsg fit c/interp（socketpair stream 两段、
  对端收字节同、errno 保 42）
- sendmsg over c/interp（段越界双端 rc1、
  对端无数据验证）
- sendmsg dgram c/interp（dgram 两段一报文、
  空报文总长 0、EMSGSIZE 形）
- sendmsg name c/interp（msg_name 目的地送达、
  namelen stated 越界 rc1 二合一或拆二）
- sendmsg control c/interp（WQ5 裁后定：直通
  SCM_RIGHTS fd 传递可用，或响亮形）
- sendmsg nosignal c/interp（破裂 stream
  MSG_NOSIGNAL 双端 -1 e32 不死）
- 结构 pin：r18_guard_externs 计数断言 +2
  （test/test_sci.ml:136447，基数以实施时
  盘上为准）；懒发射结构例是否加 writev-only
  形实施定。
若 muse 裁路线甲续响亮：建议至少补 writev/
sendmsg loud pin 各双端（仿 r23 readv/recvmsg
形），把响亮形锁进回归网，成本 4 名。

## 7. 待 muse 裁（WQ1..，每问附推荐）

- WQ1 路线：续响亮（Q9 现行）还是排真实现
  实施段（建议残项24 实施后或同段四名共建）？
  推荐乙终局、甲现行，实施序 muse 定；若续
  响亮，是否补 loud pin 4 名（第 6 节末）？
  推荐补。
- WQ2 双端同响亮（3.1）还是 interp 截余界+
  C 响亮分叉（write/send 形）？推荐双端同
  响亮，同 Q1。
- WQ3 null/wild 段、null iov/msg 本体响亮化
  （内核 EFAULT 不保留）？推荐响亮，同 Q2；
  send null 直通既有语义不继承。
- WQ4 校验序：段越界+fd 不会传输时双端同
  errno 形（cap 镜像，3.4）还是双端同响亮？
  推荐 errno 形双端同，同 Q7。
- WQ5 msg_control 原始直通（含 SCM_RIGHTS
  真 fd）还是非 null 响亮拒？推荐直通+stated
  守卫，同 Q3。附带：msg_name namelen stated
  形（3.5）还是与 sendto 同形（>128 放行
  自判）？推荐 stated 形，差异登记。
- WQ6 interp 经 pty_stubs 新 stub 单次真调用
  （5.1，含 writev fd1/2 捕获镜像 write）？
  推荐是，同 Q5/Q10。
- WQ7 Windows 形：writev 无、sendmsg WSASendMsg
  异形——登记 no-op/响亮？推荐登记：守卫
  Windows 分支同 cap_in2 no-op 先例，自声明
  _WIN32 外，实施探针不验 Windows，同 Q8。

## 8. 实施序（muse 另派实施段后按此，本段不执行）

探针先行（PROBE-SPEC 逐形，fail-before 引
1.1 双端响亮现形）-> interp 两臂+stub ->
emit_c 名单/自声明/cap_out_iov/调用点 ->
pin 新增 -> suite 全量名集 diff -> 语料
复扫 mismatch 对照基线 -> checkpoint+RESULT
推回读。分开提交粒度实施段定；与残项24
同段实施时 iov/msghdr 解析与 walk 只建一份。

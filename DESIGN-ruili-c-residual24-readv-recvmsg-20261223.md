# DESIGN ruili-c 残项24 独立设计段：readv/recvmsg 双端语义与 iovec 守卫（2026-12-23）

muse relay 83065 派单：「残项24树挂起不反复要放行。
改派独立设计段：readv/recvmsg双端语义与iovec守卫
设计稿加探针规格，隔离分支推回读；实施待树恢复。
——muse」原派单 muse 83049：readv/recvmsg 双端真
实现，iovec 逐段 cap 守卫同形响亮拒、静默错值 0
硬门，探针先行、pin 双端；实施树
~/workspace/ocaml-sci-residual24 挂起等用户放行，
本段不碰。recvfrom 属 inventory169 不动。
基线 fb4eceef2c6641ad4dd27964df74296ab0fb41bf
（残项23头，suite 1428/0/0、语料 478 mismatch 9、
静默错值 0），分支 ruili-c-residual24-design，
开工现读 HEAD/工作树干净/磁盘 113G 可用核对一致。
纯静态设计：只读既有 RESULT/PROBE 与源码现形，
未构建、未跑 suite、未运行探针、lib/test 零改动。
探针逐形规格见
PROBE-SPEC-ruili-c-residual24-readv-recvmsg-20261223.md。

## 1. 现形（盘上现读）

- 双端均无实现：interp 无 readv/recvmsg 臂，落
  dispatch 尾 unknown extern 响亮形
  （lib/interp.ml:42923 `unknown extern '%s' (not
  implemented by the ocaml-sci interpreter)` rc1）；
  emit_c 两名不在 libc_externs 真 libc 名单
  （lib/emit_c.ml:2691-2703 net 段 recv/send/
  sendto/recvfrom 在列、readv/recvmsg 不在），
  声明即 weak stub 响亮形（lib/emit_c.ml:7946
  emit_weak_stub、49201 选入，`sa: unimplemented
  extern %s (weak stub; ...)` exit 1）。
  残项23 探针实测确认（PROBE-ruili-c-residual23-
  cap-20261223.md「readv/recvmsg」节），双端响亮
  pin 锁形（test/test_sci.ml:136385-136410
  r23 readv/recvmsg loud c+interp 各 2 名）。
  无入站写缓冲面可守，是本项要新建的面。
- 兄弟名现形（设计须同族）：
  - interp read（lib/interp.ml:22326）：fd 截 i32、
    count 0 为真零长 syscall（fd 校验、buf 不验）、
    负 count -1/EFAULT（fd 校验优先）、count>0 时
    decode_ptr 失败（null/wild）响亮
    `read: expected buffer pointer`、at-end 响亮
    `read: buffer pointer out of bounds`、传输截
    于目标块余界（合法短读）、失败置 modelled
    errno、成功/EOF 不动 errno。
  - interp recv（lib/interp.ml:25473）：经
    pty_stubs.c sa_recv stub（lib/interp.ml:336
    recv_c、lib/pty_stubs.c:962）跑真 recv，errno
    预置传入、内核自判校验序与 errno；len 截余界、
    null buf 直通内核 EFAULT/EAGAIN 形、wild/
    past-end 任意 len 响亮、dgram MSG_TRUNC 返全长、
    len 0 stream 不消费/dgram 消费待收报文。
  - emit_c 入站 cap 守卫：cap_in chunk
    （lib/emit_c.ml:2877 sa_cx_guard_cap_in）read/
    recv stated len>注册余界响亮拒 rc1
    `<名>: length past buffer bound`，errno 形
    放行（read count<=0、recv null、fd 不会传输
    时保内核错误：fcntl/fstat 探 read fd、
    getsockopt 探 recv fd）；cap_in2 chunk
    （lib/emit_c.ml:2973，残项23）fgets/
    gethostname/readlink/getcwd/realpath 条件形
    （实际写量判定，短写合法）。守卫懒发射 G2：
    r18_guard_externs 名单（lib/emit_c.ml:2735，
    现 86 名，结构 pin test/test_sci.ml:136447
    断言 =86）、r22_guard_chunks 按 helper 分块
    依赖闭包（lib/emit_c.ml:2782 起）、
    r22_guard_direct 名->chunk 映射
    （lib/emit_c.ml:4279，read/recv->[cap_in]）、
    调用点 r18_guard match 逐名发守卫语句
    （lib/emit_c.ml:50566 read、50572 recv）。
    指针三分类：known（registry 余界）/derived
    （ptr_add past-end 出处）/wild（<1MiB）响亮，
    unknown-foreign 直通（cap 族登记洞）。
  - iov 解析先例：interp sa_io_writev_all
    （lib/interp.ml:36723）按 stride 16 读
    {ptr,len} 对（load_u64 off+8 取 len、
    mem_load Ptr 取 base）；emit_c 对应 helper
    sa_cx_io_writev_all（lib/emit_c.ml:29422）。
    结构数组守卫先例：sa_cx_guard_poll
    （lib/emit_c.ml:3495）nfds 对 fds 余界
    （rem/8）判定、null/wild/derived 响亮。
  - 自声明先例：recv/send/sendto 无 ISO C 声明，
    emit_c 按名自声明 `extern long recv(int,
    void *, size_t, int);`（lib/emit_c.ml:4847 起），
    与 net helper chunk 的 sys/socket.h 声明兼容；
    Windows winsock 形登记。

## 2. 入参形与结构布局（LP64，x86-64 目标）

SA 侧声明形（沿 r23 pin 源）：
`@extern readv(fd: i32, iov: ptr, iovcnt: i32) -> i64`、
`@extern recvmsg(fd: i32, msg: ptr, flags: i32) -> i64`。
fd/flags 截 i32（read/recv 先例），返 i64 ssize_t。

struct iovec（16 B）：+0 iov_base ptr、+8 iov_len
u64。struct msghdr（56 B）：+0 msg_name ptr、
+8 msg_namelen u32（+4 填充）、+16 msg_iov ptr、
+24 msg_iovlen u64、+32 msg_control ptr、
+40 msg_controllen u64、+48 msg_flags i32
（+4 填充）。布局为 Linux LP64 形，实施探针须
以 offsetof 实测复核（探针规格 P0），不凭记忆
落码；32 位目标不在面内（AGENTS x86-64 定向）。

## 3. 双端语义规格

### 3.1 总口径：新面双端同响亮（推荐，待裁 Q1）

read/recv 的 interp 截余界是既有语义未动、C 端
响亮拒，形成响亮形分叉（残项20 先例，mismatch
登记类）。readv/recvmsg 是全新面，无既有语义
要保：推荐双端同形响亮——任一段 stated len>
该段 base 注册余界（interp 块余界 / C registry
余界），双端 rc1 同文
`<名>: length past buffer bound`，不截断、不
短读冒充。先例 fread/fgets 双端同响亮
（残项20/23）。收益：不新增 mismatch 类、
静默错值 0 硬门最易证、守卫 walk 双端共用
同一判定表。备选乙：interp 逐段截余界（read
形）+ C 响亮，分叉登记——仅当 muse 要与 read
读数口径完全对齐时取，代价多一类 mismatch。

stated-cap 判定（非 cap_in2 条件形）：iov_len
是确切传输上界，同 read count；实际数据短于
stated 合法（短读），但 stated 本身越余界即
程序声明了不存在的容量，响亮拒——与 cap_in
同口径。cap_in2 条件形只因 fgets n/gethostname
len 等参数语义允许 stated>余界而实际短写，
iovec 无此语义，不套用。

### 3.2 iovec 逐段守卫（双端同一判定表）

按序 walk i=0..iovcnt-1（recvmsg 为 msg_iov/
msg_iovlen），每段：

1. iov_len=0：跳过，base 不验（null/at-end/
   wild 皆合法，内核同形；探针复核）。
2. iov_len>0 且 base null/wild/derived past-end：
   响亮 `<名>: expected buffer pointer`（null/
   wild）或 `<名>: buffer pointer out of bounds`
   （derived/at-end 余界 0），同 cap_in 文形。
   内核本形为 -1/EFAULT，响亮化为安全侧
   （read null 先例）；recv null 直通是既有
   语义，本项不继承（待裁 Q2）。
3. iov_len>base 余界：响亮
   `<名>: length past buffer bound`。
4. base unknown-foreign（C 端 registry 不识且
   非 wild/derived）：直通真 libc（cap 族登记
   洞，不扩大不缩小）；interp 端 decode 失败
   即响亮——此不对称是 cap 族既有形，登记。
5. 段间重叠/同段重复：合法，守卫逐段独立判，
   填充按序后写覆盖先写（内核序），不特判。
6. iov 数组本身：iovcnt>0 时 iov 须 known 且
   余界>=iovcnt*16，否则响亮（null/wild 同 2
   文形、余界不足 `length past buffer bound`；
   poll 守卫 rem/8 先例放大到 rem/16）。C 端
   unknown-foreign iov 直通（登记洞同 4）。
   msghdr 本体同理：余界>=56。

walk 成本：iovcnt 上限 1024（见 3.3），每段
一次 registry 查界，与 cap_in 单查同级乘段数；
合法路径只在声明并调用两名时付（懒发射）。

### 3.3 iovcnt 边界与总长溢出（errno 形放行）

- iovcnt=0：合法零长形，同 read count 0 /
  recv len 0：fd 仍校验（坏 fd -1/EBADF、
  readv 目录 fd -1/EISDIR 待探针、recvmsg 非
  socket -1/ENOTSOCK），iov/msg_iov 不验
  （null 合法）；recvmsg dgram 总长 0 消费待收
  报文（recv len 0 先例，探针复核），stream
  返 0 不消费。守卫 walk 零段、直通。
- iovcnt<0 或 >IOV_MAX（1024）：-1/EINVAL
  errno 形，双端不响亮、不 walk（防巨 iovcnt
  遍历）。与坏 fd 的先后（内核 fdget 先行推测
  EBADF 优先）探针复核后定序：C 端守卫见
  iovcnt 越界直接放行真 libc 自判；interp 端
  须合成同序（先 fd 探针形或先 EINVAL，以
  探针读数为准）。
- 总长 sum(iov_len) 溢出/超 SSIZE_MAX：各段
  单独合界时（重叠重复段可叠出巨总长）双端
  -1/EINVAL errno 形：C 守卫 walk 时累加并
  封顶判定，超界放行真 libc（内核 import_iovec
  自判 EINVAL）或守卫合成——推荐放行自判，
  与 iovcnt 越界同路；interp 合成 -1/EINVAL，
  序对坏 fd 以探针为准。单段 len 巨值必先触发
  3.2-3 响亮（余界有限），不入本形；unknown-
  foreign 段巨 len 在 C 端直通内核 EINVAL，
  登记。
- msg_iovlen 为 size_t：>1024 同 iovcnt 越界形
  （含巨值/负形以 u64 读，>1024 即 EINVAL 形）。

### 3.4 传输语义（合法形双端同值）

- 按段序填充，返总字节 n>=0；短读/EOF（文件
  尾、pipe 可用字节、stream 可用字节）返实际
  n，n 之后段与段内尾部字节不写（pin 以哨兵
  字节锁）；EOF 返 0；成功含 0 不动 errno。
- 阻塞语义须单次系统调用形：pipe/stream 可用
  字节少于总长时立即返短读，不逐段等待填满。
  这决定 interp 实施路线（见 5.1，逐段
  Unix.read 循环会在第二段阻塞、与内核分叉，
  不取）。
- 失败返 -1 置 errno（EBADF/EISDIR/EAGAIN/
  EINTR/ENOTSOCK/ENOTCONN/EINVAL 等内核形），
  失败不写任何段（EFAULT 类已响亮化，不在
  errno 面）；errno 预置形双端同（成功保 42
  探针口径）。
- readv fd 面同 read：普通文件/pipe/socket/
  终端皆可，目录 -1/EISDIR（总长>0），只写 fd
  -1/EBADF。守卫 fd 不会传输时保内核错误：
  C 端沿 cap_in read 路（fcntl F_GETFL + fstat
  目录判定）——但注意双端同响亮口径下 interp
  亦须同序：段越界 + 坏 fd 时双端同为 errno
  形还是同为响亮，须一并定（推荐同 cap_in
  既有分工的镜像：fd 不会传输则 errno 形
  双端同、会传输才响亮；interp 以零长探针形
  判 fd，read 负 count 探针先例。待裁 Q7）。
- recvmsg fd/flags 面同 recv：flags 直通内核
  （MSG_PEEK 不消费、MSG_WAITALL 填满或 EOF
  短返、MSG_DONTWAIT 空 -1/EAGAIN、MSG_OOB
  stream -1/EINVAL / dgram -1/EOPNOTSUPP、
  未知位忽略、fd 先于 flags 判定——recv 臂
  实测口径 lib/interp.ml:25473 注释，recvmsg
  探针逐形复核不默认全同）。dgram 截断丢弃
  余部；MSG_TRUNC 返全报文长（可 >总长），
  段内只写总长，msg_flags 置 MSG_TRUNC。

### 3.5 recvmsg 特有面

- msg_name/msg_namelen：msg_name 非 null 且
  namelen>0 时内核写入对端地址（写量
  min(namelen, 实际地址长)）并回写 namelen=
  实际地址长。守卫 stated 形：namelen>msg_name
  余界响亮 `recvmsg: length past buffer bound`
  （同 3.1 stated 口径；实际地址短于 stated
  不豁免，待裁 Q4）。msg_name null 或 namelen=0：
  不写地址、namelen 回写形探针复核（内核置
  实际长或不动，以读数为准双端同）。
  msg_name wild/derived 且 namelen>0：响亮
  同 3.2-2 文形。地址内容双端同源内核，
  pin 只锁 namelen 与 family 首字节级稳定形，
  不锁具体地址字节（socketpair 形地址为空/
  inet 形端口随机，pin 设计见探针规格）。
- msg_control/msg_controllen：辅助数据面。
  守卫 stated 形同 msg_name（controllen>余界
  响亮）。语义取舍（待裁 Q3）：推荐原始直通
  ——内核写入 cmsg 字节、回写 controllen=
  实际长、截断置 msg_flags MSG_CTRUNC，interp
  经 stub 主机缓冲原样拷回；SCM_RIGHTS 传入的
  fd 号是真主机 fd，与 interp fd 模型（裸主机
  fd 号，read 臂注释）自洽，SA 程序可直接用。
  备选：msg_control 非 null 一律响亮拒
  （`recvmsg: control not supported` 拟文），
  面小但与 C 真 libc 分叉成响亮形、且堵死
  合法 SCM 形。controllen=0/msg_control null：
  不收辅助数据，MSG_CTRUNC 回写形探针复核。
- msg_flags 回写：成功时内核写 msg_flags
  （MSG_TRUNC/MSG_CTRUNC/MSG_EOR 等）；双端
  须同值回写 +48 i32。失败时回写与否探针
  复核（推测不动，哨兵锁形）。
- msg 本体 null/wild/余界<56：响亮
  `recvmsg: expected buffer pointer` /
  `length past buffer bound`（内核 -1/EFAULT
  响亮化，同 Q2）。
- 与 recvfrom/inventory169 边界：本项只建
  recvmsg 名面（dispatch 臂、守卫名、pin 名
  皆 recvmsg），recvfrom 名继续 unknown/stub
  响亮、169 held 不动。须明示：recvmsg+
  msg_name 功能上覆盖 recvfrom 能力，这是
  名字面边界而非能力边界，muse 知情裁定
  （待裁 Q6）；实施不得顺手给 recvfrom 开臂/
  开守卫/翻 pin。
- writev/sendmsg 不在派单面：继续双端响亮，
  登记不对称（出站 iovec 无 cap 写穿风险，
  只有 over-read 面，另案）。待裁 Q9 确认。

## 4. 静默错值 0 硬门如何保证

- 写面全枚举：段数据（3.2 逐段）、msg_name
  （3.5 stated）、msg_control（3.5 stated）、
  msghdr 回写三字段（namelen/controllen/flags，
  本体余界>=56 已守）、iov 数组只读不写。
  无第六写面；每写面 stated 上界<=注册余界
  或响亮。
- 判定在传输前全 walk 完成：任一段不合界
  整调用响亮、零字节写入、fd 数据不消费
  （守卫/校验先于系统调用），无部分写后
  才拒的半成品形。
- unknown-foreign 直通是唯一未守面，cap 族
  既有登记洞原样继承、不因本项扩大（段 base
  与单 buf 同类）；interp 端无此洞（decode
  失败响亮），分叉为响亮形非静默。
- errno 形与响亮形不重叠：errno 形（iovcnt
  越界、总长超 SSIZE_MAX、fd/flags 内核形、
  EOF/短读）双端同值；响亮形双端同文 rc1；
  任一形不落「一端返值一端写穿」。
- pin 双端锁每类形（第 6 节），语料复扫
  mismatch 基线 9 不新增（实施段实测，
  语料含两名与否实施时先 grep 登记）。

## 5. 双端实现落点（实施段照此施工，本段不做）

### 5.1 interp（lib/interp.ml + lib/pty_stubs.c）

- dispatch 新增两臂：readv 邻 read 臂
  （lib/interp.ml:22326 后）、recvmsg 邻 recv
  臂（lib/interp.ml:25473 后），unknown 尾
  （42923）不动。
- 共用 iov 解析 helper（新）：读 iov 数组
  （mem_load Ptr + load_u64，sa_io_writev_all
  先例 lib/interp.ml:36723）、逐段 decode_ptr/
  block_bytes 余界判定（read 臂形）、总长
  累加封顶；msghdr 解析 helper（新）：按 2 节
  偏移 load 字段、回写 mem_store U32/U64/I32。
- 传输经新 stub（推荐，待裁 Q5）：pty_stubs.c
  新增 sa_readv/sa_recvmsg，仿 sa_recv
  （lib/pty_stubs.c:962）：errno 预置传入、
  主机 iovec 指向 malloc 段缓冲（或单缓冲
  切分）、真 readv/recvmsg 单次调用、返
  (n, errno_after, 拼接数据, msg 回写字段)；
  interp 按 n 散射回各段 block（clear_
  overlay_range 逐段，read/recv 先例）、回写
  msg 三字段与 name/control 字节。理由：
  OCaml Unix 无 readv/recvmsg；单次调用保
  阻塞/短读/flags/校验序全内核形；errno 序
  不自合成（iovcnt/EINVAL 等 errno 形由真
  调用产出，interp 只在 stub 前做响亮形
  校验、且校验序按 Q7 定）。备选纯 OCaml：
  readv 单缓冲 Unix.read 后散射（总长巨时
  缓冲上限问题、目录/EISDIR 等序自合成）、
  recvmsg 无纯路（flags/name/control 必须
  stub）——不推荐，Q5 一并裁。
- stub 主机缓冲上限：总长已受各段余界与
  SSIZE_MAX 双限，实际分配总长字节；巨总长
  合法形（重叠段叠加）malloc 失败返
  -1/ENOMEM（sa_recv 先例形），登记。

### 5.2 emit_c（lib/emit_c.ml）

- 两名入 libc_externs net 段（lib/emit_c.ml:
  2691-2699 邻 recv/sendto/recvfrom）：真 libc
  解析、不发 weak stub；自声明
  `extern long readv(int, void *, int);` /
  `extern long recvmsg(int, void *, int);`
  仿 recv 自声明（4847 起），Windows 无 readv/
  recvmsg 在 winsock 形登记（Q8）。
- 守卫新 chunk `cap_in3`（r22_guard_chunks
  追加，依赖 [base]、needs_registry=true，
  位置在 cap_in2 后保拓扑序）：helper
  sa_cx_guard_readv(fd,iov,iovcnt) /
  sa_cx_guard_recvmsg(fd,msg,flags)，共用
  static walk 函数（读段 base/len 用 memcpy
  避对齐假设）；判定表同 3.2/3.3/3.5，fd
  不会传输探针复用 cap_in 两路（fcntl+fstat /
  getsockopt，base chunk 已声明 fcntl/
  getsockopt）。iovcnt 越界/总长超界放行
  真 libc 自判 EINVAL（3.3）。
- 名单三处同步：r18_guard_externs 86->88
  （+readv/recvmsg）、r22_guard_direct
  +("readv",["cap_in3"])/("recvmsg",["cap_in3"])、
  调用点 r18_guard match +两臂发守卫语句
  （仿 read/recv 臂 50566/50572，参数序
  fd/iov/iovcnt 与 fd/msg/flags）。
- fortify 面：glibc 是否有 __readv_chk 类
  fortify（realpath/fgets abort 先例）实施
  探针先查（探针规格 P0）；若有且合形 abort，
  守卫改包装调用形（cap_in2 fgets/realpath
  noinline 先例），设计预留此分支。
- 懒发射：chunk 只在两名实际调用时选入，
  registry 随 chunk 依赖拉入（G2 既有机制），
  无调用程序产物零增。

## 6. pin 影响清单

须翻（4 名，源形失效非只改期望）：
r23 readv loud c/interp、r23 recvmsg loud
c/interp（test/test_sci.ml:136385-136410）。
旧源 readv(0,buf8,1) 把 buf 当 iovec 读
{base=未初始化,len=...}，新语义下形无定义
意义，必须换源：以 r24 fit/over 形替代，
名集 diff 记 -4 +新增（实施 RESULT 明示，
不冒充纯新增）。

新增拟表（双端成对，实施时先单独核对输出
再进全量，残项23 方法；名数实施定稿）：
- r24 readv fit c/interp（tmpfile/pipe 三段
  含零长段、短读哨兵、errno 保 42）
- r24 readv over c/interp（末端指针段余界 0
  len>0 双端 rc1；或第二段越界，整调用零写）
- r24 readv zero c/interp（iovcnt 0 null iov
  返 0、坏 fd e9）
- r24 readv einval c/interp（iovcnt -1/1025
  -1 e22、数据不消费）
- r24 recvmsg fit c/interp（socketpair stream
  两段、PEEK 不消费后实收）
- r24 recvmsg over c/interp（段越界双端 rc1、
  数据不消费以随后 recv 验证）
- r24 recvmsg name c/interp（dgram socketpair
  msg_name 回写 namelen 形、namelen stated
  越界 rc1 二合一或拆二）
- r24 recvmsg trunc c/interp（dgram MSG_TRUNC
  返全长、msg_flags 置位、段哨兵）
- r24 recvmsg control c/interp（Q3 裁后定：
  直通形 controllen 回写/CTRUNC，或响亮形）
- 结构 pin：r18_guard_externs 计数断言
  86->88（test/test_sci.ml:136447）；懒发射
  结构例是否加 readv-only 形实施定。

## 7. 待 muse 裁（Q1..，每问附推荐）

- Q1 双端同响亮（3.1）还是 interp 截余界+
  C 响亮分叉（read 形）？推荐双端同响亮：
  新面无既有语义、不新增 mismatch 类。
- Q2 null/wild 段、null iov/msg 本体响亮化
  （内核 EFAULT 不保留）？推荐响亮，同 read
  null 先例、walk 双端一表；recv null 直通
  是既有语义不继承。
- Q3 msg_control 原始直通（含 SCM_RIGHTS 真
  fd）还是非 null 响亮拒？推荐直通+stated
  守卫：fd 模型自洽、不堵合法形；响亮拒
  与真 libc 分叉且面不完整。
- Q4 msg_name/control stated 越界即响亮
  （实际写短不豁免）？推荐 stated 形同
  iov_len；条件形（cap_in2 式探针）在此无
  探针路（地址长调用前不可知）且口径不一。
- Q5 interp 经 pty_stubs 新 stub 单次真调用
  （5.1）？推荐是：阻塞/flags/校验序全内核
  形，纯 OCaml 路 recvmsg 不通、readv 阻塞
  分叉。
- Q6 recvmsg 能力覆盖 recvfrom、名面不越
  169（3.5）的边界确认？推荐确认：只建
  recvmsg 名，recvfrom 继续 held 响亮，
  实施不顺手开臂。
- Q7 校验序：段越界+fd 不会传输时双端同
  errno 形（cap_in 镜像，3.4）还是双端同
  响亮（校验先行）？推荐 errno 形双端同：
  与 cap_in 既有 pin 口径一致（坏 fd 越界
  e9 双端同值，残项20 fit pin）。
- Q8 Windows 形：readv 无、recvmsg winsock
  WSARecvMsg 异形——登记 no-op/响亮？推荐
  登记：守卫 Windows 分支同 cap_in2 三探针
  no-op 先例，自声明 _WIN32 外，实施探针
  不验 Windows。
- Q9 writev/sendmsg 继续双端响亮登记不对称
  （3.5）？推荐是，出站面另案不在本派单。
- Q10 iovcnt/总长 EINVAL 形 C 端放行真 libc
  自判、interp stub 真调用自产（3.3），不
  合成？推荐是，序与 errno 全内核形；
  前提 Q5 stub 路成立。

## 8. 实施序（残项24 树恢复后按原序，本段不执行）

探针先行（PROBE-SPEC 逐形，fail-before 引
残项23 双端响亮读数）-> interp 两臂+stub ->
emit_c 名单/自声明/cap_in3/调用点 -> pin 翻
4+新增 -> suite 全量名集 diff -> 语料 478
复扫 mismatch 对照 9 -> checkpoint+RESULT
推回读。分开提交粒度实施段定。

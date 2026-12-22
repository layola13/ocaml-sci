# PROBE-SPEC ruili-c writev/sendmsg 探针规格（2026-12-23）

muse relay 83112 独立设计段配套文件：只写规格
不执行。实施段（muse 另派、WQ1 裁路线乙后）
按本规格逐形探针先行，读数落 PROBE 文件再
实施；若裁路线甲续响亮，只跑 fail-before 形
确认响亮并补 loud pin（DESIGN 6 节末）。
语义口径见 DESIGN-ruili-c-writev-sendmsg-
20261223.md（下称 DESIGN，节号引其文）。
基线 a19e6c0bf589c099642f79898808b1b5418812e4
（readv/recvmsg 设计段头）。

## 方法（实施段执行口径，仿残项23/24 探针）

- 每形一个 SA 程序，双端：interp（sa run）对
  emit_c（build-c + cc -std=c99 -O1 -lm，与
  suite run_case 同口径）。输出 r（返值）/e
  （errno，预置 42）/对端或文件回读字节/msg
  哨兵字段，逐字比对。
- 源段 src=alloc 8 已知字节填充，越界形用末端
  指针（ptr_add buf,128 余界 0，环境无关，残项
  23 over pin 法）与第二段越界形（验整调用零
  送出：文件为空/pipe 无数据/对端 DONTWAIT 收
  空）。出站零送出验证是每 over 形必备判据，
  只 rc1 不算过（与 fail-before 不可区分）。
- 数据汇全本地确定形，不用外网：tmpfile 回读、
  pipe（预填/排空控制部分写）、socketpair
  （stream 与 dgram 各一）对端回读。阻塞形一律
  非阻塞（O_NONBLOCK/MSG_DONTWAIT）或预置
  容量，避免探针挂起；单形超时 5s，超时即
  登记不重试凑数。
- fail-before 现形（全部形共通）：双端 rc1
  响亮——interp `unknown extern 'writev'/
  'sendmsg' (not implemented...)`（DESIGN 1.1，
  lib/interp.ml:42923）、C weak stub `sa:
  unimplemented extern ...`（lib/emit_c.ml:
  7946）。无既有实测读数（残项23 只测 readv/
  recvmsg），实施段探针先行须先落一遍
  fail-before 读数确认基线（预期全 rc1 响亮），
  实施后同表复跑 pass-after；任一形双端分叉
  且非 DESIGN 登记形（unknown-foreign 直通、
  SIGPIPE 默认处置、WQ 裁定前备选形）即停该
  形登记，不改判据凑绿。
- SIGPIPE 形隔离：默认处置形只在子进程跑并记
  退出码（C 预期 141、interp 预期 -1/e32 登记
  分叉，DESIGN 3.6），不进双端同值表；同值形
  一律先忽略处置或 MSG_NOSIGNAL。

## P0 前置核（非 SA 形，实施前先做）

| 形 | 内容 | 判据 |
|---|---|---|
| P0-1 | offsetof/sizeof 实测 struct iovec/msghdr（宿主 cc 一次性程序） | 与 DESIGN 2 节布局表逐项同；不同则先改 DESIGN 再实施 |
| P0-2 | glibc fortify 查 __writev_chk/__sendmsg_chk 符号与合形调用（小对象已知时） | 无 chk 或合形不 abort：守卫前置形；合形 abort：改包装调用形（DESIGN 5.2 预留分支） |
| P0-3 | IOV_MAX/SSIZE_MAX/PIPE_BUF/MSG_* 值宿主头文件核 | 1024 / 2^63-1 与 DESIGN 3.3 同；MSG_NOSIGNAL/MORE/OOB 位值记入探针读数供 pin 用 |

## A. writev 合法/部分写形

| 形 | 构造 | 双端预期（pass-after） |
|---|---|---|
| A1 多段恰写 | tmpfile，三段 "abc"/"def"/"ghij" len 3/3/4，lseek 回读 | r=10 e=42，回读 abcdefghij |
| A2 零长段混排 | 段 len 0(null base)/4/0(at-end base)/4 | r=8，回读两实段拼接，零长段不验 |
| A3 iovcnt 0 | iov=0 iovcnt=0，tmpfile fd | r=0 e=42，文件空 |
| A4 全零长段 | 三段 len 0，tmpfile fd | r=0 e=42 |
| A5 pipe 原子小写 | pipe，段 3/3 总长 6<=PIPE_BUF，读端回读 | r=6，回读 6 字节一序 |
| A6 非阻塞部分写 | pipe 预填至满（非阻塞写端），排空一小块后 writev 总长>空位 | r=空位字节数（0<r<总长）e=42，短写上浮不补写；再写 r=-1 e=11 |
| A7 重叠段 | 同 src 两段 len 4/4（base 同） | r=8，回读同 4 字节两遍 |
| A8 恰界段 | src alloc 8 段 len 8 | r=8 e=42（stated=余界合法） |
| A9 socket fd | socketpair stream，段 3/3，对端回读 | r=6 字节同 A1 形 |
| A10 fd1 捕获 | writev(1, 段 "ab"/"cd", 2) | 双端 stdout "abcd" r=4（interp 捕获路 DESIGN 5.1） |

## B. writev 守卫/errno 形

| 形 | 构造 | 双端预期 |
|---|---|---|
| B1 末端段越界 | 段 base=末端指针 len 100，tmpfile | 双端 rc1 `writev: length past buffer bound`（WQ2 裁后文定），文件空 |
| B2 第二段越界 | 段1 合界 len 4、段2 len>余界，pipe | rc1 同 B1，pipe 无数据（整调用零送出） |
| B3 null 段 | 段 base=0 len 8 | rc1 `writev: expected buffer pointer`（WQ3） |
| B4 wild 段 | 段 base=4096 len 8 | rc1 同 B3 文 |
| B5 iov 数组余界不足 | iov alloc 16（一段容量）iovcnt=2 | rc1 `writev: length past buffer bound` |
| B6 null iov | iov=0 iovcnt=1 | rc1 `writev: expected buffer pointer`（WQ3） |
| B7 iovcnt 0 坏 fd | fd=-1 iovcnt=0 | r=-1 e=9 |
| B8 iovcnt 负 | iovcnt=-1，合法 iov，pipe | r=-1 e=22，pipe 无数据 |
| B9 iovcnt 1025 | iov 足容（alloc 1025*16 零长段）iovcnt=1025 | r=-1 e=22 |
| B10 iovcnt 1024 | 同 B9 iovcnt=1024 全零长段，tmpfile | r=0 e=42（上限合法） |
| B11 总长超 SSIZE_MAX | 多段重复同一合界段叠加至超界（构造受限则登记） | r=-1 e=22 双端同，零送出；构造受限以单元级判定表代验，不冒充实测 |
| B12 坏 fd 合界段 | fd=-1 段合界 | r=-1 e=9 |
| B13 坏 fd 越界段 | fd=-1 段越界（B1 形） | WQ4 裁定形：推荐 r=-1 e=9 双端同（errno 形优先）；备选双端 rc1 |
| B14 只读 fd | open 只读 fd，段合界 | r=-1 e=9 |
| B15 只读 fd 越界段 | 只读 fd 段越界 | WQ4 形同 B13（推荐 r=-1 e=9） |
| B16 目录 fd | open 目录 fd（只读），段合界/iovcnt 0 各一 | r=-1 e=9（write 先例复核值） |
| B17 单段巨 len | 段 len=2^63（负形 u64）src alloc 8 | rc1 length past（段界先于总长，DESIGN 3.3） |
| B18 破裂 pipe 忽略处置 | 先 signal(SIGPIPE,SIG_IGN)，pipe 读端关，段合界 | 双端 r=-1 e=32 不死 |
| B19 破裂 pipe 默认处置 | 子进程隔离，读端关，段合界 | 登记分叉读数：C 退出 141、interp r=-1 e=32（DESIGN 3.6，不进同值表） |
| B20 越界+破裂 pipe | 读端关，段越界 | 双端 rc1 守卫文，不死于 SIGPIPE（DESIGN 3.6） |

## C. sendmsg 合法/flags/部分写形

| 形 | 构造 | 双端预期 |
|---|---|---|
| C1 stream 两段 | socketpair stream，段 "abc"/"def"，msg_name/control null，flags 0，对端回读 | r=6 回读 abcdef，e=42，msg 三字段哨兵不动（只读复核 DESIGN 2 节） |
| C2 dgram 两段一报文 | dgram socketpair，段 3/3，对端单次 recv | r=6，对端一次收 6 字节（报文原子） |
| C3 dgram 空报文 | 总长 0（iovlen=0），对端 recv | r=0，对端收 0 字节报文（sendto len0 先例复核） |
| C4 stream 总长 0 | iovlen=0 stream | r=0 e=42，对端无数据 |
| C5 MSG_DONTWAIT 满 | stream 预填满，DONTWAIT 段 8 | r=-1 e=11 |
| C6 stream 部分写 | 预填至近满后 DONTWAIT sendmsg 总长>空位 | r=空位（0<r<总长）短写上浮，对端回读序同 |
| C7 dgram 超限 | dgram 总长超报文上限（unix dgram 大段） | r=-1 e=90（EMSGSIZE），对端无报文（整报文不送） |
| C8 MSG_NOSIGNAL 破裂 | 对端关闭，flags=MSG_NOSIGNAL，段 8 | 双端 r=-1 e=32 不死 |
| C9 无 NOSIGNAL 破裂 | 子进程隔离，同 C8 flags=0 | 登记分叉：C 141、interp -1/e32（同 B19 口径） |
| C10 MSG_MORE | stream MSG_MORE 段 3 后普通段 3，对端回读 | 两次 r=3，回读 6 字节序同（攒包不丢不重） |
| C11 MSG_OOB stream | 段 "abc" flags=MSG_OOB，对端 MSG_OOB recv+普通 recv | r=3，紧急字节 'c'、普通队列 "ab"（send 先例复核） |
| C12 MSG_OOB dgram | dgram flags=MSG_OOB | r=-1 e=95（EOPNOTSUPP，send 先例复核） |
| C13 未知 flag 位 | flags=未知高位，stream 段 6 | r=6 正常送，位忽略（send 先例复核） |
| C14 未连接 dgram 无目的地 | 未连接 dgram，msg_name null | r=-1 e=89（EDESTADDRREQ） |
| C15 未连接 stream | 未连接 inet stream（或监听 socket），段 8 | r=-1 e=32（EPIPE，send 先例复核；NOSIGNAL 形防信号干扰） |

## D. sendmsg 守卫/name/control 形

| 形 | 构造 | 双端预期 |
|---|---|---|
| D1 段越界 | 末端指针段 len 100，stream | 双端 rc1 `sendmsg: length past buffer bound`，对端无数据 |
| D2 null 段 | 段 base=0 len 8 | rc1 `sendmsg: expected buffer pointer`（WQ3） |
| D3 msg null | msg=0 | rc1 `sendmsg: expected buffer pointer`（WQ3） |
| D4 msg 余界不足 | msg alloc 32（<56） | rc1 `sendmsg: length past buffer bound` |
| D5 msg_iovlen 1025 | msg_iov 足容零长段 iovlen=1025 | r=-1 e=22 |
| D6 msg_iovlen 巨值 | iovlen=2^64-1 | r=-1 e=22（不 walk） |
| D7 非 socket fd | tmpfile fd，合界段 | r=-1 e=88（ENOTSOCK） |
| D8 坏 fd 越界段 | fd=-1 段越界 | WQ4 形同 B13（推荐 r=-1 e=9） |
| D9 name 合界送达 | dgram socketpair 带 msg_name=对端地址（getsockname 形构造）namelen 合界 | r=报文长，对端收到；或已连接带目的地形记录内核值双端同 |
| D10 name stated 越界 | msg_name 末端指针 namelen=128 | rc1 `sendmsg: length past buffer bound`（WQ5），对端无数据 |
| D11 name null namelen>0 | msg_name=0 namelen=128，已连接 stream | 探针记录内核形（推测正常送，sendto 先例），双端同后定 pin |
| D12 name wild | msg_name=4096 namelen=128 | rc1 expected buffer pointer 形（WQ3/WQ5） |
| D13 name 已连接 stream 带目的地 | 已连接 stream，msg_name 非 null namelen>=1 | r=-1 e=106（EISCONN，sendto 先例复核） |
| D14 control 合界无辅助 | msg_control alloc 64 controllen=0，普通报文 | r=正常，对端收到（controllen=0 不读 control） |
| D15 control stated 越界 | msg_control 末端指针 controllen=64 | rc1 length past（WQ5），对端无数据 |
| D16 control SCM_RIGHTS | WQ5 直通裁后：cmsg 带一 fd（tmpfile 预置字节）经 dgram socketpair 发送，对端 recvmsg 取 fd 回读 | r=正常，对端 fd 可用回读预置字节；构造不可行则登记降级为 D14/D15/D17，不冒充 |
| D17 control 畸形 cmsg | controllen 合界但 cmsg_len 越 controllen/截断头 | r=-1 e=22 双端同（内核自判），对端无数据 |
| D18 control 总长 0 带 SCM | 总长 0 + SCM_RIGHTS cmsg | 探针记录内核形（送达/拒），双端同后定 pin（DESIGN 3.3） |
| D19 失败哨兵 | 坏 fd，msg 三字段哨兵预置 | r=-1 e=9，三字段不动记录双端同 |

## 覆盖对照（派单要求逐项）

合法多段写 A1/C1、逐段越界 B1/B2/D1、总长
溢出 B11、iovcnt 极值 B7-B10/D5/D6、零长段
A2-A4/C3/C4、部分写/短写 A6/C6、原子性
A5/C2/C7、sendmsg flags C5/C8/C10-C13、
name D9-D13、control D14-D18、EPIPE/SIGPIPE
B18-B20/C8/C9、errno 双端同（全形 e 预置 42）、
单次真调用（A5/A6/C2/C6 判据含原子/短写形，
逐段循环实现必挂 A6/C7 形）。fail-before 全形
引 DESIGN 1.1 双端 rc1 响亮现形（实施段先落
实测），pass-after 判据逐形如表；WQ2/WQ3/
WQ4/WQ5 未裁形（B1/B3/B6/B13/B15、C1 文形、
D1-D4/D8/D10/D12/D15）探针读数按推荐形记，
muse 改裁则只改对应行判据与 pin，不重探
其余形。形数：P0 3 + A 10 + B 20 + C 15 +
D 19 = 67 形（B19/C9 为登记分叉形，不进
双端同值表）。

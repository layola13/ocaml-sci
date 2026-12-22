# PROBE-SPEC ruili-c 残项24 readv/recvmsg 探针规格（2026-12-23）

muse relay 83065 独立设计段配套文件：只写规格
不执行。实施段（残项24 树恢复后）按本规格逐形
探针先行，读数落 PROBE 文件再实施。语义口径
见 DESIGN-ruili-c-residual24-readv-recvmsg-
20261223.md（下称 DESIGN，节号引其文）。
基线 fb4eceef2c6641ad4dd27964df74296ab0fb41bf
（残项23头）。

## 方法（实施段执行口径，仿残项23 探针）

- 每形一个 SA 程序，双端：interp（sa run）对
  emit_c（build-c + cc -std=c99 -O1 -lm，与
  suite run_case 同口径）。输出 r（返值）/e
  （errno，预置 42）/各段首尾哨兵字节/msg
  回写字段，逐字比对。
- 目标段 dst=alloc 8 哨兵填充（如 0xEE），
  越界形用末端指针（ptr_add buf,128 余界 0，
  环境无关，残项23 over pin 法）与第二段
  越界形（验整调用零写、数据不消费）。
- 数据源全本地确定形，不用外网：tmpfile 预写
  已知字节、pipe/socketpair（stream 与 dgram
  各一）预送已知字节。阻塞形一律预置数据或
  MSG_DONTWAIT/非阻塞，避免探针挂起；单形
  超时 5s（语料口径），超时即登记不重试凑数。
- fail-before 现形（全部形共通）：双端 rc1
  响亮——interp `unknown extern 'readv'/
  'recvmsg' (not implemented...)`、C weak stub
  `sa: unimplemented extern ...`，残项23 探针
  实测（PROBE-ruili-c-residual23-cap-20261223.md
  readv/recvmsg 节，源形 readv(0,buf,1)/
  recvmsg(0,buf,0)）。故每形 pass-after 判据
  必须含 rc0 返值/字节/errno 具体值，只 rc1
  的形须验响亮文与零写/不消费，不以 rc1 本身
  为通过（与 fail-before 不可区分）。
- 探针先于实施跑一遍落 fail-before 读数
  （预期全 rc1 响亮，与上引一致即确认基线），
  实施后同表复跑 pass-after；任一形双端分叉
  且非 DESIGN 登记形（unknown-foreign 直通、
  Q 裁定前的备选形）即停该形登记，不改判据
  凑绿。

## P0 前置核（非 SA 形，实施前先做）

| 形 | 内容 | 判据 |
|---|---|---|
| P0-1 | offsetof/sizeof 实测 struct iovec/msghdr（宿主 cc 一次性程序） | 与 DESIGN 2 节布局表逐项同；不同则先改 DESIGN 再实施 |
| P0-2 | glibc fortify 查 __readv_chk/__recvmsg_chk 符号与合形调用（小对象已知时） | 无 chk 或合形不 abort：守卫前置形；合形 abort：改包装调用形（DESIGN 5.2 预留分支） |
| P0-3 | IOV_MAX/SSIZE_MAX/MSG_* 值宿主头文件核 | 1024 / 2^63-1 与 DESIGN 3.3 同；MSG_TRUNC/CTRUNC 位值记入探针读数供 pin 用 |

## A. readv 合法形

| 形 | 构造 | 双端预期（pass-after） |
|---|---|---|
| A1 多段恰填 | tmpfile "abcdefghij"，三段 len 3/3/4 | r=10 e=42，三段字节 abc/def/ghij |
| A2 短读 | 同源 5 字节，三段 len 3/3/4 | r=5，段1 abc、段2 de+哨兵、段3 全哨兵，e=42 |
| A3 EOF | 空 tmpfile，段 len 8 | r=0 e=42 段哨兵不变 |
| A4 零长段混排 | 段 len 0(null base)/4/0(at-end base)/4，源 8 字节 | r=8，两实段各 4 字节，零长段不验不写 |
| A5 pipe 短读不阻塞 | pipe 预写 3 字节写端保持开，段 len 8/8 | r=3 立即返（超时即 fail，验单次调用形 DESIGN 3.4），段2 哨兵 |
| A6 重叠段 | 同 dst 两段 len 4/4（base 同），源 8 字节 | r=8，dst=后 4 字节（后写覆盖），e=42 |
| A7 恰界段 | dst alloc 8 段 len 8，源 >=8 | r=8 e=42（stated=余界合法） |
| A8 socket fd | socketpair stream 预送 6 字节，段 3/3 | r=6 字节同 A1 形（readv 于 socket 合法） |

## B. readv 守卫/errno 形

| 形 | 构造 | 双端预期 |
|---|---|---|
| B1 末端段越界 | 段 base=末端指针 len 100，源有数据 | 双端 rc1 `readv: length past buffer bound`（Q1 裁后文定），零写 |
| B2 第二段越界 | 段1 合界 len 4、段2 len>余界，pipe 预置数据 | rc1 同 B1，段1 哨兵不变（整调用零写），随后普通 read 仍读到预置数据（不消费） |
| B3 null 段 | 段 base=0 len 8 | rc1 `readv: expected buffer pointer`（Q2） |
| B4 wild 段 | 段 base=4096 len 8 | rc1 同 B3 文 |
| B5 iov 数组余界不足 | iov alloc 16（一段容量）iovcnt=2 | rc1 `readv: length past buffer bound` |
| B6 null iov | iov=0 iovcnt=1 | rc1 `readv: expected buffer pointer`（Q2） |
| B7 iovcnt 0 | iov=0 iovcnt=0，tmpfile fd | r=0 e=42 |
| B8 iovcnt 0 坏 fd | fd=-1（或已关 fd）iovcnt=0 | r=-1 e=9 |
| B9 iovcnt 负 | iovcnt=-1，合法 iov | r=-1 e=22，数据不消费（随后 read 验证） |
| B10 iovcnt 1025 | iov 数组足容（alloc 1025*16 零长段）iovcnt=1025 | r=-1 e=22 |
| B11 iovcnt 1024 | 同 B10 iovcnt=1024 全零长段，tmpfile | r=0 e=42（上限合法） |
| B12 总长超 SSIZE_MAX | 两段重叠大 alloc（如 alloc 1MiB 段 len 各 2^62 形须先过段界——构造不出合界巨段时以多段重复同一合界段叠加至超界，或登记构造受限） | r=-1 e=22 双端同；构造受限则登记并以单元级判定表代验，不冒充实测 |
| B13 坏 fd 合界段 | fd=-1 段合界 | r=-1 e=9 |
| B14 坏 fd 越界段 | fd=-1 段越界（B1 形） | Q7 裁定形：推荐 r=-1 e=9 双端同（errno 形优先）；备选双端 rc1 |
| B15 目录 fd | open 目录 fd，段合界 len 8 | r=-1 e=21（EISDIR，探针复核值） |
| B16 只写 fd | open 写端 fd，段合界 | r=-1 e=9 |
| B17 单段巨 len | 段 len=2^63（负形 u64）dst alloc 8 | rc1 length past（段界先于总长，DESIGN 3.3） |

## C. recvmsg 合法/flags 形

| 形 | 构造 | 双端预期 |
|---|---|---|
| C1 stream 两段 | socketpair stream 预送 "abcdef"，段 3/3，msg_name/control null，flags 0 | r=6 字节 abc/def，e=42，msg_flags=0，namelen/controllen 回写形记录（哨兵预置验动/不动） |
| C2 stream 短读 | 预送 4 字节段 3/3 | r=4，段2 首字节+哨兵 |
| C3 EOF | 对端关闭，段 8 | r=0 e=42 |
| C4 MSG_PEEK | 预送 6 字节，PEEK 段 6 后实收段 6 | 两次 r=6 字节同（不消费） |
| C5 MSG_DONTWAIT 空 | 无数据 DONTWAIT 段 8 | r=-1 e=11 |
| C6 MSG_WAITALL | 预送 4 字节后对端关闭，WAITALL 段 8 | r=4（EOF 短返）不挂起 |
| C7 dgram 恰收 | dgram socketpair 送 6 字节报文段 3/3 | r=6 |
| C8 dgram 截断 | 送 10 字节段总长 6，flags 0 | r=6，余部丢弃（下一收为空/DONTWAIT e11），msg_flags 形记录 |
| C9 dgram MSG_TRUNC | 同 C8 flags=MSG_TRUNC | r=10，段写 6，msg_flags 含 MSG_TRUNC 位 |
| C10 总长 0 dgram | 送 6 字节，iovlen=0 | r=0 且报文被消费（下一收 DONTWAIT e11），recv len0 先例复核 |
| C11 总长 0 stream | 预送 6 字节 iovlen=0 后实收 | r=0，实收仍 6（不消费） |
| C12 MSG_OOB stream | flags=MSG_OOB 段 8 | r=-1 e=22（recv 先例复核） |
| C13 未知 flag 位 | flags=未知高位，预送数据 | r=正常收，位忽略（recv 先例复核） |

## D. recvmsg 守卫/name/control 形

| 形 | 构造 | 双端预期 |
|---|---|---|
| D1 段越界 | 末端指针段 len 100，预送数据 | 双端 rc1 `recvmsg: length past buffer bound`，数据不消费（随后 recv 验证） |
| D2 null 段 | 段 base=0 len 8 | rc1 `recvmsg: expected buffer pointer`（Q2） |
| D3 msg null | msg=0 | rc1 `recvmsg: expected buffer pointer`（Q2） |
| D4 msg 余界不足 | msg alloc 32（<56） | rc1 `recvmsg: length past buffer bound` |
| D5 msg_iovlen 1025 | msg_iov 足容零长段 iovlen=1025 | r=-1 e=22 |
| D6 msg_iovlen 巨值 | iovlen=2^64-1 | r=-1 e=22（不 walk） |
| D7 非 socket fd | tmpfile fd，合界段 | r=-1 e=88（ENOTSOCK） |
| D8 坏 fd 越界段 | fd=-1 段越界 | Q7 形同 B14（推荐 r=-1 e=9） |
| D9 name 合界 | dgram socketpair，msg_name alloc 128 namelen=128 | r=报文长，namelen 回写实际长（socketpair 形记录值，pin 只锁回写动/不动与范围不锁具体字节） |
| D10 name stated 越界 | msg_name 末端指针 namelen=128 | rc1 `recvmsg: length past buffer bound`（Q4），数据不消费 |
| D11 name null namelen>0 | msg_name=0 namelen=128 | 探针记录内核形（推测正常收、namelen 回写实际长），双端同后定 pin |
| D12 name wild | msg_name=4096 namelen=128 | rc1 expected buffer pointer 形（Q2/Q4） |
| D13 control 合界无辅助 | msg_control alloc 64 controllen=64，普通报文 | r=正常，controllen 回写 0 形记录，msg_flags 无 CTRUNC |
| D14 control stated 越界 | msg_control 末端指针 controllen=64 | rc1 length past（Q4），数据不消费 |
| D15 control SCM_RIGHTS | Q3 直通裁后：对端 sendmsg 带 fd（实施探针构造法登记，SA 侧无 sendmsg 时以宿主辅助进程/预置 socketpair+宿主发送端构造，双端同构造） | r=正常，controllen 回写 cmsg 长，cmsg 内 fd 号可用（对该 fd read 得预置字节）；构造不可行则登记降级为 D13/D14+CTRUNC 形，不冒充 |
| D16 control 截断 | controllen 小于 cmsg 长（同 D15 构造） | msg_flags 含 MSG_CTRUNC，controllen 回写截断长 |
| D17 失败回写 | 坏 fd，msg 三字段哨兵预置 | r=-1 e=9，三字段动/不动记录双端同 |
| D18 flags 回写成功形 | C1/C9 哨兵预置 msg_flags | 成功回写覆盖哨兵，值双端同 |

## 覆盖对照（派单要求逐项）

合法多段读 A1/C1、逐段越界 B1/B2/D1、总长
溢出 B12、iovcnt 极值 B7-B11/D5/D6、零长段
A4/B11、短读/EOF A2/A3/A5/C2/C3、recvmsg
flags C4-C6/C9/C12/C13、name D9-D12、control
D13-D16。fail-before 全形引残项23 双端响亮
读数（方法节），pass-after 判据逐形如表；
Q1/Q2/Q4/Q7 未裁形（B1/B3/B6/B14/C2 文形、
D1-D4/D8/D10/D12/D14）探针读数按推荐形记，
muse 改裁则只改对应行判据与 pin，不重探
其余形。

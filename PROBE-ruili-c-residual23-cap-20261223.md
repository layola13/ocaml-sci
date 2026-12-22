# PROBE ruili-c 残项23 入站 cap 同族扩围（2026-12-23）

muse relay 82940 派单：fgets/gethostname/readlink/
getcwd/realpath/readv/recvmsg 七名入站 cap 同族
扩围（recvfrom 属 inventory169 held 不动），同形
响亮拒绝双端统一，逐形探针先行、静默错值 0 硬门。
基线 f22c91c04d90e4c50376249c27762384ac72c4f4
（残项22头，开工现读 HEAD/分支 ruili-c-residual23/
工作树干净核对一致）。本文件为 fail-before 探针
落盘，实施前提交；原始读数 .tmp/r23/probe.py +
probe.json（不提交，关键读数落此）。

## 方法

41 形 SA 程序，目标 dst=alloc 8（余界 8），errno
预置 42，输出 r/e/buf 前 8 字节。双端：interp
（sa run）对 emit_c（build-c + cc -std=c99 -O1
-lm，与 suite run_case 同口径）。环境实测值：
hostname `htch-runtime`（12 B）、cwd
`/home/hatch/workspace/ocaml-sci-residual23`
（43 B）、readlink /etc/localtime 目标 27 B、
realpath /etc/hostname 13 B。

## 逐名探针结果（fail-before）

### fgets(buf, n, f) — interp 已响亮，C fortify abort / 写穿

| 形 | interp | C |
|---|---|---|
| 长行 n=100 dst8 | rc1 `fgets: buffer too small` | abort -6 fortify |
| 短行 hi n=100 dst8 | rc0 buf=hi | rc0 同（n>余界但短行合法） |
| 长行 n=8 dst8 | rc0 7 字符 | rc0 同 |
| n=0 / n=-1 | rc0 r=0 | rc0 r=0 同 |
| n=1 | rc0 只写 NUL | rc0 同 |
| 空文件 n=100 | rc0 r=0 | rc0 同 |
| 恰 7 字符+换行 n=100 | rc1 buffer too small（需 9 B） | abort -6 |
| 恰 7 字符 EOF n=100 | rc0 | rc0 同 |
| null buf 长行 | rc1 `fgets: null buffer` | segfault -11 |
| null buf 空文件 | rc0 r=0 | rc0 r=0 同 |
| 末端指针（余界 0）n=100 长行 | rc1 buffer too small | rc0 写穿（fortify 不知余界） |

处置方向：条件形守卫（残项20 登记）：n>余界不能
预拒（短行合法）；须按实际行长判定，实际写
>余界时与 interp 同文响亮拒 `fgets: buffer too
small` rc1。null buf 长行同理 `fgets: null buffer`。

### gethostname(buf, len) — 静默写穿（标红）

| 形 | interp | C |
|---|---|---|
| len=100 dst8 | rc0 r=0（零增长写 13 B） | rc0 r=0 写穿分配 |
| len=13 dst8 | rc0 r=0 | rc0 写穿 |
| len=-1（巨 size_t）dst8 | rc0 r=0 | rc0 写穿 |
| len=8 dst8 | rc0 r=-1 e=36 写 8 B | rc0 同（恰界合法） |
| len=4 dst8 | rc0 r=-1 e=36 写 4 B | rc0 同 |
| len=0 / len=0 null | rc0 r=-1 e=36 不写 | rc0 同 |
| len=100 null | rc1 expects a pointer | rc1 同文（既有守卫） |

实际写量 = len<=namelen ? len : namelen+1。len>余界
且实际写>余界时 C 响亮拒（残项20 cap 先例：
interp 语义未动、双端 pin 锁形、无静默错值）；
len>余界但实际写<=余界（如 len=100、余界>=13）
合法放行——本探针余界 8 无此形，实施 pin 补。

### readlink(path, buf, cap) — 静默写穿（标红）

| 形 | interp | C |
|---|---|---|
| cap=100 dst8（目标 27 B） | rc0 r=27（零增长） | rc0 r=27 写穿 |
| cap=8 dst8 | rc0 r=8 | rc0 同恰界 |
| cap=0 / cap=-1 | rc0 r=-1 e=22 | rc0 同 |
| 缺失路径 cap=100 | rc0 r=-1 e=2 不写 | rc0 同 |
| 普通文件 cap=100 | rc0 r=-1 e=22 不写 | rc0 同 |
| null buf cap=100 | rc1 expects a pointer | rc0 r=-1 e=14（响亮形分叉，既有） |

实际写量 = min(目标长, cap)。cap>余界但目标短
合法；失败形不写、errno 形放行不抢。null buf
分叉为既有响亮形（双端都非静默），本项可顺手
对齐 interp 响亮形（守卫条件：路径可解析时）。

### getcwd(buf, size) — 静默写穿（标红），无既有守卫

| 形 | interp | C |
|---|---|---|
| size=100 dst8（cwd 43 B） | rc0 写 44 B 零增长 | rc0 写穿 |
| size=44 / 45 dst8 | rc0 | rc0 写穿 |
| size=-1 dst8 | rc0 | rc0 写穿 |
| size=8 dst8 | rc0 r=0 e=34 ERANGE 不写 | rc0 同 |
| size=0 dst8 | rc0 r=0 e=22 | rc0 同 |
| size=0/100 null | rc0 malloc 形 | rc0 同 |
| wild 4096 size=100 | rc1 expects a pointer or null | rc0 r=0 e=14（响亮形分叉，既有） |

实际写量：size<=cwdlen 时 ERANGE 不写（合法
errno 形，size>余界也不拒）；size>cwdlen 写
cwdlen+1，>余界响亮拒。null malloc 形放行。

### realpath(path, resolved) — fortify abort，连合形也 abort

| 形 | interp | C |
|---|---|---|
| /etc/hostname dst8（需 14 B） | rc0 e=22 零增长 | abort -6 fortify |
| /etc dst8（需 5 B，合形） | rc0 e=22 | abort -6（__realpath_chk 要求 PATH_MAX 缓冲） |
| 缺失长路径 dst8 | rc0 r=0 e=2 部分前缀写零增长 | abort -6 |
| null resolved | rc0 malloc 形 e=22 | rc0 同 |
| wild resolved | rc1 expects a pointer or null | rc1 同文（既有守卫） |
| null path dst8 | rc0 r=0 e=22 不写 | abort -6 fortify |

处置方向：调用点须避开 fortify chk（合形 abort
是现行缺陷面）；实际写量（成功全长 / 失败部分
前缀长）+1>余界响亮拒，合形与 null path errno
形放行且不再 abort。

### readv / recvmsg — 双端均无此名（响亮，无 cap 面）

interp rc1 `unknown extern 'readv'/'recvmsg' (not
implemented...)`；C rc1 weak stub `sa: unimplemented
extern ...`。双端同为响亮拒绝、无静默错值、无
入站写缓冲面可守。处置：登记无面 + 双端 pin 锁
响亮形（与残项20 登记「interp 无此名」一致，
本项实测确认 C 端亦无真实现）。

## 实施计划（沿残项20 守卫机制与响亮形）

- 响亮形：`<名>: length past buffer bound` rc1
  （fgets 沿 interp 文 `fgets: buffer too small`，
  双端同文）；interp 语义零改动（fgets 本就响亮
  双端统一，其余 interp 零增长/截断形 pin 锁，
  C 响亮拒——残项18/20 cap 先例，无静默错值）。
- 条件形：实际写量判定（探针调用/包装调用），
  合法 cap 内与 errno 形（ERANGE/ENAMETOOLONG
  恰界/失败不写/null malloc 形）放行不变。
- 每名 pin 双端；suite 名集 + 语料478 对照
  （基线 suite1403/1/0、mismatch9）。

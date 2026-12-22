# PROBE-SPEC ruili-c cap loud5 收口探针规格（2026-12-23）

配套 DESIGN-ruili-c-cap-loud5-closure-20261223.md
（muse relay 83372，基线
a1c6b777dc4a5b08093ecf852ab21590977dd8b4）。
**只写规格，不运行**：本段未构建、未跑 suite、
未运行任何探针。规格供 muse 裁 LQ1-LQ7 后
实施/复扫段执行；命令形为规格示意，路径以
执行段 worktree 为准，中间产物只落该树 .tmp/
不提交。

## 0. 通用约定

- 双端：interp（sa run 形）对 emit_c（build-c +
  cc -std=c99 -O1 -lm，语料复扫口径）；每形记
  rc/stdout/stderr/errno 预置后读数四项。
- errno 预置 42（__errno_location store 42）为
  既有 cap pin 口径；响亮形 errno 不作判据
  （守卫 exit 1 前不置 errno 形），只登记。
- 构建形：`dune build` 后
  `./_build/default/bin/main.exe build-c prog.sa
  -o prog.c`；单次命令 ≤10 分钟，分片跑。
- 判据分路线：A 路线预期即下表双端分叉形
  逐字成立（等价类内）；B 路线实施后预期
  interp 列翻为与 C 列同形（rc1 + 同文），
  其余形不变。任一形出现静默错值（越界字节
  入 stdout、写穿后继续 rc0、恰界误拒）即
  硬门失败、停段上报。
- pin 名建议前缀 `cap_loud5_`，双端后缀
  `_c` / `_interp`；既有 pin 不改名，新 pin
  只补 stderr 文锁与同源双端形。

## 1. 逐例探针（P-L1..L5，对应五 hash）

### P-L1 f043b8a771 send cap

输入形：socketpair，buf=alloc 8（buf[0]=65、
buf[7]=72），send(a,buf,100,0) 后
send(a,buf,-1,0)，errno 预置 42，recv 回读
首/尾字节，printf `n=%ld,%ld e=%d,%d b=%ld,%ld`
（同 test/test_sci.ml:43978 interp send cap 源）。

| 端 | rc | stdout | stderr |
|---|---|---|---|
| interp | 0 | `n=8,8 e=42,42 b=65,72\n` | 空 |
| emit_c | 1 | 空 | `error[Runtime]: send: length past buffer bound\n` |

pin 建议：cap_loud5_send_c（新，锁 rc+stderr）/
interp 侧沿用 interp send cap。边界伴随形：
len=8 恰界双端 n=8 rc0；len=9 超 1 形同上
分叉；坏 fd send(-1,buf,100,0) 双端 -1
errno 形同值（r18 cap fit c 已锁，复核即可）。

### P-L2 0a2362ff5e sendto cap

输入形：同 P-L1，sendto(a,buf,100,0,0,0) 后
sendto(a,buf,-1,0,0,0)（同 test:44379
interp sendto cap 源）。

| 端 | rc | stdout | stderr |
|---|---|---|---|
| interp | 0 | `n=8,8 e=42,42 b=65,72\n` | 空 |
| emit_c | 1 | 空 | `error[Runtime]: sendto: length past buffer bound\n` |

pin 建议：cap_loud5_sendto_c（新）/ interp
sendto cap 沿用；r18 cap sendto neg c
（test:135832）已锁负 len C rc1，补 stderr
文锁或并入新 pin 二选一（LQ3）。

### P-L3 a33df6abe4 write short

输入形：buf=stack_alloc 64，尾 4 字节
abcd，inner=buf+60，write(1,inner,10)，
errno 预置 42，printf `r=%ld e=%d`
（同 test:26126 interp write short 源）。

| 端 | rc | stdout | stderr |
|---|---|---|---|
| interp | 0 | `abcdr=4 e=42\n` | 空 |
| emit_c | 1 | 空 | `error[Runtime]: write: length past buffer bound\n` |

pin 建议：cap_loud5_write_c（新，同源锁文）；
r18 cap write over c（test:135851）为 pipe
fd 形 rc1 已锁。边界伴随形：count=4 恰界
双端 r=4；count=5 超 1 分叉同上；write
count=-1 双端 -1/EFAULT 同值（残项19 统一
形登记，复核）；null count>0 双端响亮形
对照登记、不入等价类。

### P-L4 20b9cc63b3 loud_cap_src

输入形：loud_cap_src 原源（test:135650-135691）：
send len 100 于 alloc 8 + write count 10 于
stack 尾 4 字节，printf
`sendgt=%ld sendn=%ld wr=%ld`。

| 端 | rc | stdout | stderr |
|---|---|---|---|
| interp | 0 | `sendgt=0 sendn=8 wr=4\n` | 空 |
| emit_c | 1 | 空 | `error[Runtime]: send: length past buffer bound\n` |

pin 现状：loud_cap_forks rc1 空 stdout /
interp loud cap forks rc0（test:135692-135694）
已锁，只补 C 侧 stderr 文断言
（cap_loud5_loud_cap_c 或扩既有 pin 形，
执行段定，不改预期值）。

### P-L5 9d8c7d5e5b recv 负 len

前置：先按 sweep 抽取口径（DESIGN 残项18
语料节：抽 test 内嵌程序 + examples 3 例、
源码 md5 前 10 位）复现 478 名单，定位
9d8c7d5e5b 语料副本确切源码并登记出处
（LQ5）；定位不到则以 r20 cap recv neg
同形源（test:136078-136096：src=alloc 128
send 100、dst=alloc 8、recv(b,dst,-1,0)）
为替代探针并明记替代关系，不冒认同源。

| 端 | rc | stdout | stderr |
|---|---|---|---|
| interp | 0 | `rc=8\n`（替代源形） | 空 |
| emit_c | 1 | 空 | `error[Runtime]: recv: length past buffer bound\n` |

pin 现状：r20 cap recv neg c/interp 双端已锁
rc/stdout，只补 stderr 文锁。边界伴随形：
recv len=8 恰界双端 rc=8；len=100 超界
分叉同上（r19 cap inbound interp /
r20 cap inbound c 已锁 read+recv 合并形）；
非 socket fd recv 超界双端 errno 形同值；
recv null 双端内核形同值。

## 2. 等价类边界探针（P-L6，防归一吞新形）

每形双端预期逐字同（不入等价类），任一分叉
即新 mismatch、不得归一：

| 形 | 预期（双端） |
|---|---|
| send/sendto/write/read/recv 恰界 len=rem | rc0，传输值=rem，errno 预置不变 |
| 坏 fd 超界（send/recv 非 socket、read 坏/只写/目录 fd、write 只读 fd） | -1 + 内核 errno，双端同值 |
| read count=0（buf 不验）/ count=-1 | 0 / -1 EFAULT，双端同 |
| send/recv null buf（len>0） | 内核 EFAULT 形双端同（send null 残项19 统一形） |
| write null count=0 / count>0 | 0 同 / 双端响亮对照登记 |
| fread size*count 超界 | 双端响亮 `fread: buffer too small` rc1（已统一，不入等价类） |
| cap_in2 合法形（fgets 短行 n>rem、getcwd ERANGE、readlink 失败、realpath null path、gethostname len0） | errno/合法形双端同（残项23 pin 现状复核） |
| 未知外来 buf 合法 len | 放行双端同值；超界形只登记观测、不入等价类（LQ6） |

## 3. sweep 归一探针（P-L7，A 路线）

- 输入：478 语料复扫全量（r18/r20/r22/r23
  口径：interp run 对 build-c + cc，exit/
  stdout 逐字，5s 超时）。
- 预期：mismatch 总 9 = abort 登记 1 +
  cap 等价类 5（P-L1..L5 hash 逐名）+
  DIR held 3；known-fork 分列后未解释 0；
  静默错值 0；timeout 名集与残项23 登记
  对照、flaky 单列不冒认。
- 阴性对照：名单外任一 hash 形变（rc/stdout
  与登记不符）必须显形为未解释 mismatch，
  归一逻辑只认五 hash + P-L 形双条件，
  不认「cap 字样」泛匹配。

## 4. B 路线附加探针（P-L8，仅 B 裁定后）

- P-L1..L5 interp 列翻转预期：rc1、stdout
  空、stderr 与 C 列逐字同；恰界与 errno
  形（P-L6）全不变。
- pin 审计清单逐名翻预期：interp send cap、
  interp sendto cap、interp write short、
  interp loud cap forks、r19 cap inbound
  interp、r20 cap recv neg interp，及
  interp read/recv/send/sendto/write 综合例
  内超界形逐名核（执行段 grep 登记全表）。
- 语料预期：五例转 match，mismatch 9->4，
  无新增 mismatch/timeout 名。

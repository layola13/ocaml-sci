# PROBE-SPEC ruili-c cap5 路线B探针规格（2026-12-23）

配套 DESIGN-ruili-c-cap5-route-b-20261223.md
（muse relay 84518，基线
124aaac2570458fb608436f7d21237cc8b425b2e）。
**只写规格，未实施、未翻规格、未运行探针。**
规格供 muse 裁 BQ1-BQ6 后 L-B1 实施段执行；
现行路线 A 登记等价口径不变。命令形为规格
示意，中间产物只落实施树 .tmp/ 不提交。

## 0. 通用约定

- 双端：interp（sa run 形）对 emit_c（build-c +
  cc -std=c99 -O1 -lm，语料口径）；每形记
  rc/stdout/stderr/errno 预置后读数四项，
  errno 预置 42（既有 cap pin 口径），响亮形
  errno 只登记不作判据。
- 翻转前基线：P-B1..P-B5 双端分叉形与登记表
  KF-CAP-01..05 逐字合（fail-before 证据）；
  翻转后预期双端 rc1、stdout 同（多为空）、
  stderr 逐字同（pass-after）。任一形静默
  错值（越界字节入 stdout、写穿后 rc0、
  恰界误拒、errno 形误响亮）即硬门失败、
  停段上报。
- pin 名建议前缀 `cap_b_`，双端后缀
  `_c`/`_interp`；既有 pin 不改名，翻预期
  逐名登记审计表（P-B10）。
- 单次命令 ≤10 分钟；suite 全量 TMPDIR 指
  树内 .tmp/ 避 tmpfs 满盘（mismatch9 教训）。

## 1. 逐例探针（P-B1..P-B5，对应 cap5）

输入形同 cap-loud5 PROBE-SPEC P-L1..P-L5
（同源 pin 形），预期列只写翻转后形；
翻转前形以登记表为准复核。

### P-B1 f043b8a771 send cap

socketpair，buf=alloc 8，send(a,buf,100,0)
后 send(a,buf,-1,0)，errno 预置 42。
翻转后双端：rc1、stdout 空、stderr
`error[Runtime]: send: length past buffer bound\n`；
对端 recv 无数据（零字节传输断言）。

### P-B2 0a2362ff5e sendto cap

同 P-B1 sendto 形。翻转后双端 rc1、stdout
空、stderr sendto cap 文逐字同；对端无数据。

### P-B3 a33df6abe4 write short

buf=stack_alloc 64 尾 4 字节 abcd，
write(1,inner,10)。翻转后双端 rc1、stdout
空（abcd 不先行）、stderr write cap 文逐字同。

### P-B4 20b9cc63b3 loud_cap_src

loud_cap_src 原源（test/test_sci.ml:135746
起）。翻转后双端 rc1、stdout 空、stderr
send cap 文逐字同（首个 send 响亮）。

### P-B5 9d8c7d5e5b recv 负 len

前置 BQ5：先按 sweep 抽取口径复现 478 名单
定位语料副本源码并登记出处；定位不到以
r20 cap recv neg 同形源（test:136170 起：
src=alloc128 send100、dst=alloc8、
recv(b,dst,-1,0)）替代并明记替代关系。
翻转后双端 rc1、stdout 空、stderr recv cap
文逐字同；socket 队列数据未消费断言
（响亮后再 recv 恰界仍得原数据，实施段
以双进程/双端对照形锁）。

## 2. 不翻形探针（P-B6，errno/合法形防误翻）

每形双端预期逐字同、翻转前后不变，任一
分叉即新 mismatch 不得归一：

| 形 | 预期（双端） |
|---|---|
| 五名恰界 len=rem / len<rem | rc0 传输值正确，errno 预置不变 |
| 五名 len/count=0（合法 fd） | 0 形双端同（read/write fd 校验形含坏 fd -1/EBADF） |
| read/write 负 count（合法 fd） | -1/EFAULT，rc0 续行，**不响亮** |
| read/write 负 count（坏 fd） | -1/EBADF 先行 |
| send/sendto/recv 超界+非 socket fd | -1/ENOTSOCK 或 EBADF 内核形，**不响亮** |
| read 超界+坏/只写/目录 fd | -1/EBADF 或 EISDIR 内核形，不响亮 |
| write 超界+只读 fd | -1/EBADF，不响亮 |
| write 超界+fd1/fd2 | 响亮 cap 文 rc1（capture 视为会传输） |
| send/sendto/recv null buf len>0 | 内核 EFAULT/EAGAIN 形双端同 |
| read/write null count>0 | 既有 `expected buffer pointer` 响亮文不变 |
| wild/past-end buf 任意 len | 既有 `buffer pointer out of bounds`/`expected buffer pointer` 文不变 |
| fread size*count 超界 | 双端 `fread: buffer too small` 不变 |
| cap_in2 合法形（fgets 短行等） | errno/合法形双端同不变 |

## 3. 判定序与附带形探针（P-B7..P-B9）

- P-B7 fd 探针形集：socketpair/inet socket、
  pipe 双向、普通文件 O_RDONLY/O_WRONLY/
  O_RDWR、目录 fd、/dev/null、已关闭 fd、
  accmode 3 形——五名超界逐 fd 形双端
  响亮/errno 判定同集断言（BQ3）。
- P-B8 附带形：dgram send 超界整包不发
  （对端无 datagram）；recv MSG_TRUNC/
  MSG_WAITALL 超界响亮不短返；send 超界
  前已发数据完整性；write 超界 pipe 无
  部分写出。双端逐字同。
- P-B9 sendto 判定序：addrlen 非法
  （负/超 128）+len 超界、addr null+len
  超界、未连接 inet+len 超界——cap 响亮
  与 addr errno 先后双端同序断言（BQ4
  裁定形为准）。

## 4. pin 审计与 stderr 锁（P-B10/P-B11）

- P-B10 审计表：grep interp 五名综合例
  （send/sendto/write/read/recv 全部
  expect_run 与 run_case 同源形）逐名登记
  超界/恰界/errno 形分类；翻预期名集与
  DESIGN 影响面七名对照，增减逐名说明。
  suite 红名只许审计表内名，表外红停段。
- P-B11 stderr 锁：interp 侧新 pin 锁
  `error[Runtime]: <名>: length past buffer
  bound\n` 逐字（五名各一或参数化一形
  五断言），emit_c 侧同文锁对照；文改字
  双端 pin 同红。

## 5. 语料与登记表探针（P-B12）

- 478 全扫（口径 DESIGN 现状节）：预期
  match 327、mismatch 1（abort 登记等价）、
  timeout 10 同集、静默错值 0；逐名差对
  mismatch9 终点只许 cap5 五名
  mismatch→match。
- known-fork 判定：mismatch 面未解释 0/
  登记等价 1（abort）/held 0/静默 0；
  KF-CAP-01..05 退役墓碑后旧分叉形喂入
  入未解释（harness 墓碑形同 DIR 先例）。
- 登记表终点 entries 30/candidates 0/
  tombstones 10，validate/check-view ok、
  harness S6/T6/U6 PASS、gate
  --expect 30,0,10 --untested 0 七项 true。
- suite 全量：名集增量=cap_b_ 新 pin，
  失败名集为空；读数与名集口径随 RESULT。

## 6. 回退探针（P-B13）

整段 revert 后 P-B1..P-B5 回登记分叉形、
语料 mismatch 6 登记等价、登记表回
35/0/5——回退演练只在副本/分支形验证，
不落主线提交。

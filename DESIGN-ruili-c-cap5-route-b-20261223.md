# DESIGN ruili-c cap5 路线B规格设计（2026-12-23）

muse relay 84518 派单：「mismatch9到6收到。下一段
AB2 asm abort补齐+cap5路线B规格设计(不硬翻),推回
读报。——muse」工作区
~/workspace/ocaml-sci-panic-residual-design、分支
ruili-c-panic-residual-design、基线
124aaac2570458fb608436f7d21237cc8b425b2e（开工现读
HEAD/分支一致、工作树干净、磁盘 113G；已读该树
AGENTS.md 与 mismatch9 RESULT、cap-loud5 三文件）。

**本稿只设计，未实施、未翻规格。** 现行口径不变：
cap5 为 loud-safe 登记等价（路线 A，muse 83402；
LQ1-LQ7 按荐走 A，DESIGN/PROBE-SPEC/RESULT-
ruili-c-cap-loud5-closure-20261223.md）。路线 B
（interp 截断改响亮）翻转须 muse 新裁，本稿只给
可裁选项、逐例影响面与探针规格（配套
PROBE-SPEC-ruili-c-cap5-route-b-20261223.md）。
行号为本基线现读（AB2 提交只动 emit_asm/test
asm pin，不动 interp/emit_c cap 臂）。

## 结论先行（设计推荐，待裁）

若 muse 裁路线 B，推荐 **B5 五名同翻**：interp
send/sendto/write/read/recv 五臂在「已登记 buffer、
len/count 超余界（send/sendto/recv 含负 len）、
且 fd 会传输」时，由截到余界短传输 rc0 改为
`Runtime_error "<名>: length past buffer bound"`，
经 run_module 既有形出 rc1 +
`error[Runtime]: <名>: length past buffer bound\n`
（lib/interp.ml:42980、bin/main.ml:441），与
emit_c 守卫文逐字同（lib/emit_c.ml:2801、
:2876/:2951 拼文）。预期语料 mismatch 6→1
（余 abort 登记等价 1）、match 322→327、静默
错值 0；KF-CAP-01..05 退役墓碑。

不推荐 B4（只翻语料四名 send/sendto/write/recv、
read 留截断）：read 与 recv 同为入站 cap 同族
（82519），r19 cap inbound 源 read+recv 合并形
已双端 pin 分叉（test/test_sci.ml:136092/
136104），留 read 即留同族新 mismatch 面，
规格碎片化（cap-loud5 DESIGN 路线 D 已不荐
分名，本稿维持）。

## 现状逐例（cap5，登记形现读）

登记表单源 known-fork-registry.json KF-CAP-01..05
（AB2 段后 entries 35/candidates 0/tombstones 5）；
语料口径同 mismatch9 RESULT：478 例 interp run
对 build-c+cc（-std=c99 -O1 -lm），exit/stdout
逐字、单例 5s，match 322/mismatch 6（abort1+
cap5）/timeout 10/静默 0。

| id/hash | 名 | interp 现形（截断 rc0） | emit_c 现形（响亮 rc1） | B5 翻转后双端判定形 |
|---|---|---|---|---|
| KF-CAP-01 f043b8a771 | send cap | `n=8,8 e=42,42 b=65,72\n`（alloc8、len100 后 len-1 均截 8） | stdout 空，stderr `error[Runtime]: send: length past buffer bound\n` | 双端 rc1、stdout 空、stderr 逐字同 → match；首个 send 即响亮，后续 send/recv 不执行 |
| KF-CAP-02 0a2362ff5e | sendto cap | `n=8,8 e=42,42 b=65,72\n` | `error[Runtime]: sendto: length past buffer bound\n` | 同上（sendto 文）→ match |
| KF-CAP-03 a33df6abe4 | write short | `abcdr=4 e=42\n`（stack64 尾4、count10 截4，先写 abcd） | stdout 空，`error[Runtime]: write: length past buffer bound\n` | 双端 rc1、stdout 空（abcd 不再先行写出，守卫/响亮在传输前）、stderr 逐字同 → match |
| KF-CAP-04 20b9cc63b3 | loud_cap_src | `sendgt=0 sendn=8 wr=4\n` | 首个 send 响亮拒，stdout 空 | 双端 rc1、stdout 空、send 文逐字同 → match；write 臂本例不达 |
| KF-CAP-05 9d8c7d5e5b | recv 负 len | rc0 长 stdout（登记形 fails=0…，负 len 截余界） | `error[Runtime]: recv: length past buffer bound\n`，stdout 空 | 双端 rc1、stdout 空、stderr 逐字同 → match |

注：例 5 语料副本确切源码出处仍未在本树定位
（cap-loud5 DESIGN LQ5 登记缺口维持）；B 实施段
须先按 sweep 抽取口径复现名单核源，或以
r20 cap recv neg 同形源（test:136170 起，
recv(b,dst,-1,0) interp `rc=8\n`/C rc1）为替代
探针并明记，不冒认同源（探针规格 P-B5）。

## 翻转规格（B5，逐臂判定序）

interp 五臂现读位置：read lib/interp.ml:22326、
write :22413、recv :25473、send :25574、
sendto :25684；截断点均为
`want = if len<0 或 len>remaining then remaining`
形（read/write 负 count 先行 errno 形，见下）。
emit_c 守卫：出站 sa_cx_guard_cap
（lib/emit_c.ml:2825，路由 :50435/:50441/:50454）、
入站 sa_cx_guard_cap_in（:2901，路由
:50619/:50625）。B5 只改 interp 五臂的超界处置，
emit_c 零改动；判定序须与 emit_c 守卫逐形对齐，
否则 errno 形被误翻成响亮、造新 mismatch：

1. **不翻形（双端 errno/合法形，逐字保持）**：
   - 恰界 len=rem、len<rem 合法传输；len/count=0
     （read/write fd 校验形、send/recv 零长形）。
   - read/write 负 count：双端 -1/EFAULT（fd 校验
     后，坏 fd EBADF 先行；interp :22326/:22413
     注释形、emit_c cap is_write 有符号判定/
     cap_in len<=0 放行）。**write 负 count 不
     响亮**，与 send/sendto/recv 负 len 响亮
     严格区分。
   - 坏 fd/不会传输 fd 超界：send/sendto/recv
     非 socket（ENOTSOCK/EBADF）、read 坏/只写/
     目录 fd、write 只读 fd——内核 errno 形
     双端同值。interp 现形是截断后调真 syscall
     得 errno；B5 须在响亮前做「fd 会传输」
     判定，镜像 emit_c 守卫的 getsockopt
     SO_TYPE（socket 三名）/fcntl F_GETFL
     accmode（write/read）/fstat 目录（read）
     探针（emit_c :2856-2878、:2933-2950），
     探针不过则走现行 errno 路径不响亮。
     write fd 1/2 capture 路由（interp 注释形）
     视为会传输、超界响亮（emit_c fd1/2 不探
     fcntl 直接响亮，同形）。
   - null buf：send/sendto/recv 内核 EFAULT/
     EAGAIN 形放行（emit_c cap null 放行、
     cap_in recv null 放行）；read/write null
     count>0 双端既有响亮文
     `<名>: expected buffer pointer` 不变，
     不改成 cap 文。
   - wild/ past-end/derived 外 buf：既有响亮文
     `<名>: buffer pointer out of bounds` /
     `expected buffer pointer` 不变（判定序在
     cap 判定之前，镜像 emit_c registry/
     derived/wild 序）。未知外来 buf（emit_c
     registry 查不到放行洞、interp decode 不到
     响亮）为既有登记分叉，B5 不顺带扩面
     （LQ6 维持）。
2. **翻转形（唯一新响亮面）**：已登记 buffer
   （decode 成功、off 在界内）、超界
   （send/sendto/recv：len<0 或 len>rem；
   write/read：count>rem）、fd 会传输——
   传输前 raise Runtime_error cap 文，零字节
   传输（不发送、不写出、不消费入站数据，
   与 emit_c 守卫前置同形）；此前已输出的
   stdout/stderr 保留，errno 预置不作判据
   （进程 rc1 终局，双端同）。
3. **附带形随翻**：dgram 截断发送（现 interp
   发截断 datagram）翻后整包不发；MSG_TRUNC/
   MSG_WAITALL capped 形（recv 注释登记形）
   超界时响亮、不再短返；sendto addr 校验序
   （addrlen 非法 EINVAL 等既有形）与 cap
   判定先后须探针锁定（P-B9），以 emit_c
   守卫在 call 前、libc addr 校验在 call 内
   的现形为准：cap 响亮先于 addr errno，
   interp 须同序或登记分叉待裁（BQ4）。

## 影响面

- **pin 翻预期（interp 侧，实施段逐名审计）**：
  interp write short（test:26192）、interp send
  cap（:44073）、interp sendto cap（:44474）、
  interp loud cap forks（:135788）、r19 cap
  const over interp（:136049）、r19 cap inbound
  interp（:136092，read+recv 合并）、r20 cap
  recv neg interp（:136190）。另 send/sendto/
  write/read/recv 综合例内超界形须 grep 逐名
  审计全表（探针规格 P-B10），审计表随实施
  RESULT 落盘，未审计名不翻。
- **pin 形缺口**：expect_run 只锁 rc+stdout、
  不锁 stderr；B5 后 interp 侧须补 stderr
  逐字锁 pin（run_module stderr 回调或 CLI
  形，探针规格 P-B11），否则文漂移无门。
  emit_c 侧 pin（loud_cap_forks、r18/r20 cap
  C 形）预期不变，只复核。
- **登记表**：五例转 match 后 KF-CAP-01..05
  退役墓碑（entries 35→30、tombstones 5→10、
  change_log+1 带 B 裁定号），harness 当前态
  断言（终点条数、cap 转正锚、等价列计数）
  同步，S6/T6/U6+gate 全 PASS；旧分叉形
  再现命中墓碑入未解释。路线 A 等价类定义
  随之退役，不保留双口径。
- **语料**：预期 match 322→327、mismatch 6→1
  （abort 登记等价）、timeout 10 同集、静默 0；
  全扫逐名差只许 cap5 五名，其余名形变即
  停段上报（硬门）。
- **兼容**：依赖 interp 短传输的既有程序
  （超界 len 靠截断续行）翻后响亮 rc1——
  响亮失败非静默错值，但属规格端行为翻转，
  须 muse 明裁（LQ7：直接翻+pin 审计荐 /
  弃用期）。sa_std 内部调用若有超界形，
  suite 全量即审计面，红名逐名归因不批量
  改预期。
- **ASM 面**：libc send/sendto/write/read/recv
  在 ASM 为未知 extern stub99（现读实测 write
  形），B5 不动 ASM；ASM cap 形随 ASM B0/B1/B2
  等既有批另议，不借 B5 扩面。
- **同族不翻**：fread 双端已响亮
  （`fread: buffer too small`）不变；cap_in2
  五名（fgets/gethostname/readlink/getcwd/
  realpath 条件形）与 writev/sendmsg iov cap
  不在 B5 内，将来语料显形按 LQ4 口径另裁，
  本稿不预判。

## 与 LQ 走A登记等价的关系

现行裁定链：82119（emit_c 越界响亮不静默
截断）、82519（入站同形）、83402/LQ1-LQ7 按荐
走 A 登记等价类归一。B5 与 82119/82519 不冲突
（C 侧形不变、interp 向响亮形靠拢），但推翻
LQ1 的 A 路线收口与 interp 短传输规格形，
**须 muse 新裁明示翻转**，本稿与 AB2 段均未
实施。裁 B 后 A 等价类登记退役（上节登记表
形）；裁维持 A 则本稿归档、cap5 登记等价
继续，mismatch 6 为终点形。两路线互斥，
不混段（cap-loud5 DESIGN 实施分段形维持：
L-B1 独立段、探针先行）。

## 风险与回退

- 风险一（判定序）：fd 会传输探针与 emit_c
  守卫探针形不一致（accmode 3、目录 read、
  socketpair vs inet、fd1/2 capture、dup2
  重定向登记分叉）→ errno 形误响亮或超界
  漏响亮。探针 P-B6..P-B9 逐形锁，实施段
  先探针后翻臂。
- 风险二（审计漏名）：综合例内嵌超界形未
  审计 → suite 红或语料新 mismatch。P-B10
  grep 审计表 + 全扫逐名差硬门兜底。
- 风险三（文漂移）：interp 文与 emit_c 文
  任一改字即双端 stderr 分叉回 mismatch；
  P-B11 stderr 锁 pin 双端同文。
- 回退：interp 五臂 + pin 预期 + 登记表
  同段提交链，整段 revert 即回 A 登记等价
  形（emit_c 未动、语料回 mismatch 6 登记
  形）；回退不需数据迁移。

## 待 muse 裁的问题（BQ，每问给荐）

- BQ1 是否翻路线 B：维持 A 登记等价（现行
  裁定）/ 裁 B5 五名同翻（荐，若要 mismatch
  归零至 abort1）/ B4 四名（不荐）。
- BQ2 兼容口径：直接翻转+pin 审计（荐，
  LQ7 维持）/ 先登记弃用期再翻。
- BQ3 fd 会传输探针形：镜像 emit_c 守卫
  探针（荐）/ interp 自有判定（须逐形证明
  与守卫同集）。
- BQ4 sendto addr 校验与 cap 判定序：
  cap 响亮先行镜像 emit_c（荐）/ addr
  errno 先行（登记分叉）。
- BQ5 例 5 源码核源：实施段先复现名单
  核源（荐，LQ5 维持）/ 以 r20 同形源
  替代探针明记。
- BQ6 stderr 锁 pin 形：补 interp 侧文锁
  （荐）/ 维持 rc+stdout 锁形。

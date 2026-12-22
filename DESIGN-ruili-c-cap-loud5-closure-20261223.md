# DESIGN ruili-c cap loud5 收口（2026-12-23）

muse relay 83372 派单：「裁定：GQ1-GQ6 与 CQ1-CQ5
全按荐登记。下一段同分支续：cap loud5 收口设计加
探针规格，推回读，不新开隔离树。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
a1c6b777dc4a5b08093ecf852ab21590977dd8b4（开工现读
核对 HEAD/分支一致、工作树干净、磁盘 113G；已读
该树 AGENTS.md）。本稿纯静态设计：只读既有
RESULT/DESIGN/PROBE 文档与源码（grep/读行），不改
lib/ 与 test/、不构建、不跑 suite、不运行探针或
树内脚本、不推送、不发 relay、不改水位；挂起树
（cap-loud5-design/corpus-timeout/tls-flaky/
guard-registry/emitc-guard-cc/residual21/
residual24 等）只读引用未动，残项11/inventory166/
169/resweep99/hello/SAB 未碰。行号为本基线现读；
区分已实施 / 登记残差 / 设计推荐。

## 结论先行（推荐）

cap loud5 不是 5 个待修缺陷，而是同一裁定形的
5 个语料观测：**interp 把超界 len/count 截到分配
余界作合法短传输（rc0），emit_c 按 muse 82119/
82519 裁定越界响亮拒绝（rc1，
`error[Runtime]: <名>: length past buffer bound`），
不静默截断、不越界读/写穿**。双端都无静默错值，
分叉只在「短传输值 vs 响亮拒」的观测形，sweep
逐字比对记 mismatch。

推荐收口路线 **A 登记等价类归一**（照 abort 登记
与 panic 101 细节等价类先例）：

1. 规格明记 cap 等价类：已登记 buffer、len/count
   超余界（或负 len 的 send/sendto/recv 形）且 fd
   会传输时，interp 截断短传输 rc0 与 emit_c 响亮
   拒 rc1 为同一规格的双端等价形；errno 形
   （坏 fd/不会传输/null 等）双端同值不在等价类
   内、照常逐字等。
2. sweep known-fork 名单单列 cap loud5 五 hash，
   mismatch 计数分「未解释」与「cap 等价类登记」
   两列，新 mismatch 一眼可见；不改双端语义、
   不动既有 pin 预期，只补 stderr 文锁 pin
   （见探针规格）。
3. 若 muse 要 mismatch 数字清零，备选路线 B
   （interp 改响亮拒、双端同形）单独立段定价，
   不与 A 混段；路线 C（emit_c 改截断）与
   82119/82519 裁定相悖，不推荐。

## 现状逐例（确切 5 例）

名单出处：RESULT-ruili-c-residual20-20261223.md
:126-128 首列五例，残项22（RESULT-ruili-c-
residual22-20261223.md 语料复扫节）与残项23
（RESULT-ruili-c-residual23-20261223.md:106-108）
复扫 mismatch 9 不变、逐名同集：abort 登记 1
（d49c0efa46）+ cap 响亮形 5 + L5 DIR held 3
（0222a233a8/ede20be5ee/aa9973f338），静默错值 0。
语料口径：478 例，interp sa run 对 build-c + cc，
exit/stdout 逐字比对，5s 超时（残项20 RESULT
语料复扫节）；hash 为源码 md5 前 10 位
（DESIGN-ruili-c-residual18-mismatch104-
classification-20261223.md 分类全表节）。

| # | hash / 名 | 形 | interp 现形 | emit_c 现形 | pin 现状 |
|---|---|---|---|---|---|
| 1 | f043b8a771 send cap | alloc 8、send len 100 后 send len -1，errno 预置 42（DESIGN 残项18 :154） | rc0 `n=8,8 e=42,42 b=65,72`（截到余界 8） | rc1 响亮拒 `send: length past buffer bound`，stdout 空 | interp send cap（test/test_sci.ml:43978）；C 侧无同源 pin，r18 cap fit c（:135815）锁恰界+坏 fd、loud_cap_forks 锁合并形 |
| 2 | 0a2362ff5e sendto cap | 同上 sendto 形（DESIGN 残项18 :150） | rc0 `n=8,8 e=42,42 b=65,72` | rc1 `sendto: length past buffer bound` | interp sendto cap（test:44379）；r18 cap sendto neg c（:135832）锁负 len C 响亮 |
| 3 | a33df6abe4 write short | stack 64 尾 4 字节（inner=buf+60）write count 10（DESIGN 残项18 :152） | rc0 `abcdr=4 e=42`（截到 4） | rc1 `write: length past buffer bound` | interp write short（test:26126）；r18 cap write over c（:135851）锁 C 响亮 |
| 4 | 20b9cc63b3 loud_cap_src | send len 100 于 alloc 8 + write count 10 于尾 4 字节合并形（test:135650-135691） | rc0 `sendgt=0 sendn=8 wr=4` | rc1 首个 send 即响亮拒，stdout 空 | 双端同源 pin 已有：loud_cap_forks rc1 空 stdout / interp loud cap forks rc0（test:135692-135694） |
| 5 | 9d8c7d5e5b recv | recv 负 len 形，残项20 入站守卫后新增（RESULT 残项20 :120-122） | rc0 截断（rc=8 形） | rc1 `recv: length past buffer bound` | r20 cap recv neg c/interp 双端锁形（test:136094-136096，C rc1 / interp `rc=8`）；r20 cap inbound c（:136009）锁 read/recv 超界 C 响亮 |

逐例说明与证据链：

- 例 1-4 源于残项18 S1 cap 4 例：守卫前 C 真 libc
  越界读续发（n=100/109632、wr=10 含越界字节，
  DESIGN 残项18 :103），62581cd emit_c bounds
  守卫后转响亮拒，静默错值面已消、观测形仍记
  mismatch（RESULT 残项18 :49-58、:112-114）。
- 例 5 源于残项20 入站 cap 同形守卫（75fd486）：
  read/recv 写穿分配是静默内存破坏，守卫后
  recv 负 len C 响亮拒 vs interp 截断 rc0，
  「响亮形分叉，无静默错值，与 cap 先例同类」
  （RESULT 残项20 :120-122）。注：本树现行
  recv_src（test:39008 起）grep 无负 len recv
  形（残项20 已把 suite 内旧 pin 形改恰界 64，
  RESULT 残项20 20-1 节），9d8c7d5e5b 为语料
  副本 hash、其确切源码出处未在本树定位；
  实施/复扫段须先按 sweep 抽取口径复现名单
  再动计数（LQ5），本稿不编造其源码。
- stderr 形：C 侧 `error[Runtime]: <名>: length
  past buffer bound\n`（lib/emit_c.ml:2797-2800
  sa_cx_guard_loud、:2873/:2948 拼文），interp
  侧无 stderr（rc0 正常输出）。残项22 附带计数
  stderr 不同 19 例中 cap 响亮 5 例即此形
  （RESULT 残项22 语料复扫节）。
- errno 形不在分叉内：守卫只在 fd 会传输时触发，
  坏/只写/目录 read fd、非 socket recv/send fd、
  read count 0/负 count、recv/send null 等保持
  内核 errno 形双端同值（lib/emit_c.ml:2810-2878
  cap 注释与判定、:2880-2951 cap_in；r18 cap fit
  c 的 bad=-1、r20 cap inbound fit 双端
  `bad=-1 e=9 neg=-1 e=14` 已 pin）。
- 守卫机制现状：出站 sa_cx_guard_cap
  （lib/emit_c.ml:2822，send/sendto/write 路由
  :50382/:50388/:50401），入站 sa_cx_guard_cap_in
  （:2898，read/recv 路由 :50566/:50572），
  fread 同形双端已统一响亮（:2952 起，
  `fread: buffer too small`，不在 loud5 内）；
  残项23 cap_in2 同族扩围（fgets/gethostname/
  readlink/getcwd/realpath 条件形，RESULT 残项23
  实施节）不新增 mismatch。未知外来 buf
  （registry 查不到且非 derived/wild）放行是
  守卫族既有登记洞（RESULT 残项23 登记残差），
  不在 loud5 五例内，收口不顺带扩面（LQ6）。

## 收口路线选项

照既有先例三形对照：abort 信号形保持登记 +
sweep 归一（DESIGN 残项19 P3/P4，interp exit 134
/ C SIGABRT -6）；panic 101 细节登记等价类
（DESIGN panic 残差收口 1A，规范前缀 + 可选细节
后缀）；DIR held 3 随 inventory166 held 不收口
（本稿不碰）。cap loud5 与 abort/101 同类：
双端形都已是裁定形，差的只是计数与规格登记。

### A 登记等价类归一（推荐）

- 规格文档明记等价类定义（上结论 1）+ sweep
  known-fork 名单五 hash 单列 + 补 stderr 文锁
  pin（探针规格 P-L1..L5）。lib 语义零改动。
- 收益：mismatch 9 的解释闭环（abort 1 + cap
  等价类 5 + DIR held 3），新 mismatch 不被旧
  登记淹没；保 82119/82519 裁定与 interp 短
  传输语义；成本最小、零回归面。
- 代价：mismatch 数字不降（分列后未解释为 0，
  登记列 5）；外部消费者须知等价类（明记即可，
  同 101 先例）。

### B 双端同形统一：interp 改响亮拒

- interp send/sendto/write/read/recv 超界（及负
  len 形）由截断改 Runtime_error
  `<名>: length past buffer bound`，与 emit_c
  逐字同形；fread 本已双端响亮、同族一致。
- 收益：五例转 match，mismatch 9->4（余 abort
  登记 1 + DIR held 3）；双端规格单形。
- 代价/风险：改 interp 规格端语义——截断是
  已定价的合法短传输形（lib/emit_c.ml:2811-2814
  注释明记），依赖短传输的既有程序行为变；
  pin 影响面大（interp send cap/sendto cap/
  write short/loud cap forks/r19 cap inbound
  interp/r20 cap recv neg interp 等预期全翻，
  另 interp read/recv 综合例内超界形须逐名审计）；
  与残项18 路线乙「C 侧守卫镜像 interp 严形」
  的方向相反，须 muse 明裁规格端翻转。
  实施须独立段：探针先行、逐名 pin 审计、
  语料复扫验证五例转 match 且无新增。

### C 双端同形统一：emit_c 改截断

- emit_c wrapper 把 len/count 截到余界后调 libc，
  与 interp 短传输同值。入站截断虽不写穿，
  但属静默截断，直接违 82119「越界响亮拒绝
  同形不静默截断」与 82519「双端同形响亮拒」
  裁定；且负 len/巨值形截断语义须新定价。
  不推荐，除非 muse 推翻前裁。

### D 规格端分名裁定（出站/入站分收）

- 如出站三名（send/sendto/write）走 B、入站
  recv 走 A（或反之）。无先例支持分名：残项20/
  23 已把入站与出站定为同形同族，分名只增
  规格碎片。不推荐，仅登记为可选形。

### E 只改 sweep 计数、不登记规格

- known-fork 名单入 sweep 但规格不记等价类。
  与 A 差在规格闭环：下次语料扩形（新 cap 形
  入集）仍要逐例解释。A 含 E 且多一步登记，
  推荐 A 不取 E 单独。

## 与既有裁定的衔接

- 残项18 cap4（muse 82119）：emit_c bounds
  wrapper 越界响亮拒绝同形不静默截断——A/B
  均保 C 侧形，C 违之。
- 残项20 入站 cap（muse 82519）：read/recv
  同形响亮拒、双端 pin 锁形——例 5 即此裁定
  的语料观测，A 将其与出站四例归同一等价类。
- 残项23 同族扩围（muse 82940）：cap_in2
  条件形实际写量判定、合法形与 errno 形放行
  不变——等价类定义须与之对齐：只有「 stated
  len 超界且会传输」的 read/recv/send/sendto/
  write 形入等价类，cap_in2 五名实际写越界
  C 响亮而 interp 零增长/响亮的形不入 loud5
  名单（语料未显形），其 pin 锁形现状不变；
  若将来语料显形，按同一等价类口径登记或
  另裁（LQ4）。
- GQ1-GQ6/CQ1-CQ5 全按荐登记（83372）：guard
  注册表直查与 cc 复测口径与本稿无语义交叉；
  直查实施段若动 cap chunk 查询路径，须保
  响亮形逐字不变（其探针规格 P-G1 已含 cap
  越界形），本稿等价类定义即其对照基准。
- panic 残差收口（83159）与 writev/sendmsg
  设计（83112）：iov 逐段 cap 同形响亮拒为
  残项24 方向，其语料显形时同 LQ4 口径；
  本稿不预判残项24 实施形。

## 静默错值 0 硬门

- 收口任一路线实施段的硬门：语料复扫静默
  错值 0、五例逐 hash 形与本稿逐例表一致
  （A）或转 match（B）、errno 形双端同值
  pin 不翻、恰界合法形不误拒。
- A 路线 lib 零改动，硬门退化为：known-fork
  名单只含五 hash 且逐例双端形复核与表一致，
  名单外 mismatch 不得被归一吞掉（新 hash
  默认未解释）。
- 未知外来 buf 放行洞、探针上限形、Windows
  形等既有登记残差不因收口被冒认消解。

## 实施分段与回滚（裁后执行，本段不实施）

- 段 L-A1（A 路线）：规格登记落文档 + sweep
  known-fork 名单与分列计数 + stderr 文锁 pin
  （探针规格 P-L1..L5 先行核形）。checkpoint +
  RESULT，语料复扫读数随报。回滚：名单与
  文档单提交可整段 revert，lib 无改动。
- 段 L-B1（仅 B 裁定后）：interp 五名超界改
  响亮 + pin 逐名审计翻预期 + 语料复扫。
  与 L-A1 互斥，不混段。回滚：interp 臂与
  pin 同提交 revert，C 侧形不变、五例回
  mismatch 登记形。
- 序：先裁 LQ1 路线；A 则 L-A1 一段收口；
  B 则先探针规格执行核形再 L-B1。两路线
  都不与 guard 直查/cc 复测实施段混段，
  避免 cap chunk 形变与计数变同轮不可分。

## 待 muse 裁的问题（LQ，每问给荐）

- LQ1 收口路线：A 登记等价类归一（荐）/
  B interp 改响亮双端同形 / C emit_c 改截断
  （不荐）/ D 分名（不荐）。
- LQ2 等价类登记落点：规格文档明记 + sweep
  known-fork 分列（荐，A 含）/ 只 sweep 名单
  （E）/ 只文档不改计数。
- LQ3 stderr 文锁：补 pin 锁 C 侧
  `error[Runtime]: <名>: length past buffer
  bound` 逐字（荐）/ 维持 rc+stdout 锁形现状。
- LQ4 cap_in2/writev/sendmsg 同族将来语料
  显形时：同等价类口径登记（荐）/ 逐例另裁。
- LQ5 例 5 语料副本 9d8c7d5e5b 出处：实施/
  复扫段先按抽取口径复现名单核源（荐）/
  以 RESULT 残项20 登记为准不复核。
- LQ6 未知外来 buf 放行洞：维持登记不扩面
  （荐）/ 另开段定价。
- LQ7 B 路线若取，interp 短传输语义翻转的
  兼容口径：直接翻转 + pin 审计（荐）/
  先登记弃用期再翻。

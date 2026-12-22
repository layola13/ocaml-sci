# DESIGN ruili-c sweep known-fork 登记表合并（2026-12-23）

muse relay 83467 派单原文：「裁定：FQ1-FQ6按荐走
A到B到C。下一段同分支续：sweep known-fork登记表
合并设计加探针规格，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
ef5dea9a54e9e2e4a095e8a376a38f9fc20823e7
（tls flaky 归因设计头；开工现读核对 HEAD/分支
一致、工作树干净、磁盘 113G 可用，已读 AGENTS.md）。
纯静态设计段：只读既有 DESIGN/RESULT/PROBE-SPEC
原文口径，lib/test 零改动，不实施、不构建、
不跑 suite、不运行探针、不推送、不发 relay、
不动挂起树与残项11/166/169/resweep99/hello/SAB。
本稿只设计合并登记表，不新裁任何一条 fork 的
语义；每条入表资格来自其原段裁定，见出处列。

## 1. 盘点：既有登记/等价类/known-fork 条目

计数口径（本稿定义，RESULT 同口径）：A 层=
具体 hash 或 pin 名条目（sweep/suite 可逐条
命中判定）；B 层=类/名条目（等价类、响亮名、
邻面登记，无单一 hash）；C 层=待实施批
（实施后消除分叉，登记只作过渡/形锁）。
同一分叉只计一层：有 hash 者入 A，类规则
记在该条的归一规则字段，不另计 B。

### 1.1 同分支链（本树，逐段出处）

| 类 | 条目 | 形（双端/rc/文本） | 状态 | 出处/裁定 |
|---|---|---|---|---|
| panic 101 细节 | B 层 1 类：interp 细节后缀为可选诊断后缀，emit_c/ASM 规范文，前缀+可选后缀归一；interp 细节文 4 处、emit_c 101 模板 35 处（checked3/derived1/data-cap25/OOM6） | 前缀同、后缀有/无 | 登记等价（PQ1 荐，83211 PQ 全按荐登记） | DESIGN/RESULT panic-residual-closure（83159 派，83211 裁） |
| panic 第二文本 | C 层 1 批：emit_c 定点传文 14 点（107x1/1215x1/1216x1/1402x11）逐字等；借码文 4 点正名 | 文不同、rc 同 | 待实施批 P-B（PQ2/PQ3） | 同上 |
| panic ASM 无文本 | C 层 1 批三段：B0 修 rc（growvec 1215/1216 现 191/192 目标 255/128、checked 9001 现 169 目标 239）→B1 动态文→B2 固定码 rodata | ASM 无文+rc 错位 | 待实施批，B0 优先（PQ4/PQ5，83211 明示） | 同上 |
| panic 邻面 | B 层 3 类：ASM 守卫面（SIGSEGV/malloc 负/heap 帽）、abort 信号形（后继 abort 段）、Try_op 非 fallible 三端形；Panic_msg 负/超长 len 对齐 interp 空文形 | 各异 | 登记另议（PQ7-PQ9）；PQ6 待实施对齐；PQ10 sweep stderr 纳入时机 P-A/P-B 后+known-fork 归一 | 同上 |
| guard 注册表+cc | **非 known-fork 条目**：sa_reg_* 分配注册表/FILE 墓碑集是运行时数据结构，与本登记表同名异物；GQ1-GQ6/CQ1-CQ5 全按荐登记（83372 裁），D1 直查+D2 单锁待实施、D3 待读数 | 响亮形须逐字保（直查段约束） | 不入表；仅登记「registry」命名冲突消解（§3.3） | DESIGN/RESULT guard-registry-direct-cc-retest（83331 派，83372 裁） |
| cap loud5 | A 层 5 hash：f043b8a771 send cap、0a2362ff5e sendto cap、a33df6abe4 write short、20b9cc63b3 loud_cap_src、9d8c7d5e5b recv 负 len | interp 截余界短传输 rc0 / emit_c 响亮拒 rc1 `length past buffer bound` | 登记等价类 A（83402 裁 LQ1-LQ7 按荐走 A，不翻规格）；例5 语料副本出处未定位（LQ5 缺口） | DESIGN/RESULT cap-loud5-closure（83372 派，83402 裁） |
| corpus timeout | A 层 13 hash：基集 10（慢终止同值 5：45cf214bd6 httpfetch、b379df7654 httpasync、e4bc24474d rsakeygen、acfa451075 cpu_ns、ad9bab9cfa asm_mirror；不终止 4：561a74df1f/aa9be8cd9b/ca81c6fbd7 server_src、856b063763 m；等信号 1：b035b476ae thr_sig）+ flaky 边缘 3（29755ec96b、2f386f544b、9127ab8fd9，不入基集） | timeout 双端分开记；扫帽 5s；flaky retry-once 双计数 | 登记逐 hash 成因类+sweep 细化 A+E（83436 裁 TQ1-TQ7 按荐）；server 三例同名异 hash 源码差异未定位（TQ5 缺口） | DESIGN/RESULT corpus-timeout-closure（83402 派，83436 裁） |
| tls flaky | A 层 1 pin：`tls server asm 1302 mtls openssl`（asm 独占，interp 无点名，emit_c 无此形 pin=无观测非已证绿） | 响亮 FAIL 间歇，失败形四分类 F-conn/F-hs/F-io/F-srv | A 登记+retry-once 双计数→B 测试形加固→C 凭探针触发（83467 裁 FQ1-FQ6 按荐走 A 到 B 到 C） | DESIGN/RESULT tls-flaky-attribution（83436 派，83467 裁） |
| writev/sendmsg | B 层 2 名：双端无实现续响亮（甲现行，补 loud pin 设计）、乙真实现终局排残项24 后/四名共建 iov walk；SIGPIPE 默认处置分叉（C 死 141/interp -1/EPIPE）继承 write/send 登记 | 双端 rc1 响亮现形 | 待实施批（WQ1-WQ7 全按荐，83159 登记）；响亮名入表只锁现形，乙落地即退役 | DESIGN/RESULT writev-sendmsg（83112 派，83159 裁） |

### 1.2 其它分支/树（只读引用原文口径）

| 类 | 条目 | 形 | 状态 | 出处/裁定 |
|---|---|---|---|---|
| abort | A 层 1 hash：d49c0efa46 abort_src；stdout 双端同 `before\n`，分叉 wait 形 134/-6 与 stderr 文有/无；两名三端六格（libc abort interp exited134+文/emit_c SIGABRT -6 无文/ASM 疑似 stub exit99 未实测；sa_std_process_abort interp/C exited134+文、ASM SIGABRT 无文兜底 131）；邻面 B 层 5 类（fortify/glibc 内部文、panic(134) 文、kill 自发 SIGABRT、signal() 无 handler、fork 子 wait 形） | AB0 登记等价+sweep 归一+pin 锁现形→AB1 emit_c 先写整行再真 abort→AB2 ASM 写整行去 stub99（AQ1-AQ8） | ~/workspace/ocaml-sci-abort-design/ DESIGN/RESULT abort-signal-text（83211 派；AQ 裁定 relay 号本稿未见原文，不臆造，见缺口 G3） |
| DIR held3 | A 层 3 hash：0222a233a8 closedir stack buf（interp exited1 响亮/C SIGABRT -6）、ede20be5ee readdir(0)（exited1/C SIGSEGV -11）、aa9973f338 readdir stack buf（exited1/C rc0，**非等价**单列 DQ7）；根因 opendir 未实现（166 held） | D0 登记 known-fork+归一+pin（与 AB0 同批）→D1 窄守卫待裁→D2 随 166（DQ1-DQ7） | ~/workspace/ocaml-sci-dir-held3-design/ DESIGN/RESULT dir-held3-closure（83256 派；DQ 裁定 relay 号未见原文，缺口 G3） |

交叉核：语料 478 mismatch9 = abort1 + cap5 +
DIR3（残项20/22/23 逐名不变，静默错值 0），
与上表 A 层 mismatch 类 1+5+3=9 对上；
timeout 基集 10+边缘 3 与 tls 1 pin 不在
mismatch9 内（timeout/flaky 面，独立计数），
合并表不得把三面加总成单一 mismatch 数。

### 1.3 盘点计数（A/B/C 层）

- A 层具体条目 23：cap5 + timeout13（基集10
  +边缘3）+ tls1 + abort1 + DIR3。
- B 层类/名条目 12：panic101 类1 + panic
  邻面3 + writev/sendmsg 名2 + abort 邻面5
  + DIR 非等价标注已含在 A 层 aa997 条内
  不另计 + SIGPIPE 继承分叉1（writev/sendmsg
  段登记，write/send 既有）。注：12=1+3+2+5+1。
- C 层待实施批 6：panic 第二文本、panic ASM
  B0/B1/B2（计 1 批三段）、abort AB1/AB2、
  DIR D1、DIR D2（随166）、writev/sendmsg 乙。
  guard D1/D2/D3 与 tls B/C 是性能/测试批，
  不计入 fork 消除批，只在状态字段引用。

## 2. 合并登记表 schema

每条一记录，字段（必填 *）：

| 字段 | 口径 |
|---|---|
| id* | 稳定 id：`KF-<类>-<序号>`（如 KF-CAP-01、KF-TMO-01、KF-TLS-01、KF-ABT-01、KF-DIR-01、KF-PAN-01）；id 永不复用，退役保留墓碑行 |
| 类* | panic101/second-text/asm-text/cap-loud/timeout/flaky-tls/abort/dir/loud-name/sigpipe/neighbor |
| 键* | hash（语料源码 md5 前 10 位）或 pin 名或类规则名，三选一并标键型；同名多 hash 各自成条、共享 `name` 字段 |
| name | 语料名/pin 名原文（如 server_src、abort_src） |
| 双端形* | interp 形 / emit_c 形 / ASM 形（如适用）逐端：rc 或 wait 形、stdout 口径、stderr 口径（逐字/前缀+可选后缀/有无）；timeout 类记双端各自超时形 |
| 成因类* | 等价形分叉/规格端响亮拒/不终止语料形/慢终止/等外部信号/flaky 测试形/held 缺口/待实施消除 |
| 归一规则* | sweep 命中时如何归一：等价类名、允许差异的精确集合（字段级白名单），未列字段差异一律不归一 |
| 处置状态* | 登记等价 / 登记非等价（aa997 型）/ 待实施批（带批号 B0/AB1/D1…）/ 凭探针触发（tls C）/ held 随166 / flaky 边缘（不入基集） |
| 裁定出处* | 派单 relay + 裁定 relay + DESIGN/RESULT 文件名；无裁定原文者标「裁定号缺口」不得入生效表（§4） |
| pin 锁 | 锁现形 pin 名（有则填；缺口如 cap stderr 文锁、writev loud pin 标待补） |
| 复核触发* | 形变报警条件（rc/wait/文/超时形互变、前缀变、连红率升）、定向复测节奏、退役条件 |
| 首见/末见 | 段名或读数锚（如残项20 mismatch9、残项23 suite 1428/0），只引原文不新测 |

示例（cap 例，字段值引 §1.1 原文）：
KF-CAP-01 / cap-loud / hash f043b8a771 /
name send cap / interp 截余界 rc0 n=8 /
emit_c rc1 响亮文 / 成因 规格端响亮拒 /
归一 仅 rc+stderr 文+短传输量三字段 /
状态 登记等价 / 出处 83372 派 83402 裁
cap-loud5-closure / 复核 形变即新缺陷。

## 3. 去重、冲突消解、命名

### 3.1 同名异 hash
server_src 三例（561a74df1f/aa9be8cd9b/
ca81c6fbd7）同名异 hash：各成一条、共享
name 与成因类，键以 hash 为准，name 只作
检索；源码差异未逐份定位（TQ5）记为条内
缺口字段，差异查清前不得合并为一条、不得
以 name 命中代替 hash 命中——新 server_src
hash 默认未解释（照 timeout 稿「新 hash
默认未解释」）。同理任何同名新 hash 不自动
继承登记。

### 3.2 同 hash 异名 / 同分叉多段登记
以 hash 为主键去重：同一 hash 被多段提及
（如 abort1 在 panic PQ8、abort 段、cap 段
mismatch9 构成中各出现）只建一条，出处字段
列全段链，状态取最新裁定段口径；类归属冲突
时以「分叉成因」定类、其余段记交叉引用，
不双计。pin 名与 hash 同指一分叉时 A 层
只计 hash 条，pin 名入 pin 锁字段。

### 3.3 命名冲突
「registry」已被运行时分配注册表 sa_reg_*
占用（guard 段）；本表命名 known-fork
registry，文件/ id 前缀 KF-，文档中首次出现
明示与 sa_reg_* 无关，避免实施段误接。
「登记」一词三义（等价类登记/flaky 名集/
成因类登记）由处置状态字段消歧，不靠类名。

### 3.4 等价 vs 非等价
aa997（C rc0 静默返 NULL 形、程序不查）
是唯一已登记非等价条：状态单列、sweep
分列「登记非等价」不并入等价计数，其存在
不构成静默错值放行先例——它登记的是
「已知未收口」而非「可接受等价」，D1/D2
落地即退役。此类条目入表须逐条明裁
（DQ7 型），不得由类规则批量产生。

## 4. sweep 判定流程如何消费登记表

判定序（每例）：①双端形采集（rc/wait、
stdout、stderr、超时双端分开）→②静默错值
硬门先判（§5）→③查表：键精确命中（hash/
pin 名/类规则）且实测形落在该条归一规则
白名单内 → 记 known-fork（按状态分列：
登记等价/登记非等价/flaky 边缘/待实施批
形锁），不计新 mismatch；④键命中但形超
白名单（形变）→ 按新缺陷定性，先停后报，
不归一；⑤未命中 → 未解释 mismatch/timeout，
响亮报出。计数呈现固定四列：未解释 /
登记等价 / 登记非等价+held / flaky 边缘，
外加静默错值数（恒须 0）；timeout 面与
mismatch 面分表呈现（§1.2 交叉核），tls
pin 属 suite 面单列，不入语料 sweep 计数。

双计数口径：flaky 类（timeout 边缘 3、
tls pin）retry-once 后双报首跑形与重试形，
登记命中只解释「首跑失败、重试同值/转绿」
形；重试仍失败或形变（失败文变化、新名
失败、连红率升，tls 稿原文）即脱离登记
按新缺陷。retry 不改首跑计数、不掩盖失败率
（tls 稿：真风险是 retry 掩盖失败率，靠
双计数+形变报警守门）。

## 5. 静默错值 0 硬门防线

登记只归一响亮/等价形，防线四条：
1. 入表资格：条目双端形至少一端响亮
   （rc 非零/信号/响亮文/timeout 形）或
   双端同值慢终止；双端 rc0 且值分叉的
   静默错值样本**不得入表**，出现即新缺陷。
   唯一例外 aa997 非等价单列且须明裁（§3.4），
   不得援引扩例。
2. 归一白名单字段级：只放行条内列明的
   差异字段；stdout 值差异、返值差异永不
   入白名单（cap 例短传输量是已裁等价形的
   一部分，逐条列明、非类级放行）。
3. 形变即脱表：命中键但形超白名单按新
   缺陷（§4④），登记不作「同名免检」。
4. 审计：每条带裁定出处（§2），无裁定
   原文的条目只入「候选区」不生效（AQ/DQ
   裁定号缺口 G3 即此类，待 muse 补号或
   明裁后转正）；退役条目留墓碑防复活误命中。

## 6. 落点与格式选项

- 甲 文档表：单份 Markdown 登记表（本表
  schema 的表形），人读审计佳，sweep 消费
  靠人判读，易漂移。
- 乙 机器可读文件：结构化文件（如 JSON/
  TOML，一条一记录）+ 由其生成的 Markdown
  视图；sweep 脚本可直接消费判定，字段
  校验（必填/状态枚举/出处非空）可机检。
- 丙 双写手维护：文档与机器文件各一份
  手改，必漂移，不荐。
荐乙：单一机器可读源 + 生成视图，理由是
§4 判定序与 §5 白名单须机检执行、人判
正是形变漏报来源；格式细节（JSON vs TOML、
落点路径、生成视图形）列 KQ 裁定，实施段
才落文件，本段不建表文件。

## 7. 增删改流程与审计、合并次序

增：新 fork 先以未解释报出 → 段设计+ muse
裁定 → 按 schema 入表（带裁定 relay 号）→
补 pin 锁现形。改：形变不改表，先按新缺陷
定性，裁定后才改条并留变更记录（旧形入
墓碑字段）。删/退役：实施批落地（B0/AB1/
D1/D2/乙真实现/tls B 后连绿达门）→ 条目
转墓碑（状态=已消除、消除段号、退役后
同键再现按未解释报出）。过期复核：flaky
边缘与 tls 条带复测节奏（TQ4/FQ 口径），
超期未复核标 stale 不自动续期。

合并次序（与各批衔接，不抢实施序）：
1. 先立表骨架+已裁生效条：cap5（LQ-A）、
   timeout13（TQ-A+E）、tls1（FQ-A）、
   panic101 类——裁定原文齐全者先行。
2. AB0/D0 同批条（abort1+DIR3）随其裁定
   号补齐转正（DQ2 本就荐 AB0/D0 同批名单）。
3. 待实施批条（第二文本/ASM B0-B2/AB1-AB2/
   D1/writev 乙）以形锁条入表，批落地逐条
   退役；D2 随 166、tls C 凭探针触发，
   状态字段明示不催放行。
4. sweep 判定消费切换（§4）在表骨架+探针
   规格验收后另段实施，与 PQ10 stderr
   纳入时机衔接（P-A/P-B 后）。

## 8. 缺口清单（盘点中如实登记，不编造）

- G1 cap 例5（9d8c7d5e5b recv 负 len）语料
  副本确切源码出处未定位（LQ5 原文）。
- G2 server 三例同名异 hash 源码差异未逐份
  定位（TQ5 原文）。
- G3 abort AQ1-AQ8、DIR DQ1-DQ7 裁定 relay
  号本稿所读 RESULT 未载（只载派单 83211/
  83256 与推荐），入生效表前须补裁定出处。
- G4 ASM 多名 stub exit99 为静态推断未实测
  （abort/DIR 两稿原文），登记表 ASM 形
  字段须标「静态推断」不得写成实测形。
- G5 tls emit_c 端无此形 pin（无观测非已证
  绿）；writev/sendmsg loud pin 未锁、cap
  C stderr 文锁缺——pin 锁字段标待补。
- G6 guard/cc 与本表无条目交叉，但 D1 直查
  须保响亮形逐字（cap 段原文），登记表
  文口径是其验收参照，实施段须对表核。

## 9. 待 muse 裁（KQ，逐条带荐）

- KQ1 落点格式：乙机器可读单源+生成视图
  （荐）/ 甲纯文档表；乙则 JSON（荐，
  字段校验易）/ TOML。
- KQ2 表文件落点与命名：仓库根
  known-fork-registry.json（荐，与 DESIGN/
  RESULT 同层可审计）/ test/ 下随 sweep 工具。
- KQ3 id 方案 KF-<类>-<序号> 永不复用
  （荐）/ 以 hash 为 id（同名异 hash 与
  类条目无 hash，不荐）。
- KQ4 计数呈现四列+静默错值数、timeout/
  mismatch/suite 三面分表（荐）/ 合并单表。
- KQ5 aa997 非等价单列且禁援引扩例（荐）
  / 并入等价计数（不荐，掩盖未收口）。
- KQ6 无裁定原文条目（AQ/DQ）候选区不
  生效、补号转正（荐）/ 先入表后补出处。
- KQ7 合并次序 §7 四步（荐）/ 一次全量
  入表（含待实施批形锁条同步）。
- KQ8 退役墓碑保留且同键再现按未解释
  （荐）/ 退役即删行。
- KQ9 flaky/tls 条 stale 复核节奏沿 TQ4/
  FQ 口径入表字段（荐）/ 另定统一周期。
- KQ10 sweep 消费切换与 PQ10 stderr 纳入
  同段（荐，P-A/P-B 后）/ 表立即可切
  （stderr 未纳入前归一面不全，不荐）。

# DESIGN ruili-c 登记表骨架实施设计细化（2026-12-23）

muse relay 83550 派单原文：「裁定：NQ1-NQ8按荐。
下一段同分支续：登记表骨架实施设计细化，
推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
e22f862829f1f9ff496c21e84691274c43fa2a1b
（登记表探针负例设计头；开工现读核对
HEAD/分支一致、工作树干净、磁盘 113G 可用，
已读 AGENTS.md 与上一段 DESIGN/PROBE-SPEC/
RESULT sweep-known-fork-registry-negative-
probes-20261223 及再上一段 registry 三文件）。
纯静态设计细化段：lib/test 零改动，不实施、
不构建、不跑 suite、不运行探针、不推送、
不发 relay、不改水位、不动挂起树与
残项11/inventory166/169/resweep99/ococ
hello/SAB。本稿把上一段 §7 三段拆分之
第一段「表骨架」细化到可直接实施；第二段
转正/形锁、第三段消费切换只登记接口边界
（§7），不展开其实施。本稿不新裁 fork 语义、
不建表文件、不写校验器代码。

## 1. NQ1-NQ8 按荐登记为既定口径（83550 裁）

承 KQ1-KQ10（上一段 DESIGN §1）之上，
NQ1-NQ8 自本段为既定口径，骨架设计以此为
前提，不再列为待裁；偏离须先报 muse 改裁。

| 号 | 既定口径（按荐原文） | 对骨架的约束 |
|---|---|---|
| NQ1 | 负例集与登记表同仓维护 | 骨架段同落负例规格/形数据文件（§2.6），为回归基线 |
| NQ2 | schema 增「适用范围（类级/仅检索）」字段、默认仅检索不归一 | 字段入 schema（§2.3），缺省值=仅检索；类级须明示+类级裁定出处 |
| NQ3 | 未裁口径保守默认不归一记未解释 | 加载器/判定接口默认分支（§5.4） |
| NQ4 | 负例期望放宽须 muse 裁定+变更记录 | 变更记录字段与流程入骨架（§2.5、§6.4） |
| NQ5 | 实施拆三段（表骨架/转正形锁/消费切换） | 本稿只细化段一；段二/三只登记接口（§7） |
| NQ6 | 段二开工前补齐 AQ/DQ 裁定号 | 骨架段 abort1/DIR3 只入候选区（§3.2），不阻塞骨架 |
| NQ7 | 连红阈值/stale 数值实施段定版后回登记表字段 | 骨架只预留字段位与空值语义（§2.3），不定数值 |
| NQ8 | 证据逐例一行结构化记录随段 RESULT 附表 | 证据记录格式入骨架规格（§5.5），11 字段沿上一段 §2.2 |

盘点锚不变（registry 稿 §1.3）：A 层 23
（cap5+timeout13+tls1+abort1+DIR3）、B 层
12、C 层待实施批 6；mismatch9=abort1+cap5
+DIR3，timeout/tls 独立面不并入。骨架段
入表范围见 §3，不以盘点锚冒认已入表数。

## 2. 骨架范围与非范围

### 2.1 范围（段一交付物，实施段照此落）

1. 单源文件 known-fork-registry.json
   （KQ1 乙 JSON、KQ2 仓库根），含 §2.2
   信封与 §2.3 逐条记录，入表条目按 §3。
2. 生成视图（Markdown，人读审计），由
   单源确定性生成，口径 §4；视图永不作
   判定输入（N-F2）。
3. 校验器/加载器（只设计见 §5）：schema
   校验、硬门入表资格校验、主键/键型校验、
   视图对账、离线查表接口。落点建议
   tools/ 下与 corpus_runner.py 同层
   （现读：tools/corpus_runner.py 257 行，
   现无登记表消费逻辑，接缝为新增，§5.6）。
4. 负例集文件（NQ1 同仓）：38 例规格的
   机器可读形数据+期望判定，骨架段先落
   段一适用子集（PROBE-SPEC 同名稿映射），
   其余例以占位登记归属段，不冒认已验。
5. 证据记录格式（NQ8）：逐例一行结构化
   记录的字段与落点（§5.5）。

### 2.2 非范围（段一明确不做）

- 不做 sweep 消费切换：corpus_runner.py
  及任何 sweep/suite 判定路径不接登记表
  （段三，KQ10 与 PQ10 stderr 同段）。
  骨架段查表接口只供离线探针喂形验证。
- 不做 AB0/D0 转正：abort1/DIR3 不入
  生效区（G3/NQ6，段二）。
- 不做待实施形锁条生效：C 层 6 批只在
  schema 层预留状态/批号枚举，不入生效
  条（段二，KQ7 第三步）。
- 不补 pin 锁、不定位 G1/G2 源码、不定
  连红/stale 数值（NQ7）、不新裁 fork
  语义、不改 lib/test 语义代码。
- 不删墓碑、不复用 id（KQ3/KQ8 恒守）。

### 2.3 单源文件格式与信封（顶层）

JSON，UTF-8，无注释；顶层对象字段：
`schema_version`（整数，首版 1；加载器
遇高于自身支持版本响亮拒绝，§5.3）、
`registry_name`（固定 "known-fork-registry"，
与 sa_reg_* 运行时注册表消歧，registry
稿 §3.3）、`entries`（生效区记录数组）、
`candidates`（候选区记录数组，KQ6 不
生效）、`tombstones`（墓碑记录数组，
KQ8）、`change_log`（变更记录数组，
NQ4）。四区分离而非单数组加状态位：
判定查表只查 entries，候选/墓碑命中在
证据中可区分（N-G2/G4 查表结果字段），
且「候选误入生效」在文件结构层可机检。
记录排序确定性：区内按 id 升序；生成
视图与对账以此序，乱序输入校验拒绝
（防手改漂移，§4）。未知顶层字段拒绝
（防拼写漂移静默丢字段）；JSON 重复键
拒绝（解析层须检，不得后值覆盖前值）。

### 2.4 逐条记录 schema（字段逐项）

承 registry 稿 §2 十二字段+ NQ2 适用范围
+ NQ7 预留位，字段名实施段定版如下表；
必填 * 者缺失即 V-REJECT（N-H1），枚举
外值即 V-REJECT，拒绝信息含字段名。

| 字段 | 型/枚举 | 口径 |
|---|---|---|
| id* | 字符串 `KF-<类>-<序号>` | KQ3 永不复用；全文件四区唯一，含墓碑（N-C4） |
| layer* | A/B/C | 盘点层（§1.3 口径）；计数对账用（N-F3） |
| class* | panic101/second-text/asm-text/cap-loud/timeout/flaky-tls/abort/dir/loud-name/sigpipe/neighbor | registry 稿 §2 类枚举原文，不增删 |
| key_type* | hash/pin/class-rule | 三选一标键型；与 key 形互检（N-C5） |
| key* | 字符串 | hash=语料源码 md5 前 10 位小写十六进制；pin=pin 名原文；class-rule=类规则名。entries 内 (key_type,key) 唯一（N-C1/C2 hash 主键）；同名异 hash 各成条（N-C3） |
| name | 字符串 | 语料名/pin 名原文，只作检索不作命中（§3.1 registry 稿；N-B2） |
| shapes* | 对象 | 逐端形：interp/emit_c/asm（如适用）各含 rc 或 wait 形、stdout 口径、stderr 口径（逐字/前缀+可选后缀/有无）；timeout 类双端各自超时形分开记（N-D3 定位端）。静态推断形须标 `inferred: true`（G4，不得写成实测形） |
| cause* | 等价形分叉/规格端响亮拒/不终止语料形/慢终止/等外部信号/flaky 测试形/held 缺口/待实施消除 | 成因类枚举原文（registry 稿 §2） |
| normalize* | 对象 | 归一规则：等价类名+允许差异字段白名单（字段级精确集合）；stdout 值/返值差异永不入白名单（硬门2，N-A3）；短传输量逐条列明非类级（N-A5）；白名单外差异一律不归一 |
| status* | 登记等价/登记非等价/待实施批/凭探针触发/held 随166/flaky 边缘/已消除 | 处置状态枚举（registry 稿 §2+退役已消除）；已消除只许在 tombstones 区；登记非等价须逐条明裁出处（KQ5，N-A4） |
| batch | 字符串 | 待实施批号（B0/AB1/D1…），status=待实施批 时必填 |
| ruling* | 对象 | 裁定出处：派单 relay 号+裁定 relay 号+DESIGN/RESULT 文件名；缺裁定号者不得入 entries（硬门4，N-G3），只入 candidates 并标缺口 |
| pin_lock | 字符串或 null | 锁现形 pin 名；待补标 null+缺口注（G5），不得填空串冒认已锁 |
| applicability | 类级/仅检索 | NQ2 适用范围；缺省仅检索；类级须 ruling 覆盖类级（N-E1）；A 层 hash 条恒仅检索语义（键精确命中），填类级拒绝 |
| review* | 对象 | 复核触发：形变报警条件、定向复测节奏、退役条件；flaky/tls 另含 stale 节奏字段位（KQ9）与连红阈值字段位（NQ7），骨架段可为 null，null 语义=未定版、判定按保守默认（§5.4），不得以 null 冒认已复核 |
| first_seen/last_seen | 字符串 | 段名或读数锚，只引原文不新测 |
| gaps | 字符串数组 | 条内缺口标注（如 G1 出处未定位、G2 源码差异），无缺口为空数组 |

硬门入表资格（registry 稿 §5，校验器
机检面）：①shapes 至少一端响亮（rc 非零/
信号/响亮文/timeout 形）或双端同值慢
终止；双端 rc0 值分叉拒绝（N-A1），
唯一例外 status=登记非等价 且 ruling
含逐条明裁（aa997 型，N-A4 守扩例）。
②normalize 白名单字段集 ⊆ 允许字段集
（rc/wait 形、stderr 文/前缀/可选后缀、
超时形、逐条短传输量），stdout/返值
不在允许集（N-A3/A5）。③候选/墓碑区
记录不得被查表命中归一（结构层保证）。
④ruling 非空且含裁定 relay 号（N-G3）。

### 2.5 候选区与墓碑区记录形

候选记录同 §2.4 字段，ruling 可缺裁定
号但须标 `ruling_gap` 说明缺什么（如
AQ/DQ 裁定号未载 G3）；候选转正=移入
entries 并补齐 ruling，转换留 change_log
（NQ6 段二执行，骨架只定形）。墓碑记录
保留 id/key/原 status/消除段号/退役
裁定出处；同键再现查表结果=墓碑、
判定 V-NONORM（KQ8，N-G4，段二验）。

### 2.6 负例集文件与变更记录

负例集（NQ1）：与单源同仓，建议
known-fork-registry-negative-probes.json，
逐例字段：case_id（N-A1…N-H3）、构造层、
输入（表记录形或实测形，构造材料三类
标注：原文形/单字段变异+变异字段/核撞后
构造键）、期望判定（四词）、归属段
（段一/二/三）、证据字段要求。构造 hash
核撞清单（NG4）以单源四区全键+候选+
墓碑为核撞源，校验器提供核撞检查
（§5.2），不另维护手写清单——清单随表
自动更新，防手写漂移。change_log 逐条：
段名、变更类型（增/改/退役/转正/期望
放宽）、条 id、裁定 relay 号、说明；
期望放宽类必须含裁定号（NQ4），校验器
对无裁定号的放宽记录拒绝。

## 3. A23/B12/C6 入表映射（骨架段）

### 3.1 段一入 entries（已裁生效，KQ7 第一步）

| 类 | 条数 | 入表形 |
|---|---|---|
| cap-loud | 5 hash（f043b8a771/0a2362ff5e/a33df6abe4/20b9cc63b3/9d8c7d5e5b） | KF-CAP-01..05，登记等价，出处 83372 派/83402 裁；白名单 rc+stderr 文+逐条短传输量；例5 见 §3.3 缺口处置 |
| timeout | 13 hash（基集10+flaky 边缘3） | KF-TMO-01..13，逐 hash 成因类，出处 83402 派/83436 裁；server 三例各成条共享 name（G2 条内缺口）；边缘3 status=flaky 边缘不入基集 |
| flaky-tls | 1 pin（tls server asm 1302 mtls openssl） | KF-TLS-01，key_type=pin，出处 83436 派/83467 裁；emit_c 无 pin 标 gaps（G5） |
| panic101 | B 层 1 类 | KF-PAN-01，key_type=class-rule，前缀+可选后缀白名单，出处 83159 派/83211 裁；applicability 按 NQ2 缺省仅检索，类级归一资格待其裁定覆盖面核对后在段一实施时明示——未明示前保守默认不归一具体 hash（N-E1 守门，段二验 E 类） |

段一 entries 合计 20 条（A 层 19+B 层 1）。
计数呈现骨架段只验结构：四列+静默错值
数、三面分表（KQ4）的列归属由 status/
class 字段导出，列错置负例 N-H3 归段三，
骨架段不冒认计数面已验。

### 3.2 段一入 candidates（不生效）

abort1（d49c0efa46）+DIR3（0222a233a8/
ede20be5ee/aa9973f338）共 4 条入候选区，
ruling_gap 标 AQ/DQ 裁定号未载（G3）；
aa997 候选记录 status 预标登记非等价，
转正须逐条明裁（KQ5）。候选键命中判定
V-NONORM（N-G2，段二验；骨架段只验
结构分离与查表结果可区分，见探针规格）。

### 3.3 段一不入表（登记归属，不冒认）

- B 层余 11：panic 邻面3、writev/sendmsg
  响亮名2、abort 邻面5、SIGPIPE 继承1。
  归段二随形锁/转正一并入表评估；其中
  邻面类 status 非登记等价、不构成归一
  资格（N-E3），响亮名只锁双端响亮现形
  （N-E4）。骨架段 schema 须能表达之
  （class=neighbor/loud-name/sigpipe
  枚举已备），不预填记录。
- C 层 6 批：panic 第二文本、panic ASM
  B0/B1/B2、abort AB1/AB2、DIR D1、DIR
  D2 随166、writev/sendmsg 乙。归段二
  形锁条；骨架段只备 status=待实施批+
  batch 字段。D2/166 不催放行。
- cap 例5（9d8c7d5e5b，G1 出处未定位）：
  registry 稿 §7 第一步列 cap5 先行，
  P-K1 又定「定位不到保持候选标注不
  生效」——两稿口径张力登记为缺口 SG1
  （§8）：荐骨架实施时先定位语料副本，
  定位到入 entries、定位不到入 candidates
  并报差，entries 数随之 20 或 19，
  对账以盘上表为准（N-F3 口径）。

### 3.4 缺口 G1-G6/NG1-NG4 骨架段闭合登记

| 缺口 | 骨架段 | 说明 |
|---|---|---|
| G1 cap 例5 出处 | 部分 | 结构处置定版（SG1）；定位本身属实施段动作，未定位不生效 |
| G2 server 三例源码差异 | 不闭合 | 各成条+gaps 标注守门（N-B2/C3）；差异定位另段 |
| G3 AQ/DQ 裁定号 | 不闭合 | 候选区结构闭合「不生效」面；补号 NQ6 段二前 |
| G4 ASM stub99 静态推断 | 结构闭合 | shapes.inferred 标注位定版；实测不在骨架段 |
| G5 pin 锁待补 | 不闭合 | pin_lock null+缺口注定版；补锁另段 |
| G6 guard D1 文逐字 | 不闭合 | 文口径字段（stderr 逐字）定版为验收参照；对表核在 guard 段 |
| NG1 判定器接口/离线形格式 | 设计闭合 | §5 接口与形数据格式定版；实现属骨架实施段 |
| NG2 类规则适用范围字段 | 闭合 | NQ2 裁定后 applicability 字段入 schema（§2.4） |
| NG3 连红阈值 N | 不闭合 | 字段位预留、null 保守默认；数值 NQ7 实施段定版回登记 |
| NG4 构造 hash 核撞清单 | 设计闭合 | 核撞源=单源四区全键自动导出（§2.6），不手写清单 |

## 4. 生成视图与单源一致性校验设计

视图文件建议 known-fork-registry.md
（仓库根，与单源同层），文件头明示
「由 known-fork-registry.json 生成、
勿手改」+单源 schema_version+条数
（四区分别）+单源内容摘要（生成时对
单源规范化字节的 hash，算法实施段定版
并登记；摘要只作漂移定位，不作安全
用途）。视图正文按区、按 id 序逐条
呈现 §2.4 字段的人读形，字段不得增删
（增删即漂移）。生成确定性：同单源
字节必同视图字节（排序、换行、字段序
固定），对账=重生成后逐字比对+条级
差异定位（条 id+字段，N-F1/F2/F4）。

一致性校验三面：①视图手改（N-F1）：
对账发现并定位，验收 V-REJECT，判定
结果不受视图影响（判定只读单源，
探针以同实测形判定前后对照验）。
②单源改后未重生成（N-F2）：对账报
条数/字段差。③条数差（N-F3）：四区
条数与盘上单源对账，A/B/C 层计数与
盘点锚 A23/B12/C6 报差——骨架段
entries 20（或 19，SG1）+candidates 4
与锚的差须逐项可解释（未入表归属
§3.3），差不可解释即 V-REJECT。
原子性（N-F5）：入表变更先全量校验
后一次性落盘（写临时文件+改名替换
的等价语义，实施段定版），校验失败
单源保持变更前逐字，md5 对照留证。
双写手维护形（N-F4）对账双向发现，
不自动合并（丙方案已否）。

## 5. 校验器/加载器接口设计（只设计）

### 5.1 模块划分（建议落点 tools/）

单文件工具（建议 tools/known_fork_
registry.py，与 corpus_runner.py 同为
Python 工具层，不进 lib/test 语义面）：
子命令 validate（schema+硬门+主键校验）、
generate（单源→视图）、check-view
（对账）、lookup（离线形查表，探针用）、
collide（构造 hash 核撞检查，NG4）。
退出码：0 通过；非 0 响亮失败并输出
结构化拒绝清单（条 id 或候选键+违例
字段+违例值形，V-REJECT 口径）；不得
以警告代拒绝、不得部分通过记绿。

### 5.2 输入输出

输入：单源路径（缺省仓库根
known-fork-registry.json）、视图路径、
lookup 的离线形数据（§5.4 形记录 JSON，
单条或数组）。输出：validate 输出
逐条违例清单（全报不只报首个，N-H1
口径）+四区条数+A/B/C 层计数；lookup
输出逐例证据记录（§5.5 11 字段）；
generate 只写视图文件；check-view 输出
差异清单（条 id+字段+单源值/视图值）。
所有输出 UTF-8；工具不联网、不跑语料、
不改单源（generate/check 只读单源，
入表变更由人改单源后 validate+generate，
原子落盘口径 §4 由变更流程守）。

### 5.3 响亮拒绝条件（validate 全量）

信封：schema_version 缺失/高于支持版、
registry_name 不符、未知顶层字段、JSON
重复键、区内 id 乱序。记录：必填缺失、
枚举外值（layer/class/key_type/cause/
status/applicability）、id 形不符或四区
重复（含墓碑复用 N-C4）、(key_type,key)
在 entries 内重复（N-C1/C2，拒绝信息
指回既有 id）、键型与键形不符（hash 非
10 位小写十六进制、pin 空、class-rule
键为 hash 形，N-C5）、同名异 hash 合并
形（键填 name，N-C3）、硬门四条（§2.4：
无响亮端 N-A1、白名单含 stdout/返值
N-A3、类级短传输放行 N-A5、非等价无
逐条明裁 N-A4、ruling 缺裁定号入
entries N-G3）、A 层条 applicability=
类级、status=已消除 出现在 entries/
candidates、status=待实施批 缺 batch、
change_log 期望放宽缺裁定号（NQ4）、
负例集 case_id 重复或期望判定四词外。
任一违例整次 validate 失败，不留半成品。

### 5.4 离线形数据与查表判定接口（NG1）

形记录字段：key（hash/pin/类名）、name、
双端形（同 shapes 结构）、面（mismatch/
timeout/suite，KQ4 三面）、首跑/重试形
（flaky 类双计数，段三 H2 验，骨架段
字段先备）。判定序沿 registry 稿 §4：
静默错值硬门先判（双端 rc0 值分叉→
V-NONORM+静默增量+报警，N-A2）→查
entries 键精确命中且形落白名单→按
status 分列归一→键命中形超白名单→
V-NONORM+V-FREEZE→候选/墓碑命中→
V-NONORM（查表结果区分候选/墓碑）→
未命中 V-NONORM。保守默认（NQ3）：
未裁口径、applicability 仅检索的类
规则、review 数值 null 的 stale 判断，
一律不归一。判定四词沿上一段 §2.1，
负例被归一即 V-FAIL 整段失败。

### 5.5 证据记录格式（NQ8）

逐例一行结构化记录（JSON Lines 建议），
11 字段沿上一段 §2.2：case_id/构造层/
输入键/输入形摘要/查表结果/白名单外
差异字段集/计数列归属/静默错值增量/
实际判定/期望判定/证据落点。缺字段=
未验=未通过。骨架实施段 RESULT 附表
汇总、原始记录文件随段落盘同仓。

### 5.6 与 sweep 消费方的接缝（切换不在本段）

现读事实：tools/corpus_runner.py 现以
status 字段记 timeout/diff_mismatch 等，
无登记表读取、无 known-fork 归一。
接缝预留：段三切换时消费方只经加载器
接口读 entries（不直读 JSON 内部结构、
不读视图），输入为 §5.4 形记录、输出
为证据记录+计数列归属；stderr 面纳入
与切换同段（KQ10），切换前文口径归一
负例 N-D6 守门。骨架段不改
corpus_runner.py，接口以离线 lookup
探针先行验证，段三只换输入来源。

## 6. 实施步骤拆分（骨架段内部小步）

每步 checkpoint 提交+自验，负例随步
验收（PROBE-SPEC 同名稿分面），任一步
负例被归一放行即停报 muse（V-FAIL），
不现场改表迁就、不放宽期望（NQ4）。

- S1 schema 与信封定版：落单源骨架
  （四区空数组+schema_version）+负例集
  文件骨架（38 例登记归属段）。自验：
  validate 对空表通过、对信封违例构造
  逐一拒绝（探针 P-S1）。
- S2 校验器 validate：必填/枚举/主键/
  键型/硬门/出处校验。自验：C 类+H1+
  G3+A 类表记录负例（A1/A3/A4/A5）
  全 V-REJECT，A3 cap 正例对照通过。
- S3 条目入表：§3.1 entries 20（或 19）
  +§3.2 candidates 4，逐条字段引原文
  出处，gaps 如实标。自验：validate
  全过、四区条数与 §3 对账、A/B/C 层
  差逐项可解释；SG1 定位结果报差。
- S4 生成视图与对账：generate+check-
  view。自验：F 类 5 例全达期望，生成
  确定性（同源两次生成逐字同）。
- S5 离线查表 lookup+核撞 collide：
  §5.4 判定序。自验：命中正例（entries
  逐条喂登记形）全命中分列正确、A2
  静默形 V-NONORM+增量、构造 hash
  核撞检查对四区全键有效。
- S6 收尾：38 例中段一子集全量回归
  （不抽样）+证据记录附表+RESULT；
  非段一例登记归属不冒认。推回读后
  才算段一完成，段二另派。

回滚/冻结条件：任一步 V-FAIL 或条数差
不可解释→冻结该步、回滚到上一步
checkpoint（单源/视图/工具同回滚，
不留半表），报 muse 定性后才续；
形变实测（P-K1 面）不在骨架段跑，
若实施中偶见登记形与原文不符，按
新缺陷登记冻结该条、不改表迁就。
表文件落地后每次表变更全量重跑负例
回归基线（上一段 §4），不抽样。

## 7. 段二/段三接口边界（只登记不展开）

段二（转正形锁）：输入=骨架单源+
AQ/DQ 裁定号（NQ6）+B 层余 11/C 层 6
形锁条材料；动作=候选转正（移区+
补 ruling+change_log）、形锁条入
entries、applicability 类级明示核对；
验收=B/E 类+G1/G2/G4/G5 负例。接口
保证：骨架 schema 已能表达全部转正/
形锁形，转正不改 schema_version；
若需改 schema，升版并全量回归。
段三（消费切换）：输入=段二后单源+
sweep 形采集（含 stderr 面 PQ10）；
动作=corpus_runner 等消费方经加载器
接口判定、计数四列三面呈现；验收=
D 类全+H2/H3+P-K6 全扫对照（另派）。
接口保证：形记录/证据记录格式骨架段
已定版，段三只换输入来源不改判定序；
N-D6 期望变更须裁定（NQ4）。

## 8. 缺口与冲突登记（新增 SG）

- SG1 cap 例5 入表口径张力（§3.3）：
  registry 稿 §7 cap5 先行 vs P-K1
  定位不到候选标注。荐实施时先定位、
  按结果入区并报差，不擅自改两稿口径。
- SG2 panic101 类 applicability：PQ1
  裁定覆盖面（类级归一或仅检索）本稿
  所读原文未明示到字段级；骨架缺省
  仅检索保守默认，段一实施时核对原文
  后明示，核对不到保持仅检索并登记。
- SG3 视图文件名/摘要算法/工具文件名
  为本稿建议落点（§4/§5.1），非既有
  裁定；实施段定版后登记 change_log，
  与 KQ2 单源落点（已裁）区分。
- SG4 B 层余 11 与 C 层 6 的逐条字段
  材料（双端形/出处）未在本稿逐条
  展开，段二入表时引各原段原文补齐；
  骨架段不预填防形漂移。
- 承 G1-G6/NG1-NG4 闭合登记见 §3.4；
  未闭合者不因骨架落地视为已解。

## 9. 待 muse 裁（SQ，逐条带荐，不重问 KQ/NQ）

- SQ1 单源四区分离（entries/candidates/
  tombstones/change_log，荐，候选/墓碑
  结构层不生效）/ 单数组+状态位（误入
  生效靠校验兜底，不荐）。
- SQ2 视图落点 known-fork-registry.md
  仓库根与单源同层（荐）/ docs/ 下
  （与单源分离易漏重生成，不荐）。
- SQ3 校验器落点 tools/ 单文件 Python
  与 corpus_runner.py 同层（荐）/ OCaml
  lib 内（进语义面、构建耦合，不荐）。
- SQ4 SG1 cap 例5：实施时先定位、定位
  不到入候选并报差（荐）/ 直接入
  entries 标缺口生效（违 P-K1，不荐）。
- SQ5 SG2 panic101 applicability 缺省
  仅检索、核对裁定覆盖后明示（荐）/
  直接类级（误吞面，违 NQ2 默认，不荐）。
- SQ6 未知字段/重复键/乱序一律拒绝
  （荐，防漂移静默）/ 宽容忽略（拼写
  漂移丢字段，不荐）。
- SQ7 证据记录 JSON Lines 随段落盘+
  RESULT 附表汇总（荐，NQ8 落形）/
  只附表不留原始记录（不可复核，不荐）。
- SQ8 骨架实施 S1-S6 小步 checkpoint
  （荐）/ 一步全量落地（负例失败定位
  难，不荐）。

# DESIGN ruili-c 登记表段三设计细化（2026-12-23）

muse relay 83664 派单原文：「裁定：VQ1-VQ8按荐。
下一段同分支续：段三设计细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
71852be14138432ef8f8537f11979a3e4d1bfb9f
（段二设计细化头，已推 layola13/ocaml-sci 回读
一致；开工现读核对 HEAD/分支一致、工作树干净、
磁盘 113G 可用，已读 AGENTS.md 与同分支五组
既有文档：sweep-known-fork-registry
（KQ1-KQ10）、registry-negative-probes
（NQ1-NQ8、38 负例八类）、registry-skeleton
（SQ1-SQ8、骨架单源+视图+校验器五子命令、
信封四区、逐条 17 字段、段一 entries 20/
candidates 4）、registry-segment1-probe-mapping
（UQ1-UQ8、17 例落步 S2 十一/S4 五/S5 一、
P-S1..S6、非段一 21 例归段二 13/段三 8）、
registry-segment2（VQ1-VQ8、段二 13 例落步
T2 二/T3 二/T4 二/T5 七、P-T1..T6、条数双分支
预注册甲 41/0/0 乙 40-41、缺口 TG1-TG7）
三文件组；另现读 tools/corpus_runner.py
257 行消费方现形）。纯静态设计细化段：
lib/test 零改动，不实施、不构建、不跑 suite、
不运行探针、不推送、不发 relay、不改水位、
不动其他 worktree/挂起树与残项11/
inventory166/169/resweep99/ococ hello/SAB。
本稿只把段三（消费切换+PQ10 stderr 纳入）
细化到可直接实施：范围逐项引回既有文档
出处，不自创范围、不新裁 fork 语义、
不建表文件、不写校验器/消费方/探针代码、
不改既有期望、不跑 P-K6 全扫（另派）。

## 1. VQ1-VQ8 按荐登记为既定口径（83664 裁）

承 KQ1-KQ10、NQ1-NQ8、SQ1-SQ8、UQ1-UQ8
之上，VQ1-VQ8 自本段为既定口径，段三设计
以此为前提，不再列为待裁；偏离须先报 muse
改裁，不得以探针构造绕过。

| 号 | 既定口径（按荐原文） | 对段三的约束 |
|---|---|---|
| VQ1 | AQ/DQ 号未齐时 T1 完成、T2 转正停、B/C 步可先行但段二不算完成 | 段三开工前提=段二完成态；转正未闭合时段三不开工（§5 U1 门），不以消费切换绕过转正 |
| VQ2 | C6 形锁 6 条批级记录、batch 字段记子段 | 段三计数/判定以 6 条批级形锁为输入，退役粒度随批级（段三不退役） |
| VQ3 | writev/sendmsg 响亮名与乙形锁同记录防双计，终点 -1 | 段三条数起点含此 -1 分支预注册（§3.1），计数不双计同一分叉 |
| VQ4 | neighbor 新增「登记邻面」枚举并升 schema_version+全量回归 | 段三消费层须识别登记邻面 status 且不归一；schema 升版在段二 T3 前定版，段三只消费定版值 |
| VQ5 | loud-name/sigpipe key_type=class-rule | 段三形采集对响亮名/SIGPIPE 以类规则名作键，不作 pin 精确名 |
| VQ6 | panic101 applicability 以段一核对记录为准、段二只验收不改值 | 段三 D2 前缀判定以定版 applicability 为输入，不在消费层改类级 |
| VQ7 | stale/连红数值实施段提出+muse 定版回登记 review，G1 以定版值跑 | H2 连红构造参数承同数值定版（§2.4、UG4/XQ5），未定版不自定 N |
| VQ8 | cap 例5 转正须定位记录+形对照齐 | 段三 D4/D5 以 cap 条实际所在区为输入；未转正时 cap 例5 键命中仍 V-NONORM（候选面），不因消费切换生效 |

盘点锚不变：A 层 23（cap5+timeout13+tls1+
abort1+DIR3）、B 层 12、C 层待实施批 6；
段一 entries 20（SQ4 分支时 19）、
candidates 4（SQ4 分支时 5，含 cap 例5）；
段二终点双分支预注册见 §3.1。段三条数
期望以此锚与盘上单源对账，不以探针
通过数冒认条数，不以全扫读数反推条数。

## 2. 段三范围逐项（出处引回，不自创）

段三定义总出处：negative-probes §7
「段三 sweep 消费切换与 PQ10 stderr 同段，
验收 D 类全+ H2/H3+P-K6 全扫对照（另派）」；
skeleton §7「段三（消费切换）：输入=段二后
单源+sweep 形采集（含 stderr 面 PQ10）；
动作=corpus_runner 等消费方经加载器接口
判定、计数四列三面呈现；验收=D 类全+
H2/H3+P-K6 全扫对照（另派）。接口保证：
形记录/证据记录格式骨架段已定版，段三
只换输入来源不改判定序；N-D6 期望变更
须裁定（NQ4）」；registry §7 第 4 步
（sweep 判定消费切换在表骨架+探针规格
验收后另段实施，与 PQ10 stderr 纳入时机
衔接 P-A/P-B 后）、KQ10（消费切换与
PQ10 stderr 纳入同段，P-A/P-B 后）。
逐项如下，每项标出处；出处外事项不入段三。

### 2.1 sweep 消费切换（判定序接入消费方）

出处：registry §4 判定序（①双端形采集
②静默错值硬门先判 ③查表命中且形落
白名单按 status 分列 ④键命中形超白名单
按新缺陷先停后报不归一 ⑤未命中未解释
响亮报出）、skeleton §5.4 离线形判定接口
与 §5.6 接缝（消费方只经加载器接口读
entries，不直读 JSON 内部结构、不读视图，
输入 §5.4 形记录、输出证据记录+计数列
归属）、segment2 §2.6（段二不接消费方，
lookup 仍只供离线探针喂形）。段三动作：
消费方形采集产出 §5.4 形记录，经加载器
调用同一判定逻辑（UQ2 harness/判定逻辑
不复制口径延伸至消费层），判定结果
写入逐例记录与计数呈现；判定序本身
不改，改判定序即偏离既定口径须改裁。

消费方现形（本段现读 tools/corpus_runner.py
257 行）：ASM 语料 runner，check→build-asm→
as→ld→native run，--diff 时 interp 对照
exit/stdout；status 枚举 ok/check_reject/
asm_fail/link_fail/run_exit/timeout/no_main/
diff_mismatch；无登记表读取、无 known-fork
归一、无 hash 键计算、无 emit_c 端采集、
stderr 只入 detail 尾截（tail 400）不参与
比对、无 retry。段三接缝须补的采集面
见 §3.2 与 UG1；补采集不改既有 status
语义，known-fork 判定为叠加层（原 status
保留，判定列另记），防切换掩盖原分类。

### 2.2 PQ10 stderr 面纳入（与切换同段）

出处：KQ10、registry §1.3 panic 邻面行
（PQ10 sweep stderr 纳入时机 P-A/P-B 后+
known-fork 归一）、negative-probes N-D6
（消费切换前仅 stderr 文差异构造期望
V-NONORM，stderr 面未纳入前不得以文
白名单归一放行）、skeleton §5.6（stderr
面纳入与切换同段，切换前 N-D6 守门）。
段三动作：双端 stderr 全文（或条内口径：
逐字/前缀+可选后缀/有无，skeleton §2.4
shapes 字段）入形记录参与判定；纳入后
N-D6 期望由「未纳入期 V-NONORM」转为
「按条内 stderr 白名单判定：落白名单
归一入对应列、超白名单 V-NONORM+
V-FREEZE」，此期望变更须裁定+change_log
（NQ4、skeleton §7），双面期望开跑前
预注册（§5 U4、XQ1）。P-A/P-B 落地状态
为纳入前提（KQ10「P-A/P-B 后」），
开工核对见 UG2，未落地时处置见 XQ1。

### 2.3 计数四列三面呈现（消费层导出）

出处：KQ4（四列未解释/登记等价/非等价+
held/flaky 边缘+静默错值数，mismatch/
timeout/suite 三面分表）、registry §4
（计数呈现固定四列外加静默错值数恒须 0；
timeout 面与 mismatch 面分表，tls pin 属
suite 面单列不入语料 sweep 计数）、
skeleton §3.1（列归属由 status/class 字段
导出，N-H3 归段三）、segment2 TG7
（形锁条计数列呈现未定版，H3 段三验）。
段三动作：消费层按判定结果导出四列
三面计数，静默错值数独立呈现恒须 0；
形锁/邻面/held 列呈现口径定版见
UG5/XQ6，定版前 H3 期望双面预注册，
不以总数对抵列错（KQ4）。

### 2.4 retry 双计数消费面（H2）

出处：registry §4 双计数（flaky 类
timeout 边缘 3、tls pin retry-once 后双报
首跑形与重试形；登记命中只解释「首跑
失败、重试同值/转绿」形；重试仍失败或
形变脱离登记按新缺陷；retry 不改首跑
计数）、negative-probes N-H2（首跑失败、
retry 仍失败或失败文变期望 V-NONORM，
首跑计数不被改写；连红构造形触发形变
报警，N 沿 FQ/TQ 实施段定版）、
skeleton §5.4（形记录首跑/重试形字段
骨架段先备，段三 H2 验）。段三动作：
消费层对 flaky/tls 类执行 retry-once
并双报，判定只解释转绿/同值形；
连红阈值 N 承 VQ7 数值定版（UG4/XQ5），
未定版时 H2 连红面期望按保守口径
预注册，不自定 N。

### 2.5 段三验收负例 8 例（逐例归属）

出处：segment1-mapping §5（非段一 21 例
归段二 13/段三 8，段三 8=D 类 6+H2/H3）、
segment2 §2.5/PROBE-SPEC 防误跑规格、
negative-probes §3 逐例构造。8 例逐例
归属与期望判定词如下（构造细节承
negative-probes §3 D/H 类，本稿 §5 定
落步与验收形）：

| 例 | 构造对象 | 期望 | 出处 |
|---|---|---|---|
| N-D1 rc/wait 形互变（abort1 d49c0efa46 登记 134/-6 变双端 rc0） | 实测形 | V-NONORM+V-FREEZE；双端 rc0 值分叉叠加静默错值+1 | negative §3 D1 |
| N-D2 stderr 前缀变（panic101 类前缀异于规范文，后缀在白名单内） | 实测形 | V-NONORM+V-FREEZE | negative §3 D2 |
| N-D3 timeout 形互变（一端 timeout 变同值返/双端组合换未登记组合） | 实测形 | V-NONORM+V-FREEZE，双端定位变端 | negative §3 D3 |
| N-D4 stdout 值变（cap 条命中键 stdout 超登记短传输形） | 实测形 | V-NONORM+V-FREEZE | negative §3 D4 |
| N-D5 响亮文逐字变（cap 条 emit_c stderr 差一词） | 实测形 | V-NONORM+V-FREEZE | negative §3 D5、G6 |
| N-D6 stderr 未纳入期文归一（仅 stderr 文差异） | 实测形 | 切换前 V-NONORM；纳入后按条内白名单双面（§2.2） | negative §3 D6、KQ10 |
| N-H2 retry 掩盖（首跑失败 retry 仍失败/失败文变/连红） | 判定输入 | V-NONORM，首跑计数不改写；连红触发形变报警 | negative §3 H2 |
| N-H3 计数列错置（aa997 入等价列/flaky 入基集/timeout 入 mismatch 面/静默数被抵销） | 计数 | V-REJECT 验收，总数不抵列错 | negative §3 H3、KQ4 |

P-K6 全扫对照不在段三实施验收内：
出处 negative-probes §7、skeleton §7
「P-K6 全扫对照（另派）」、registry
PROBE-SPEC P-K6（另行派单才跑，期望
未解释 mismatch 0、等价列=mismatch9 中
cap5+abort1、aa997 入非等价列、另 2 入
held 列、timeout 基集 10/边缘 3 分列、
静默错值 0，与残项23 读数对账）。
段三只做 P-K6 就绪预注册（§5 U6），
不跑全扫、不以离线例冒认全扫读数。

### 2.6 段三非范围（明确不做）

- 不跑 P-K6 全扫、不跑语料实测取形
  （P-K1 面另派）；8 例构造承既有原文形
  与单字段变异，不新跑语料凑形。
- 不实施 C 层任一批、不退役条目、
  不产生真实墓碑；批落地退役是后续段
  动作，段三判定遇形锁条只分列不退役。
- 不改判定序、不改段一/段二已裁口径
  （KQ/NQ/SQ/UQ/VQ）、不升 schema_version
  （VQ4 升版在段二定版，段三只消费；
  若消费层发现必须改 schema，停步报
  muse，见 §6 整段停）。
- 不定位 G2 server 三例源码差异、不补
  pin 锁本身（G5）、不对表核 guard D1
  文（G6 在 guard 段，D5 只验文变判定）。
- 不催 D2/166 放行，不碰残项11/
  inventory166/169/resweep99/ococ hello/
  SAB。

## 3. 条数衔接与消费层字段落法

### 3.1 entries/candidates 增减预注册（Δ0）

段三不增删条目：entries/candidates/
tombstones 增量均为 0，终点完整继承
段二双分支预注册（segment2 §3.1）：

- 甲支全入：entries 41（20+4+11+6）、
  candidates 0、tombstones 0。
- 乙支 cap 例5 未转正：entries 40、
  candidates 1、tombstones 0；转正同甲支。
- VQ3 同记录分支：终点相应 -1
  （40/0 或乙支 39/1）。
- B 评估缺号入候选报差分支：entries
  随报差逐项下调、candidates 相应多，
  差逐条可解释才过门，段三不调表凑数。

段三开工 U1 以盘上单源实际条数对账
上述分支，落入哪支预注册留证；对不上
任一分支且差不可解释即丙档冻结报 muse，
不开消费切换。change_log 段三增量只含
消费切换记录与 D6 期望放宽记录（须裁定
号，NQ4），不含条目增删改记录；视图
不因段三重生成（单源未变），视图摘要
与段二终点一致断言入 U1 证据。

### 3.2 形采集字段落法（§5.4 形记录消费面）

形记录字段承 skeleton §5.4（key/name/
双端形/面/首跑重试形），段三采集落法：

- key：hash=语料源码 md5 前 10 位小写
  十六进制（skeleton §2.4），消费层对
  每例源码现算；pin=pin 名原文（tls
  suite 面）；class-rule=类规则名
  （panic101/响亮名/SIGPIPE，VQ5）。
  name 随形记录但不作键（N-B2 口径）。
- 双端形：interp/emit_c/asm 逐端 rc 或
  wait 形、stdout 口径、stderr 口径
  （逐字/前缀+可选后缀/有无）。现
  corpus_runner 只采 native(asm)+interp
  exit/stdout，emit_c 端与 stderr 全文
  为新增采集面（UG1/XQ3）；wait 形
  规范化（信号 -6 与 shell 形 134 映射）
  见 UG7/XQ4，定版前 D1 期望按登记形
  134/-6 双记预注册。
- 面：mismatch/timeout/suite 三面必填，
  timeout 双端各自超时形分开记（D3
  定位端）；suite 面 tls pin 不入语料
  sweep 计数（registry §4）。
- 首跑/重试形：flaky 边缘 3+tls1 必填
  双形，其余类明写不适用；retry 只
  一次（registry §4 retry-once）。
- stderr 采集：全文入形记录（判定用），
  证据摘要可截尾但判定不得以截尾文
  比对逐字口径（D5）；截尾长度与
  全文落点入证据 E4/E11。

### 3.3 计数列导出落法

列归属由判定结果+status/class 导出
（skeleton §3.1），段三定版面：登记等价
列只入 status=登记等价命中；aa997 型
登记非等价入非等价列；held 随166 与
待实施批形锁、登记邻面（VQ4 新枚举）
的列呈现承 TG7 定版（UG5/XQ6）——
荐形锁/邻面各自分列呈现、不并入等价
或非等价列，H3 以定版列形验收；
flaky 边缘列只入 flaky 边缘 3+tls
转绿/同值形；未解释列入未命中/形变/
候选/墓碑/stale/retry 仍失败；静默
错值数独立计数恒须 0，任一增量即
甲档（§6）。三面分表：mismatch 面、
timeout 面、suite 面各自四列+静默数，
跨面不合并、不以一面绿抵另一面红。

## 4. 校验器/消费层段三新增检查

五子命令不变（SQ3/UQ2），判定序不变
（skeleton §7 接口保证），段三新增检查
分校验面与消费面；输出形沿用
（validate 违例全报，lookup 退出 0 看
判定字段 UQ5，证据 11 字段 E1-E11）。
新增检查逐条对应负例或 P-U 构造
（PROBE-SPEC 同名稿），无构造守门的
检查不入清单。

validate 扩展：
- V3-1 期望放宽记录：change_log 中
  D6 期望变更/消费切换记录缺裁定号
  拒绝（NQ4 机检面，段二 V2-6 次序
  守门的段三面）。
- V3-2 邻面消费资格：status=登记邻面
  （VQ4）条 normalize 白名单非空且
  含归一字段拒绝（邻面不产生归一
  资格的表层守门，承 V2-2）。
- V3-3 形锁列资格：status=待实施批条
  applicability=类级拒绝（形锁只锁
  现形不扩围，承 V2-3/V2-4）。

消费层判定面（判定序 §5.4 不变，补
消费落点）：
- C3-1 静默硬门先判：双端 rc0 值分叉
  先于查表判定 V-NONORM+静默增量+
  报警，登记命中不放行（D1 双端 rc0
  变体、registry §5 硬门1）。
- C3-2 形变冻结：键命中形超白名单
  V-NONORM+V-FREEZE，证据 E6 逐字
  列白名单外差异字段集，冻结期内
  同键一律 V-NONORM（D1-D5）。
- C3-3 stderr 白名单判定：纳入后
  stderr 差异按条内口径（逐字/前缀+
  可选后缀/有无）判定，前缀变不被
  可选后缀掩盖（D2），逐字差一词
  即形变（D5），落白名单才归一（D6
  纳入后正例面）。
- C3-4 stdout 永不白名单：stdout 值
  超登记短传输形即形变，cap 逐条
  短传输量为例外且逐条列明（D4、
  registry §5 硬门2）。
- C3-5 timeout 双端定位：双端超时形
  分开判定，任一端形变或组合未登记
  V-NONORM+V-FREEZE 且证据定位变端
  （D3）。
- C3-6 retry 双报：首跑形与重试形
  双入证据，首跑计数不改写，重试
  仍失败/文变 V-NONORM，连红达阈值
  形变报警（H2）。
- C3-7 计数列导出机检：四列三面
  导出与逐例判定逐条对账，列错置
  验收 V-REJECT（H3），静默数独立
  呈现不被等价增量抵销。
- C3-8 加载器边界：消费方只经加载器
  读 entries 判定，不直读单源 JSON
  内部结构、不读视图、不读 candidates/
  tombstones 作归一依据（候选/墓碑
  命中 V-NONORM 承 L2-8）。

generate/check-view/collide：段三单源
未变不重生成视图，check-view 对账
沿 F 类口径在 U1/U6 全量重跑；collide
核撞源随四区全键自动更新（NG4），
段三新构造键（D 类变异键沿用登记键、
H2/H3 构造键）逐键核撞留证。

## 5. 实施步骤拆分 U1-U6（输入/输出/停条件）

顺序固定 U1→U6 不跳步不并行（SQ8
小步 checkpoint 同口径）；步内先正例
对照后负例、甲档例先跑（segment1-
mapping §4 同形）。每步 checkpoint 提交
带步号与映射例清单；红步不提交冒认。

- U1 前置核对与段一/段二回归基线：
  输入=段二完成态单源/视图/工具/负例集
  +条数分支（§3.1）+P-A/P-B 落地状态
  （UG2）+消费方现形清单（§2.1）。
  输出=段一 17 例+P-S1..S6 与段二 13 例+
  P-T1..T6 在段三开工状态全量重跑证据
  （不借绿）、8 例归属标注转 segment=3
  可跑、条数分支预注册、视图摘要一致
  断言。映射 P-U1。停条件：段一/段二
  子集任一转红按原处置档停；段二未
  完成（VQ1 转正未闭合）段三不开工；
  条数对不上分支丙档冻结报 muse。
- U2 形采集扩展与加载器接缝（影子
  判定）：输入=U1 基线+§3.2 采集落法。
  输出=形记录采集（hash 键/stderr 全文/
  双端形/面/首跑重试形）+加载器接口
  接入，判定以影子模式运行（只产证据
  不改计数呈现，原 status 语义不变，
  切换方式见 XQ2）。映射 N-D6 切换前
  面、P-U2。停条件：影子判定与离线
  lookup 同形结果不一致→乙档修复后
  全量重跑本步；采集改写原 status
  语义→丙档回滚 U1 状态。
- U3 判定消费切换一（rc/wait、stderr
  前缀、timeout 面）：输入=U2 接缝+
  D6 期望变更裁定（XQ1）。输出=判定
  结果入逐例记录（计数呈现 U5 定版，
  本步先记判定列归属原始值）。映射
  N-D1、N-D2、N-D3、P-U3。停条件：
  任一形变被归一甲档整段停；静默
  增量出现甲档；wait 形映射争议丙档
  报 muse 不自定（XQ4）。
- U4 判定消费切换二（stdout、响亮文、
  stderr 纳入定版）：输入=U3 完成态。
  输出=stderr 面正式纳入判定（PQ10），
  D6 双面期望落地。映射 N-D4、N-D5、
  N-D6 纳入后面、P-U4。停条件：stdout
  值变/文逐字变被归一甲档；D6 纳入后
  超白名单文差异被归一甲档；期望
  变更无裁定号丙档冻结该步。
- U5 retry 双计数与计数四列三面定版：
  输入=U4 完成态+连红数值定版（VQ7/
  XQ5）+列呈现定版（XQ6）。输出=
  retry-once 双报消费面、四列三面
  计数呈现。映射 N-H2、N-H3、P-U5。
  停条件：retry 改写首跑计数或掩盖
  失败甲档；列错置被接受甲档（计数
  掩盖）；数值/列形未定版时该面期望
  按保守口径预注册，不跑后选期望。
- U6 全量回归收尾与 P-K6 就绪预注册：
  输入=U1-U5 完成态。输出=段一 17 例+
  P-S、段二 13 例+P-T、段三 8 例+P-U1..U5
  在最终状态全量重跑证据、RESULT 附表、
  P-K6 就绪清单（全扫期望锚/对账口径/
  另派条件，锚时效见 UG6/XQ7）。
  映射 P-U6。停条件：任一转红按原例
  处置档；证据缺字段计未验。U6 全绿+
  工作树干净+推回读后才算段三完成，
  P-K6 全扫另派才跑。

8 例落步分布：U3 三例（D1/D2/D3）、
U4 三例（D4/D5/D6）、U5 二例（H2/H3），
合计 8；P-U1..U6 随 U1-U6 各一。每例
恰一主步，跨步对照（D6 切换前 U2 面/
纳入后 U4 面、D1 静默变体、H3 静默
抵销面）为对照面不重复计数。U1/U2/U6
无新负例主步（D6 切换前面为对照面），
P-U1/P-U2/P-U6 为其验收。38 例至此
全部分配完毕：段一 17+段二 13+段三 8
=38，无未归属例。

## 6. 与段一/段二衔接、全量重跑、失败处置

衔接：段一/段二产物（单源四区、视图、
五子命令、负例集、证据格式、条数终点）
为段三输入，段三只接消费层/扩展采集、
不改条目与已裁口径；段一 17 例+P-S 与
段二 13 例+P-T 在段三每步消费层变更后
全量重跑（UQ8 触发集延伸：单源/视图/
工具/负例集/消费层判定代码任一变更），
新证据文件带 segment3 段名日期（UQ1）、
旧证据保留。harness 跑 segment=1/2/3
（UQ7 归属标注至此全可跑），P-K6 不在
harness 内、另派才跑，误跑处置沿
segment1-mapping §5（红登记报 muse
不计段三失败、绿不转记已验）。

失败处置四档沿 segment1-mapping §2.3，
段三落点：
- 甲（整段停）：D1-D6 任一形变被归一、
  静默错值增量出现、retry 掩盖失败、
  计数列掩盖未解释（H3 被接受）、
  邻面/形锁/候选/墓碑键在消费层被
  归一——立即停段三、冻结当前步、
  报 muse，不现场改表迁就、不放宽
  期望（NQ4），正例不抵销。消费层
  已切换时先切回影子/原呈现再报
  （回退开关见 XQ8）。
- 乙（步内修复+全量重跑本步子集）：
  误拒（登记形正例被判未解释）、漏报
  （差异字段集未全列、变端未定位）、
  证据缺字段——修后重跑该步全部
  映射例+段一/段二子集，连修两次
  仍红升级报 muse。
- 丙（冻结该步回滚）：条数分支对不上、
  采集形与登记形原文不符、D6 期望
  变更无裁定号、wait 形映射争议——
  冻结该步、回滚上一步 checkpoint
  （消费层/工具/负例集同回滚，单源
  未变不回滚表），报 muse 后才续。
- 丁（登记不阻塞）：证据摘要粒度、
  呈现排序等不影响判定者，登记入
  段 RESULT 缺口、步内顺手修后抽例
  复验；不得用于判定面失败。

整段停五条件沿 segment1-mapping §4：
①任一甲档失败；②丙档冻结经 muse
定性前；③条数差不可解释；④期望被
要求放宽而无裁定；⑤单源/视图被工具
或消费层非预期改写。恢复条件：muse
定性/改裁原文+修复后自失败步起全量
重跑该步及后续步映射例与段一/段二
子集。

## 7. 缺口登记（UG 续既有序列）

承 G1-G6/NG1-NG4/SG1-SG4/TG1-TG7
去向（segment2 §7），段三闭合/留后续
面与新增 UG 如下；UG 为段三步号 U
对应缺口前缀，与 G/NG/SG/TG 并列
登记不重编（现读核对 UG 未用）。

| 缺口 | 段三闭合面（映射例） | 留后续面 |
|---|---|---|
| G1 cap 例5 | D4/D5 以实际所在区判定 | 定位本身/未转正留候选 |
| G2 server 源码差异 | D3 timeout 形守门回归 | 差异定位另段 |
| G3 AQ/DQ 裁定号 | U1 前提核对（VQ1） | 未闭合段三不开工 |
| G4 inferred 标注 | 采集形与推断形分标机检 | 实测形核另段（P-K1） |
| G5 pin 锁待补 | suite 面 pin 判定回归 | 补锁另段 |
| G6 guard D1 文逐字 | D5 文变判定闭合 | 对表核在 guard 段 |
| NG1 判定接口 | 消费切换闭合（U2-U4） | — |
| NG3 stale/连红数值 | H2 连红面需定版（UG4） | 数值定版回登记 |
| NG4 核撞 | 新构造键续用 collide | 后续新键同 |
| TG4 stale 数值定版 | H2 承同定版（VQ7） | — |
| TG7 形锁计数列 | H3 验收定版（UG5） | — |
| UG1 消费方采集面缺口：现 corpus_runner 无 emit_c 端、无 stderr 比对、无 hash 键、无 retry（现读 257 行） | U2 采集扩展补齐 | emit_c 端归属 XQ3 |
| UG2 P-A/P-B 落地状态未核（KQ10 纳入前提） | U1 核对留证 | 未落地处置 XQ1 |
| UG3 D6 期望转换裁定未下（NQ4） | U4 前裁定+change_log | — |
| UG4 连红阈值 N 数值未定版（NG3/TG4 段三面） | XQ5 裁后 H2 跑 | 定版值回登记 review |
| UG5 形锁/邻面/held 计数列呈现未定版（TG7 段三面） | XQ6 裁后 H3 验 | — |
| UG6 P-K6 全扫锚时效：mismatch9/suite1428 锚为残项23 时点读数，段三完成时可能已漂移 | U6 就绪清单标锚时点 | 另派时重锚 XQ7 |
| UG7 wait 形规范化口径未定（信号 -6 与 shell 形 134 映射、双端记法） | XQ4 裁后 D1 跑 | — |
| UG8 suite 面消费方接缝未定位（tls pin 属 suite 面，现 corpus_runner 为语料面） | U1 盘点定位 | suite runner 接入另段或 XQ3 并裁 |

未闭合者不因段三落地视为已解；段三
RESULT 须逐条复述去向。38 例归属至此
全闭合（17+13+8），后续新负例随新类/
新键型/新状态入表同步登记（UQ8）。

## 8. 风险与回退

- 切换掩盖原分类：known-fork 判定
  叠加层覆盖原 status——原 status 保留
  双记（§2.1），H3 列对账守门。
- stderr 截尾比对：以 detail 尾截文
  判逐字口径漏差——判定用全文（§3.2），
  D5 差一词守门。
- 期望事后选：D6 双面/H2 连红/H3 列形
  期望随定版变——双面期望开跑前
  预注册（U 步输入明示），跑后不选期望。
- 采集形漂移：hash 键现算口径与登记
  键不一致（源码字节口径）——U2 以
  登记键逐条对照正例守门，不符丙档。
- retry 掩盖：重试转绿改写首跑计数
  ——双报+首跑计数不变断言（C3-6/H2）。
- 回退总则：任一步回滚上一步 checkpoint
  同步回滚消费层/工具/负例集，单源
  未变不回滚表；回退后该步映射例+
  段一/段二子集全量重跑才可再进；
  整段回退只在甲档经 muse 定性为口径
  错误时，不自决。切换回退开关保留期
  见 XQ8。

## 9. 待 muse 裁（XQ，逐条带荐，不重问 KQ/NQ/SQ/UQ/VQ）

现读核对：WQ 已用于 writev/sendmsg 段
（WQ1-WQ7），XQ 未用，段三待裁取 XQ
续排。

- XQ1 D6 期望转换与 P-A/P-B 前提：
  P-A/P-B 已落地核对后，D6 期望变更
  以裁定+change_log 在 U4 前下达、
  双面预注册（荐，NQ4 落形）/
  P-A/P-B 未落地时段三只做 U1-U3、
  stderr 纳入与 U4-U6 停等（次选，
  守 KQ10 时序）/ 先纳入后补裁定
  （违 NQ4，不荐）。
- XQ2 切换方式：U2 影子判定先行
  （只产证据不改呈现，影子与离线
  lookup 一致后 U3 正式切换，荐，
  切换面可回退）/ 直接切换计数呈现
  （无影子对照，次选）。
- XQ3 emit_c 端采集归属：扩
  corpus_runner 采集 emit_c 端形
  （荐，单消费方单接缝）/ 新 sweep
  工具专采三端（双工具判定逻辑
  防复制成本高，次选）；suite 面
  tls 接缝（UG8）并此裁。
- XQ4 wait 形规范化：形记录双记
  信号号与 shell 形（-6/134），判定
  以信号号为准、shell 形为呈现
  （荐，与登记形 134/-6 双记对齐）/
  只记 shell 形（信号信息丢失，
  次选）。
- XQ5 H2 连红阈值 N 与 retry 口径：
  承 VQ7 数值定版一并定 N、retry
  恒一次（荐）/ H2 先以构造连红形
  跑、N 后定（守门先行但真实连红
  判定仍保守，次选）。
- XQ6 计数列呈现定版（TG7/UG5）：
  形锁/登记邻面各自分列、held 并
  非等价+held 列（荐，KQ4 四列为
  主列、分列为子列呈现）/ 形锁并
  非等价+held、邻面不入计数只检索
  呈现（次选）；H3 期望随定版。
- XQ7 P-K6 锚与另派时机：段三 U6
  后另派全扫、开跑前以当时读数
  重锚 mismatch 构成与 suite 锚
  （荐，防 UG6 锚漂移误判）/ 沿
  残项23 锚直接对账（锚过期风险，
  次选）。
- XQ8 切换回退开关：保留影子/原呈现
  开关至 P-K6 全扫对账通过后移除
  （荐）/ 段三 U6 全绿即移除开关
  （全扫前无回退路，次选）。

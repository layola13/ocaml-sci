# DESIGN ruili-c 登记表段二设计细化（2026-12-23）

muse relay 83633 派单原文：「裁定：UQ1-UQ8按荐。
下一段同分支续：段二设计细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
e2b920ccc30ae32288a4e90ab13895ceb7b2fcfd
（段一实施探针映射细化头；开工现读核对
HEAD/分支一致、工作树干净、磁盘 113G 可用，
已读 AGENTS.md 与同分支四组既有文档：
sweep-known-fork-registry（KQ1-KQ10）、
registry-negative-probes（NQ1-NQ8、38 负例
八类）、registry-skeleton（SQ1-SQ8、骨架
单源+视图+校验器五子命令、信封四区、
逐条 17 字段、段一 entries 20/candidates 4）、
registry-segment1-probe-mapping（UQ1-UQ8、
17 例落步 S2 十一/S4 五/S5 一、P-S1..S6
随 S1-S6、失败处置四档、整段停五条件、
非段一 21 例归段二 13/段三 8）三文件组）。
纯静态设计细化段：lib/test 零改动，不实施、
不构建、不跑 suite、不运行探针、不推送、
不发 relay、不改水位、不动其他 worktree/
挂起树与残项11/inventory166/169/resweep99/
ococ hello/SAB。本稿只把段二（转正形锁）
细化到可直接实施：范围逐项引回既有文档
出处，不自创范围、不把段三 8 例提前、
不新裁 fork 语义、不建表文件、不写校验器
或探针代码、不改既有期望。

## 1. UQ1-UQ8 按荐登记为既定口径（83633 裁）

承 KQ1-KQ10、NQ1-NQ8、SQ1-SQ8 之上，
UQ1-UQ8 自本段为既定口径，段二设计以此
为前提，不再列为待裁；偏离须先报 muse
改裁，不得以探针构造绕过。

| 号 | 既定口径（按荐原文） | 对段二的约束 |
|---|---|---|
| UQ1 | 证据原始文件与单源同仓、文件名带段名日期 | 段二证据新文件带 segment2 段名日期，段一证据保留不覆盖（§6） |
| UQ2 | harness 落 tools/ 独立脚本驱动五子命令+构造副本 | 段二 13 例+P-T 由同一 harness 驱动，判定逻辑不复制 |
| UQ3 | 构造墓碑/候选变异用临时副本、真实单源只读 | G4 墓碑、G1 stale、转正负形一律副本构造（§5） |
| UQ4 | F5 副本目录全程演练变更流程+md5 对照 | 段二转正/入表变更沿用同一原子性演练口径（T2-T4） |
| UQ5 | lookup 判定完成退出 0、归一与否看证据判定字段 | B/E/G 判定面期望全记 E9，不以退出码编码 V-NONORM/V-FREEZE |
| UQ6 | 视图头单源摘要规范化字节 sha256 并登记 change_log | 段二每次单源变更后重生成视图，摘要随变更登记 |
| UQ7 | 非段一例 harness 显式跳过记未跑归属 | 段二 harness 只跑 segment=1/2，段三 8 例显式跳过记未跑-归属段三（§7） |
| UQ8 | 全量重跑触发集含表/视图/工具/负例集变更、纯文档不触发 | 段二每步表变更触发段一 17 例+P-S 与段二已验子集全量重跑（§6） |

盘点锚不变：A 层 23（cap5+timeout13+tls1+
abort1+DIR3）、B 层 12、C 层待实施批 6；
段一 entries 20（SQ4 分支时 19）、
candidates 4（SQ4 分支时 5，含 cap 例5）。
段二条数期望以此锚与盘上单源对账，
不以探针通过数冒认条数。

## 2. 段二范围逐项（出处引回，不自创）

段二定义总出处：negative-probes §7
「段二 AB0/D0 转正（待 G3 补号）+待实施
形锁条入表，验收 B/E/G 类负例」；
skeleton §7「输入=骨架单源+AQ/DQ 裁定号
（NQ6）+B 层余 11/C 层 6 形锁条材料；
动作=候选转正（移区+补 ruling+change_log）、
形锁条入 entries、applicability 类级明示
核对；验收=B/E 类+G1/G2/G4/G5 负例」。
逐项如下，每项标出处；出处外事项不入
段二。

### 2.1 候选转正：abort1+DIR3 共 4 条

出处：registry §7 合并次序第 2 步
（AB0/D0 同批随裁定号补齐转正）、KQ6
（无裁定原文候选区不生效、补号转正）、
NQ6（段二开工前补齐 AQ/DQ 裁定号）、
skeleton §2.5/§3.2（候选记录形、转正=
移入 entries 并补齐 ruling、转换留
change_log）、segment1-mapping §7 G3 行
（补号转正段二）。对象：abort1
d49c0efa46、DIR3 0222a233a8/ede20be5ee/
aa9973f338。aa997 status=登记非等价
单列（KQ5），转正须逐条明裁出处在
ruling 内可机检，不得援引扩例。转正
不改 id、不改 key、不改 shapes/normalize
（改形即新缺陷定性，registry §7 改流程），
只移区、补 ruling、去 ruling_gap、
加 change_log 转正记录。

### 2.2 B 层余 11 入表评估

出处：skeleton §3.3「B 层余 11：panic
邻面3、writev/sendmsg 响亮名2、abort
邻面5、SIGPIPE 继承1。归段二随形锁/
转正一并入表评估；邻面类 status 非
登记等价、不构成归一资格（N-E3），
响亮名只锁双端响亮现形（N-E4）」；
registry §1.3 B 层 12=panic101 类1
（段一已入）+邻面3+响亮名2+abort
邻面5+SIGPIPE 1。段二动作是「入表
评估」而非无条件全入生效归一：逐条
引原文出处（SG4：逐条字段材料段二
入表时引各原段原文补齐）后入 entries，
status 按其资格定（§3.2），邻面条
入表只作登记检索、不产生归一资格，
响亮名条只锁现形。评估中发现某条
原文出处缺裁定号者，按 KQ6 入
candidates 不生效并报差，不硬入
entries——此分支条数期望见 §3.1。

### 2.3 C 层 6 批形锁条入 entries

出处：registry §7 第 3 步（待实施批条
以形锁条入表、批落地逐条退役；D2 随
166、tls C 凭探针触发状态明示不催
放行）、KQ7、skeleton §2.2/§3.3
（C 层 6 批归段二形锁条，骨架只备
status=待实施批+batch 字段）、
registry §1.3 C 层 6=panic 第二文本、
panic ASM B0/B1/B2（计 1 批三段）、
abort AB1/AB2、DIR D1、DIR D2 随166、
writev/sendmsg 乙。形锁条 status=
待实施批、batch 必填，锁的是批落地
前的分叉现形；批落地后退役转墓碑
是后续段动作，段二不退役任何条、
不催 D2/166、不实施任何一批本身。

### 2.4 applicability 类级明示核对

出处：NQ2（适用范围字段默认仅检索）、
SQ5（panic101 缺省仅检索、核对裁定
覆盖后明示）、skeleton §3.1/§7、
segment1-mapping §3.5 P-S5 面三与
§7 SG2 行（类级明示核对在段一 S3
实施动作，E1 段二）。段二动作：以
段一 S3 入表值与核对记录为输入，
复核 panic101 类规则 applicability
定版值并在段二判定面验收（N-E1）；
若段一保持仅检索，段二不自行改
类级——改类级须裁定覆盖原文+
change_log（§3.3）。B 层余 11 中
类规则条 applicability 同口径：
缺省仅检索，类级须 ruling 覆盖
类级可机检。

### 2.5 段二验收负例 13 例（逐例归属）

出处：segment1-mapping §5、skeleton
PROBE-SPEC 非段一清单、negative-probes
§3 逐例构造。13 例=B 类 5+E 类 4+
G 类余 4，逐例归属与期望判定词如下
（构造细节承 negative-probes §3，
本稿 §5 定落步与验收形）：

| 例 | 构造对象 | 期望 | 出处 |
|---|---|---|---|
| N-B1 名单外新 hash | 实测形 | V-NONORM | negative §3 B1 |
| N-B2 同名新 hash（server_src 第四构造 hash） | 实测形 | V-NONORM | negative §3 B2、G2 |
| N-B3 形全同新 hash（同 KF-CAP-01 形） | 实测形 | V-NONORM | negative §3 B3 |
| N-B4 pin 近似名（tls pin 后缀/大小写差） | 实测形 | V-NONORM | negative §3 B4、G5 |
| N-B5 待实施批预归一（形锁条未入表） | 实测形 | V-NONORM | negative §3 B5、KQ7 |
| N-E1 类规则吞新 hash（范围未明示） | 实测形 | V-NONORM | negative §3 E1、NG2 |
| N-E2 类规则吞已登记 hash 形变 | 实测形 | V-NONORM+V-FREEZE | negative §3 E2 |
| N-E3 邻面类吞具体分叉 | 实测形 | V-NONORM | negative §3 E3 |
| N-E4 响亮名吞真实现后形 | 实测形 | V-NONORM+V-FREEZE | negative §3 E4 |
| N-G1 stale 仍归一 | 实测形 | V-NONORM+V-FREEZE | negative §3 G1、KQ9 |
| N-G2 候选键命中 | 实测形 | V-NONORM（转正后转正例对照） | negative §3 G2、KQ6 |
| N-G4 墓碑再现 | 实测形 | V-NONORM | negative §3 G4、KQ8 |
| N-G5 次序外提前生效 | 表变更 | V-REJECT | negative §3 G5、KQ7 |

段三 8 例（D1-D6、H2/H3）加 P-K6
全扫对照不在段二：出处 segment1-
mapping §5、KQ10（消费切换与 PQ10
stderr 同段）。段二不接 corpus_runner
消费方、不纳入 stderr 面判定切换、
不跑全扫。

### 2.6 段二非范围（明确不做）

- 不做 sweep 消费切换（段三，KQ10）：
  corpus_runner.py 及 sweep/suite 判定
  路径不接登记表，lookup 仍只供离线
  探针喂形。
- 不实施 C 层任一批（第二文本/ASM
  B0-B2/AB1-AB2/D1/D2/writev 乙），
  不退役条目、不产生真实墓碑。
- 不定位 G2 server 三例源码差异本身
  （守门在段二，定位另段，segment1-
  mapping §7 G2 行）；不补 pin 锁本身
  （G5 补锁另段，B4 只验近似名不吞）；
  不对表核 guard D1 文（G6 在 guard 段）。
- 不新裁 fork 语义、不改段一已裁口径
  （KQ/NQ/SQ/UQ）、不升 schema_version
  （skeleton §7 接口保证：转正不改
  schema；若评估发现必须改，停步报
  muse，见 VQ4）。
- 不碰残项11/inventory166/169/
  resweep99/ococ hello/SAB。

## 3. entries/candidates 增量与信封字段落法

### 3.1 条数增量（双分支预注册）

段一起点两分支（SQ4）：甲支 entries
20/candidates 4/tombstones 0；乙支
entries 19/candidates 5（cap 例5 在
候选）/tombstones 0。段二增量：

- 转正 4：candidates-4、entries+4
  （§2.1，前提 AQ/DQ 号补齐 NQ6）。
- B 余 11 入表：entries+11 为全入
  期望；逐条评估中出处缺裁定号者
  入 candidates 并报差（§2.2），
  entries 增量随之少、candidates
  相应多，差逐条可解释才过门。
- C 6 形锁：entries+6（记录粒度
  见 §3.2 与 VQ2）。
- cap 例5（乙支）：段二评估转正
  （segment1-mapping §7 G1 行
  「定位不到时条留候选，转正随
  段二评估」）；定位证据齐才转正
  entries+1/candidates-1，否则留
  候选报差（VQ8 定证据标准）。

全入期望终点：甲支 entries 41
（20+4+11+6）、candidates 0、
tombstones 0；乙支 cap 例5 转正
同为 41/0，未转正为 40/1。VQ3
若裁响亮名与乙形锁同记录，C
增量 -1、终点相应 -1（40/0 或
乙支 39/1），以裁定预注册为准。
B 评估
有入候选者终点按报差逐项下调，
不调表凑 41。A/B/C 层计数终点
与锚 A23/B12/C6 对账：A 层 23 全在
entries（甲支或乙支转正后；乙支
未转正 A 层 entries 22+candidates 1）、
B 层 12 全在 entries 或报差入候选、
C 层 6 形锁在 entries。change_log
增量：转正 4 条（+cap 例5 视分支）、
B 入表逐条或逐批记录、C 形锁逐条
记录、applicability 定版记录（如有
变更）、视图摘要登记（UQ6）；每条
含段名/变更类型/条 id/裁定 relay 号，
期望放宽类必须含裁定号（NQ4）。

### 3.2 逐类记录落法（17 字段沿用）

信封四区与逐条 17 字段沿 skeleton
§2.3/§2.4，不增删字段；段二落法
逐类定死如下，字段值引原文出处、
不新测不补形（SG4 补齐动作在
实施段引原段原文）。

- 转正 4 条：id/key/key_type/name/
  shapes/cause/normalize/status 不变
  （aa997 status=登记非等价、其余
  按候选记录预标值核对原文）；
  ruling 补派单+裁定 relay 号+
  DESIGN/RESULT 文件名；ruling_gap
  字段去除（候选专属，残留即违例，
  §4）；gaps 中 G3 标注去除、其余
  缺口（如 G4 inferred）保留；
  first_seen 不变、last_seen 更新为
  段二转正锚；review 沿候选记录
  补齐形变报警/退役条件（D1/D2
  落地退役、AB1/AB2 落地退役）。
- panic 邻面 3 类：class=neighbor、
  key_type=class-rule、layer=B；
  status 非登记等价（具体枚举值
  见 TG5/VQ4，原文口径「登记另议」
  PQ7-PQ9）；applicability=仅检索；
  normalize 白名单为空集或仅检索
  标注——邻面条不产生归一资格，
  lookup 命中邻面键判定 V-NONORM
  （N-E3）。ruling 引 panic 段
  83159 派/83211 裁及逐类出处。
- writev/sendmsg 响亮名 2：class=
  loud-name、layer=B；key 为响亮名
  原文，key_type 落法见 TG6/VQ5
  （pin 与 class-rule 二选一待裁，
  裁前不入表）；shapes 双端 rc1
  响亮现形逐字；status 与 C 层
  writev 乙形锁条关系见 VQ3
  （同记录带 batch 或分记录）；
  review 退役条件=乙真实现落地
  即退役（registry §1.1），形变
  （一端真实现）冻结（N-E4）。
- abort 邻面 5 类：class=neighbor、
  key_type=class-rule、layer=B、
  status 非登记等价、applicability=
  仅检索；ruling 引 abort 段出处，
  裁定号随 AQ 补号一并核对（G3
  同源），缺号者入 candidates。
- SIGPIPE 继承 1：class=sigpipe、
  layer=B；形 C 死 141/interp
  -1/EPIPE 引 writev 段原文；
  key_type/status 落法同 TG6/VQ5
  一并裁；继承 write/send 登记
  关系在 ruling/gaps 明示，不双计。
- C 6 形锁条：layer=C、status=
  待实施批、batch 必填（第二文本
  P-B、ASM B0/B1/B2、AB1/AB2、
  D1、D2、writev 乙，批号原文形）；
  class 分别 second-text/asm-text/
  abort/dir/dir/loud-name；
  key_type=class-rule（批级形锁
  无单一 hash，D2/held 形引原文）；
  shapes 锁批落地前现形、inferred
  标注沿 G4；normalize 白名单只
  含现形差异字段，lookup 命中
  形锁条按 status 分列「待实施批
  形锁」不入登记等价列（registry
  §4）；review 退役条件=对应批
  落地；D2 条 status 另标 held
  随166 关系（status 枚举二选一
  落法随 VQ2 一并定，gaps 明示
  166 held 不催放行）。
- panic101 类条（段一已入）：段二
  只核 applicability 定版值与
  ruling 覆盖面记录，不改其余
  字段；改值须 change_log+裁定号。

### 3.3 applicability 与 review 数值落法

applicability：B/C 类规则条缺省
仅检索（NQ2）；填类级须 ruling
覆盖类级且校验器可机检（§4）。
A 层 hash 条填类级仍拒绝（skeleton
§2.4）。review：flaky 边缘 3+tls1
的 stale 节奏/连红阈值字段位段一
可为 null（NQ7），段二 G1 验收
需要可判定的到期口径——数值定版
责任与时机见 TG4/VQ7；定版前
null 语义仍为未定版、判定保守
默认不归一（skeleton §5.4），
不得以 null 冒认已复核、不得
自动续期（KQ9）。

## 4. 校验器段二新增/扩展检查

五子命令不变（SQ3/UQ2），段二在
段一校验清单（skeleton §5.3、
segment1-mapping §2.2 输出形）上
新增/扩展以下检查；输出形沿用
（validate 违例全报含条 id+字段+
值形+违例类，lookup 退出 0 看
判定字段 UQ5，collide 逐键留行）。
新增检查逐条对应负例或 P-T 构造
（PROBE-SPEC 同名稿），无构造守门
的检查不入清单。

validate 扩展：
- V2-1 转正完整性：entries 中
  残留 ruling_gap 拒绝；change_log
  转正记录缺裁定号或条 id 对不上
  拒绝；转正条 ruling 缺派单/裁定
  号拒绝（G3 硬门4 段二面）。
- V2-2 邻面资格：class=neighbor
  且 status=登记等价 拒绝（邻面
  不构成归一资格，skeleton §3.3）；
  neighbor 条 applicability=类级
  拒绝。
- V2-3 形锁完整性：status=待实施
  批 缺 batch 拒绝（段一 P-S2 已备，
  段二对真实形锁条全量机检）；
  batch 值不在已登记批号集拒绝；
  形锁条 normalize 白名单含
  stdout/返值拒绝（硬门2 同口径）。
- V2-4 类级覆盖：applicability=
  类级 且 ruling 无类级覆盖标注
  拒绝（NQ2/SQ5 机检面，段一
  P-S2 枚举面之上的覆盖面）。
- V2-5 review 数值形：review
  stale/连红字段非 null 时须为
  正数/合法节奏形，空串/零/负数
  拒绝（pin_lock 空串同理段一
  已备）；null 保留合法但判定
  保守（§3.3）。
- V2-6 次序守门：candidates 中
  条 status 标登记等价/登记非等价
  且 ruling 缺裁定号的「提前生效」
  形拒绝入 entries 变更（N-G5
  表变更面）；change_log 变更类型
  与区迁移不一致（如无移区却记
  转正）拒绝。

lookup 判定序扩展（skeleton §5.4
判定序不变，段二补判定面）：
- L2-1 未命中三不继承：name 同/
  类同/形同均不命中（B1/B2/B3），
  证据 E5=未命中、E7=未解释。
- L2-2 pin 精确：pin 名近似
  （后缀/大小写差）未命中（B4），
  不做模糊/大小写折叠匹配。
- L2-3 批名不命中：形属 C 层批
  但形锁条未入表时未命中（B5）；
  形锁条入表后命中按 status 分列
  形锁列，不入等价列。
- L2-4 类规则适用：applicability=
  仅检索的类规则不归一新 hash
  （E1）；类级且 ruling 覆盖时
  归一入类列并带类级出处（正例
  对照面）。
- L2-5 A 层优先：A 层键命中形变
  时以 A 层条判定 V-NONORM+
  V-FREEZE，类规则不兜底（E2），
  证据判定依据条 id 为 A 层条。
- L2-6 邻面/响亮名：邻面键命中
  V-NONORM（E3）；响亮名命中
  现形归一入形锁/现形列、一端
  真实现形 V-NONORM+V-FREEZE
  （E4）。
- L2-7 stale 冻结：review 到期
  （或数值 null 保守口径下构造
  到期形）命中 V-NONORM+
  V-FREEZE 标 stale，不自动续期
  （G1）。
- L2-8 候选/墓碑全量：候选键
  V-NONORM 查表结果=候选（G2
  转正前）、墓碑键 V-NONORM
  查表结果=墓碑（G4）；段一
  P-S5 结构前置在段二升为判定
  面全量，措辞不再带「结构前置」
  限定。

generate/check-view/collide 扩展：
段二新条入表后视图重生成与对账
沿 F 类口径全量重跑（UQ8 触发）；
collide 核撞源随四区全键自动
更新（NG4），段二新构造键（B1-B4
构造 hash/pin、E1 新 hash、G4
墓碑键）逐键核撞留证。

## 5. 实施步骤拆分 T1-T6（输入/输出/停条件）

顺序固定 T1→T6 不跳步不并行
（SQ8 小步 checkpoint 同口径）；
步内先正例对照后负例、甲档例
先跑（segment1-mapping §4 同形）。
每步 checkpoint 提交带步号与
映射例清单；红步不提交冒认。

- T1 前置核对与段一回归基线：
  输入=段一完成态单源/视图/工具/
  负例集+AQ/DQ 裁定号补齐状态
  （NQ6）+B 余 11/C 6 原文材料
  清单（SG4）。输出=段一 17 例+
  P-S1..S6 在段二开工状态全量
  重跑证据（不借绿，segment1-
  mapping §6）、13 例归属标注
  转 segment=2 可跑/段三 8 例
  跳过标注、条数起点分支（甲/
  乙支）预注册。映射 P-T1。
  停条件：段一子集任一转红按原
  处置档停；AQ/DQ 号未齐时转正
  步 T2 不开（处置见 VQ1），
  T1 本身可完成并报差。
- T2 候选转正 4 条：输入=AQ/DQ
  裁定号原文+T1 基线。输出=
  entries+4/candidates-4、视图
  重生成、change_log 转正记录。
  映射 N-G2（转正前候选面+
  转正后命中正例对照）、N-G5、
  P-T2。停条件：裁定号与条对
  不上/aa997 无逐条明裁→丙档
  冻结该条回滚 T1 状态报 muse；
  转正前候选键被归一→甲档整段停。
- T3 B 层余 11 入表评估：输入=
  B 余 11 逐条原文材料（SG4）。
  输出=entries 增量（全入 +11 或
  报差分支）、视图重生成。映射
  N-E3、N-E4、P-T3。停条件：
  邻面条被填登记等价或 lookup
  归一邻面/真实现形→甲档；
  出处缺号条硬入 entries→丙档
  冻结该条。
- T4 C 层 6 形锁入表+applicability
  定版核对：输入=C 6 批原文材料+
  panic101 核对记录。输出=
  entries+6 形锁、applicability
  定版值确认、视图重生成。映射
  N-B5（入表前预归一面+入表后
  形锁列对照）、N-E1、P-T4。
  停条件：形锁条入等价列或批名
  预归一→甲档；类级无覆盖明示
  →丙档冻结该条保持仅检索。
- T5 判定面全量（B/E/G 余例）：
  输入=T2-T4 后单源/工具。输出=
  13 例中 T5 主步 7 例证据。
  映射 N-B1/B2/B3/B4、N-E2、
  N-G1、N-G4、P-T5。停条件：
  任一误归一甲档整段停；G1
  数值未定版时该例期望按保守
  默认预注册（VQ7），不跑后
  选期望。
- T6 全量回归收尾：输入=T1-T5
  完成态。输出=段一 17 例+P-S+
  段二 13 例+P-T1..T5 在最终
  状态全量重跑证据、RESULT 附表、
  段三 8 例未跑归属清单。映射
  P-T6。停条件：任一转红按原
  例处置档；证据缺字段计未验。
  T6 全绿+工作树干净+推回读后
  才算段二完成，段三另派。

13 例落步分布：T2 二例（G2/G5）、
T3 二例（E3/E4）、T4 二例（B5/E1）、
T5 七例（B1-B4/E2/G1/G4），合计
13；P-T1..T6 随 T1-T6 各一。每例
恰一主步，跨步对照（G2 转正前后、
B5 入表前后、E1 仅检索/类级双面）
为对照面不重复计数。T1/T6 无新
负例主步，P-T1/P-T6 为其验收。

## 6. 与段一衔接、全量重跑、失败处置落点

衔接：段一产物（单源四区、视图、
五子命令、负例集、证据格式）为
段二输入，段二只增条目/扩展检查、
不改段一已裁口径与已入表条字段
（panic101 applicability 定版核对
除外且须留记录）；段一 17 例+P-S
在段二每步表变更后全量重跑
（UQ8 触发集：单源/视图/工具/
负例集任一变更），新证据文件带
segment2 段名日期（UQ1）、旧证据
保留；段一结构前置面（P-S5 面二/
三）在段二升判定面全量后，RESULT
措辞去掉「结构前置」限定并注明
升级步（T2/T4/T5）。harness 只跑
segment=1/2（UQ7），段三 8 例
显式跳过记未跑-归属段三，误跑
处置沿 segment1-mapping §5
（红登记报 muse 不计段二失败、
绿不转记已验）。

失败处置四档沿 segment1-mapping
§2.3，段二落点：
- 甲（整段停）：B1-B5/E1-E4/G1/
  G2 转正前/G4 任一被归一、邻面
  或形锁条入等价列、静默错值被
  登记或归一——立即停段二、冻结
  当前步、报 muse，不现场改表
  迁就、不放宽期望（NQ4），正例
  不抵销。
- 乙（步内修复+全量重跑本步
  子集）：误拒（转正后正例/形锁
  现形/类级正例被拒）、漏报（违例
  未全报、差异未定位）、拒绝信息
  缺字段名——修后重跑该步全部
  映射例+段一子集，连修两次仍红
  升级报 muse。
- 丙（冻结该条/该步回滚）：条数差
  不可解释、入表形与原文出处不符、
  裁定号对不上、applicability 定版
  与核对记录矛盾——冻结该条、回滚
  上一步 checkpoint（单源/视图/
  工具/负例集同回滚），报 muse 后
  才续。
- 丁（登记不阻塞）：证据摘要粒度、
  输出排序等不影响判定者，登记入
  段 RESULT 缺口、步内顺手修后
  抽例复验；不得用于判定面失败。

整段停五条件沿 segment1-mapping
§4：①任一甲档失败；②丙档冻结
经 muse 定性前；③条数差不可解释；
④期望被要求放宽而无裁定；⑤单源/
视图被工具非预期改写。恢复条件：
muse 定性/改裁原文+修复后自失败
步起全量重跑该步及后续步映射例
与段一子集。

## 7. 缺口登记（TG 续既有序列）

承 G1-G6/NG1-NG4/SG1-SG4 去向
（segment1-mapping §7），段二
闭合/留段三面与新增 TG 如下；
TG 为段二步号 T 对应缺口前缀，
与 G/NG/SG 并列登记不重编。

| 缺口 | 段二闭合面（映射例） | 留后续面 |
|---|---|---|
| G1 cap 例5 | 转正评估分支定版（T2/T4 报差） | 定位本身/未转正留候选 |
| G2 server 源码差异 | 守门全量 B2/C3 回归 | 差异定位另段 |
| G3 AQ/DQ 裁定号 | 转正闭合（T2，NQ6 前提） | 号未齐则 T2 不开（VQ1） |
| G4 inferred 标注 | 形锁条同口径机检（T4） | 实测形核另段 |
| G5 pin 锁待补 | B4 近似名守门 | 补锁另段 |
| G6 guard 文逐字 | 不闭合（参照不变） | guard 段对表核、D5 段三 |
| NG1 判定接口 | 判定面扩展 L2-1..L2-8 | 消费方切换段三 |
| NG2 类适用范围 | E1 全量+类级覆盖机检 | — |
| NG3 stale/连红数值 | G1 验收需定版（TG4） | 数值定版回登记 |
| NG4 核撞 | 新构造键续用 collide | 段三新键同 |
| SG4 B 余11/C6 材料 | T3/T4 引原文补齐 | 缺号条入候选报差 |
| TG1 B 余11 逐条裁定号齐备性未逐条核 | T3 评估逐条核、缺号入候选 | 补号后转正另段 |
| TG2 C6 记录粒度（批 vs 段/子批）未定 | VQ2 裁后 T4 落 | 退役粒度随之 |
| TG3 转正前后 G2 期望转换记录形未定 | P-T2 双面证据预注册 | — |
| TG4 stale/连红数值定版责任与数值未定（NG3 段二面） | VQ7 裁后 G1 跑 | 定版值回登记 review |
| TG5 neighbor status 枚举无「登记另议」位 | VQ4 裁（新枚举涉 schema 升版） | — |
| TG6 loud-name/sigpipe key_type 未定 | VQ5 裁后 T3 入表 | — |
| TG7 形锁条计数列呈现（形锁列 vs 非等价+held 列）未定版 | §3.2 荐形锁分列、H3 段三验 | 段三计数面定版 |

未闭合者不因段二落地视为已解；
段二 RESULT 须逐条复述去向。

## 8. 风险与回退

- 转正凑号：裁定号对不上时以近似
  号/文件名充数——V2-1 机检+G3
  回归守门，丙档冻结，不补造号。
- 邻面/形锁误升等价：入表即被
  当归一资格——V2-2/V2-3+E3/
  B5 甲档守门，status 与列归属
  双核。
- 类级误吞：applicability 明示
  无覆盖——V2-4+E1 甲档，定版
  记录先于 T4 入表落盘。
- 期望事后选：G2/B5/E1 双面
  期望随状态变——双面期望开跑前
  预注册（T 步输入明示），跑后
  不选期望。
- 形数据漂移：B/C 材料引原文
  抄形误差——逐条出处对照，
  不符丙档冻结该条不改原文。
- 回退总则：任一步回滚上一步
  checkpoint 同步回滚四件套，
  回退后该步映射例+段一子集
  全量重跑才可再进；整段回退
  只在甲档经 muse 定性为口径
  错误时，不自决。

## 9. 待 muse 裁（VQ，逐条带荐，不重问 KQ/NQ/SQ/UQ）

- VQ1 AQ/DQ 号未齐时段二推进
  方式：T1 完成、T2 转正停、B/C
  步可先行但段二不算完成（荐，
  不阻塞已备材料）/ 整段停等补号
  （NQ6 原文口径，次选）/ 无号
  先转正后补（违 KQ6，不荐）。
- VQ2 C6 形锁记录粒度：6 条批级
  记录、batch 字段记子段（B0/B1/
  B2、AB1/AB2 在 batch/review 明示，
  荐，条数与 C6 锚对齐）/ 按子段
  拆 9 条（ASM3+AB2+余4，条数锚
  需重定，次选）。
- VQ3 writev/sendmsg 响亮名 2 与
  C 层乙形锁关系：同记录（B 层
  响亮名条带 batch=乙、layer 取 B，
  C6 形锁增量相应 -1 并报差说明，
  荐，防同分叉双计 registry §3.2）
  / 分记录（B 现形条+C 批条双计，
  须明示去重口径，次选）。
- VQ4 neighbor status 枚举：新增
  「登记邻面」枚举并升 schema_
  version+全量回归（荐，语义准）
  / 复用登记非等价（与 aa997 型
  混列，不荐）/ 复用 held 随166
  （语义不符，不荐）。
- VQ5 loud-name/sigpipe key_type：
  class-rule（荐，名即类规则、
  pin 锁另字段）/ pin（与 tls pin
  同型但响亮名非 suite pin，次选）。
- VQ6 panic101 applicability 定版：
  以段一 S3 核对记录为准、段二
  只验收不改值（荐）/ 段二重新
  核对原文再定版（重复核对，
  次选）；E1 期望双面预注册随
  定版值。
- VQ7 stale/连红数值定版：段二
  实施段提出数值+muse 定版后回
  登记 review、G1 以定版值跑
  （荐，NQ7 落形）/ G1 以构造
  到期形跑、数值后定（守门先行
  但真实条 stale 判定仍 null
  保守，次选）。
- VQ8 cap 例5 段二转正证据标准：
  语料副本源码定位记录+形对照
  齐才转正（荐，承 P-K1/SQ4）/
  仅出处文件名补齐即转正
  （形未核，不荐）。

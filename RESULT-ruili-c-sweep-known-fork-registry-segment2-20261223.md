# RESULT ruili-c 登记表段二设计细化段（2026-12-23）

muse relay 83633 派单：「裁定：UQ1-UQ8按荐。
下一段同分支续：段二设计细化，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
e2b920ccc30ae32288a4e90ab13895ceb7b2fcfd
（段一实施探针映射细化头，开工现读核对
HEAD/分支一致、工作树干净、磁盘 113G 可用，
已读 AGENTS.md 与同分支四组既有文档
registry/negative-probes/skeleton/
segment1-probe-mapping 三文件组）。未推送、
未发 relay、未改水位；其他 worktree/挂起树
未动，残项11/inventory166/169/resweep99/
ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 03557d1686c4675c0ba0876cec90d3d2ca19d49b | DESIGN-ruili-c-sweep-known-fork-registry-segment2-20261223.md | 678 | b663bbf0e23da9e0323bb42e091cdd3e |
| 2 | 7aa8c36bdebdaf3375209b8fe88b86fba09e39cb | PROBE-SPEC-ruili-c-sweep-known-fork-registry-segment2-20261223.md | 333 | af3c8a545fec76b7cd0a1b88ff13c7f6 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-segment2-20261223.md | 见完工报告 | 见完工报告 |

## UQ1-UQ8 既定口径登记（83633 按荐裁）

UQ1 证据原始文件同仓带段名日期；UQ2
harness 落 tools/ 独立脚本驱动五子命令；
UQ3 构造变异用临时副本真实单源只读；
UQ4 F5 副本目录全程演练+md5；UQ5 lookup
判定完成退出 0 看判定字段；UQ6 视图摘要
规范化字节 sha256 登记 change_log；UQ7
非本段例显式跳过记未跑归属；UQ8 全量
重跑触发集含表/视图/工具/负例集变更。
八条自本段为既定口径（承 KQ1-KQ10/
NQ1-NQ8/SQ1-SQ8），段二以此为前提，
偏离须改裁。盘点锚不变 A23/B12/C6，
段一 entries 20（SQ4 分支 19）、
candidates 4（分支 5）。

## 段二范围与核心设计结论

范围逐项引回既有文档出处（DESIGN §2）：
候选转正 abort1+DIR3 共 4 条（registry
§7 第 2 步/KQ6/NQ6，aa997 非等价单列
逐条明裁，转正不改 id/key/形）；B 层
余 11 入表评估（skeleton §3.3，panic
邻面3+响亮名2+abort 邻面5+SIGPIPE1，
邻面非等价不构成归一资格、响亮名只锁
现形、缺裁定号者入 candidates 报差）；
C 层 6 批形锁条入 entries（registry
§7 第 3 步，status=待实施批+batch，
D2 随166 不催放行）；applicability
类级明示核对（NQ2/SQ5，段二只验收
定版值）；验收负例 13 例（B1-B5/E1-E4/
G1/G2/G4/G5）。段三 8 例（D1-D6/H2/H3）
+P-K6+消费切换明确不提前（KQ10）。

条数增量双分支预注册（DESIGN §3.1）：
转正 +4、B 余 11 全入 +11（报差分支
下调）、C 形锁 +6，甲支终点 entries
41/candidates 0/tombstones 0，乙支
cap 例5 转正同 41/0、未转正 40/1；
VQ3 裁同记录时终点 -1。信封四区与
逐条 17 字段沿 skeleton 不增删，逐类
记录落法（转正/邻面/响亮名/SIGPIPE/
形锁/panic101 核对）见 DESIGN §3.2。
校验器扩展：validate V2-1..V2-6
（转正完整性/邻面资格/形锁完整性/
类级覆盖/review 数值形/次序守门）、
lookup L2-1..L2-8（未命中三不继承/
pin 精确/批名不命中/类规则适用/
A 层优先/邻面响亮名/stale 冻结/
候选墓碑全量），五子命令与输出形
不变。实施步 T1-T6（前置基线→转正→
B 入表→形锁+类级定版→判定面全量→
全量回归），每步输入/输出/停条件
见 DESIGN §5；13 例落步 T2 二例
（G2/G5）、T3 二例（E3/E4）、T4 二例
（B5/E1）、T5 七例（B1-B4/E2/G1/G4），
P-T1..T6 随步各一，双面例（G2/B5/
E1/E4）对照不重复计数。新增负形
八形登记 P-T2/T3/T4（转正残留/变更
记录/改键、邻面资格、batch 值集/
类级覆盖/形锁白名单），38 例未覆盖
原因已逐项说明，不编入 38 编号。
与段一衔接：段一产物为输入、不改
已裁口径、每步表变更段一子集全量
重跑不借绿（UQ8）、结构前置升判定
面全量、段三 8 例防误跑。失败处置
四档与整段停五条件段二落点见
DESIGN §6。缺口 TG1-TG7 新增登记
（B 逐条裁定号/C6 粒度/G2 期望转换/
stale 数值/neighbor 枚举/key_type/
形锁计数列），承 G/NG/SG 去向表
见 DESIGN §7。

数字核对：13=5+4+4、21=13+8、
38=17+21、41=20+4+11+6、B12=
1+3+2+5+1、C6 批与 registry §1.3
逐项对上；与既有文档数字无差异，
VQ2/VQ3 分支条数变化已在 DESIGN
§3.1 预注册登记，非口径 silently
变更。

## 下一段建议

VQ 裁定后段二实施段按 T1-T6 照单
执行验收（NQ6 补号为 T2 前提），
每步 checkpoint，T6 全绿推回读后
段三消费切换另派。若 VQ4 裁新增
neighbor 枚举，schema 升版+全量
回归须在 T3 前定版。

## 待裁问题索引（DESIGN §9 VQ1-VQ8，逐条带荐）

VQ1 AQ/DQ 号未齐时 T2 停、B/C 先行
段二不算完成（荐）；VQ2 C6 形锁
6 条批级记录（荐）；VQ3 响亮名与
乙形锁同记录防双计（荐，终点 -1）；
VQ4 neighbor 新增「登记邻面」枚举
升 schema_version（荐）；VQ5 loud-
name/sigpipe key_type=class-rule
（荐）；VQ6 panic101 applicability
以段一核对记录为准段二只验收（荐）；
VQ7 stale/连红数值实施段提出+muse
定版回登记（荐）；VQ8 cap 例5 转正
须定位记录+形对照齐（荐）。

## 声明

纯静态设计细化段：未实施、未构建、
未跑 suite、未运行任何探针；lib/test
零改动，三提交只含三份 Markdown。
待 watch 核推回读并汇报 muse。

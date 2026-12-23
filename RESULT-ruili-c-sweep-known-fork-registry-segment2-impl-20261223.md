# RESULT ruili-c 登记表段二实施（2026-12-23）

muse relay 83843 派单原文：「段一入账。
续段二实施，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
43aa1c69c368a4537a068453bdd060714f8e134f
（段一实施头；开工现读核对 HEAD/分支一致、
工作树干净、磁盘 113G 可用，已读 AGENTS.md、
segment2 三文件组、preimpl-gate 三文件组、
segment1-impl RESULT）。真实施段：T1-T6
顺序不跳步，每步过 GM-T1..GM-T6 步门
checkpoint 提交。lib/test/bin 语义零改动
（git diff 基线..HEAD -- lib test bin 为空）；
只改登记表/视图/工具/证据/文档。
不推送、不发 relay、不改水位（watch 核推回读）。

**段二不算完成（VQ1）**：AQ/DQ 裁定号
盘上未载（候选 ruling_gap 原文），T2 转正
停、B/C 先行；G2 转正后正例对照未跑。
其余 12 例全达期望。

## 1. 既定口径登记（不重问已裁）

承 KQ1-KQ10/NQ1-NQ8/SQ1-SQ8/UQ1-UQ8 之上：
VQ1-VQ8 按荐（83664）、XQ1-XQ8 按荐
（83743）、YQ1-YQ8 按荐（83785）。段二
落点：VQ1 T2 停 B/C 先行不算完成；VQ2 C6
批级 6 条 batch 记子段；VQ3 响亮名与乙形锁
同记录终点 -1；VQ4 neighbor 新增「登记邻面」
枚举升 schema_version=2（T3 前定版，YQ4）；
VQ5 loud-name/sigpipe key_type=class-rule；
VQ6 panic101 applicability 仅检索只验收
不改值；VQ7 stale/连红数值本段提出（§6）
待 muse 定版回登记，G1 以保守默认预注册跑
（GM-T5「定版值或保守默认」）；VQ8 cap 例5
定位未齐留候选。

## 2. 提交链（T1-T6 checkpoint）

| 步 | 提交 | 内容 |
|---|---|---|
| T1 | 27b4366 | 段一基线全量重跑+V2/L2 校验器/harness 段二模式（GM-T1/P-T1） |
| T2 | cbd5840 | 转正停（VQ1）；G2 转正前/G5/P-T2 负形三形守门（GM-T2） |
| T3 | d14efcc | schema 升 2+B 层余 11 评估，E3/E4（GM-T3） |
| T4 | 4d2b055 | C 层形锁+applicability，B5/E1（GM-T4） |
| T5 | df14ab6 | 判定面 B1-B4/E2/G1/G4（GM-T5） |
| T6 | 本提交 | 全量回归+gate 机检+RESULT（GM-T6/P-T6） |

交付文件：known-fork-registry.json（单源，
2196 行，md5 3f7312c81961c3868a76e1e40789615d，
规范化 sha256
c0642f5d139d3b69ec4322cdf5f6e6a19df562379bb76a43eecb6b234008293a）、
known-fork-registry.md（生成视图，2376 行，
md5 740f5567697571e61be13db8b3fe40c4）、
tools/known_fork_registry.py（587 行，
V2-1..V2-6/L2-1..L2-8 落地、gate 参数化）、
tools/known_fork_registry_harness.py（753 行，
--segment2 模式）、证据
known-fork-registry-segment2-evidence-20261223.jsonl
（97 行，md5 5c0f0975684247b95339451bb2841685）、
门证据 known-fork-registry-segment2-gate-20261223.jsonl。
段一证据保留不覆盖（UQ1）。

## 3. 条数终点与分支对账

终点 entries 27 / candidates 13 / tombstones 0，
层 A23/B12/C5（C6 批=entries2+candidates3+
乙同记录 B 层响亮名带 batch，VQ3）。
与全入期望（乙支 cap 未转正 40/1，VQ3 -1
为 39/1）差逐项：entries -12 = 转正 4 未转
（AQ/DQ 号未齐，VQ1）+ abort 邻面 5 缺 AQ
号入候选（TG1）+ C 层 AB1/AB2、D1、D2 缺
AQ/DQ 号入候选；candidates 相应 +12。
不调表凑数。B 层 12 全对锚（entries7=
panic101+邻面3+响亮名2+SIGPIPE1，
candidates5=abort 邻面）；A 层 23 全对锚
（entries18+candidates5，含 cap 例5）。

## 4. 逐歩读数

- T1（GM-T1）：段一 17 例+P-S1..S5 开工
  状态全量重跑全 PASS（不借绿；单源/视图/
  段一证据 md5 与段一 RESULT 逐字同），
  起点分支乙 19/5/0、AQ/DQ 未齐、13/8 例
  归属预注册落门证据。
- T2（GM-T2，停）：转正 4 条未移区。
  守门面已跑：G2 转正前四候选键逐键
  V-NONORM/E5=候选/E7=未解释；G5 两形
  （无号移入 entries、形锁提前入表无号）
  V-REJECT 且副本 md5 不变；P-T2 负形三形
  （ruling_gap 残留/转正记录缺号/转正改键）
  逐形 V-REJECT。G2 转正后对照未跑（§5）。
- T3（GM-T3）：schema_version 升 2+登记邻面
  枚举定版登记 change_log；B 入表 entries
  25/candidates10。E3 邻面三条键喂具体分叉
  逐条 V-NONORM/E7=未解释；E4 响亮名双面
  （现形归一-形锁、一端真实现
  V-NONORM+V-FREEZE）；P-T3 对账+负形二形
  （neighbor 登记等价/neighbor 类级）
  V-REJECT。段一子集全量重跑 PASS（UQ8）。
- T4（GM-T4）：C 形锁 entries27/candidates13。
  B5 双面（入表前副本未命中 V-NONORM、
  入表后归一-形锁不入等价列）；E1 新 hash
  落 panic101 类形 V-NONORM/E5=仅检索类规则
  不归一（applicability 仅检索不变，VQ6）；
  P-T4 对账+负形三形（batch 值不在集/类级
  无覆盖/形锁白名单 stdout）V-REJECT。
  段一子集全量重跑 PASS。
- T5（GM-T5）：B1 名单外/B2 server_src 第四
  构造/B3 形全同/B4 pin 后缀+大小写差逐形
  V-NONORM 未命中；E2 KF-CAP-01 形变
  V-NONORM+V-FREEZE 判定依据 A 层条类不兜底；
  G1 flaky 边缘构造到期形
  V-NONORM+V-FREEZE 标 stale（保守默认
  预注册，数值待定版 §6）；G4 副本墓碑键
  V-NONORM/E5=墓碑，真实 tombstones 仍 0；
  P-T5 构造键逐键核撞全异。
- T6（GM-T6）：终点全量重跑不抽样——段一
  S1-S5+T2 守门/T3/T4/T5 全 PASS，证据
  97 行逐例 11 字段齐，gate 机检全过
  （validate/条数 27,13,0/check-view/sha256
  登记/11 字段/未验 9 无判定词/无 V-FAIL）。

13 例判定汇总：12 例达期望（B1-B5、E1-E4、
G1、G4、G5；E2/E4/G1 为
V-NONORM+V-FREEZE 叠加，B5/E4 双面均达），
G2 转正前面达期望、转正后面对照未跑。
无误归一、无甲档触发。段一对照：17 例
终点重跑仍全达期望（S2 十一 V-REJECT、
S4 五 V-REJECT、A2 V-NONORM），条数
19/5→27/13、schema 1→2。

## 5. 未验清单（显式跳过记未跑）

- N-G2 转正后正例对照：未跑-AQ/DQ 裁定号
  未齐 T2 转正停（VQ1），补号后另段跑。
- 段三 8 例：N-D1..D6、N-H2、N-H3，
  harness 逐例记「未跑-归属段三」无判定词
  （gate 机检未验 9=8+1）。P-K6 全扫未跑
  （另派，YQ6）。

## 6. 待裁/缺口去向

- AQ/DQ 裁定 relay 号（G3/TG1）：转正 4 条
  +abort 邻面 5+C 层 AB/D1/D2 共 12 条卡
  此号；补号原文齐备后转正/入 entries
  另段，aa997 须逐条明裁（KQ5）。不自创编号。
- VQ7 数值提议（待 muse 定版回登记 review）：
  stale=2 段（flaky 边缘/tls 条两段未复核
  即到期冻结）、consecutive_red=3（连红 3 次
  冻结待裁）。定版前 review 数值保持 null
  保守默认不归一（V2-5 机检正数形已备）。
- G1 cap 例5 留候选（VQ8 定位+形对照齐
  才转正）；G2 server 源码差异定位另段
  （B2 守门已全量）；G4 inferred 形锁同口径
  机检、实测另段；G5 pin 补锁另段（B4 守门
  已跑）；G6 guard 文对表核 guard 段/D5 段三。
- TG2 C6 批级粒度已落（VQ2）；TG3 G2 双面
  证据分开留行已落；TG5 登记邻面枚举已落
  （VQ4）；TG6 key_type=class-rule 已落
  （VQ5）；TG7 形锁分列已落（COLUMN 形锁列，
  段三计数面 H3 验）。
- NG1 判定面 L2-1..L2-8 已落，消费切换段三；
  NG2 E1+类级覆盖机检已闭合；NG3 数值见上；
  NG4 核撞续用已落。SG4 材料已引原文补齐
  （缺号条入候选报差）。

## 7. 失败处置记录（乙档四次）

T3 S3 条数对账未含中间态 25/10、T4 E1
类形喂入无 class 面回退、T4 面二墓碑副本
key_type 随 entries[0] 漂移、T5 E2 构造形
触发静默硬门先判——均乙档修复（对账分支
补中间态/lookup 类面回退/构造键型修正/
E2 改 stderr 形变面）后本步子集+段一子集
全量重跑 PASS，checkpoint 前修复。无期望
放宽、无删例。失效证据由重跑新证据覆盖，
事实在此登记（YQ5）。

## 8. 下一段建议

补 AQ/DQ 号后先闭 T2 转正+G2 转正后对照
（段二完成态 GM-T6 出口），再段三消费切换
另派（GM-U1 前提=段二完成态）。VQ7 数值
请 muse 定版回登记。
待裁问题：AQ/DQ 号补齐、VQ7 数值定版两项
（§6），不新问已裁事项。

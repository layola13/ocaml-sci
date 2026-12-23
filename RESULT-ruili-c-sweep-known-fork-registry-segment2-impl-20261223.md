# RESULT ruili-c 登记表段二实施（2026-12-23）

muse relay 83843 派单原文：「段一入账。
续段二实施，推回读。——muse」
闭合派单 muse relay 83929 原文：「段二B/C
落盘收到2df185b。AQ/DQ裁定主会话默认同意
按你设计推荐补号:12条按推荐入区,T2转正+
G2转正后对照立即跑,VQ7定版stale=2段/连红
=3。闭合后报段二完成态再派段三,不要停等。
——muse」AQ 既有裁定 relay 83243「AQ1-AQ8
全按荐：AB0登记等价类并行B0，AB1/AB2序
照荐」、DQ 既有裁定 relay 83278「DQ1-DQ7
全按荐：D0登记与AB0同批，D1窄守卫，D2
随166」。
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
43aa1c69c368a4537a068453bdd060714f8e134f
（段一实施头）；B/C 先行头
2df185b8d13b7f32696a244dd60e58bd01bfd353，
闭合在此之上两 checkpoint（§2）。真实施段：
T1-T6 顺序不跳步，每步过 GM-T1..GM-T6 步门
checkpoint 提交。lib/test/bin 语义零改动
（git diff 基线..HEAD -- lib test bin 为空）；
只改登记表/视图/工具/证据/文档。
不推送、不发 relay、不改水位（watch 核推回读）。

**段二完成态（83929 闭合）**：12 条按设计
推荐补号入区，entries 39 / candidates 1 /
tombstones 0；T2 转正 4 条移区、G2 转正后
正例对照已跑、VQ7 定版 stale=2 段/连红=3
落盘。13 例全达期望（双面均达），段一 17 例
终点重跑全达，P-T1..T6 全过，gate 机检全过。
唯一留候选 cap 例5（KF-CAP-05，VQ8 定位
未齐），与乙支未转正期望 39/1（VQ3 -1）逐项
对齐，无差额未解释项。

## 1. 既定口径登记（不重问已裁）

承 KQ1-KQ10/NQ1-NQ8/SQ1-SQ8/UQ1-UQ8 之上：
VQ1-VQ8 按荐（83664）、XQ1-XQ8 按荐
（83743）、YQ1-YQ8 按荐（83785）。段二
落点：VQ1 T2 停 B/C 先行（83929 补号后
闭合，见下）；VQ2 C6 批级 6 条 batch 记子段；
VQ3 响亮名与乙形锁同记录终点 -1；VQ4 neighbor
新增「登记邻面」枚举升 schema_version=2
（T3 前定版，YQ4）；VQ5 loud-name/sigpipe
key_type=class-rule；VQ6 panic101 applicability
仅检索只验收不改值；VQ7 stale/连红数值
83929 定版 stale=2 段/连红=3 回登记 review
（flaky 边缘 3+tls1 共 4 条，NG3 缺口去除）；
VQ8 cap 例5 定位未齐留候选。
83929 补号口径：AQ 条 7（KF-ABT-01/02、
KF-NBR-04..08）ruling_relay=83243，DQ 条 5
（KF-DIR-01..05）ruling_relay=83278，12 条
均记 closure_relay=83929；aa997（KF-DIR-03）
逐条明裁 per_entry_ruling+注记，登记非等价
单列不入等价列（KQ5）。

## 2. 提交链（T1-T6 checkpoint + 闭合两步）

| 步 | 提交 | 内容 |
|---|---|---|
| T1 | 27b4366 | 段一基线全量重跑+V2/L2 校验器/harness 段二模式（GM-T1/P-T1） |
| T2 | cbd5840 | 转正停（VQ1）；G2 转正前/G5/P-T2 负形三形守门（GM-T2） |
| T3 | d14efcc | schema 升 2+B 层余 11 评估，E3/E4（GM-T3） |
| T4 | 4d2b055 | C 层形锁+applicability，B5/E1（GM-T4） |
| T5 | df14ab6 | 判定面 B1-B4/E2/G1/G4（GM-T5） |
| T6 | 2df185b | 全量回归+gate 机检+RESULT B/C 先行态（GM-T6/P-T6） |
| 闭合1 | 9268d6a | AQ83243/DQ83278 12 条补号入区+VQ7 定版，视图重生成（83929） |
| 闭合2 | aa50c42 | G2 双面+P-T1..T6/段一 17 例全量重跑+gate 39/1/0（83929） |
| 闭合3 | 本提交 | RESULT 段二完成态 |

交付文件：known-fork-registry.json（单源，
2294 行，md5 57a641d64ada2f135a59e8cd0c310b75，
规范化 sha256
3f912b297ecd4308df1ce025029403a8968cafa2daa8ad3026ada528a5f0afa4）、
known-fork-registry.md（生成视图，2513 行，
md5 129c36689c9697885a529d2e93a2eeb7）、
tools/known_fork_registry.py（587 行，
V2-1..V2-6/L2-1..L2-8 落地、gate 参数化，
闭合改 gate 默认期望 39,1,0/未验 8 与 stale
报警文案定版口径）、
tools/known_fork_registry_harness.py（820 行，
--segment2 模式，闭合切 T1/T2/T3/T4/T6 对账
口径至完成态）、证据
known-fork-registry-segment2-evidence-20261223.jsonl
（108 行，md5 ea27b65a569d69b89779d253d50b3923）、
门证据 known-fork-registry-segment2-gate-20261223.jsonl
（10 行，含 GM-T2闭合/GM-T6闭合两行）。
段一证据保留不覆盖（UQ1）。

## 3. 条数终点与分支对账

B/C 先行终点 entries 27 / candidates 13 /
tombstones 0；闭合 12 条入区后终点
entries 39 / candidates 1 / tombstones 0，
层 A23/B12/C5（C6 批=C 层 entries 5 记录+
乙同记录 B 层响亮名带 batch，VQ3）。
12 条逐项：T2 转正 4（KF-ABT-01 AQ、
KF-DIR-01/02/03 DQ，change_log type=转正
逐条带裁定号+from_key）+ abort 邻面 5
（KF-NBR-04..08 AQ，B 层登记邻面仅检索
不归一）+ C 层 3 记录（KF-ABT-02 AB1/AB2
AQ、KF-DIR-04 D1/KF-DIR-05 D2 DQ，
change_log type=增逐条带裁定号）。
与全入期望（乙支 cap 未转正 40/1，VQ3 -1
为 39/1）差 0：唯一 candidates KF-CAP-05
cap 例5 定位未齐留候选（VQ8），即 39/1
的 1。不调表凑数。A 层 23=entries 22+
candidates 1（cap 例5）；B 层 12 全在
entries；C 层 5 记录全在 entries（6 批）。
12 条 id/layer/class/key_type/key/name/shapes/
cause/normalize/status/batch/applicability/
first_seen 与闭合前逐字不变（脚本对账），
只改 ruling（补号）/去 ruling_gap/gaps 去
G3 标注/last_seen；其余条仅 VQ7 4 条改
review+gaps，change_log 旧 5 条前缀不变、
新增 13 条（转正 4+增 8+定版 1）共 18 条。

## 4. 逐歩读数

- T1（GM-T1）：段一 17 例+P-S1..S5 开工
  状态全量重跑全 PASS（不借绿）；闭合
  P-T1 复核预注册：终点 39/1/0、AQ 条 7/
  DQ 条 5、12 条 closure_relay=83929、
  entries 无 ruling_gap、cap 例5 留候选、
  VQ7 4 条 stale=2/连红=3、段二 13/段三 8
  归属，全 ok。
- T2（GM-T2，闭合）：转正 4 条移区。
  G2 双面分开留行：转正前副本回候选面
  四键逐键 V-NONORM/E5=候选/E7=未解释；
  转正后同四键命中正例，KF-ABT-01/
  KF-DIR-01/KF-DIR-02 归一-登记等价、
  KF-DIR-03（aa997）归一-登记非等价+held
  不入等价列，列与 status 一致。G5 两形
  （无号标登记等价入 entries、形锁提前
  入表无号）V-REJECT 且副本 md5 不变；
  P-T2 正面对账（validate/check-view/终点/
  12 条入区/转正 4 键与 DESIGN §2.1 锚同/
  aa997 逐条明裁/ruling 双号+83929/
  change_log 转正 4+增 8 逐条）全 ok，
  负形三形（ruling_gap 残留/转正记录缺号/
  转正改键）逐形 V-REJECT。
- T3（GM-T3）：schema_version 升 2+登记邻面
  枚举定版登记 change_log；闭合后 B 层
  entries 12/candidates 0。E3 邻面八条
  （panic 3+abort 5）键喂具体分叉逐条
  V-NONORM/E7=未解释；E4 响亮名双面
  （现形归一-形锁、一端真实现
  V-NONORM+V-FREEZE）；P-T3 对账+负形二形
  （neighbor 登记等价/neighbor 类级）
  V-REJECT。
- T4（GM-T4）：闭合后 C 层 entries 5/
  candidates 0。B5 双面（入表前副本未命中
  V-NONORM、入表后归一-形锁不入等价列）；
  E1 新 hash 落 panic101 类形 V-NONORM/
  E5=仅检索类规则不归一（applicability
  仅检索不变，VQ6）；P-T4 对账+负形三形
  （batch 值不在集/类级无覆盖/形锁白名单
  stdout）V-REJECT。
- T5（GM-T5）：B1 名单外/B2 server_src 第四
  构造/B3 形全同/B4 pin 后缀+大小写差逐形
  V-NONORM 未命中；E2 KF-CAP-01 形变
  V-NONORM+V-FREEZE 判定依据 A 层条类不兜底；
  G1 定版值边界：flaky 边缘 review_age=3 段
  （>stale=2）V-NONORM+V-FREEZE 标 stale、
  review_age=2 段未到期归一-flaky 边缘正例；
  G4 副本墓碑键 V-NONORM/E5=墓碑，真实
  tombstones 仍 0；P-T5 构造键逐键核撞全异。
- T6（GM-T6，闭合）：终点全量重跑不抽样——
  段一 S1-S5（17 例+P-S1..S6）+段二
  T1/T2闭合/T3/T4/T5（13 例+P-T1..T6）
  全 PASS，证据 108 行逐例 11 字段齐、
  actual 与 expected 逐行全同，gate 机检
  全过（validate/条数 39,1,0/check-view/
  sha256 登记/11 字段/未验 8 无判定词/
  无 V-FAIL）。

13 例判定汇总：13 例全达期望（B1-B5、
E1-E4、G1、G2、G4、G5；E2/E4/G1 为
V-NONORM+V-FREEZE 叠加，B5/E4/G2 双面
均达，G1 定版值双界均达）。负形八形
（P-T2 三+P-T3 二+P-T4 三）全 V-REJECT。
无误归一、无甲档触发。段一对照：17 例
终点重跑仍全达期望（S2 十一 V-REJECT、
S4 五 V-REJECT、A2 V-NONORM），条数
19/5→27/13→39/1、schema 1→2。

## 5. 未验清单（显式跳过记未跑）

- 段三 8 例：N-D1..D6、N-H2、N-H3，
  harness 逐例记「未跑-归属段三」无判定词
  （gate 机检未验 8）。P-K6 全扫未跑
  （另派，YQ6）。段二 13 例无未跑项。

## 6. 待裁/缺口去向

- AQ/DQ 裁定号与 VQ7 数值两项已闭合
  （83243/83278/83929，§1/§3），不再待裁。
- G1 cap 例5 留候选（VQ8 定位+形对照齐
  才转正）；G2 server 源码差异定位另段
  （B2 守门已全量）；G4 inferred 形锁同口径
  机检、实测另段；G5 pin 补锁另段（B4 守门
  已跑）；G6 guard 文对表核 guard 段/D5 段三。
  D1 窄守卫已裁未实施、D2 随 inventory166
  held 不催放行、AB1/AB2 未实施，均以形锁
  条登记，批落地退役是后续段动作。
- TG2 C6 批级粒度已落（VQ2）；TG3 G2 双面
  证据分开留行已落（闭合双面齐）；TG5 登记
  邻面枚举已落（VQ4）；TG6 key_type=class-rule
  已落（VQ5）；TG7 形锁分列已落（COLUMN 形锁列，
  段三计数面 H3 验）。
- NG1 判定面 L2-1..L2-8 已落，消费切换段三；
  NG2 E1+类级覆盖机检已闭合；NG3 数值已定版
  回登记（VQ7）；NG4 核撞续用已落。

## 7. 失败处置记录（乙档四次，B/C 先行期）

T3 S3 条数对账未含中间态 25/10、T4 E1
类形喂入无 class 面回退、T4 面二墓碑副本
key_type 随 entries[0] 漂移、T5 E2 构造形
触发静默硬门先判——均乙档修复（对账分支
补中间态/lookup 类面回退/构造键型修正/
E2 改 stderr 形变面）后本步子集+段一子集
全量重跑 PASS，checkpoint 前修复。闭合两步
全量重跑一次全 PASS，无新增失败。无期望
放宽、无删例。失效证据由重跑新证据覆盖，
事实在此登记（YQ5）。

## 8. 下一段建议

段二完成态已立（GM-T6 出口），段三消费
切换可另派（GM-U1 前提=段二完成态已满足）；
83929「闭合后报段二完成态再派段三」，
等 muse 派段三，不自开。待裁问题：无段二
遗留待裁（cap 例5 定位、G2/G4/G5/G6 为
另段缺口，§6），不新问已裁事项。

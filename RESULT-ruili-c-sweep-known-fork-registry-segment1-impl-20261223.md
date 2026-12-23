# RESULT ruili-c 登记表段一实施（2026-12-23）

muse relay 83785 派单原文：「裁定：YQ1-YQ8按荐。
下一段同分支续：段一实施，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
9e1fd7e56a617c713abb573061e722bfd4c55866
（实施前总门设计头；开工现读核对 HEAD/分支一致、
工作树干净、磁盘 113G 可用）。真实施段：S1-S6
顺序不跳步（SQ8），每步过 GM-S1..GM-S6 步门
checkpoint 提交。lib/test/bin 语义零改动
（git diff 基线..HEAD -- lib test bin 为空）；
只加登记表/工具/视图/负例集/证据/文档。
不推送、不发 relay、不改水位（watch 核推回读）。

## 1. YQ1-YQ8 按荐登记为既定口径（83785 裁）

承 KQ1-KQ10/NQ1-NQ8/SQ1-SQ8/UQ1-UQ8/VQ1-VQ8/
XQ1-XQ8 之上，YQ1-YQ8 按荐（preimpl-gate
DESIGN §9 原文）：YQ1 harness 扩 gate 机检
（tools 工具 gate 子命令+harness 落地）；
YQ2 门证据同仓带段名日期+门号
（known-fork-registry-segment1-gate-20261223.jsonl，
逐行 gate 字段；证据文件同形带段名日期）；
YQ3 原文锚+推回读哈希认证（转述不算，
推回读由 watch 核）；YQ4 schema T3 前定版登记
（段二事，本段 schema_version=1）；YQ5 自失败步
重跑+失效标记保留（本段 S4 乙档修复后 S4 全量
重跑，旧证据由 S6 新文件覆盖、失效事实记 §4）；
YQ6 P-K6 另派重锚四件（段三后事）；YQ7 回退开关
U2 定版+muse 确认移除（段三事）；YQ8 逐段派单
（段二另派）。

## 2. 提交链（S1-S6 checkpoint）

| 步 | 提交 | 内容 |
|---|---|---|
| S1 | a268e63 | 信封骨架+负例集38例+validate（GM-S1/P-S1） |
| S2 | a30df26 | validate 硬门全量（GM-S2，11例+P-S2） |
| S3 | 30c82d9 | 入表 entries19/candidates5（GM-S3/P-S3） |
| S4 | ec4c2ce | generate/check-view（GM-S4，F1-F5+P-S4） |
| S5 | 5186bc7 | lookup/collide（GM-S5，A2+P-S5+F1补跑） |
| S6 | 本提交 | 全量回归+gate 机检+RESULT（GM-S6/P-S6） |

交付文件：known-fork-registry.json（单源，仓库根
KQ1/KQ2，1322 行，md5 8b2af02a5931e8e02fe714bd4c34e43e，
规范化 sha256 950ba0328c6677cb2cef128fb37421d3e6ce88b3d3874cafa5970caf2cc87666）、
known-fork-registry.md（生成视图 SQ2，1429 行，
md5 b0e4d011089e17a3f5bfc6c62b53e463）、
known-fork-registry-negative-probes.json（38 例，
310 行）、tools/known_fork_registry.py（五子命令
validate/generate/check-view/lookup/collide+gate，
523 行）、tools/known_fork_registry_harness.py
（UQ2 独立脚本，439 行）、证据
known-fork-registry-segment1-evidence-20261223.jsonl
（73 行，md5 ccc295de5783cda9bc876ab5cd312f20）、
门证据 known-fork-registry-segment1-gate-20261223.jsonl。

## 3. 逐歩读数

- S1（GM-S1）：P-S1 信封六形（schema_version
  缺失/高于支持版、registry_name 不符、未知顶层
  字段、区内 id 乱序、未知记录字段）+JSON 重复键
  逐形 V-REJECT，空四区 validate 过（条数全 0）。
  负例集 38 例归属段一17/段二13/段三8。
- S2（GM-S2）：11 例 A1/A3/A4/A5/C1-C5/G3/H1
  全 V-REJECT（H1 三形+多违例一例全报），A3 cap
  短传输量逐条列明正例对照通过；P-S2 九形
  （layer/class/key_type/applicability 枚举外、
  A 层类级、已消除入 entries、待实施批缺 batch、
  pin_lock 空串、静态推断未标 inferred）+
  change_log 期望放宽缺号+负例集 case_id 重复/
  期望四词外，逐形 V-REJECT。验收项 11+P-S2=12。
- S3（GM-S3）：SQ4 cap 例5（9d8c7d5e5b）先定位
  ——本树仅 DESIGN/RESULT 原文载 hash、语料副本
  源码不在本树（cap-loud5 DESIGN 明载未定位），
  定位证据先于入表落门证据文件；定位不到入
  candidates 报差，落分支乙：entries 19
  （cap4+timeout13+tls1+panic101 类1）、
  candidates 5（cap 例5+abort1+DIR3）、
  tombstones 0。A 层 23 对锚（entries18+
  candidates5），B 层 1（余 11 段二），C 层 6
  段二。panic101 applicability=仅检索（SQ5
  缺省，类级覆盖未明示，gaps 标 SG2）。gaps
  如实标：G1 cap 例5、G2 server 三例、G5 tls
  emit_c 无 pin+cap 文锁、G3 候选 ruling_gap。
  P-S3 对账全过，逐条 ruling 双号机检。
- S4（GM-S4）：F1 视图手改定位条 id+字段
  V-REJECT；F2 单源改未重生成报差；F3 视图删条
  报条数/层差；F4 双面各改双向发现不自动合并
  （副本 md5 前后不变）；F5 副本目录第 6 条违例
  整次拒绝、落盘目标 md5 前后逐字同、坏单源
  generate 拒绝、视图未重生成。P-S4 同源两次
  生成逐字同且同真实视图，视图增/删字段均发现
  定位。摘要 sha256 登记视图头+change_log（UQ6）。
- S5（GM-S5）：A2 静默形 V-NONORM+静默增量 1+
  硬门报警（甲档先跑）；P-S5 面一 entries 19/19
  逐条喂登记形全命中，列归属登记等价/mismatch、
  登记等价/timeout、flaky 边缘/timeout、登记
  等价/suite 分列；面二候选 5 键+构造墓碑键全
  V-NONORM（结构前置，判定面全量段二 G2/G4）；
  面三 panic101 仅检索喂新 hash V-NONORM；
  面四 collide 逐区撞（entries/candidates/
  tombstones 副本）+异键通过逐键留行。F1 lookup
  对照补跑：视图手改前后 lookup 逐字同。
- S6（GM-S6）：最终状态段一 17 例+P-S1..S5
  全量重跑不抽样（harness --all，S1-S5 rerun
  全 PASS），证据 73 行逐例 11 字段（E1-E11）齐，
  gate 机检全过（validate/条数分支乙/check-view/
  sha256 登记/11 字段/未验 21 无判定词/无 V-FAIL）。

17 例判定汇总：S2 十一例 V-REJECT、S4 五例
V-REJECT、S5 一例（A2）V-NONORM，全部达期望，
无误归一、无甲档触发。

## 4. 失败处置记录（乙档一次）

S4 首跑 P-S4 删字段面未发现：check-view 以
get 比较，删 null 值字段（pin_lock）不可见——
真对账洞。乙档修复（字段缺失即差异）后 S4
子集全量重跑 PASS，checkpoint amend（未推送）。
失效证据已由重跑新证据覆盖，事实在此登记（YQ5）。

## 5. 未验清单（21 例，显式跳过记未跑）

段二 13 例：N-B1..B5、N-E1..E4、N-G1、N-G2、
N-G4、N-G5。段三 8 例：N-D1..D6、N-H2、N-H3。
harness 逐例记「未跑-归属段二/三」，证据文件
对应行无判定词（gate 机检）。P-K6 全扫未跑
（另派，YQ6）。

## 6. 缺口去向（承 G/NG/SG/VG）

G1 cap 例5 留 candidates，定位/转正随段二评估；
G2 server 三例各成条+gaps，差异定位另段；
G3 AQ/DQ 号未载，候选不生效，段二 T2 前置；
G4 inferred 标注位+未标拒绝落地，实测另段；
G5 pin_lock null+gaps，补锁另段；G6 文口径入
shapes，D5 段三。NG1 lookup 接口落地；NG2
applicability 字段落地；NG3 数值字段位 null
保守默认，定版回登记；NG4 collide 四区全键。
SG1 SQ4 分支乙闭合口径；SG2 仅检索缺省；
SG3 落点/摘要定版登记 change_log；SG4 B 余
11/C6 材料段二引原文。VG1 gate 机检落地
（YQ1）；VG2 门证据同仓带段名日期+门号（YQ2）；
VG3/VG4/VG8 原文锚+推回读哈希（YQ3，推回读
待 watch）；VG5 T3 前定版（YQ4）；VG6 U2 定版
（YQ7）；VG7 自失败步重跑+失效保留（YQ5，
§4 实例）。

## 7. 下一段建议与待裁

下一段建议：段二（转正形锁 T1-T6）另派（YQ8），
开工前提段一推回读完成态（GM-T1）；T2 需 AQ/DQ
裁定号齐备（VQ1/G3），T3 前 schema 升版定版
（YQ4/VQ4）。
待裁问题：无新增。既有未闭合缺口去向如 §6，
不新问已裁事项。

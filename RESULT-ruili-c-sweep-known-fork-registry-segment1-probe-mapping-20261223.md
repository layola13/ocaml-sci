# RESULT ruili-c 登记表段一实施探针映射细化段（2026-12-23）

muse relay 83587 派单：「裁定：SQ1-SQ8按荐。
下一段同分支续：段一实施探针映射细化，
推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
4857129235828a56ecc5e074a65f0bfeab3cbde1
（登记表骨架实施设计细化段头，开工现读
核对 HEAD/分支一致、工作树干净、磁盘
113G 可用，已读 AGENTS.md 与上一段
skeleton 三文件、前段 negative-probes
三文件及更早 known-fork 登记表合并设计
三文件口径）。未推送、未发 relay、未改
水位；挂起树未动，残项11/inventory166/
169/resweep99/ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 10e6fa91a541b09332f60f3d1a518480018bb7a8 | DESIGN-ruili-c-sweep-known-fork-registry-segment1-probe-mapping-20261223.md | 691 | 764182ffa00a12270f936094b9036f8b |
| 2 | 04b823b99e14df53986312d88356376524df2473 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-segment1-probe-mapping-20261223.md | 269 | d4071fedd1b65ecb696c3dcc0d5815f6 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-segment1-probe-mapping-20261223.md | 见完工报告 | 见完工报告 |

## SQ1-SQ8 既定口径登记（83587 按荐裁）

SQ1 单源四区分离 entries/candidates/
tombstones/change_log；SQ2 视图落点
仓库根 known-fork-registry.md；SQ3
校验器 tools/ 单文件 Python；SQ4 cap
例5 先定位、不到入候选报差；SQ5
panic101 applicability 缺省仅检索、
核对裁定覆盖后明示；SQ6 未知字段/
重复键/乱序一律拒绝；SQ7 证据 JSON
Lines 落盘+RESULT 附表；SQ8 实施
S1-S6 小步 checkpoint。八条自本段为
既定口径（承 KQ1-KQ10/NQ1-NQ8），
映射以此为前提，偏离须改裁。盘点锚
不变 A23/B12/C6，段一 entries 20
（SQ4 分支 19）、candidates 4。

## 核心映射结论

逐例映射定死（DESIGN §3、PROBE-SPEC
逐例表）：段一 17 例落步 S2 十一例
（A1/A3/A4/A5/C1-C5/G3/H1，全
validate、V-REJECT，A3 带 cap 短传输
正例对照）、S4 五例（F1-F5，
check-view/generate，F1 另 lookup
前后对照、F5 副本目录原子性 md5
留证）、S5 一例（A2 lookup，
V-NONORM+静默增量 1）；P-S1..S6
随 S1-S6 各一（信封六形/schema
扩展九形/入表对账/视图确定性/
查表正例与结构前置四面/全量回归
证据）。每例定死实施步、校验器
子命令（validate/generate/check-view/
lookup/collide）、判定词、证据重点
字段（E1-E11 编号，11 字段全必填、
不适用明写层别）、期望输出形
（退出码+结构化违例/差异/证据
清单，lookup 判定完成退出 0 看
判定字段）、失败处置四档（甲误
归一整段停、乙步内修复全量重跑
本步子集、丙冻结回滚上一步
checkpoint、丁登记不阻塞；A1/A3/
A4/G3/P-S2 类级面校验洞升级停步）。
覆盖顺序 S1→S6 不跳步、步内先
正例后负例甲档例先跑、步门全绿
才 checkpoint 进下一步；整段停
五条件与恢复口径定版（DESIGN §4）。

非段一 21 例归属与防误跑：段二 13
（B5+E4+G1/G2/G4/G5）、段三 8
（D6+H2/H3），P-K6 另派；负例集
segment 字段+harness 只跑段一显式
跳过记未跑+RESULT 已验/未验分表+
结构前置限定措辞三层防误跑，误跑
红绿均登记、绿不转记已验。表变更
全量重跑落点：单源/视图/工具/负例
集任一变更触发 17 例+P-S 全量不
抽样、证据新文件保留旧文件、纯
文档不触发、期望放宽须裁定+
change_log（NQ4）。缺口去向逐条
（DESIGN §7）：段一闭合/守门 G1
处置、G2 守门、G3 结构、G4 标注、
G5 形、G6 参照、NG1/NG2/NG4、
SG1/SG2 口径、SG3 文件名；留段二/
三 G2 差异定位、G3 补号转正、G5
补锁、NG3 数值、SG4 B 余11/C6
材料、E/B/G 与 D/H 判定面。实施
顺序/每步验收/风险（形漂移、校验器
自证、正例误杀、条数凑数、证据
补写）与回退总则见 DESIGN §8。

## 下一段建议

段一实施段按 S1-S6 照映射执行验收
（信封→validate→入表→视图对账→
lookup/collide→全量回归），每步
checkpoint，S6 全绿推回读后段二
转正形锁另派（NQ6 补 AQ/DQ 号在
段二开工前）。UQ 裁定若改证据落点/
harness/退出码口径，S1 前先改裁
再实施。

## 待裁问题索引（DESIGN §9 UQ1-UQ8，逐条带荐）

UQ1 证据原始文件同仓带段名日期
（荐）；UQ2 harness 落 tools/ 独立
脚本驱动五子命令（荐）；UQ3 构造
墓碑/候选变异用临时副本（荐）；
UQ4 F5 副本目录全程演练+md5
（荐）；UQ5 lookup 判定完成退出 0
看判定字段（荐）；UQ6 视图摘要
规范化字节 sha256 登记（荐）；
UQ7 非段一例显式跳过记未跑
（荐）；UQ8 全量重跑触发集含工具/
负例集变更（荐）。

## 声明

纯静态设计细化段：未实施、未构建、
未跑 suite、未运行任何探针；lib/test
零改动，三提交只含三份 Markdown。
待 watch 核推回读并汇报 muse。

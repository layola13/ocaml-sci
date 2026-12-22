# RESULT ruili-c 登记表骨架实施设计细化段（2026-12-23）

muse relay 83550 派单：「裁定：NQ1-NQ8按荐。
下一段同分支续：登记表骨架实施设计细化，
推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
e22f862829f1f9ff496c21e84691274c43fa2a1b
（负例设计头，开工现读核对 HEAD/分支一致、
工作树干净、磁盘 113G 可用，已读 AGENTS.md
与前两段 registry/negative-probes 六文件；
只读检索消费方 tools/corpus_runner.py 257 行，
现无登记表消费）。未推送、未发 relay、未改
水位；挂起树只读引用未动，残项11/
inventory166/169/resweep99/ococ hello/SAB
未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 052af4fa785b90a292035cc2a5ad32996f1137d4 | DESIGN-ruili-c-sweep-known-fork-registry-skeleton-20261223.md | 486 | e996ffc2111436eed57613240ae8d1da |
| 2 | 54ee5822314ae805d54fc80f54d2da66b34cf619 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-skeleton-20261223.md | 191 | 559603417674479542f7b9287a786cbc |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-skeleton-20261223.md | 见完工报告 | 见完工报告 |

## NQ1-NQ8 既定口径登记（83550 按荐裁）

NQ1 负例集与登记表同仓维护；NQ2 schema
增适用范围字段默认仅检索不归一；NQ3 未裁
口径保守默认不归一；NQ4 负例期望放宽须
裁定+变更记录；NQ5 实施拆三段；NQ6 段二
开工前补 AQ/DQ 裁定号；NQ7 连红/stale
数值实施段定版回登记；NQ8 证据逐例一行
结构化记录随 RESULT 附表。八条自本段为
既定口径（承 KQ1-KQ10），骨架以此为前提，
偏离须改裁。盘点锚不变 A23/B12/C6。

## 设计要点摘要

骨架范围：单源 known-fork-registry.json
（KQ1/KQ2）+生成视图+校验器/加载器+
负例集文件+证据记录格式；非范围：消费
切换（段三 KQ10）、AB0/D0 转正与形锁
生效（段二）、补 pin/定位源码/定数值。
单源信封四区分离 entries/candidates/
tombstones/change_log（候选/墓碑结构层
不生效），schema_version/未知字段/重复
键/乱序响亮拒绝；逐条 17 字段（承
registry 稿 §2+NQ2 applicability+NQ7
预留位）逐项定型/枚举/必填，硬门四条
机检面定版（无响亮端拒、白名单 stdout/
返值永不入、短传输逐条非类级、非等价
逐条明裁、ruling 缺裁定号不入生效区）。
入表映射：段一 entries 20 条（cap5+
timeout13+tls1+panic101 类，SG1 时 19）、
candidates 4（abort1+DIR3，G3 不生效）、
B 层余 11+C 层 6 归段二不预填。视图
确定性生成+重生成逐字对账定位条+字段、
原子落盘 md5 留证（F 类）。校验器接口
五子命令 validate/generate/check-view/
lookup/collide（建议 tools/ 单文件，
与 corpus_runner.py 同层），拒绝条件
全量枚举、违例全报；离线形数据与判定序
（硬门先判→键精确命中白名单→形变冻结
→候选/墓碑/未命中不归一，NQ3 保守
默认）定版闭合 NG1；核撞源=四区全键
自动导出闭合 NG4；applicability 字段
闭合 NG2。实施 S1-S6 小步 checkpoint
随步验收、V-FAIL 冻结回滚上一步。
段二/三只登记接口边界（转正不改
schema、段三只换输入来源不改判定序）。

探针规格：38 负例段一适用 17 例逐例
映射（A5+C5+F5+G3+H1，期望判定四词+
证据 11 字段），非段一 21 例登记归属
（段二 B5+E4+G 余4=13，段三 D6+H 余2=8，
加 P-K6 另派）；骨架专属 P-S1..S6
（信封/schema 扩展/入表对账/视图确定性/
查表正例与结构前置/回归证据）随 S1-S6
验收；通过/失败五类判据沿负例稿。

## 缺口登记

承 G1-G6/NG1-NG4 骨架闭合表见 DESIGN
§3.4：结构/设计闭合 G4（inferred 标注）、
NG1（接口定版）、NG2（applicability）、
NG4（核撞源）；部分 G1（SG1 处置定版、
定位属实施段）；不闭合 G2 server 源码
差异、G3 AQ/DQ 裁定号（NQ6 段二前）、
G5 pin 锁、G6 guard 文对表核、NG3
连红阈值（NQ7）。新增 SG1 cap 例5 入表
口径张力（registry §7 cap5 先行 vs
P-K1 定位不到候选标注，荐先定位按结果
入区报差）；SG2 panic101 applicability
裁定覆盖面原文未明示到字段级（缺省
仅检索）；SG3 视图/工具文件名与摘要
算法为建议落点待实施段定版登记；SG4
B 余11/C6 逐条字段材料段二补齐不预填。

## 下一段建议

骨架实施段按 DESIGN §6 S1-S6 推进
（schema 信封→校验器→入表→视图对账→
离线查表→全量回归收尾），段一 17 例+
P-S 随步验收，推回读后段二转正形锁
另派（NQ6 补号在段二开工前）。SQ 裁定
若改四区/落点口径，S1 前先改裁再实施。

## 待裁问题索引（DESIGN §9 SQ1-SQ8，逐条带荐）

SQ1 单源四区分离（荐）；SQ2 视图落点
仓库根 known-fork-registry.md（荐）；
SQ3 校验器 tools/ 单文件 Python（荐）；
SQ4 cap 例5 先定位、不到入候选报差
（荐）；SQ5 panic101 applicability 缺省
仅检索核对后明示（荐）；SQ6 未知字段/
重复键/乱序一律拒绝（荐）；SQ7 证据
JSON Lines 落盘+附表汇总（荐）；SQ8
实施 S1-S6 小步 checkpoint（荐）。

## 声明

纯静态设计细化段：未实施、未构建、未跑
suite、未运行任何探针；lib/test 零改动，
三提交只含三份 Markdown。待 watch 核推
回读并汇报 muse。

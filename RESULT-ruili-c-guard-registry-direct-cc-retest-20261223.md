# RESULT ruili-c guard 注册表直查 + cc 复测口径合并设计段（2026-12-23）

muse relay 83331 派单：「emitc设计树挂起登记，不催放行。
改在已成功推过的panic设计分支上续段：guard注册表直查加
cc复测口径合并设计稿，推回读，不再新开隔离树。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design，基线
ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d（开工现读
核对 HEAD/分支一致、工作树干净、已读该树
AGENTS.md）。未推送、未发 relay、未改水位；
挂起树（guard-registry-design/emitc-guard-cc-design/
corpus-timeout/tls-flaky/cap-loud5）与残项11/
inventory166/169/resweep99/hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 09cd325683f6b15a30cfe8387ed4ca74c1540ff1 | DESIGN-ruili-c-guard-registry-direct-cc-retest-20261223.md | 470 | edb0f5fb68c7dd662b439a227d312fee |
| 2 | d7ccf2d0777c47ac28809bef9a34b472d55b2685 | PROBE-SPEC-ruili-c-guard-registry-direct-cc-retest-20261223.md | 179 | 2344ba13ed34a6a2e221c873c213d726 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-guard-registry-direct-cc-retest-20261223.md | 见完工报告 | 见完工报告 |

## 设计要点

- 现状盘点（源码静态检索）：两套注册表分开——
  分配注册表 sa_reg_*（exact 哈希 + interior
  页哈希/大块二分 + derived 表 + 代际戳 memo，
  sa_reg_lookup 双重加锁）与 FILE 墓碑集
  （线性数组 set_has，墓碑为空已免锁）；registry
  标记 chunk 10 个，查询顺序分 lookup 先行 /
  derived 先行两类；need_registry 由入选 chunk
  标记决定，registry chunk 发射早于 guard chunk。
- 直查 D1：snprintf_buf 已验证 memo 谓词抽为
  reg_direct chunk（base 后、cap 前），接入
  cap/cap_in/fread/cap_in2/dest/snprintf_buf
  六 chunk，命中免锁、未命中回落全程，语义与
  响亮形不变论证在稿；D2：守卫专用单锁入口
  去双重 glock；D3：closed 墓碑哈希化待
  P-G4 读数；免锁 exact 哈希/derived 免锁化/
  生成期消去/格式 memo 明确不做并登记理由。
- 读数锚（引原文）：残项19 生成 C +39.2%、
  cc +10.2%、feof 7.71x/snprintf 2.51x
  （RESULT-ruili-c-residual19-guard-perf-20261223.md）；
  残项22 懒发射后生成 C -23.5%、cc 改善未证
  （+2.9%/复测 +1.1%，漂移 52.5-64.3s）、
  feof 约 1.36x/snprintf 约 1.34x
  （RESULT-ruili-c-residual22-20261223.md）。
- cc 复测口径：变体矩阵 V0 守卫关/V1 懒发射前/
  V2 现状/V3 直查候选；363 可编译交集逐文件
  配对计时为主口径（AB/BA 交替、每例 3 次
  中位、95% 区间），整语料 4 worker 7 轮
  ABBA 为辅；未受影响 123 例作阴性对照噪声
  标尺；-fsyntax-only 与全形分离；C 体积/
  产物/墙钟双指标；预注册判定：改善成立
  配对比 ≤0.97 且区间上界 <1.00，未证/退化
  界线分明，V2->V3 用非退化上界 1.02。
- 探针规格：P-G1..G6 等价性（命中/未命中/
  interior/end/derived/wild/null/抖动、生成 C
  子集不变、墓碑形、微基准、并发冒烟）+
  P-C1..C5 cc 复测（变体准备/配对计时/整语料
  墙钟/体积/判定），只写规格未运行。

## 待裁问题索引（11 条，逐条推荐在 DESIGN 第 4 节）

- GQ1 直查档位 D1+D2 先行；GQ2 接入 chunk
  范围；GQ3 D2 入口形；GQ4 D3 哈希范围；
  GQ5 derived 锁外竞态登记；GQ6 生成期消去
  登记。
- CQ1 V1 历史头重建；CQ2 loadavg 作废阈值/
  绑核；CQ3 判定阈值；CQ4 分离测与单名集；
  CQ5 复测与直查合并一轮。

## 声明

纯静态设计段：未实施、未构建、未跑 suite、
未运行任何探针/基准；lib/test 零改动，
三提交只含三份 Markdown。待 watch 核推回读
并汇报 muse。

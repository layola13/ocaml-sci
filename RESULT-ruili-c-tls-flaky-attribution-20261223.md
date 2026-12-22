# RESULT ruili-c tls flaky 归因设计段（2026-12-23）

muse relay 83436 派单：「裁定：TQ1-TQ7按荐走A加E。
下一段同分支续：tls flaky归因设计加探针规格，推回读。
——muse」工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
b9520707ccd0a796ea4ea2d4b88d96cd67304efc（corpus timeout
收口设计头，开工现读核对 HEAD/分支一致、工作树干净、
磁盘 113G 可用；已读该树 AGENTS.md）。未推送、未发
relay、未改水位；挂起树（residual21/24/25、cap-loud5、
corpus-timeout、tls-flaky 旧树、guard-registry、
emitc-guard-cc 等）未动，残项11/inventory166/169/
resweep99/ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 08123603b254425df627c8444ca02930a749e421 | DESIGN-ruili-c-tls-flaky-attribution-20261223.md | 268 | 78e79e4e56f082e7ae0c34e1680763f3 |
| 2 | bc94d5d0ff3e1e5e340cfc0a30a95ab1258e9b77 | PROBE-SPEC-ruili-c-tls-flaky-attribution-20261223.md | 143 | 606cdea57751671ee4cf77f640c0b0fd |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-tls-flaky-attribution-20261223.md | 见完工报告 | 见完工报告 |

## 盘点结论摘要

- 失败名恒为一：`tls server asm 1302 mtls openssl`，
  RESULT-*.md 现读 118 处/104 份文件（残项16 登记
  时 97 处提及、37 处唯一失败名）；asm 端独占点名，
  interp 同族无 flaky 点名，emit_c 端无此形 pin
  （无观测、非已证绿）。读数链 atomic 469/1 →
  resweep97 974/1 → 残项16 同二进制 1338/1→1339/0
  → 残项18 1368/1 fresh 同名 → 残项22 1403/1 两跑
  连红 → 残项23 1428/0 转绿（不冒认修复）。
- 语料侧：corpus timeout 基集 10 + flaky 边缘 3
  无 tls 例，server 三例为 ssh 弱桩；语料
  interp-vs-emit_c 面与本 pin asm-vs-openssl 面
  不重合，只共享负载因子与登记口径纪律。
- 静态时序点（test/test_sci.ml）：端口探后关再绑
  TOCTOU（:16285-16290）、固定 sleep 代就绪同步
  （:16330/:16339/:16342/:16393）、单次连接无重试、
  无超时 waitpid 的 err 收尾形反证最简
  connect-refused、mtls 独有增量（require_client_
  cert + 客户端证书 + 多一轮飞行）、证书生成与
  as/ld 失败有独立报告文已被排除、s_client
  stderr 不入 report 致归因信息丢失。
- 归因：**测试形为主、环境形放大、ASM mtls
  验证路径代码竞态未证不可排除**；失败全为
  响亮 FAIL、通过三重条件，假绿无静态路径，
  真风险是 retry 掩盖失败率，靠双计数+形变
  报警守门。
- 推荐收口序 **A 登记+retry-once 双计数 →
  B 测试形加固（就绪轮询/端口重试/driver 连接
  重试/观测捕获，test-only）→ C 代码竞态修复
  凭探针证据触发**，与 TQ 裁定 A+E 同向衔接。

## 探针规格摘要

PROBE-SPEC P-F1..P-F6 只写规格未运行：P-F1 隔离
50 跑基线失败率、P-F2 负载注入对照、P-F3 握手
分片/延迟注入（代码竞态证伪门）、P-F4 端口
TOCTOU 抢占注入、P-F5 mtls 四臂 A/B（时序窗口
vs 路径分离）、P-F6 B 加固验收门；每形带目的、
预期读数、证伪/判定门，失败形四分类
F-conn/F-hs/F-io/F-srv 以 stderr 特征为准，
与 suite 名集/语料对照口径已写清。

## 明示与待裁

未实施、未构建、未跑 suite、未运行任何探针；
diff 仅上述三份新文档，lib/test 零改动。
待 muse 裁 FQ1-FQ6（DESIGN 末节，逐条带荐）：
FQ1 收口序、FQ2 retry 双计数口径、FQ3 B 加固
范围、FQ4 探针先行与否、FQ5 登记名集范围、
FQ6 C 触发门。完工待 watch 核推回读汇报 muse。

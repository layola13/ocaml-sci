# RESULT ruili-c sweep known-fork 登记表合并设计段（2026-12-23）

muse relay 83467 派单：「裁定：FQ1-FQ6按荐走A到
B到C。下一段同分支续：sweep known-fork登记表
合并设计加探针规格，推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
ef5dea9a54e9e2e4a095e8a376a38f9fc20823e7
（tls flaky 设计头，开工现读核对 HEAD/分支一致、
工作树干净、磁盘 113G 可用，已读 AGENTS.md）。
未推送、未发 relay、未改水位；挂起树
（residual21/24/25、cap-loud5、corpus-timeout、
tls-flaky、guard-registry、emitc-guard-cc 等）
只读引用未动，残项11/166/169/resweep99/
ococ hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 7bd66c2696865c68ce49e5497b9b17b1bb0b6354 | DESIGN-ruili-c-sweep-known-fork-registry-20261223.md | 271 | 70db569915dd285bd65736947b296509 |
| 2 | 115f34338a152216c34f4706652c9212c6a291b6 | PROBE-SPEC-ruili-c-sweep-known-fork-registry-20261223.md | 98 | aa7676c3435beff5a59253e6945a94b5 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-sweep-known-fork-registry-20261223.md | 见完工报告 | 见完工报告 |

## 盘点计数（口径 DESIGN §1.3）

- A 层具体 hash/pin 条目 23：cap loud5 五例
  （f043b8a771/0a2362ff5e/a33df6abe4/
  20b9cc63b3/9d8c7d5e5b，83402 裁 A 登记等价）、
  corpus timeout 13（基集 10 逐 hash 成因类+
  flaky 边缘 3，83436 裁 A+E）、tls pin 1
  （`tls server asm 1302 mtls openssl`，83467
  裁 FQ A→B→C）、abort1（d49c0efa46，AB0）、
  DIR held3（0222a233a8/ede20be5ee/aa9973f338，
  D0，aa997 非等价单列）。交叉核 mismatch9=
  abort1+cap5+DIR3 对上，timeout/tls 独立面
  不并入 mismatch 计数。
- B 层类/名条目 12：panic101 等价类1、panic
  邻面3（PQ7-PQ9）、writev/sendmsg 响亮名2
  （甲续响亮/乙终局，83159 裁 WQ）、abort 邻面5、
  SIGPIPE 继承分叉1。guard 注册表/cc
  （GQ/CQ，83372 裁全按荐）非 known-fork 条目，
  只消解 registry 命名冲突（sa_reg_* 运行时
  注册表 vs 本表 KF-）。
- C 层待实施批 6：panic 第二文本 14 点、ASM
  B0/B1/B2（PQ 全按荐 83211、B0 优先）、abort
  AB1/AB2、DIR D1、DIR D2 随166、writev/
  sendmsg 乙。

## 设计荐案摘要

统一 schema（id KF-<类>-<序号>/类/键 hash 或
pin 名/双端形/成因类/字段级归一白名单/处置
状态/裁定出处/pin 锁/复核触发）；去重以 hash
为主键、同名异 hash（server 三例）各成条不以
name 继承、aa997 非等价单列禁扩例；sweep
判定序静默错值硬门先判→键精确命中且形落
白名单才归一→形变/未命中按新缺陷响亮报；
计数四列（未解释/登记等价/非等价+held/flaky
边缘）+静默错值数，三面（mismatch/timeout/
suite）分表；flaky retry-once 双计数不改首跑；
落点荐乙机器可读单源+生成视图；合并次序
已裁生效条先行→AB0/D0 补裁定号转正→待实施
批形锁条→消费切换与 PQ10 stderr 同段。
探针规格 P-K1..K6（逐类抽样/命中未命中/双计数/
静默错值负例/schema 校验/全扫对照），负例被
归一放行即整段失败。只写规格未运行。

## 冲突/缺口（DESIGN §8 G1-G6）

G1 cap 例5 语料副本出处未定位；G2 server 三例
源码差异未定位；G3 AQ/DQ 裁定 relay 号所读
RESULT 未载（候选区不生效待补号）；G4 ASM
stub99 静态推断未实测；G5 tls emit_c 无 pin、
writev loud pin/cap stderr 文锁待补；G6 guard
D1 直查须保响亮形逐字、以本表文口径为参照。

## 待裁问题索引（DESIGN §9 KQ1-KQ10，逐条带荐）

KQ1 格式乙机器可读+视图（JSON 荐）；KQ2 落点
根目录 known-fork-registry.json（荐）；KQ3 id
KF 方案（荐）；KQ4 四列计数三面分表（荐）；
KQ5 aa997 非等价单列禁扩例（荐）；KQ6 无裁定
原文候选区不生效（荐）；KQ7 合并次序四步
（荐）；KQ8 退役墓碑保留（荐）；KQ9 stale
复核沿 TQ4/FQ（荐）；KQ10 消费切换与 PQ10
stderr 同段（荐）。

## 声明

纯静态设计段：未实施、未构建、未跑 suite、
未运行任何探针；lib/test 零改动，三提交只含
三份 Markdown。待 watch 核推回读并汇报 muse。

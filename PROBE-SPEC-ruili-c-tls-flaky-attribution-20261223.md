# PROBE-SPEC ruili-c tls flaky 归因探针规格（2026-12-23）

muse relay 83436 派单配套规格，基线
b9520707ccd0a796ea4ea2d4b88d96cd67304efc、分支
ruili-c-panic-residual-design。**只写规格、不运行**：
本段不构建、不跑 suite、不执行任何探针形；下列
次数/门限为实施段执行口径，预期读数为判定形
描述、非实测。对象 pin：
`tls server asm 1302 mtls openssl`
（test/test_sci.ml:16416-16420 四跑之二，函数
test_tls_server_suite_run test:16239 起）。归因
背景见 DESIGN-ruili-c-tls-flaky-attribution-
20261223.md（测试形为主、环境放大、代码竞态
未证）。

## 通用口径

- 探针形为独立 harness 复刻该 pin 的 server/
  driver 形（同源码模板、同 openssl s_client
  参数、同判定三重条件），不改 test/lib；harness
  落 .tmp 不提交，读数入实施段 RESULT。
- 每跑记录：成败、server out 全文、s_client
  stderr 全文、端口号、server 就绪时刻与
  connect 时刻差、握手完成时刻、机器负载
  （uptime load）采样。现有报告形丢失的
  s_client stderr（DESIGN 静态点 6）为必采项。
- 失败形分类：F-conn（connect refused/超时）、
  F-hs（握手期 alert/超时）、F-io（握手后读写/
  回显失败）、F-srv（server chk err 且 client
  侧无对应错误）。分类以 stderr 特征为准：
  含 `Connection refused`/`connect:errno` 记
  F-conn；含 `alert`/`handshake failure`/
  `verify` 记 F-hs；回显缺失但 Verification OK
  记 F-io；余记 F-srv。
- 单探针形墙钟上限 10 分钟（家规单次测试上限）；
  超限分批并登记批次数，不放宽单跑判定。
- 与 suite 名集对照：探针失败率只与该 pin
  历史「数跑一红」量级对照，不外推其他登记名
  （ssh/pty/sse/core_pty，残项16 五名集）；与
  语料对照：corpus flaky 边缘 3 例与本 pin
  不同面（DESIGN 语料节），探针读数不入
  sweep 计数，两口径只共享 retry 双计数形。

## P-F1 基线失败率（无负载隔离复跑）

- 目的：测 pin 在隔离、低负载下的本征失败率，
  作 B 加固前后对照基线。
- 形：harness 原样复刻（固定 sleep 0.5+1.0/
  2.0/2.0、探端口关再绑、单次连接），连跑
  50 次，串行。
- 预期读数：若测试形+环境形为主，隔离下
  失败率应低于 suite 内量级（0-2/50）；失败形
  以 F-conn/F-hs 为主。
- 证伪：隔离下仍 ≥5/50 且形集中 F-hs/F-srv
  → 环境形解释力不足，代码竞态权重上调，
  优先 P-F3/P-F5。

## P-F2 负载注入对照

- 目的：验证失败率与负载相关性（残项22 连红、
  残项18 同期 timeout flaky 的负载假说）。
- 形：同 P-F1 harness，背景加 CPU 负载
  （如 4 线程忙等或并行跑语料 sweep 一轮），
  连跑 50 次；与 P-F1 同机同日背靠背。
- 预期读数：负载下失败率显著高于 P-F1
  （如 ≥3 倍或绝对 +4/50 以上），失败时刻
  server 就绪延迟分布右移。
- 证伪：两率无显著差 → 负载假说弱化，转向
  P-F4 端口形或 P-F3 分片形。

## P-F3 握手分片/延迟注入

- 目的：定性 ASM mtls 验证路径对部分 record/
  分片到达的敏感性（代码竞态假说）。
- 形：client 侧经代理或 driver 改造，把
  ClientHello 与客户端 Certificate 飞行分片
  发送并插入 50/200/500ms 间隔，每档 20 次；
  其余同 P-F1。对照档为不分片 20 次。
- 预期读数：若路径健壮，各档失败率与对照
  无差；若敏感，失败率随分片/间隔单调上升
  且形集中 F-hs/F-srv。
- 证伪/判定门：任一分片档失败率 ≥ 对照
  +15 个百分点（20 次计 ≥3 次差）判阳性，
  触发 DESIGN 的 C 路线另段定性；全档无差
  判阴性，代码竞态假说降级。

## P-F4 端口 TOCTOU 注入

- 目的：量化探端口关再绑窗口（test:16285-16290）
  的实际占用概率与失败形。
- 形：harness 在探端口关闭后、server listen 前
  的窗口内，以外部进程抢占同端口（占满全窗口
  与占窗口前半两档），各 10 次；另测无注入时
  窗口时长分布（探端口关闭到 listen 成功）。
- 预期读数：抢占档 server listen 失败、形为
  server err + client F-conn，与历史失败形
  对照是否同形（尤其 server 是否自行退出
  而非挂死，DESIGN 静态点 4）。
- 证伪：抢占形与历史形不同（如 server 挂死
  须外杀）→ TOCTOU 非历史主因，B 路线端口
  重试降为防御性、不计归因。

## P-F5 mtls A/B 对照

- 目的：分离「mtls 握手更长」与「mtls 验证
  路径本身」两解释。
- 形：同 harness 四臂各 30 次串行交错：
  (a) 1302 asm mtls（对象）、(b) 1302 asm
  非 mtls、(c) 1303 asm 非 mtls、(d) mtls
  但 driver sleep 放宽至 4.0/4.0（时序窗口
  放大臂）。负载条件四臂一致。
- 预期读数：测试形假说下 (a)>(b)≈(c) 且
  (d) 回落至 (b) 量级；代码路径假说下
  (d) 仍显著高于 (b)。
- 判定门：(d) 与 (a) 失败率差 <2/30 且
  (a)>(b)+3/30 → 路径假说上调、触发 C
  定性；(d) 回落至 (b)±1/30 → 测试形
  闭合，B 加固为正解。

## P-F6 B 加固形验收（实施段用）

- 目的：B 路线（就绪轮询+端口重试+driver
  连接重试+观测捕获）实施后的验收门。
- 形：加固后 harness 于 P-F2 负载条件下
  连跑 50 次，retry 触发次数单列（双计数）。
- 验收门：首跑失败率较 P-F2 基线下降且
  retry 后终局失败 0/50；任一失败形须带
  完整 stderr 与分段 chk 标识可分类
  （F-conn/F-hs/F-io/F-srv 无一落「未知」）。
- 证伪：加固后首跑失败率不降或出现新形
  → 停 B、转 P-F3/P-F5 定性，不叠加重试
  次数掩盖（DESIGN 静默错值节纪律）。

## 判定汇总口径

- 归因闭合条件：P-F1/P-F2 给出失败率与负载
  关系、P-F5 分离时序窗口与路径、P-F4 定
  TOCTOU 形，三者指向一致才登记成因类定版；
  任一阳性指向代码路径（P-F3 门或 P-F5 门）
  即触发 C 路线，不以 A 登记吞掉。
- 所有探针读数入实施段 RESULT 时带：形编号、
  次数、失败数/率、失败形分布、负载采样、
  与 P-F1 基线的差；不报无分母的「复跑绿」。

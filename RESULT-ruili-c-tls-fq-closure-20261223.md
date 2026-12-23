# RESULT ruili-c KF-TLS-01 FQ 收口（2026-12-23）

依据 muse relay 83467「裁定：FQ1-FQ6按荐走A到B到C」
+ 85892「裁:PQ7 heap帽评估先行;TLS FQ按序;SQ5
类级覆盖;PQ8维持登记」。FQ 细节以 DESIGN
tls-flaky-attribution 末节为准：FQ1 A→B、C 凭探针
触发；FQ2 retry-once 首跑/重试双计数；FQ3 B 四件
全做；FQ4 B 段内先探针；FQ5 仅登记名一名；
FQ6 B 后仍翻红或探针阳性另段。基线 PQ7 头
450240e268fb36f69d966fc797240b78e2e0a845
（suite1533/0，登记 28/0/13），分支
ruili-c-panic-residual-design。前 worker 四提交
（C/A+B/两修正）已在盘，本段接管核 diff、补
G5 pin 真根因修正、跑定向+full suite、更新
登记表。不推送、不发 relay、不改水位，完工待
watch 核推回读汇报 muse。不碰 held（残项11/
166/169/21/24/25、resweep99、ococ hello、
27 备份、SAB），不做 86022 PQ7 实施与 SQ5。

**结论先行：FQ 序齐全落地。C 根因实锤并已修：
ASM tls accept 的 ALPN/SNI 指针借 ClientHello
缓冲，mtls client flight 覆写后 negotiated_json
alpn 变垃圾（可打印时静默错值、转义时 bl=72
响亮 flaky），提前栈拷贝后 probe alpn=h2
6/6 exact。A 登记+retry 双计数、B driver 加固、
G5 emit_c 观测 pin 均在位。full suite
1534/0 rc0（基线 1533+新增 pin1，逐名合），
登记名首跑绿、无 flaky 行，静默错值 0。
登记表 28/0/13 不变、change_log 36→37，
validate/check-view/gate 与 harness S6/T6/U6
全 PASS。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 450240e | PQ7 closure（suite1533/0） |
| C | 262e6d9 | ASM ALPN/SNI 提前栈拷贝 |
| A+B | 8ff12e3 | driver 加固/retry 双计数/G5 pin |
| B修正 | dd8880d | driver python 缩进转义 |
| G5修正 | 4d7481f | weak-stub 裸连接解 accept |
| G5修正2 | 071dbe6 | 裸连接 12s deadline 轮询 |
| G5修正3 | a57c1ee | 裸连接 python 缩进真根因 |
| 登记 | b39e39d | KF-TLS-01 gaps/change_log37 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

改动面：lib/emit_asm.ml +35 行（C 一处）、
test/test_sci.ml（B driver + G5 pin）、登记表
json/md/harness 锚/证据三份。interp/emit_c
lib 零改。

## A/B/C 核对（逐 FQ）

- FQ1/FQ6 C 触发：探针阳性触发，非预修。
  C 拷贝区 rbp+2048（alpn，u8 长≤255）与
  rbp+2304（sni≤768），均为 client-ALPN 表
  （64×16B）选后死区；静态核 copy 点后
  accept 续段无 2048..3071 写入。SNI>768
  不拷贝仍借缓冲，登记 gaps 未验（见下）。
- FQ2 A：仅登记名 `tls server asm 1302 mtls
  openssl` 且仅 F-conn 类 retry-once，打印
  flaky-first/flaky-retry 双计数行；其余类
  （F-hs/F-io/F-srv）与同族三跑不重试。
  FQ5 名集仅此一名，登记表 key 不变。
- FQ3 B 四件：driver 就绪轮询（仅 refused
  重连，裸 TCP 探活会吃掉单 accept 故不用）、
  等 Verification: OK 才写、等回显才关、
  s_client 输出落文件入报告、四分类
  F-conn/F-hs/F-io/F-srv、server chk_cnt
  分段码作失败 rc。端口每 attempt 新探，
  retry 整跑换端口。
- FQ4 探针：前 worker probe（.tmp/tls-fq/
  probe*.py，未入仓）定位 alpn 垃圾；本段
  定向复测见下。B 前基线失败率未在本段
  重测，不冒认失败率下降数字。

## 读数（静默 0 为闸）

- 定向 probe（mtls asm 1302，negotiated_json
  原文打印形）：6/6 srv 原文
  `{"version":"TLSv1.3","cipher":"TLS_AES_256_GCM_SHA384","alpn":"h2"}ok\n`
  rc0、client rc0、Verification: OK、回显
  hello-srv。注：probe 脚本 ok 判定未计 json
  前缀而误标 F-srv，以原始输出为准披露。
- G5 pin exact（standalone 同形）：emit_c
  mtls 形 rc1，输出含
  `unimplemented extern sa_std_tls_server_accept`
  与 `err\n`，weak-stub 响亮不静默成功。
  新增 pin 1 名：
  `tls server emit_c 1302 mtls weak-stub`。
- full suite 三跑逐名：suite2 1533/1、
  suite4 1533/1，唯一 FAIL 均为 G5 pin
  rc124（裸连接 python 因 OCaml 串 `\n` 后
  空格 IndentationError 从未连接，071dbe6
  连接窗假设被 suite4 证伪，a57c1ee 改
  `\t` 转义为真修正）；suite5 尾行原文
  `1534 passed; 0 failed; 0 skipped` rc0，
  日志 .tmp/tls-fq/suite5.log。名集差：
  基线 1533 + G5 新增 1 = 1534，FAIL 逐名 0。
- tls 组 exact 行（suite5）：1302 asm /
  1302 mtls asm / 1303 interp / 1303 interp
  client / 1303 asm / G5 weak-stub 六名全 ok；
  三跑 mtls 均首跑绿、无 flaky-first 行。
  flaky 逐名登记：本段无新 flaky 名，
  G5 rc124 两跑为确定性缺陷已修，不入
  flaky 登记。
- 静默错值 0 口径：negotiated_json exact
  原文（非仅 bl 长）、client 三重判定
  （cipher 名+Verification: OK+回显）、
  G5 rc/文 exact、suite FAIL 逐名。
  478 全扫未跑：interp/emit_c lib 零改，
  478 口径（interp 对 emit_c）不受影响；
  ASM 面由 probe/pin 锁。

## 登记表

entries/candidates/tombstones 28/0/13 不变，
change_log 36→37（末条 tls-fq-closure，
85892），registry_sha256
1b8b33ae51c772b7778487cf4fdc6d5dae787d67e1dfd7f58dd0883b0068598a。
KF-TLS-01 status/shapes/key 不变，gaps 更新
三条（G5 已补 pin、C 已修+SNI>768 登记、
A/B 落地+首跑率待观察），last_seen 更新，
ruling files 增本 RESULT。cause 枚举外值
曾被 validate 拒，已回 `flaky 测试形`。
generate 重生成视图后 validate（--probes）
violations []、check-view diffs []、gate
--expect 28,0,13 --untested 0 ok；harness
S6/T6/U6 全 PASS（U6 锚同步 change_log37，
证据行 73/107/139）。

## 86110 @test 只读核查（不扩大实施面）

本树有带 @test 走解释执行的 harness 一处：
bin/main.ml do_test（318-373 行）逐个
Interp.call_named（345 行）解释执行 @test
函数，stdout/stderr 吞弃、无 native 路径。
树内无 .sa 文件带 @test（grep 全树 0），
lib/flattener.ml:987 为 @test 语法识别、
tools/corpus_runner.py:23 注释提及 @test
unit 文件跳 native。按 86110 口径此
do_test 待切 native（生成 main 逐个调用走
build-asm→as/ld），本段只登记清单不实施。

## 未验项明列

1. SNI>768：不拷贝仍借 ClientHello 缓冲，
   超长 SNI negotiated sni 垃圾面未验，
   已登记 KF-TLS-01 gaps。
2. 登记名首跑失败率长期观察：本段三跑
   首跑绿不足以销登记，stale=2/
   consecutive_red=3 不变，连绿 N 未裁。
3. B 前基线失败率对照未重测（FQ4 探针
   为根因定位形，非失败率基线形）。
4. interp 端 negotiated_json alpn exact
   未单独 probe（suite 1303 interp 形
   bl 长判定绿）。
5. 478 全扫未跑（理由见上）。

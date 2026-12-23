# REANCHOR ruili-c P-K6 重锚（2026-12-23，开跑前）

muse relay 84088 派单原文：「派P-K6重锚全扫+suite/语料实测,叠042eaa9,推回读报结果。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
042eaa9f6c548ded81abefbc9bdbbf6471cda727
（开工现读 HEAD/分支一致、工作树干净、磁盘
113G 可用，已读 AGENTS.md、PROBE-SPEC
registry P-K6 节、preimpl-gate DESIGN
GM-K6/YQ6/YQ7/XQ7/XQ8、segment3-impl
RESULT P-K6 就绪清单与回退开关口径）。
本文件为 GM-K6③/YQ6 开跑前重锚落盘：
当时读数逐项报差、差可解释才开跑；旧锚
（残项23 mismatch9/suite1428）只作时点对照、
不直接对账（XQ7）。不推送、不发 relay、
不改水位；不碰残项11/166/169/resweep99/
ococ hello/SAB。

## 1. 当时锚（开跑前现读）

- 代码面：`git diff fb4ecee..042eaa9 -- lib
  test bin` 为空（fb4ecee=残项23 RESULT
  提交，旧锚读数出处 RESULT-ruili-c-
  residual23-20261223.md suite/语料节）。
  即旧锚时点后 lib/test/bin 语义零改动，
  段一至段三只改登记表/视图/工具/证据/
  文档（segment3-impl RESULT 同口径）。
  推论（待实测证伪）：suite 名集与语料
  mismatch 构成应与旧锚同，差只应来自
  flaky/timeout 环境面。
- 登记表面：entries 39 / candidates 1 /
  tombstones 0 / change_log 20，layers
  A23/B12/C5（validate 机检 ok、violations
  空）；known-fork-registry.json 2308 行
  md5 df4c85c86544f6aad4de673f4d6c5ac4、
  规范化 sha256 2ed58d8ec4e6ff6125af9208
  c8af148ebbe150da8ddd3bd7f6a9da9e5f65cbc5；
  视图 md5 e49c2a93df5cfb147eb1465802525432。
  唯一候选 KF-CAP-05（9d8c7d5e5b recv
  负 len）如实留候选（VQ8）。
- 回退开关（XQ8/GM-RB）：tools/corpus_runner.py
  --known-fork-mode off/shadow/on 在位、
  默认 off（原 status 语义不变）；consumer
  judge mode=off 不判定、shadow 只产证据、
  on 正式计数。保留至 P-K6 对账通过，
  移除须对账证据+muse 确认双签（YQ7荐），
  本段不自判移除。
- 对账口径（P-K6 原文）：语料全扫一轮对照
  未解释 mismatch 0、登记等价列=mismatch9
  中 cap5+abort1（DIR aa997 入非等价列、
  另 2 入 held 列）、timeout 面基集 10/
  边缘 3 分列、静默错值 0；差一即停报
  不调表。静默错值 0 为硬门（C3-1 先判）。

## 2. 旧锚逐项（时点对照，非对账基准）

残项23 时点（fb4ecee 树，RESULT 原文）：
suite 1428 passed/0 failed/0 skipped
（名集对残项22 +24/-0，tls mtls 名转绿
flaky 不冒认修复）；语料 478 例（interp
run 对 build-c+cc，exit/stdout 逐字，
5s 超时）mismatch 9、match 317、
emit_reject 115、match_stub 18、
stub_surface 7、timeout 12、cc_fail/
buildc_fail 0、静默错值 0。

mismatch 9 构成逐名/hash（旧锚）：
- abort 登记 1：d49c0efa46 abort_src
  （interp 134 / emit_c -6）→ KF-ABT-01；
- cap 响亮形 5：f043b8a771 send、
  0a2362ff5e sendto、a33df6abe4 write、
  20b9cc63b3 loud_cap_src（以上 4 为
  KF-CAP-01..04 登记等价）、9d8c7d5e5b
  recv_src（KF-CAP-05 候选，未转正）；
- L5 DIR held 3：0222a233a8（KF-DIR-01）、
  ede20be5ee（KF-DIR-02）、aa9973f338
  （KF-DIR-03 登记非等价）。

注（口径差登记，不调表）：P-K6 原文等价列
cap5+abort1 含候选 KF-CAP-05，且 DIR 另 2
入 held 列；登记表内 KF-CAP-05 为候选
（候选命中 V-NONORM，segment3 D4 实测）、
KF-DIR-01/02 status=登记等价（equiv_class
dir-held）。全扫判定按盘上工具实际输出
逐名报，不以 P-K6 预期列改写判定结果；
列差如实登记待 muse 定性。

timeout 面（登记表构成）：基集 10
KF-TMO-01..10（45cf214bd6 httpfetch、
b379df7654 httpasync、e4bc24474d
rsakeygen、acfa451075 cpu_ns、
ad9bab9cfa asm_mirror、561a74df1f/
aa9be8cd9b/ca81c6fbd7 server_src、
856b063763 m、b035b476ae thr_sig，
status 登记等价）；边缘 3 KF-TMO-11..13
（29755ec96b、2f386f544b、9127ab8fd9，
status flaky 边缘）。旧锚实测 timeout 12
=基集 10+边缘 2（29755ec96b/9127ab8fd9
当跑超时，2f386f544b 当跑未超时）——
边缘面跑间漂移为已知 flaky 形，差以
逐名当跑状态解释，不冒认消解/新增。

## 3. 开跑判据

差可解释（代码面零改动+登记表 39/1/0+
开关在位+口径差已登记），GM-K6③ 过，
开跑：suite 全量实测（名集对旧锚 log
逐名 diff）+语料 478 全扫（同 r23 口径
脚本形，叠加 consumer mode=on/shadow/off
三面判定证据）。单次测试上限 10 分钟。
对账不过（未解释>0/静默>0/列差）先确认
开关切回 off（默认态）再报，不调表、
不改期望、不移除开关。

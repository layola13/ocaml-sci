# RESULT ruili-c 段94 接口段 capability-contract metadata（2026-12-27）

依据 muse relay 99621「seg93入账。seg94按99565裁定
接口段emit_c识别capability-contract元数据pin3f4637f
严格校验畸形响亮拒，然后手写C int64/fptosi溢出
探针，再block-list链。」本段只做 metadata 认行
收尾；int64/fptosi 探针与块清单链不做，待 muse 派。
基线 c6345f17ae94f800dbff3a306bf0b861a9141463
（段93头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
不推送、不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）；不碰 held（resweep99、
inventory166/169、residual11/21/24/25、ococ
hello、SAB）。原 worker 五提交未收口，本轮续跑
尾段 suite、478、字节核查、登记与本 RESULT；
开工现读与 brief 合（头 ce0b1c1、A1985+B426 已
定版、B 日志与段93同、tracked 干净、磁盘约 99G），
修正后 A4 全量复跑日志在盘（635/0/0，见下）。

**结论：capability-contract metadata 严格认行
闭合，生成 C 与段93逐字节等价，闸过。** flattener
（SA 文本入口，emit_c/interp/asm 共用）逐字镜像
BEAR pin 3f4637f 校验器与拦截位置：contract 注册
行、handle 释放行、函数头 `-> T fails <kinds>`
后缀严格校验后 no-op，`assume_cap` 根授权绑字面量
0（与 renounced cap 传 0 同）；畸形 trap
ForbiddenSyntax 带 metadata 专用消息，响亮拒不
静默吞。合法组合样本生成 C 与去 metadata 等价
样本逐字节同（md5 46e00aba），畸形 23 例全 rc=1。
一处与 pin 的偏差如实登记：handle/assume_cap
拦截收窄到 metadata 位置（第二 token 为 `fails=`/
多 token rhs），语料寄存器名 handle 不回归
（cee37e521d with-C 362→363 回正、默认 C md5 回
段93值 07ce52bd）；pin 拦截更宽，语料字节等价/
无回归要求优先。语义执法（contract id 对应、
kinds 子集、token 线性）pin flattener 亦不查，
本段同不查，属 SLA 前端与 BEAR checker 面，
不发明。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | c6345f1 | 段93头 |
| checkpoint | ac86b5b | pin 形状 probe + PROBE 文件（标 unproven 先落盘） |
| 实施 | 7cf7f0c | flattener 严格识别 metadata（pin 3f4637f） |
| pin | 4e7ef70 | cap94 pin 7 名（先经 A4 单独跑 634/0） |
| 修正 | 5e37669 | metadata 关键字仅 metadata 位置保留，语料 handle 寄存器兼容，pin +keyword_register_compat 共 8 名 |
| pin 修正 | ce0b1c1 | keyword_register_compat move 语义样本修正（A4 634/1 唯一 FAIL 后） |
| 登记+证据 | 3b1580a | change_log133、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- pin 形状证据（盘上现读，PROBE-ruili-c-cap94-
  capability-contract-20261227.md 91 行 md5
  6d68860d）：`git fetch origin bear-ocaml-asm`
  后 origin/bear-ocaml-asm = FETCH_HEAD =
  3f4637f05389c8d94f85518df447669f945196ef，与
  pin 全号逐字合（只 fetch 读形状，未合并/未
  rebase/未改 pin）。形状四类：注册行
  `contract <id> cap_fs|cap_net|fails line <n>`；
  释放行 `handle fails=<kinds> from
  contract:<id>:<n>|entry_policy`；根授权
  `<dst> = assume_cap cap_fs|cap_net from
  contract:<id>:<n>`（无 entry_policy 形，裸行
  非法）；函数头后缀 `-> T fails <kinds>`（T 单
  token，可带 `!` 或 nominal `cap_fs(i64)`，头内
  出现 fails 而非此形即畸形）。kinds 文法：`none`
  单独，或 io/net/oom/parse/arith/unknown 逗号表
  （pin 允许重复项；`none,io`、空表、尾逗号
  非法）。token 参数是既有 nominal 形
  `__sla_cap_fs: cap_fs(i64)`，parse_nominal_type
  已接受，无新类型面。
- fail-before（基线现读，.tmp/cap94/probe.py）：
  合法组合样本（contract×3 + @extern 头 fails +
  函数头 fails io,net + handle 两形 + assume_cap
  两形）rc=1 `unrecognized line 'contract
  sla_main_cap_fs cap_fs line 2'`；fallible 头
  `-> i64! fails arith` rc=1 UnsupportedType。
  去 metadata 等价样本 rc=0，生成 C md5
  46e00aba9865320b869a327c8f9b9f62。畸形 23 例
  （contract 5/handle 7/assume 6/头 5）基线全
  rc=1 响亮拒，但为通用 unrecognized/multi-word/
  UnsupportedType，无 metadata 专用口径。十一形
  四模式 44 份基线现读与段93 final 逐份 md5 同
  （默认总量 427630）。
- 选择理由：实施点选 flattener 而非 emit_c 预扫
  ——预扫会使 build-c 与 check/interp 口径分叉且
  与 pin 不合；镜像 pin 校验器与拦截位置，不新
  发明形状、不放宽、不收紧（语料兼容收窄除外，
  见下披露）。

## 实施面

- lib/flattener.ml（+105 行）：新增
  contract_fails_kinds_ok / contract_ref_ok /
  contract_line_ok / handle_line_ok 四校验器；
  contract 在 classify_direct 拦截（校验后无
  指令），handle 在 classify_line 折叠前拦截
  （fails= 否则读作赋值），assume_cap 在
  classify_assignment 拦截（绑 Assign Imm 0），
  头后缀在 parse_header fallible 剥离前剥离校验。
  畸形消息：`malformed contract metadata line`、
  `malformed handle contract line`、`malformed
  assume_cap contract grant`、`invalid fails
  kinds`、`malformed fails suffix in function
  header`，全 ForbiddenSyntax。
- 语料兼容修正（5e37669，披露）：首版 handle
  拦截过宽，语料复跑抓到 cee37e521d httpsse_src
  寄存器名 handle（`handle = load hslot+0`）被
  误判畸形 handle metadata，with-C 363→362。
  收窄：handle 仅第二 token 为 `fails=...` 时
  拦截，assume_cap 仅多 token rhs 拦截（裸
  `x = assume_cap` 仍普通寄存器赋值）；畸形
  metadata 仍响亮 trap，其余 handle 行按既有
  口径拒。cee37e521d 默认 C md5 回段93值
  07ce52bd63d454a6a5f229239688df4d（本轮现读
  复核）。pin flattener 拦截更宽——偏差登记在
  提交信息、登记表 note 与本文件，不冒认与 pin
  逐字同拦截。
- test/test_sci.ml：cap94 pin 8 名
  （legal_byte_eq_stripped 默认+escape 两模式
  字节等、legal_run42、malformed_contract、
  malformed_handle、malformed_assume_cap、
  malformed_header_fails、kinds_grammar_legal
  含 none/六 kinds 全表/重复 io 按 pin/fallible
  头、keyword_register_compat）。pin 修正
  （ce0b1c1）：keyword_register_compat 首形
  `x = assume_cap` 移动寄存器致 `!assume_cap`
  双释放 UseAfterMove（A4 复跑 634/1 唯一 FAIL，
  判红看失败名），样本修正为语料 handle=load 形
  经 x 单释放，CLI check OK 后提交；修正后 A4
  全量复跑 635/0/0 定版（日志在盘，本轮现读）。

## 等价证据（零字节变化）

- 合法样本：build-c rc=0，生成 C md5
  46e00aba9865320b869a327c8f9b9f62，与去 metadata
  等价样本逐字节同（默认与 escape 两模式，escape
  md5 ad2ddc8d16cfea6f5983b96559c7b18a 两样本同）；
  interp run rc42（pin legal_run42）；check OK。
  本轮 probe-final 复跑：合法 3 例 rc=0，畸形
  23 例全 rc=1 ForbiddenSyntax 带 metadata 专用
  消息（裸 assume_cap 为 unrecognized line 响亮
  拒），与实施提交口径合。
- 十一形四模式 44 份 md5 与段93基线逐份同
  （默认 427630）：final 与本轮收尾 verify 重跑
  两轮同（verify.json 与 base.json、段93
  final.json 逐项等）；逃生 SA_EMIT_C_BLOCKLIST=0
  十一形四模式 md5 亦与基线逐份同。metadata
  no-op 通过不改变生成 C，零差，无掩盖项。
- 语料 363 例四模式 1452 份 md5 与段93 final
  逐份同：corpus-final 与本轮 corpus-verify 两轮
  对段93 corpus-final 逐份比对 diffs 0（总量逃生
  32383311/shrink_only 17618702/pool_only
  32378749/默认 17615524，with-C 363）。
- 双跑汇总不变：blocks 4083、units 97677、
  chunks 97681、coarse_chunks 94606、gap_bytes 0、
  text_only 0/list_only 0、ws 393/22（span 归属
  度量，输出差 0）、name_mismatch 1 例
  29755ec96b（const_fill constructor 文本名
  __attribute__ 伪影，段79登记延续）、
  drop_mismatch 0、ambig 403 chunk/10694 字节；
  fam_aligned 64134、fam_uncovered 30472、
  span_covered 64134（67.8%）、fine_anchored
  82160（86.8%）、ref_fallback 0、
  ref_closure_extra_entry 1031 全不变。

## 测试与门禁口径

- suite：**分段定版** 2424/0/0，非 full 一次
  定版，如实披露。口径同段93（A=main 首段 33
  调用计数门控四段、B=31、尾=3，67 调用恰覆盖
  一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版，seg.py finally
  还原）：A 450+450+450+635=1985/0/0（段93
  A1977+pin 净增 8；日志 631/631/631/816 行 md5
  9d453a81/1ffaca1d/234c347d/ac1b36a7，A1-A3 与
  段93逐字节同，A4 含 cap94 8 名全 ok）；B
  426/0/0（428 行 md5 c6cf2b7d 与段93同）；尾
  13/0/0（15 行 md5 e8e34230 与段93同，本轮
  补跑）。抖动披露：A4 修正前 634/1 唯一 FAIL
  cap94 keyword_register_compat 为样本 move 语义
  真红（非抖动），修正后 635/0 定版；其余分段
  无抖动。TMPDIR 全程落 .tmp/cap94/tmpdir。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/cap94/tmpdir，本轮跑）：首扫
  match344/mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout11 静默0；抖动例
  29755ec96b（interp 超时、C rc0，段93该例为
  match）串行复跑 interp/build-c/cc/C 三轮 rc0
  输出等，定版 match345/mismatch0/timeout10
  静默0 未解释0，与段93定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 132->133（末条 cap94-capability-
  contract-metadata，99621，type 改，entry_id
  -），layers A24/B12/C5 不变，registry_sha256
  6d6fc319dd1d7bedfa83d2ee471bbcd90760f45fba32f
  b61b38cd65b35cfdede。validate（--probes
  known-fork-registry-negative-probes.json）
  violations []、generate 视图后 check-view
  diffs []、gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据行
  73/104/138，锚同步 change_log133/末条 99621，
  segment1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-cap94-evidence-
  20261227.jsonl 12 行（十一形双跑含 fam/ref/
  span/cp 字段+语料汇总含 sweep 定版与 cap94
  pin 读数）md5 044bcbb2be8f267d7a1fc2bc478d84a8。
  原始基线/final/verify、语料双跑、suite 日志、
  sweep/jitter/harness 日志在 .tmp/cap94/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 下一刀按 99621 顺序待 muse 派（不自派）：
  手写 C int64/fptosi 溢出探针，再 block-list
  链。本段未做，不冒认。
- 语义执法残差：contract id 与注册行对应关系、
  kinds 子集、token 线性/持有证据链，pin
  flattener 亦不查，本段同不查，属 SLA 前端与
  BEAR checker 面；BEAR 若改 pin 形状须重新
  对齐（pin 仍 3f4637f，未合并未改）。
- 拦截偏差残差：handle/assume_cap 仅 metadata
  位置保留关键字，与 pin 更宽拦截的偏差已登记；
  若语料外程序把寄存器名 handle/assume_cap 用在
  metadata 形位置，仍按畸形 metadata 响亮拒，
  不静默错认。
- 多 token 返回类型带 fails 后缀 pin 判畸形，
  本段同判（malformed_header_fails 钉住）。
- 刀五（删文本解析）仍未做，fam_uncovered
  30472 条名/判定/引用/span 仍派生，障碍未消失
  （段93口径延续，本段 metadata 不改变该读数）。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与二进制
  体积口径分开。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

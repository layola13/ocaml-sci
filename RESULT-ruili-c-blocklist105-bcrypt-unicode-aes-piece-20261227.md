# RESULT ruili-c 段105 bcrypt/unicode/aes 续拆 span（2026-12-27）

依据 muse relay 100775「段104入账16c6f619。
段105取1续拆bcrypt/unicode/aes span。」基线
16c6f61939183ed8e5a9e6ddd311abb4df63a192
（段104头，开工现读复核 branch/HEAD 合、
tracked 干净），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做①续拆 bcrypt/unicode/aes 中型字面量
span；47 类型差待 BEAR 不做，刀五删文本解析
不做（分类器保留作 shadow/回退）；BEAR 试拼期
冻结 emit_c 接口与 build-c 接线，本段只做内部
拆片/登记，未动接口/接线；不推送、不发 relay、
不改水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三组拆片闭合且切默认，默认输出与段104
逐字节等价，闸过。** bcrypt（23635B/15 片）+
unicode（235554B/15 片）+aes（9978B/8 片）
三组单字面量逐定义拆片、发射时登记片 span，
合计 269167B/38 片，沿段92/97/98/101
piece_group 机制（emit_pieces 登记器段102
移除后同形复置），不新发明登记形状。shadow
双跑对账全零差（语料 span_covered
65310→65348，span_exact=span_covered，
ws_diff/mismatch/missing/fallback 全 0）才
切默认，带逐条目 exact 守卫回退。切后
span_covered 65310（69.0%）→65348/94606
（69.1%），未覆盖 span 29296→29258。分账：
本段只攻 span，三组 38 条的名/判定/引用仍
分类器派生，fam_aligned 65310/
fam_uncovered 29296/fine_anchored 83303
（88.1%）/derived 11303 不变——如实分账，
不冒认族登记或刀五障碍消失。单字面量
≥2000B emit 点至此清零（probe 实测恰余
此三组）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 16c6f61 | 段104头 |
| checkpoint | b090407 | 三组拆片+emit_pieces 复置，shadow only（标 unproven 先落盘，未切默认判定/发射 span 不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 1e4925b | 翻 piece_cut，三组 verdict unit/细条目/发射 span 读源侧片登记，逐条目 exact 守卫回退 |
| pin | e44c026 | blocklist105 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 95d064a | change_log144、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist105/probe105.py，
  基线现读，现抓语料 escape 文本）：单字面量
  emit 点 ≥2000B 恰余 3 个 269167B、est38；
  bcrypt 23635B/15 片 occ语料1/十一形0 est15
  （named14/unnamed1、pp0、multi0、paste 无、
  未终止 0），unicode 235554B/15 片 occ1/0
  est15（named14/unnamed1、pp0、multi0、
  paste 无、未终止 0），aes 9978B/8 片
  occ1/0 est8（named8/unnamed0、pp0、
  multi0、paste 无、未终止 0）；合计
  269167B/38 片/est38，与段104 probe
  est15/15/8 逐条合。基线读数现读复核：
  span_covered 65310（69.0%）、span_piece 0、
  fam_aligned 65310、fam_uncovered 29296、
  fine_anchored 83303（88.1%）、fine_derived
  11303、ref_fallback 0、ref_closure_extra
  1031，十一形 44 份与语料 1452 份 md5 合
  段104 final（默认总量 427630；语料总量
  逃生 32390255/shrink_only 17620004/
  pool_only 32385693/默认 17616826）。
- 选择理由：muse 裁① exactly，三组全拆、
  合计 est38 量级明显小于段101（est199），
  一刀 bounded；pp0、无 paste 宏、无
  multi-name、无未终止片，无真障碍，
  不需分刀；不动 emit_c 接口/build-c 接线。
- shadow 首轮（b090407）即全零差：字节零差
  （十一形 44 份+语料 1452 份 md5 合基线），
  span_covered 65348、span_piece 38 与
  probe est38 逐条合（bcrypt 15×1+unicode
  15×1+aes 8×1）、exact 65348、ws_diff/
  mismatch/missing/fallback 全 0，
  span_piece_from_source 0（未切）、
  fam/fine/ref 记账基线值。无修正轮，
  未带差切换。

## 实施面

- lib/emit_c.ml：三组字面量逐定义拆片，沿
  段101 emit_pieces 登记器发射时登记片 span
  （段102三组升 family 后登记器移除，本段
  同形复置）；名/判定/引用仍分类器派生，
  不做族登记。emit_c 接口与 build-c 接线
  未动（BEAR 试拼期冻结）。
- shadow 机制沿段85-87/90/92/97/98/101
  piece_cut：checkpoint 三组 piece_cut=false，
  span 覆盖/精确计数计三组，但 verdict unit/
  细条目/发射 span 仍分类器 chunk span；
  切默认即翻 cut 标记。pin 合成守卫形证
  shadow 与切语义。
- 切默认：三组条目 verdict unit/细条目/发射
  span 读源侧片登记，逐条目 exact 守卫回退
  （ws-diff/mismatch/缺片回退分类器并计数，
  不静默错剪），span_piece_from_source 38，
  span_from_family 65310 不变。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist105 pin 7 名
  （三组全触发片 span 覆盖 38=15+15+8、
  片 partition 组 span、合成守卫回退、判定=
  文本判定、分账恒等 fine-covered=
  uncovered-piece、逃生独立、REPORT 片
  字段字节不变；pin 程序 sa_bcrypt_hash+
  sa_unicode_normalize+sa_aes_gcm_encrypt，
  covered 200 exact、fam_aligned 162/
  uncovered 105、fine 267/anchored 209/
  derived 58）。既有 pin 程序不触发三组，
  无记账同步需要（suite A1-A3/B/尾日志与
  段104逐字节同为证）。

## 测量读数

- span 覆盖（语料 363 例）：span_covered
  65310→65348/94606（69.0%→69.1%，+38：
  bcrypt 15×1+unicode 15×1+aes 8×1），
  span_exact=span_covered 65348，
  span_piece_covered 0→38，
  span_piece_from_source 38（shadow 期 0），
  span_from_family 65310 不变，
  ws_diff/mismatch/missing/fallback 全 0。
  十一形三组 occ0 span 不变（pin 程序三组
  全触发）。
- 族/引用/锚定分账不变：fam_aligned 65310、
  fam_uncovered 29296、fine_anchored 83303
  （88.1%）、fine_derived 11303、ref_fallback
  0、ref_closure_extra_entry 1031。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变，cp 六向差
  0、cp_byte_eq 全真。
- shadow 双跑（切默认前，b090407）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（span 已计三组 65348，span_piece_
  from_source/fam/fine 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（16c6f61 重建后抓取）：
  十一形四模式与段104 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段104 final 逐份同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认
  17616826），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。登记后另重建 HEAD 复跑
  十一形 44 份+语料 verify，md5 逐份同基线
  （现读）。pin 程序 escape 334525B/default
  9357B。
- 双跑报告 final 复跑：语料汇总 blocks
  4083、units 97677、chunks 97681、
  coarse_chunks 94606、gap_bytes 0、
  text_only 0/list_only 0、ws 393/22
  （span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，
  段79登记延续）、drop_mismatch 0、ambig
  403 chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2490/0/0，非 full 一次
  定版，如实披露。口径同段104（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+701=2051/0/0（段104 A2044+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist105 7 名全 ok；日志
  631/631/631/882 行 md5 9d453a81/
  1ffaca1d/234c347d/1077ae85，A1-A3 与
  段104逐字节同、A4=段104 875 行+pin 7
  行）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段104同）；尾 13/0/0（15 行 md5 e8e34230
  与段104同）。无 FAIL 名、无抖动复跑。
  TMPDIR 全程落 .tmp/blocklist105/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist105/tmpdir）：首扫即
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，无抖动复跑，与段104定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 143->144（末条 blocklist105-
  bcrypt-unicode-aes-piece，100775，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 419356449cd22583d7a15c8f43
  efb1165d46b88f82e46884165b27bdaf86cd0c。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log144/末条 100775，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist105-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 pin105
  读数与 sweep 定版）md5
  2fa66ace1c00b5f55c5036b6182c05b8。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist105/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（65310）定义名/判定/引用/span
  四者皆源侧，piece 组条目 38 span 源侧但
  名/判定/引用仍派生，余下派生面：
  fam_uncovered 29296 条的名/判定/引用、
  未覆盖 span 29258 条细条目；单字面量
  ≥2000B emit 点已清零，余大字面量 chunk
  span 切分不再有整组未拆者。47 类型差待
  BEAR。下一刀建议待 muse 裁（不自派）：
  bcrypt/unicode/aes 逐族登记（名/判定/引用
  源侧化，沿段83/84/88/89/91/93/99/100/
  102/103/104 family 形状；bcrypt
  named14/unnamed1、unicode named14/
  unnamed1、aes named8/unnamed0，登记前
  probe 引用表）为自然续刀。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 片登记维护纪律：三组字面量增删定义时须
  同步拆片，否则 exact 守卫 ws_diff/mismatch/
  missing 计数先报（REPORT 字段+pin），
  span 自动回退分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

# RESULT ruili-c 段97 crypto/env 续拆 span（2026-12-27）

依据 muse relay 100056「段96入账96f98b92，
段97继续，47类型差待BEAR。」背景序：99621
派 metadata（段94）→手写C int64/fptosi探针
（段96）→再 block-list 链；段93 残差下一刀
①续拆 crypto/env span，本段取①。
基线 96f98b920420ce5f42a30044762d8e9acb5e9c4c
（段96头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做①续拆 crypto/env 中型字面量 span；
47 类型差待 BEAR 不做，逐族登记不做，刀五删
文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：两组拆片闭合且切默认，默认输出与段96
逐字节等价，闸过。** crypto（50909B/64 片）+
env（23473B/64 片）两组单字面量逐定义拆片、
发射时登记片 span，合计 74382B/128 片，沿
段85-87/90/92 piece_group 机制扩组，不新发明
登记形状。shadow 双跑对账全零差（语料
span_covered 64134→64646，span_exact=
span_covered，ws_diff/mismatch/missing/
fallback 全 0）才切默认，带逐条目 exact
守卫回退。切后 span_covered 64134（67.8%）
→64646/94606（68.3%），未覆盖 span
30472→29960。分账：本段只攻 span，两组
512 条的名/判定/引用仍分类器派生，
fam_aligned 64134/fam_uncovered 30472/
fine_anchored 82160（86.8%）不变——如实
分账，不冒认族登记或刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 96f98b9 | 段96头 |
| checkpoint | 21a4ebe | 两组拆片+emit_pieces 登记器恢复，shadow only（标 unproven 先落盘，未切默认判定/发射 span 不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 190e550 | 翻 piece_cut，两组 verdict unit/细条目/发射 span 读源侧片登记，逐条目 exact 守卫回退 |
| pin | 66515c6 | blocklist97 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 01fa43e | change_log136、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist97/probe97.py，
  基线现读，段96语料 escape 文本）：单字面量
  emit 点 ≥2000B 共 21 个 868145B、est1214
  条；crypto 50909B/64 片 occ语料4/十一形0
  est256（named63/unnamed1、pp0、multi-name
  0、paste 无、未终止 0），env 23473B/64 片
  occ4 est256（named46/unnamed18、pp8、
  multi 0、paste 无、未终止 0）；合计
  74382B/128 片/est512。基线读数现读复核：
  span_covered 64134（67.8%）、span_piece 0、
  fam_aligned 64134、fam_uncovered 30472、
  fine_anchored 82160（86.8%）、fine_derived
  12446、ref_fallback 0、大字面量残差
  868145B，十一形与语料 1452 份 md5 合
  段96 final（默认总量 427630；语料总量逃生
  32390255/shrink_only 17620004/pool_only
  32385693/默认 17616826）。
- 选择理由：muse 裁① exactly，两组全拆，
  合计 74382B/128 片低于段92 四组
  89283B/371 片与段90 http 组合
  148821B/218 片，一刀 bounded；无 paste
  宏、无 multi-name、无未终止片，pp 片是
  普通分类器 chunk，无真障碍，不需分刀。
- shadow 首轮（21a4ebe）即全零差：字节零差
  （十一形 44 份+语料 1452 份 md5 合基线），
  span_covered 64646、span_piece 512 与
  probe est512 逐条合（crypto 64×4+env
  64×4）、exact 64646、ws_diff/mismatch/
  missing/fallback 全 0。无修正轮，未带差
  切换。

## 实施面

- lib/emit_c.ml：两组字面量逐定义拆片，
  emit_pieces 登记器恢复（段93四组升族后曾
  删除），发射时登记片 span；名/判定/引用
  仍分类器派生，不做族登记。
- shadow 机制沿段85-87/90/92 piece_cut：
  checkpoint piece_cut=false，span 覆盖/精确
  计数计两组，但 verdict unit/细条目/发射
  span 仍分类器 chunk span；切默认即翻 cut
  标记。pin 合成守卫形证 shadow 与切语义。
- 切默认：两组条目 verdict unit/细条目/发射
  span 读源侧片登记，逐条目 exact 守卫回退
  （ws-diff/mismatch/缺片回退分类器并计数，
  不静默错剪），span_piece_from_source
  512，span_from_family 64134 不变。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist97 pin 7 名
  （两组全触发片 span 覆盖 128=64+64、
  片 partition 组 span、合成守卫回退、判定=
  文本判定、分账恒等 fine-covered=
  uncovered-piece、逃生独立、REPORT 片
  字段字节不变）。既有 pin 程序不触发两组，
  无记账同步需要（suite A1-A3/B/尾日志与
  段96逐字节同为证）。

## 测量读数

- span 覆盖（语料 363 例）：span_covered
  64134→64646/94606（67.8%→68.3%，+512：
  crypto 64×4+env 64×4），span_exact=
  span_covered 64646，span_piece_covered
  0→512，span_piece_from_source 512
  （shadow 期 0），span_from_family 64134
  不变，ws_diff/mismatch/missing/fallback
  全 0。十一形两组 occ0 span 不变（pin
  程序两组全触发）。
- 族/引用/锚定分账不变：fam_aligned 64134、
  fam_uncovered 30472、fine_anchored 82160
  （86.8%）、fine_derived 12446、ref_fallback
  0、ref_closure_extra_entry 1031。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变，cp 六向差
  0、cp_byte_eq 全真。
- shadow 双跑（切默认前，21a4ebe）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（span 已计两组 64646，span_piece_
  from_source/fam/fine 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（96f98b9 重建后抓取）：
  十一形四模式与段96 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段96 final 总量口径合。
- shadow/切后/HEAD final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32390255/
  shrink_only 17620004/pool_only 32385693/
  默认 17616826），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。收尾另重建 HEAD 复跑
  十一形 44 份，md5 逐份同基线（现读）。
- 双跑报告 final 复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/list_only 0、
  ws 393/22（span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，段79
  登记延续）、drop_mismatch 0、ambig 403
  chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2434/0/0，非 full 一次
  定版，如实披露。口径同段96（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+645=1995/0/0（段96 A1988+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist97 7 名全 ok；日志 631/631/631/826
  行 md5 9d453a81/1ffaca1d/234c347d/5734af58，
  A1-A3 与段96逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段96同）；尾 13/0/0（15 行
  md5 e8e34230 与段96同）。过程披露：A1-A3
  合跑被外层 570s 超时截断 A3 且 test 变体
  残留，git 还原 pin 版后 A3 单独复跑
  450/0/0 定版且日志与段96逐字节同；无
  FAIL 名。TMPDIR 全程落
  .tmp/blocklist97/tmpdir，无 tmpfs 满异常。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist97/tmpdir）：首扫即
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，无抖动复跑，与段96定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 135->136（末条 blocklist97-
  crypto-env-piece，100056，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 d08c4cfc5448e4d952a1b08b8b
  454d2beef667bcdf19f75867e7f88c78a7ddcb。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log136/末条 100056，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist97-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 368d3e097d1f523e501ac12636b423a6。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist97/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（64134）定义名/判定/引用/span
  四者皆源侧，piece 组条目 512 span 源侧
  但名/判定/引用仍派生，余下派生面：
  fam_uncovered 30472 条的名/判定/引用、
  未覆盖 span 29960 条细条目、其余大字面量
  793763B（868145-74382）chunk span 切分仍
  文本法。47 类型差待 BEAR（100056）。
  下一刀建议待 muse 裁（不自派）：
  ①crypto/env 逐族登记（名/判定/引用源侧化，
  沿段83/84/88/89/91/93 family 形状；两组
  named 63/46、unnamed 1/18、multi 0、
  paste 无，登记前 probe 引用表）或
  ②续拆 ecdsa/ed/od1/mem 等中型字面量 span
  （probe est140/116/105/104，拆前须 probe
  复核）或未登记 present 族（multipart/
  regex/json/toml/yaml/cookie/term 语料
  occ0）先拆片后登记。字面量词法扫描刀五后
  仍保留，那是词法不是块边界猜测。
- 片登记维护纪律：两组字面量增删定义时须
  同步拆片，否则 exact 守卫 ws_diff/mismatch/
  missing 计数先报（REPORT 字段+pin），
  span 自动回退分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

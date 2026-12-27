# RESULT ruili-c 段101 rsa/core2/fe 续拆 span（2026-12-27）

依据 muse relay 100404「段100入账。下一刀裁①续拆
rsa/core2/fe span，段101继续，真实现带测试、推后
报号回读。」基线
e484e9a16b1aad9b2bab4938d5ffefc8df3e2aea
（段100头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 未删
未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做①续拆 rsa/core2/fe 中型字面量 span；
②未登记 present 族先拆后登不做，47 类型差待
BEAR 不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改
水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三组拆片闭合且切默认，默认输出与段100
逐字节等价，闸过。** rsa（10548B/13 片）+
core2（47179B/61 片）+fe（ed||ecdsa field
core，2803B/10 片）三组单字面量逐定义拆片、
发射时登记片 span，合计 60530B/84 片，沿
段90/92/97/98 piece_group 机制（emit_pieces
登记器段100移除后同形复置），不新发明登记
形状。shadow 双跑对账全零差（语料
span_covered 65111→65310，span_exact=
span_covered，ws_diff/mismatch/missing/
fallback 全 0）才切默认，带逐条目 exact
守卫回退。切后 span_covered 65111（68.8%）
→65310/94606（69.0%），未覆盖 span
29495→29296。分账：本段只攻 span，三组
199 条的名/判定/引用仍分类器派生，
fam_aligned 65111/fam_uncovered 29495/
fine_anchored 83109（87.8%）/derived 11497
不变——如实分账，不冒认族登记或刀五障碍
消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | e484e9a | 段100头 |
| checkpoint | fb93e4b | 三组拆片+emit_pieces 复置，shadow only（标 unproven 先落盘，未切默认判定/发射 span 不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 3549aac | 翻 piece_cut，三组 verdict unit/细条目/发射 span 读源侧片登记，逐条目 exact 守卫回退 |
| pin | 08e8417 | blocklist101 pin 7 名+pin97-100 记账机械同步（先经 suite A4 单独跑核输出） |
| 登记+证据 | 1d2259f | change_log140、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist101/probe101.py，
  基线现读，现抓语料 escape 文本）：单字面量
  emit 点 ≥2000B 共 15 个 725654B、est237；
  rsa 10548B/13 片 occ语料6/十一形0 est78
  （named12/unnamed1、pp1、multi0、paste 无、
  未终止 0），core2 47179B/61 片 occ1/0
  est61（named52/unnamed9、pp6、multi0、
  paste 无、未终止 0），fe 2803B/10 片 occ6/0
  est60（named9/unnamed1、pp0、multi0、
  paste 无、未终止 0）；合计 60530B/84 片/
  est199，与段98 probe est78/61/60 逐条合。
  基线读数现读复核：span_covered 65111
  （68.8%）、span_piece 0、fam_aligned 65111、
  fam_uncovered 29495、fine_anchored 83109
  （87.8%）、fine_derived 11497、ref_fallback
  0，十一形 44 份与语料 1452 份 md5 合段100
  final（默认总量 427630；语料总量逃生
  32390255/shrink_only 17620004/pool_only
  32385693/默认 17616826）。
- 选择理由：muse 裁① exactly，三组全拆、
  合计 60530B/84 片/est199 量级明显小于段98
  （68109B/118 片/est465），一刀 bounded；
  pp 片（rsa1/core2 6）沿段86-98 piece 形状，
  无 paste 宏、无 multi-name、无未终止片，
  无真障碍，不需分刀。
- shadow 首轮（fb93e4b）即全零差：字节零差
  （十一形 44 份+语料 1452 份 md5 合基线），
  span_covered 65310、span_piece 199 与
  probe est199 逐条合（rsa 13×6+core2 61×1+
  fe 10×6）、exact 65310、ws_diff/mismatch/
  missing/fallback 全 0，span_piece_from_
  source 0（未切）、fam/fine/ref 记账基线值。
  无修正轮，未带差切换。

## 实施面

- lib/emit_c.ml：三组字面量逐定义拆片，沿
  段98 emit_pieces 登记器发射时登记片 span
  （段100四组升 family 后登记器移除，本段
  同形复置）；名/判定/引用仍分类器派生，
  不做族登记。
- shadow 机制沿段85-87/90/92/97/98 piece_cut：
  checkpoint 三组 piece_cut=false，span 覆盖/
  精确计数计三组，但 verdict unit/细条目/
  发射 span 仍分类器 chunk span；切默认即翻
  cut 标记。pin 合成守卫形证 shadow 与切语义。
- 切默认：三组条目 verdict unit/细条目/发射
  span 读源侧片登记，逐条目 exact 守卫回退
  （ws-diff/mismatch/缺片回退分类器并计数，
  不静默错剪），span_piece_from_source 199，
  span_from_family 65111 不变。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist101 pin 7 名
  （三组全触发片 span 覆盖 84=13+61+10、
  片 partition 组 span、合成守卫回退、判定=
  文本判定、分账恒等 fine-covered=
  uncovered-piece、逃生独立、REPORT 片
  字段字节不变；pin 程序 sa_rsa_pkcs1_verify+
  sa_parse_float+sa_ed25519_sign，covered 313
  exact）。pin97-100 程序触发新组，记账机械
  同步 18 名：pin97/99 crypto 程序经
  crypto_externs 触发 rsa_present（rsa 13 片，
  covered 328→341），pin98/100 ed/ecdsa 程序
  触发 fe（10 片，covered 415→425）；
  piece_groups/span_piece/REPORT 字段与分账
  恒等同步，其余 pin 不触发三组、无同步需要
  （suite A1-A3/B/尾日志与段100逐字节同为证）。

## 测量读数

- span 覆盖（语料 363 例）：span_covered
  65111→65310/94606（68.8%→69.0%，+199：
  rsa 13×6+core2 61×1+fe 10×6），
  span_exact=span_covered 65310，
  span_piece_covered 0→199，
  span_piece_from_source 199（shadow 期 0），
  span_from_family 65111 不变，
  ws_diff/mismatch/missing/fallback 全 0。
  十一形三组 occ0 span 不变（pin 程序三组
  全触发）。
- 族/引用/锚定分账不变：fam_aligned 65111、
  fam_uncovered 29495、fine_anchored 83109
  （87.8%）、fine_derived 11497、ref_fallback
  0、ref_closure_extra_entry 1031。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变，cp 六向差
  0、cp_byte_eq 全真。
- shadow 双跑（切默认前，fb93e4b）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（span 已计三组 65310，span_piece_
  from_source/fam/fine 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（e484e9a 重建后抓取）：
  十一形四模式与段100 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段100 final 逐份同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认
  17616826），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。登记后另重建 HEAD 复跑
  十一形 44 份，md5 逐份同基线（现读）。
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

- suite：**分段定版** 2462/0/0，非 full 一次
  定版，如实披露。口径同段100（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+673=2023/0/0（段100 A2016+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist101 7 名全 ok 与 pin97-100 同步
  18 名全 ok；日志 631/631/631/854 行 md5
  9d453a81/1ffaca1d/234c347d/6d389f6a，
  A1-A3 与段100逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段100同）；尾 13/0/0（15 行
  md5 e8e34230 与段100同）。过程披露：A2
  首跑因 runtime 重启中断（A1 已完 450/0/0），
  test 文件还原 pin 版后 A2 复跑 450/0/0 且
  日志与段100逐字节同，判中断非抖动；无
  FAIL 名。TMPDIR 全程落 .tmp/blocklist101/
  tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist101/tmpdir）：首扫即
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，无抖动复跑，与段100定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 139->140（末条 blocklist101-
  rsa-core2-fe-piece，100404，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 f03662236a28e3bb73a290d6c5
  d5363d2b305fb8ce4b654dc1a421b21236b96c。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log140/末条 100404，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist101-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 60434da849127bbca271aba57f02d2b4。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist101/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（65111）定义名/判定/引用/span
  四者皆源侧，piece 组条目 199 span 源侧
  但名/判定/引用仍派生，余下派生面：
  fam_uncovered 29495 条的名/判定/引用、
  未覆盖 span 29296 条细条目、其余大字面量
  665124B（725654-60530，12 点 est38）
  chunk span 切分仍文本法。47 类型差待
  BEAR。下一刀建议待 muse 裁（不自派）
  三选一：
  ①rsa/core2/fe 逐族登记（名/判定/引用
  源侧化，沿段83/84/88/89/91/93/99/100
  family 形状；rsa named12/unnamed1、core2
  named52/unnamed9 pp6、fe named9/unnamed1，
  登记前 probe 引用表）或
  ②续拆 bcrypt/unicode/aes span（probe
  est15/15/8，合计 est38 明显小于本段，
  拆前须 probe 复核）或
  ③未登记 present 族 multipart/regex/json/
  toml/yaml/cookie/term（语料 occ0）先拆片
  后登记。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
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

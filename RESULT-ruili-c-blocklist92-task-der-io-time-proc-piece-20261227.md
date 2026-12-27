# RESULT ruili-c 段92 task/der/io_time/proc 续拆 span（2026-12-27）

依据 muse relay 99421「段91入账4bd0b547
suite2402。段92裁定：②续拆task/der/io_time/
proc，先大后小。」
基线 4bd0b5478a20069cb3189faaf6b60c0b75da6fbf
（段91头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②续拆四组中型字面量 span；逐族登记
不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改水位/
memory（完工后 watch 核推回读汇报 muse）；
不碰 held（residual11/21/24/25、inventory166/
169、resweep99、ococ hello、SAB）。

**结论：四组拆片闭合且切默认，默认输出与段91
逐字节等价，闸过。** task（32612B/185 片）+
der（23556B/38 片）+ io_time（11619B/74 片）+
proc（21496B/74 片）四组单字面量逐定义拆片、
发射时登记片 span，合计 89283B/371 片，沿
段85-87/90 piece_group 机制扩组，不新发明
登记形状。shadow 双跑对账全零差（语料
span_covered 62457→64134，span_exact=
span_covered，ws_diff/mismatch/missing/
fallback 全 0）才切默认，带逐条目 exact
守卫回退。切后 span_covered 62457（66.0%）
→64134/94606（67.8%），未覆盖 span
32149→30472。分账：本段只攻 span，四组
1677 条的名/判定/引用仍分类器派生，
fam_aligned 62457/fam_uncovered 32149/
fine_anchored 81045（85.7%）不变——如实
分账，不冒认族登记或刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 4bd0b54 | 段91头 |
| checkpoint | 67879f5 | 四组拆片+emit_pieces 登记器恢复，shadow only（标 unproven 先落盘，未切默认判定/发射 span 不动；probe 证据/选择理由/预期在提交信息） |
| checkpoint 修正 | 9981d17 | task 尾片按 paste 宏调用边界再拆 164→185 片，仍 shadow（首轮 shadow mismatch 根因与修正证据在提交信息） |
| 切默认 | 27cea9a | 翻 piece_cut，四组 verdict unit/细条目/发射 span 读源侧片登记，逐条目 exact 守卫回退 |
| pin | 55ff055 | blocklist92 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 3fcd1db | change_log131、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist92/probe92.py，
  基线现读，段91语料 escape 文本）：单字面量
  emit 点 ≥2000B 共 25 个 957428B、est2828
  条；四组先大后小 task 32612B/164 片
  occ语料3/十一形3 est492（named87/unnamed77、
  pp62、multi-name 0、paste 宏 3 个 pp define
  片、未终止末片 1=SA_CX_TK_WRAP 调用尾），
  der 23556B/38 片 occ12 est456（named36/
  unnamed2、pp0、multi 0、未终止 0），
  io_time 11619B/74 片 occ5 est370（named17/
  unnamed57、pp54），proc 21496B/74 片 occ4
  est296（named24/unnamed50、pp32）；合计
  89283B/350 片/est1614。基线读数现读复核：
  span_covered 62457（66.0%）、span_piece 0、
  fam_aligned 62457、fam_uncovered 32149、
  fine_anchored 81045（85.7%）、fine_derived
  13561、ref_fallback 0、大字面量残差
  995028B，十一形与语料 1452 份 md5 合
  段91 final。
- 选择理由：muse 裁② exactly，四组全拆，
  合计 89283B/371 片（修正后）低于段87
  shared 界 190818B/539 片与段90 http 组合
  148821B/218 片；pp/paste 片是普通分类器
  chunk，唯一真障碍是 task 未终止尾，shadow
  实测裁定（下条），不硬切、不静默降级。
- 首轮 shadow（67879f5）字节零差（十一形
  44 份+语料 1452 份 md5 合基线）但 span
  mismatch 75 语料/25 每 task 形
  （span_covered 64134、span_piece 1677 非
  probe est1614、exact 64059、ws_diff/
  missing/fallback 0），全在 task 尾。根因
  查明：真分类器 shrink_analyze 段77 把
  paste 宏调用 SA_CX_TK_WRAP1/2/3 逐调用切
  chunk（止于右括号、无尾分号），probe 复刻
  gen_refs 缺此规则，把调用串与后随定义
  合并（164 片 vs 185 chunk/occ；der/
  io_time/proc 已 exact）。修正（9981d17）：
  task 尾四片按调用边界再拆 164→185 片，
  join 断言与原字面量字节等价，末调用片带
  尾换行由 fp_core_stop 切；重跑 shadow 全
  零差才切。probe est 与实测差（1614 vs
  1677=+63=21/occ×3）即此复刻缺口，如实
  记录，不回改 probe 读数冒认。

## 实施面

- lib/emit_c.ml：四组字面量逐定义拆片，
  emit_pieces 登记器恢复（段91三组升族后曾
  删除），发射时登记片 span；名/判定/引用
  仍分类器派生，不做族登记。
- shadow 机制沿段85-87/90 piece_cut：
  checkpoint piece_cut=false，span 覆盖/精确
  计数计四组，但 verdict unit/细条目/发射
  span 仍分类器 chunk span；切默认即翻 cut
  标记。pin 合成守卫形证 shadow 与切语义。
- 切默认：四组条目 verdict unit/细条目/发射
  span 读源侧片登记，逐条目 exact 守卫回退
  （ws-diff/mismatch/缺片回退分类器并计数，
  不静默错剪），span_piece_from_source
  1677，span_from_family 62457 不变。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist92 pin 7 名
  （四组全触发片 span 覆盖 371=185+38+74+74、
  片 partition 组 span、合成守卫回退、判定=
  文本判定、分账恒等、逃生独立、REPORT 片
  字段字节不变）。既有 pin86-91 程序不触发
  四组，无记账同步需要（suite A1-A3/B/尾
  日志与段91逐字节同为证）。

## 测量读数

- span 覆盖（语料 363 例）：span_covered
  62457→64134/94606（66.0%→67.8%，+1677：
  task 185×3+der 38×12+io_time 74×5+proc
  74×4），span_exact=span_covered 64134，
  span_piece_covered 0→1677，
  span_piece_from_source 1677（shadow 期 0），
  span_from_family 62457 不变，
  ws_diff/mismatch/missing/fallback 全 0。
  十一形 task 三形（th1/ta1/detach）piece
  185 exact，其余形 occ0 span 不变（pin
  程序四组全触发）。
- 族/引用/锚定分账不变：fam_aligned 62457、
  fam_uncovered 32149、fine_anchored 81045
  （85.7%）、fine_derived 13561、ref_fallback
  0、ref_closure_extra_entry 251。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变，cp 六向差
  0、cp_byte_eq 全真。
- shadow 双跑（切默认前，9981d17）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（span 已计四组 64134，span_piece_
  from_source/fam/fine 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（4bd0b54 重建后抓取）：
  十一形四模式与段91 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段91 final 逐份同。
- shadow/切后/HEAD final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524），零差。逃生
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

- suite：**分段定版** 2409/0/0，非 full 一次
  定版，如实披露。口径同段91（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+620=1970/0/0（段91 A1963+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist92 7 名全 ok；日志 631/631/631/801
  行 md5 9d453a81/1ffaca1d/234c347d/f66ff9b3，
  A1-A3 与段91逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段91同）；尾 13/0/0（15 行
  md5 e8e34230 与段91同）。无抖动/tmpfs 满
  异常（TMPDIR 全程落 .tmp/blocklist92/tmpdir）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist92/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段83/88/89/91/92 同例）
  串行复跑 interp/build-c/cc/C 四步 rc0 输出
  等，定版 match345/mismatch0/timeout10 静默0
  未解释0，与段91定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 130->131（末条 blocklist92-
  task-der-io-time-proc-piece，99421，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 eed7ad43b36859b73046f77f452
  73ee24fec0487c5ab06d0946c2944e45423ee。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log131/末条 99421，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist92-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 c39c678139da502cac7b180f86e9a1d0。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist92/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（62457）定义名/判定/引用/span
  四者皆源侧，piece 组条目 1677 span 源侧
  但名/判定/引用仍派生，余下派生面：
  fam_uncovered 32149 条的名/判定/引用、
  未覆盖 span 30472 条细条目、其余大字面量
  905745B（995028-89283）chunk span 切分仍
  文本法。下一刀建议待 muse 裁（不自派）：
  ①四组逐族登记（task/der/io_time/proc 名/
  判定/引用源侧化，沿段83/84/88/89/91
  family 形状；task paste 宏调用的合成名
  sa_cx_tk_* 与 _impl 引用须先 probe，段77
  合成规则是登记面）或②续拆 crypto/env 等
  中型字面量 span（probe est256/256，拆前
  须 probe 复核）或未登记 present 族先拆片
  后登记。字面量词法扫描刀五后仍保留，那是
  词法不是块边界猜测。
- 片登记维护纪律：四组字面量增删定义时须
  同步拆片（task 新增 WRAP 调用须逐调用
  成片），否则 exact 守卫 ws_diff/mismatch/
  missing 计数先报（REPORT 字段+pin），
  span 自动回退分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

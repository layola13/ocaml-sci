# RESULT ruili-c 段90 中型组合续拆大字面量 span（2026-12-27）

依据 muse relay 99112「段89入账81312cf
suite2388。裁②中型组合续拆，段90。」
基线 81312cfcea63df3453ca746972adc4a8409e689e
（段89头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②中型组合续拆大字面量 span；
未登记 present 族先拆后登不做，刀五删
文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：http 中型组合拆片闭合且切默认，默认
输出与段89逐字节等价，闸过。** http_client
（87209B/126 片）+ http_server（49970B/74 片）
+ shared_json（11642B/18 片，probe||json||
http_client 触发）三组单字面量逐定义拆片、
发射时登记片 span，合计 148821B/218 片，
沿段85-87 piece_group 机制扩组，不新发明
登记形状。shadow 双跑对账全零差（语料
span_covered 60269→62457，span_exact=
span_covered，ws_diff/mismatch/missing/
fallback 全 0）才切默认，带逐条目 exact
守卫回退。切后 span_covered 60269（63.7%）
→62457/94606（66.0%），未覆盖 span
34337→32149。分账：本段只攻 span，三组
2188 条的名/判定/引用仍分类器派生，
fam_aligned 60269/fam_uncovered 34337/
fine_anchored 78857（83.4%）不变——如实
分账，不冒认族登记或刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 81312cf | 段89头 |
| checkpoint | 7241dab | http 中型组合拆片+emit_pieces 登记器恢复，shadow only（标 unproven 先落盘，未切默认判定/发射 span 不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 724f697 | 翻 piece_cut，三组 verdict unit/细条目/发射 span 读源侧片登记，逐条目 exact 守卫回退 |
| pin | 1a180db | blocklist90 pin 7 名；pin86/88 记账机械同步（probe 触发 shared_json 18 片） |
| 登记+证据 | eafbdec | change_log129、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist90/probe90.py，
  基线现读，段89语料 escape 文本）：单字面量
  emit 点 ≥2000B 共 28 个 1106249B、est5016
  条；http_client 87209B/126 片 occ10
  est1260，shared_json 11642B/18 片 occ31
  est558，task 32612B/164 片 est492，
  der 23556B/38 片 est456，io_time/
  http_server/proc est296-370。
- 选择理由：http 中型组合 http_client+
  http_server+shared_json = 148821B/218 片/
  est2188，一个连贯面（client 共用 JSON
  解析器），低于段87 shared 界 190818B/539
  片；三组 multi-name 片 0、paste 宏 0、
  未终止 0、pp 0。task/der/io_time/proc
  留后续刀。

## 实施面

- lib/emit_c.ml：三组字面量逐定义拆片，
  emit_pieces 登记器恢复（段89 shared 升族
  后曾删除），发射时登记片 span；名/判定/
  引用仍分类器派生，不做族登记。
- shadow 机制沿段85-87 piece_cut：checkpoint
  piece_cut=false，span 覆盖/精确计数计三组，
  但 verdict unit/细条目/发射 span 仍分类器
  chunk span；切默认即翻 cut 标记。pin 合成
  守卫形证 shadow 与切语义。
- 切默认：三组条目 verdict unit/细条目/发射
  span 读源侧片登记，逐条目 exact 守卫回退
  （ws-diff/mismatch/缺片回退分类器并计数，
  不静默错剪），span_piece_from_source
  2188，span_from_family 60269 不变。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist90 pin 7 名
  （http 组合全触发片 span 覆盖、片 partition
  组 span、合成守卫回退、判定=文本判定、
  分账恒等、逃生独立、REPORT 片字段字节
  不变）；pin86/88 记账随 probe 触发
  shared_json 18 片机械同步。

## 测量读数

- span 覆盖（语料 363 例）：span_covered
  60269→62457/94606（63.7%→66.0%，+2188
  与 probe est 逐条合：shared_json 18×21
  +json+client 144×10+server 74×5），
  span_exact=span_covered 62457，
  span_piece_covered 0→2188，
  span_piece_from_source 2188（shadow 期 0），
  span_from_family 60269 不变，
  ws_diff/mismatch/missing/fallback 全 0。
  十一形三组 occ0，span 不变（pin 程序
  全触发）。
- 族/引用/锚定分账不变：fam_aligned 60269、
  fam_uncovered 34337、fine_anchored 78857
  （83.4%）、fine_derived 15749、ref_fallback
  0。constpool 候选 10456/fine 10456/coarse
  0/gap 0/入池 53/替换 267 全不变，cp 六向
  差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，7241dab）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（span 已计三组 62457，span_piece_
  from_source/fam/fine 记账仍基线值），字节
  与基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（81312cf 重建后抓取）：
  十一形四模式与段89 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段89 final 逐份同。
- shadow/切后/HEAD final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。收尾续跑另重建 HEAD
  复跑十一形 44 份+语料 1452 份+逃生 env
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

- suite：**分段定版** 2395/0/0，非 full 一次
  定版，如实披露。口径同段89（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+606=1956/0/0（段89 A1949+pin
  净增 7，A4 含 blocklist90 7 名全 ok；日志
  631/631/631/787 行 md5 9d453a81/1ffaca1d/
  234c347d/a61b2186，A1-A3 与段89逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段89同）；
  尾 13/0/0（15 行 md5 e8e34230 与段89同）。
  环境污染如实披露：A2 首跑 core_http_client_ws
  抖动 1 例 + /tmp tmpfs 满 No space 致复跑
  中断，清自有 /tmp/ocaml_sci_* 缓存并
  TMPDIR 落 .tmp 后 A2/A3 干净复跑 450/0、
  日志 md5 合段89 定版。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist90/tmpdir）：首扫定版
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，与段89定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 128->129（末条 blocklist90-
  http-combo-piece，99112，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 ce663d506153ce7fcbf754482
  b81796d0945c262356b221b8d38f3e35654fcf7。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log129/末条 99112，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist90-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 3ba188574175afaf0f355b0df6a95da5。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist90/（scratch
  保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（60269）定义名/判定/引用/span
  四者皆源侧，piece 组条目 2188 span 源侧
  但名/判定/引用仍派生，余下派生面：
  fam_uncovered 34337 条的名/判定/引用、
  未覆盖 span 32149 条细条目、其余大字面量
  995028B chunk span 切分仍文本法。下一刀
  建议待 muse 裁（不自派）：①三组逐族登记
  （http_client 115 名/http_server 68 名/
  shared_json 14 名，名/判定/引用源侧化，
  沿段83/84/88/89 family 形状）或②续拆
  task/der/io_time/proc 等中型字面量 span
  （est492/456/370/296；task 带 paste 宏+
  未终止片 1、io_time/proc pp 片多，拆前
  须 probe 复核）。字面量词法扫描刀五后仍
  保留，那是词法不是块边界猜测。
- 片登记维护纪律：三组字面量增删定义时须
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

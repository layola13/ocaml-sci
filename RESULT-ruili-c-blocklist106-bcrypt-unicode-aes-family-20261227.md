# RESULT ruili-c 段106 bcrypt/unicode/aes 逐族登记（2026-12-27）

依据 muse relay 100886「段105入账ef7aaccd。
段106逐族登记bcrypt/unicode/aes。」基线
ef7aaccdd7a47101e14b6c924c3aef55e9b05176
（段105头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做 bcrypt/unicode/aes 三组名/判定/引用
源侧化（逐族登记）；47 类型差待 BEAR 不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部登记，未动接口/接线；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三组逐族登记闭合且切默认，默认输出与
段105逐字节等价，闸过。** bcrypt（23635B/15 片、
14 名/60 边/1 unnamed）+unicode（235554B/15 片、
14 名/52 边/1 unnamed）+aes（9978B/8 片、8 名/
29 边/0 unnamed），合计 36 名/141 边，沿段83/84/
88/89/91/93/99/100/102/103/104 family 形状，
不新发明登记形状。shadow 双跑对账全零差
（语料 fam_aligned 65310→65348，fam 名/判定/
straddle/declared-missing/overlap 与 ref 组/
closure-missing/decl 全 0，ref_fallback 0，
ref_closure_extra 1031 不变）才切默认，带逐条目
exact 守卫回退。切后 fam_aligned 65310→65348/
94606，fam_uncovered 29296→29258，
fine_anchored 83303→83341（88.1%，+38 实测），
fine_derived 11303→11265，span_covered
65348/94606（69.1%）不变，未覆盖 span 29258
不变，span_piece_covered 38→0（standalone
piece 组清零）。三组形状与既有 family 形状全合、
引用表无真障碍，无挂账分账。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ef7aacc | 段105头 |
| checkpoint | 65983ce | 三组 family 登记，shadow only（标 unproven 先落盘，未切默认判定/引用/span 记账不动；probe 证据/选择理由/预期在提交信息；pin105 记账同步 shadow 语义） |
| 切默认 | 9cf54c9 | 翻 fs_cut，三组 verdict/引用读源侧声明，逐条目 exact 守卫回退；pin105 记账同步 |
| pin | 1dd1451 | blocklist106 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | f4caded | change_log145、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist106/probe106.py，
  基线现读，shrink_analyze 分类器全复刻过三组
  片、段105语料 escape 文本）：bcrypt
  23635B/15 片 occ语料1/十一形0，声明 14
  droppable 名/60 引用边/1 unnamed union 边
  （named14/unnamed1、pp0、multi0、paste 无、
  未终止 0、变体 0）；unicode 235554B/15 片
  occ1/0，声明 14/52/1（named14/unnamed1、
  pp0、multi0）；aes 9978B/8 片 occ1/0，声明
  8/29/0（named8/unnamed0、pp0、multi0）；
  合计 36 名/141 边、est 38 条（15+15+8，
  named36/unnamed2）。全 named droppable、
  root 名 0、unnamed root、plain unit 名
  （main/sys_argc/_getpid）边 0、non-sa_/SA_
  边 0、与 35 已登记族 1842 名及三组互重叠 0、
  closure-extra 估计 0。基线读数现读复核：
  fam_aligned 65310、fam_uncovered 29296、
  fine_anchored 83303（88.1%）、fine_derived
  11303、span_covered 65348（69.1%）、
  span_piece 38、span_from_family 65310、
  ref_fallback 0、ref_closure_extra_entry
  1031，十一形 44 份与语料 1452 份 md5 合
  段105 final（默认总量 427630；语料总量
  逃生 32390255/shrink_only 17620004/
  pool_only 32385693/默认 17616826）；pin
  程序三组全触发基线 aligned 162、uncovered
  105、anchored 209、derived 58、
  closure_extra 0、escape 334525B、default
  9357B。
- 选择理由：muse 裁段106逐族登记 exactly，
  span 段105已源侧，只加名/判定/引用声明
  （36 名/141 边，小于段102三组 73/341），
  fs_cut shadow 机制现成，pin105 程序三组
  全触发非空转，est38 一刀闭合 piece 组；
  不动 emit_c 接口/build-c 接线。
- shadow 首轮（65983ce）即全零差：字节零差
  （十一形 44 份+语料 1452 份 md5 合基线），
  语料 fam_aligned 65348 与 probe est38
  逐条合（bcrypt 15×1+unicode 15×1+aes
  8×1，named +36/unnamed +2）、
  fam_uncovered 29258、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变（估计 0）、verdict/ref_from_family/
  fine/span_piece 记账基线值；pin aligned
  162→200、uncovered 105→67，同零差。无修正
  轮，未带差切换。

## 实施面

- lib/emit_c.ml：三组 family_decl 声明
  （bcrypt_decl/unicode_decl/aes_decl，名/判定/
  引用表/unnamed union）作者位同既有声明，
  片与 span 登记沿段105不变；三组为最后
  standalone piece 组，emit_pieces 登记器再
  移除（段93/100/102先例），piece 组分析面
  留合成守卫。emit_c 接口与 build-c 接线未动
  （BEAR 试拼期冻结）。
- shadow 机制沿段88 fs_cut：checkpoint 三组
  fs_cut=false，对齐/引用组计数计三组，但
  verdict/引用/锚定记账/constpool 归属/span
  仍分类器+piece 组语义；切默认即翻 cut 标记。
  pin 合成守卫形证 shadow 与切语义。
- 切默认：三组条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），引用
  表读声明（段84逐条目 superset 守卫，过期表
  回退并计数，不静默错剪），span 计族 span，
  span_from_family 65310→65348，
  span_piece_covered 38→0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist106 pin 7 名
  （三组全触发 aligned 200/uncovered 67、
  片 15/15/8、声明完整 14/14/8 名与 60/52/29
  边与 1/1/0 unnamed、38 族名两两不重叠
  1878、合成 shadow/切语义、判定=文本判定、
  分账恒等、逃生独立、REPORT fam/ref 字段
  字节不变；pin 程序 sa_bcrypt_hash+
  sa_unicode_normalize+sa_aes_gcm_encrypt，
  fine 267/anchored 247/derived 20）。
  pin105 记账机械同步（span_piece 38→0、
  span_from_family=aligned）；既有其余 pin
  程序不触发三组，无记账同步需要（suite
  A1-A3/B/尾日志与段105逐字节同为证）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  65310→65348/94606（+38：bcrypt 15×1+
  unicode 15×1+aes 8×1，named +36/unnamed
  +2），fam_uncovered 29296→29258，
  fam_verdict_from_family=ref_covered=
  ref_from_family=span_from_family=
  span_covered=65348，fine_anchored
  83303（88.1%）→83341（88.1%，+38 实测），
  fine_derived 11303→11265，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0。十一形三组 occ0 读数不变
  （pin 程序三组全触发：aligned 200、
  uncovered 67、fine_anchored 209→247、
  fine_derived 58→20、closure_extra 0）。
- span 分账：span_covered 65348/94606
  （69.1%）不变，span_exact=span_covered，
  span_piece_covered 38→0，
  span_piece_from_source 38→0，
  span_from_family 65310→65348，
  ws_diff/mismatch/missing/fallback 全 0。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变，cp 六向差
  0、cp_byte_eq 全真。
- shadow 双跑（切默认前，65983ce）：十一形
  REPORT 44 行 + 语料 363 例 + pin 三组全
  触发，对账计数全零差（fam 已计三组
  65348，verdict/ref_from_family/fine/
  span_piece 记账仍基线值），字节与基线逐份
  同（十一形 44 份、语料 1452 份 md5）。
  非空白差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（ef7aacc 重建后抓取）：
  十一形四模式与段105 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段105 final 逐份同。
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

- suite：**分段定版** 2497/0/0，非 full 一次
  定版，如实披露。口径同段105（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+708=2058/0/0（段105 A2051+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist106 7 名全 ok；日志
  631/631/631/889 行 md5 9d453a81/
  1ffaca1d/234c347d/cbff009e，A1-A3 与
  段105逐字节同、A4=段105 882 行+pin 7
  行）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段105同）；尾 13/0/0（15 行 md5 e8e34230
  与段105同）。无 FAIL 名、无抖动复跑。
  TMPDIR 全程落 .tmp/blocklist106/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist106/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段105定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段105定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 144->145（末条 blocklist106-
  bcrypt-unicode-aes-family，100886，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 3de8378cb1b87d2a496cb4eab2
  d937165be3aa877e1cfb81224490582da67d75。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log145/末条 100886，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist106-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 pin106
  读数与 sweep 定版）md5
  5cc63dc7ae2f8120496be64a330af6cd。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist106/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（65348）定义名/判定/引用/span
  四者皆源侧，standalone piece 组清零
  （span_piece_covered 0），余下派生面：
  fam_uncovered 29258 条的名/判定/引用、
  未覆盖 span 29258 条细条目；单字面量
  ≥2000B emit 点段105已清零。47 类型差待
  BEAR。下一刀建议待 muse 裁（不自派）：
  未覆盖 29258 条的构成探查（何种发射面/
  形状占大头、是否还有整组未登记 present
  族或中型字面量以下整组可登者）后定刀，
  或刀五障碍清单逐项核销。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：三组字面量增删定义时须
  同步声明表，否则 exact 守卫 fam/ref 计数
  先报（REPORT 字段+pin），条目自动回退
  分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

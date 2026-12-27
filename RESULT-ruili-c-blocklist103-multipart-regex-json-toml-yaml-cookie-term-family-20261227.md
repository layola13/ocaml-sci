# RESULT ruili-c 段103 未登记 present 族先拆后登（2026-12-27）

依据 muse relay 100593「段102入账，
段103选②未登记族先拆后登。」基线
612ef6d3eb51f14499eb2f9cd5efa156b428966f
（段102头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 未删
未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做②multipart/regex/json/toml/yaml/
cookie/term 七族先拆片后登记；①续拆
bcrypt/unicode/aes span 不做，47 类型差待
BEAR 不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改
水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：七族拆片+登记闭合且切默认，默认输出
与段102逐字节等价，闸过。** 七族字面量
377467B 逐定义拆 726 片（multipart
22521B/54、regex 45491B/91、json
50522B/85、toml 59044B/95、yaml
98647B/158、cookie 56736B/102、term
44506B/141），源侧声明定义名 38/75/80/87/
133/94/62 = 569 个（全 droppable，root 名
空集，无名条目声明 root）+ 引用表 180/409/
445/546/962/449/320 = 3311 边 + 无名并集
5/35/7/7/16/7/10 = 87 边，沿段83/84/88/
89/91/93/99/100/102 family registry 形状，
不新发明登记形状。语料/十一形七族 occ0/0
逐族实测，est 0 条，双跑对七族空转；真闸是
七族全触发 pin 程序：shadow 对账全零差
（aligned 719→1445、uncovered 803→77、fam
name/verdict/straddle/declared-missing/
overlap 与 ref group/closure-missing/decl
全 0、ref_fallback 0、ref_closure_extra_entry
8→115）才切默认，带逐条目守卫回退。切后 pin
fine_anchored 837→1496（实测 +659）、
fine_derived 685→26、span_piece_covered
726→0；语料读数 occ0 全不变（fam_aligned
65310、fam_uncovered 29296、fine_anchored
83303（88.1%）、span_covered 65310
（69.0%））。分账：七族 726 条的名/判定/
引用/span 本段真正源侧化；未覆盖 29296 条的
名/判定/引用/span 仍分类器派生——如实分账，
不冒认刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 612ef6d | 段102头 |
| checkpoint | 44df2c1 | 七族拆片+源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 60b49f7 | 翻七族 fs_cut，判定/引用读声明，逐条目守卫回退 |
| pin | b11236e | blocklist103 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 11ed205 | change_log142、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist103/probe103.py
  + probe103b.py，基线现读，完整复刻
  shrink_analyze 分类器扫七族字面量，段102
  语料 escape 文本）：multipart 22521B/54 片
  occ语料0/十一形0 声明 38 名/180 边/5
  unnamed 并集（named38/unnamed16，pp12），
  regex 45491B/91 片 occ0/0 声明 75 名/409
  边/35 unnamed（named77/unnamed14，pp0，
  paste 宏 SA_CX_RX_PUSH 无 paste 调用），
  json 50522B/85 片 occ0/0 声明 80 名/445
  边/7 unnamed（named80/unnamed5），toml
  59044B/95 片 occ0/0 声明 87 名/546 边/7
  unnamed（named88/unnamed7），yaml
  98647B/158 片 occ0/0 声明 133 名/962 边/
  16 unnamed（named141/unnamed17，pp1），
  cookie 56736B/102 片 occ0/0 声明 94 名/
  449 边/7 unnamed（named94/unnamed8，
  pp1），term 44506B/141 片 occ0/0 声明 62
  名/320 边/10 unnamed（named62/unnamed79，
  pp57）；合计 377467B/726 片、569 名/3311
  边/87 unnamed、est 0 条（occ0 逐族实测，
  非照抄段102）。全 named droppable（580
  条）、root 名 0、unnamed root（146 条）、
  multi-name 0、未终止 0、变体名 11（前向
  声明+定义：regex2/toml1/yaml8）声明一次
  引用并集、multipart unnamed 并集带 plain
  _getpid 边、与已登记二十六族 1233 名及
  七族间重叠 0、closure_extra pin 实例估
  122（15+2+0+15+90+0+0）。余单字面量
  ≥2000B：bcrypt/unicode/aes（①不做）+
  compress/js（occ0，不在裁决）。基线读数
  现读复核：fam_aligned 65310、
  fam_uncovered 29296、fine_anchored 83303
  （88.1%）、fine_derived 11303、
  span_covered 65310/94606（69.0%）、
  span_piece 0、ref_fallback 0、
  ref_closure_extra_entry 1031，十一形与
  语料 1452 份 md5 合段102 final；pin 七族
  全触发基线 aligned 719、uncovered 803、
  anchored 837、derived 685、closure_extra
  8、escape 647934B、default 47283B。
- 选择理由：muse 裁② exactly；拆片与登记
  同段一刀（源侧声明+fs_cut shadow），occ0
  使语料/十一形双跑空转、pin 双跑为真闸，
  fs_cut shadow 机制现成，569 名/3311 边
  量级大于段100四组但形状不变、无部分登记。
- shadow 首轮（44df2c1）即全零差：pin
  aligned 1445 与 probe 726 片逐条合
  （named +580/unnamed +146）、closure_extra
  115（probe 估 122，实测 +107，变体/无名
  并集边命名 pin 程序内现存 unit），字节
  零差。无修正轮，未带差切换。

## 实施面

- lib/emit_c.ml：七族字面量逐定义拆片
  （片拼接+尾换行与原字面量逐字节同），
  新增 multipart_decl/regex_decl/json_decl/
  toml_decl/yaml_decl/cookie_decl/term_decl
  （fam_name 各 *_present），声明著于发射
  字面量旁的源码，不是运行时从分类器结果
  反推；七族发射由 emit 单字面量改
  emit_family_pieces。
- shadow 机制沿段88/89/91/93/99/100/102
  fs_cut：checkpoint cut=false，family_align
  与 ref-group 对账计数计七族，但 verdict
  unit 名/判定、引用表、anchored 记账、
  constpool 归属保持登记前语义，span 计
  piece-group；错位条目在未切族内仍保片
  span。切默认即翻 cut 标记。pin 合成
  uncut/cut 形证 shadow 与切语义。
- 切默认：七族对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细
  条目判定），引用表读声明表（段84逐条目
  超集守卫：分类器可命名 unit 的引用不在
  表内则回退分类器引用并计数——表过期只
  多留或回退，不静默错剪），span 计 family
  span，constpool 七族 span 内归属须经对齐
  覆盖条目（族内无对齐覆盖保守 Gap，段83
  口径）。逃生 SA_EMIT_C_BLOCKLIST=0 双回
  文本法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+
  族对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查变体名/plain 边/paste/重叠，shadow/
  cut ref_fallback 全程 0，closure_extra
  pin 8→115 与变体/无名并集口径合（估 122
  实测 +107），语料 closure_extra 1031
  不变（occ0）。
- test/test_sci.ml：blocklist103 pin 7 名
  （七族全触发对齐零错位且 verdict/ref/span
  全读声明、片数 54/91/85/95/158/102/141
  与 aligned 1445/uncovered 77/
  closure_extra 115 钉住、decl 完整
  38/75/80/87/133/94/62 名与 180/409/445/
  546/962/449/320 边及三十三族名两两不
  重叠 1802、合成 uncut shadow/cut 语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。pin97-102
  程序不触发七族，无记账同步需要（suite
  A1/A2/A3/B/尾日志与段102逐字节同为证）。

## 测量读数

- 族覆盖（pin 七族全触发）：fam_aligned
  719→1445（+726 与 probe 片数逐条合，
  named +580、unnamed +146），
  fam_uncovered 803→77，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**，fam_families
  6→13、fam_declared_names 430→999。语料
  363 例七族 occ0，aligned 65310/
  uncovered 29296 不变；十一形 occ0，
  aligned 不变。
- 引用/判定/span 分账（pin）：
  fam_verdict_from_family = ref_covered =
  ref_from_family = span_from_family =
  span_covered = span_exact = 1445
  （ref_fallback 0，ref_group_missing/
  extra/mismatch、ref_closure_missing、
  ref_decl_missing 全 0；
  ref_closure_extra_entry 8→115）；
  span_piece_covered shadow 726→切后 0，
  span ws_diff/mismatch/missing/fallback
  全 0。fine_anchored 837→1496（实测
  +659），fine_derived 685→26。语料
  constpool 候选 10456/fine 10456/coarse
  0/gap 0/入池 53/替换 267 全不变。
- shadow 双跑（切默认前，44df2c1）：pin
  escape/default 字节与基线同，对账计数全
  零差（aligned 已计七族 1445，verdict/
  ref_from_family/anchored 记账仍基线值，
  span_piece 726）；十一形 REPORT 44 行 +
  语料 363 例读数与基线全同（occ0），字节
  逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（612ef6d 重建后抓取）：
  十一形四模式与段102 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例
  四模式 1452 份 md5 与段102 final 逐份同
  （总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认
  17616826）；pin escape 647934B/default
  47283B。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线
  逐份同，零差；pin escape/default 字节
  与基线同。逃生 SA_EMIT_C_BLOCKLIST=0：
  十一形四模式与 pin escape/default md5
  亦与基线逐份同。登记后另重建 HEAD 复跑
  十一形 44 份+语料 final，md5 逐份同基线
  （现读）。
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

- suite：**分段定版** 2476/0/0，非 full
  一次定版，如实披露。口径同段102（A=main
  首段 33 调用计数门控四段、B=31、尾=3，
  67 调用恰覆盖一次，stdin </dev/null，
  门控补丁未入仓，test_sci.ml 已还原 pin
  版）：A 450+450+450+687=2037/0/0（段102
  A2030+pin 净增 7，A4 先行单独跑核 pin
  输出、含 blocklist103 7 名全 ok；日志
  631/631/631/868 行 md5 9d453a81/
  1ffaca1d/234c347d/f6b0a86f，A1-A3 与
  段102逐字节同、A4=段102 861 行+pin 7
  行）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段102同）；尾 13/0/0（15 行 md5 e8e34230
  与段102同）。无抖动、无修正轮。TMPDIR
  全程落 .tmp/blocklist103/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist103/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11
  静默0；抖动例 29755ec96b（interp 超时，
  段91/99/100/102同例）串行复跑 interp/
  build-c/cc/C 四步 rc0 输出等，定版
  match345/mismatch0/timeout10 静默0
  未解释0，与段102定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 141->142（末条 blocklist103-
  multipart-regex-json-toml-yaml-cookie-
  term-family，100593，type 改，entry_id
  -），layers A24/B12/C5 不变，
  registry_sha256 601344cbbed9cfdcb0fc63e
  aa5d85a500b0974ab1830f61f9cf37db4d16ce328。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log142/末条 100593，
  segment2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist103-
  evidence-20261227.jsonl 12 行（十一形双跑
  含 fam/ref/span/cp 字段+语料汇总含 pin103
  读数与 sweep 定版）md5
  d59fec15c2ac5b83ff8e36da132094ab。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist103/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（语料 65310，pin 1445）定义名/
  判定/引用/span 四者皆源侧，余下派生面：
  fam_uncovered 29296 条的名/判定/引用/
  span、其余大字面量 chunk span 切分仍
  文本法。47 类型差待 BEAR。下一刀建议待
  muse 裁（不自派）二选一：
  ①续拆 bcrypt/unicode/aes span（probe
  est15/15/8，合计 est38，拆前须 probe
  复核；拆后沿本段形状逐族登记）或
  ②compress/js 未登记 present 族
  （compress 8756B/18 片、js 9734B/28 片，
  语料 occ0）先拆片后登记。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 族声明维护纪律：七族字面量增删定义名时
  须同步 decl，否则对齐校验 name_mismatch/
  declared_missing/ref_group 计数先报
  （REPORT 字段+pin），判定/引用自动回退
  分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

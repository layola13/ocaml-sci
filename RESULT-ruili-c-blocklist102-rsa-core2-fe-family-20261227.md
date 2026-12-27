# RESULT ruili-c 段102 rsa/core2/fe 逐族登记（2026-12-27）

依据 muse relay 100498「段101入账，
段102选①逐族登记。」基线
3624355bf46adc46f31b7e4a09e8daa06a34549e
（段101头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 未删
未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做①rsa/core2/fe 逐族登记；②续拆
bcrypt/unicode/aes span 不做，③未登记
present 族先拆后登不做，47 类型差待 BEAR
不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改
水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三组逐族登记闭合且切默认，默认输出
与段101逐字节等价，闸过。** core2
（47179B/61 片）+ rsa（10548B/13 片）+ fe
（2803B/10 片）由段101 standalone piece
group 升为完整 family 登记：源侧声明定义名
core2 52/rsa 12/fe 9 = 73 个（全 droppable，
root 名空集，无名条目声明 root）+ 引用表
245/58/38 = 341 边 + 无名并集 3/0/1 边，
沿段83/84/88/89/91/93/99/100 family
registry 形状，不新发明登记形状。shadow
双跑对账全零差（语料 aligned 65111→65310，
fam name/verdict/straddle/declared-missing/
overlap 与 ref group/closure-missing/decl
全 0、ref_fallback 0、ref_closure_extra_entry
1031 不变）才切默认，带逐条目守卫回退。
切后 fam_uncovered 29495→29296，
fine_anchored 83109（87.8%）→83303
（88.1%，实测 +194），span_covered 65310
（69.0%）不变、span_piece_covered 199→0
（piece 组清零，emit_pieces 登记器照段93/100
先例移除）。分账：三组 199 条的名/判定/引用
本段真正源侧化，span 段101已源侧化、本段
只改记账归属（piece→family）；未覆盖 29296
条的名/判定/引用/span 仍分类器派生——如实
分账，不冒认刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 3624355 | 段101头 |
| checkpoint | eaf1e0e | 三组源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 15e1bad | 翻三组 fs_cut，判定/引用读声明，逐条目守卫回退；pin97-101 记账机械同步 |
| pin | c43c7b5 | blocklist102 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 2a77487 | change_log141、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist102/probe102.py，
  基线现读，完整复刻 shrink_analyze 分类器
  扫三组片，段101语料 escape 文本）：core2
  47179B/61 片 occ语料1/十一形0 声明 52 名/
  245 边/3 unnamed 并集，rsa 10548B/13 片
  occ6/0 声明 12 名/58 边/0 unnamed，fe
  2803B/10 片 occ6/0 声明 9 名/38 边/1
  unnamed；合计 73 名/341 边、est 199 条
  （61+78+60，named 178/unnamed 21）。全
  named droppable、root 名 0、unnamed root、
  multi-name 0、paste 无、pp core2 6/rsa 1
  为普通 chunk、未终止 0、变体名 0，与已登记
  二十三族 1160 名及三组间重叠 0。plain unit
  名边（main/sys_argc/_getpid）与非 sa_/SA_
  边皆 0，closure_extra 估 0——无合成名、无
  重叠意外，三组全可如实声明，无部分登记。
  基线读数现读复核：fam_aligned 65111、
  fam_uncovered 29495、fine_anchored 83109
  （87.8%）、fine_derived 11497、
  span_covered 65310/94606（69.0%）、
  span_piece 199、ref_fallback 0、
  ref_closure_extra_entry 1031，十一形与
  语料 1452 份 md5 合段101 final。
- 选择理由：muse 裁① exactly；三组 span
  段101已源侧化，本段只需补名/判定/引用
  声明（73 名/341 边，量级小于段100四组
  111 名/628 边），fs_cut shadow 机制现成、
  pin101 程序三组全触发非空转，est 199 一刀
  闭合 piece 组，fam_uncovered 预期
  29495→29296。
- shadow 首轮（eaf1e0e）即全零差：aligned
  65310 与 probe est199 逐条合，closure_extra
  1031 不变合估 0，字节零差。无修正轮，
  未带差切换。

## 实施面

- lib/emit_c.ml：新增 core2_decl（fam_name
  core2_present）、rsa_decl（rsa_present）、
  fe_decl（fe_present），声明著于发射字面量
  旁的源码，不是运行时从分类器结果反推；
  三组发射由 emit_pieces 改
  emit_family_pieces，片与 span 登记段101
  原样。三组为最后 standalone piece 组，
  emit_pieces 登记器照段93/100先例移除，
  piece 组分析面保留合成守卫（piece_groups
  恒空）。
- shadow 机制沿段88/89/91/93/99/100 fs_cut：
  checkpoint cut=false，family_align 与
  ref-group 对账计数计三组，但 verdict unit
  名/判定、引用表、anchored 记账、constpool
  归属保持登记前语义，span 仍计 piece-group；
  错位条目在未切族内仍保片 span。切默认即
  翻 cut 标记。pin 合成 uncut/cut 形证
  shadow 与切语义。
- 切默认：三组对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细
  条目判定），引用表读声明表（段84逐条目
  超集守卫：分类器可命名 unit 的引用不在
  表内则回退分类器引用并计数——表过期只
  多留或回退，不静默错剪），span 计 family
  span，constpool 三组 span 内归属须经对齐
  覆盖条目（族内无对齐覆盖保守 Gap，段83
  口径）。逃生 SA_EMIT_C_BLOCKLIST=0 双回
  文本法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+
  族对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查 plain unit 名边与非 sa_/SA_ 边三组
  皆 0，shadow/cut ref_fallback 全程 0，
  closure_extra 全程 1031 不变（无变体/
  unnamed 并集放大，合 probe 估 0）。
- test/test_sci.ml：blocklist102 pin 7 名
  （三组全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 0 三组贡献 0 钉住、
  decl 完整 52/12/9 名与 245/58/38 边及
  二十六族名两两不重叠 1233、合成 uncut
  shadow/cut 语义、判定=文本判定、分账恒等
  fine-ref_covered=uncovered 与
  fine-span_covered=uncovered 及
  from_family+fallback+span_piece=covered、
  逃生独立、REPORT fam/ref 字段字节不变）；
  pin97-101 记账随三组升 family 机械同步
  （span_piece 各程序 13/10/13/10/84→0）。
  既有其余 pin 程序不触发三组，无记账同步
  需要（suite A1/A3/B/尾日志与段101逐字节
  同、A2 复跑日志同为证）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  65111→65310/94606（69.0%，+199 与 probe
  est 逐条合：core2 61×1+rsa 13×6+fe 10×6，
  named +178、unnamed +21），
  fam_uncovered 29495→29296，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形三组
  occ0，aligned 不变（pin 程序三组全触发，
  aligned=entries=313）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 65310（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 1031 不变）；
  span_covered 65310/94606（69.0%）不变，
  span_piece_covered 199→0（piece 组清零），
  span_exact 65310、
  ws_diff/mismatch/missing/fallback 全 0。
  fine_anchored 83109（87.8%）→83303
  （88.1%，实测 +194），fine_derived
  11497→11303。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267
  全不变，cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，eaf1e0e）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（aligned 已计三组 65310，verdict/
  ref_from_family/anchored/span 记账仍
  基线值），字节与基线逐份同（十一形
  44 份、语料 1452 份 md5）。非空白差与
  空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（3624355 重建后抓取）：
  十一形四模式与段101 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例
  四模式 1452 份 md5 与段101 final 逐份同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线
  逐份同（总量逃生 32390255/shrink_only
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

- suite：**分段定版** 2469/0/0，非 full
  一次定版，如实披露。口径同段101（A=main
  首段 33 调用计数门控四段、B=31、尾=3，
  67 调用恰覆盖一次，stdin </dev/null，
  门控补丁未入仓，test_sci.ml 已还原 pin
  版）：A 450+450+450+680=2030/0/0（段101
  A2023+pin 净增 7，A4 先行单独跑核 pin
  输出、含 blocklist102 7 名全 ok；日志
  631/631/631/861 行 md5 9d453a81/
  1ffaca1d/234c347d/940ff2d0，A1-A3 与
  段101逐字节同）；B 426/0/0（428 行 md5
  c6cf2b7d 与段101同）；尾 13/0/0（15 行
  md5 e8e34230 与段101同）。过程披露三项：
  A4 首跑 676/4（FAIL pin97/98
  piece_span_verdict_eq_text 与
  report_piece_fields_byte_eq，cut 时漏同步
  span_piece_from_source json 13/10→0，
  修正并入 cut 提交后 A4 复跑 680/0/0）；
  A1-A3 连跑外层 timeout 540 在 A3 中途截断
  （A1 450/0/0 已完、test 文件还原 pin 版后
  A3 单独复跑 450/0/0 日志合段101）；
  A2 首跑 449/1 FAIL emit_c core_http_client
  （code=1 out=[err]），单独复跑 450/0/0
  且日志与段101逐字节同，判抖动。TMPDIR
  全程落 .tmp/blocklist102/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist102/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11
  静默0；抖动例 29755ec96b（interp 超时，
  段91/99/100同例）串行复跑 interp/build-c/
  cc/C 四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，
  与段101定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 140->141（末条 blocklist102-
  rsa-core2-fe-family，100498，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 b877659b064597ab040cf95b
  87544f0f9e2f7eb4780becf732611d66883e8bec。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log141/末条 100498，
  segment 2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist102-
  evidence-20261227.jsonl 12 行（十一形双跑
  含 fam/ref/span/cp 字段+语料汇总含 sweep
  定版）md5 0c1192bad48e6bda1446f5717a678f6d。
  原始基线/shadow/切后/逃生/final/verify、
  语料双跑、suite 日志在 .tmp/blocklist102/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（65310）定义名/判定/引用/span
  四者皆源侧，piece 组已清零，余下派生面：
  fam_uncovered 29296 条的名/判定/引用/span、
  其余大字面量 chunk span 切分仍文本法。
  47 类型差待 BEAR。下一刀建议待 muse 裁
  （不自派）二选一：
  ①续拆 bcrypt/unicode/aes span（段101
  probe est15/15/8，合计 est38，拆前须
  probe 复核；拆后沿本段形状逐族登记）或
  ②未登记 present 族 multipart/regex/json/
  toml/yaml/cookie/term（语料 occ0）先拆片
  后登记。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族声明维护纪律：三组字面量增删定义名时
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

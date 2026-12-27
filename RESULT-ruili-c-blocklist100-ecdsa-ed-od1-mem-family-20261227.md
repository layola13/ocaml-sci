# RESULT ruili-c 段100 ecdsa/ed/od1/mem 逐族登记（2026-12-27）

依据 muse relay 100339「段99入账，
下一刀①ecdsa/ed/od1/mem登记，段100继续。」
基线 713832fb2c610fa46710ef0afb772fd2d993f09e
（段99头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 未删
未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做①ecdsa/ed/od1/mem 逐族登记；②续拆
rsa/core2/fe span 不做，47 类型差待 BEAR
不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改
水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：四组逐族登记闭合且切默认，默认输出
与段99逐字节等价，闸过。** ed（15762B/29 片）
+ ecdsa（18554B/28 片）+ od1（23409B/35 片）
+ mem（10384B/26 片）由段98 standalone piece
group 升为完整 family 登记：源侧声明定义名
ed 27/ecdsa 26/od1 33/mem 25 = 111 个
（全 droppable，root 名空集，无名条目
声明 root）+ 引用表 164/166/157/141 = 628 边 +
无名并集 3/3/2/1 边，沿段83/84/88/89/91/93/99
family registry 形状，不新发明登记形状。
shadow 双跑对账全零差（语料 aligned
64646→65111，fam name/verdict/straddle/
declared-missing/overlap 与 ref group/
closure-missing/decl 全 0、ref_fallback 0、
ref_closure_extra_entry 1031 不变）才切
默认，带逐条目守卫回退。切后 fam_uncovered
29960→29495，fine_anchored 82644（87.4%）
→83109（87.8%），span_covered 65111
（68.8%）不变、span_piece_covered 465→0
（piece 组清零，emit_pieces 登记器照段93
先例移除）。分账：四组 465 条的名/判定/引用
本段真正源侧化，span 段98已源侧化、本段
只改记账归属（piece→family）；未覆盖 29495 条的
名/判定/引用/span 仍分类器派生——如实
分账，不冒认刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 713832f | 段99头 |
| checkpoint | 6c812b8 | 四组源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | fe20652 | 翻四组 fs_cut，判定/引用读声明，逐条目守卫回退；pin98 记账机械同步 |
| pin | 566cfba | blocklist100 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | dfc5d49 | change_log139、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist100/probe100.py，
  基线现读，完整复刻 shrink_analyze 分类器
  扫四组片，段99语料 escape 文本）：ed
  15762B/29 片 occ语料4/十一形0 声明 27 名/
  164 边/3 unnamed 并集，ecdsa 18554B/28 片
  occ5/0 声明 26 名/166 边/3 unnamed，od1
  23409B/35 片 occ3/0 声明 33 名/157 边/
  2 unnamed，mem 10384B/26 片 occ4/0 声明
  25 名/141 边/1 unnamed；合计 111 名/628 边、
  est 465 条（116+140+105+104，named
  437/unnamed 28）。全 named droppable、
  root 名 0、unnamed root、multi-name 0、
  paste 无、pp 0、未终止 0、变体名 0，
  与已登记十九族 1049 名及四组间重叠 0。
  plain unit 名边（main/sys_argc/_getpid）
  与非 sa_/SA_ 边皆 0，closure_extra 估 0——
  无合成名、无重叠意外，四组全可如实声明，
  无部分登记。基线读数现读复核：fam_aligned
  64646、fam_uncovered 29960、fine_anchored
  82644（87.4%）、fine_derived 11962、
  span_covered 65111/94606（68.8%）、
  span_piece 465、ref_fallback 0、
  ref_closure_extra_entry 1031，十一形与
  语料 1452 份 md5 合段99 final。
- 选择理由：muse 裁① exactly；四组 span
  段98已源侧化，本段只需补名/判定/引用
  声明（111 名/628 边，量级同段99两组
  109 名/491 边），fs_cut shadow 机制现成、
  pin98 程序四组全触发非空转，est 465 一刀
  闭合 piece 组，fam_uncovered 预期
  29960→29495。
- shadow 首轮（6c812b8）即全零差：aligned
  65111 与 probe est465 逐条合，closure_extra
  1031 不变合估 0，字节零差。无修正轮，
  未带差切换。

## 实施面

- lib/emit_c.ml：新增 ed_decl（fam_name
  ed_present）、ecdsa_decl（ecdsa_present）、
  od1_decl（od1_present）、mem_decl
  （mem_present），声明著于发射字面量旁的
  源码，不是运行时从分类器结果反推；四组
  发射由 emit_pieces 改 emit_family_pieces，
  片与 span 登记段98原样。四组为最后
  standalone piece 组，emit_pieces 登记器
  照段93先例移除，piece 组分析面保留
  合成守卫（piece_groups 恒空）。
- shadow 机制沿段88/89/91/93/99 fs_cut：
  checkpoint cut=false，family_align 与
  ref-group 对账计数计四组，但 verdict unit
  名/判定、引用表、anchored 记账、constpool
  归属保持登记前语义，span 仍计 piece-group；
  错位条目在未切族内仍保片 span。切默认即
  翻 cut 标记。pin 合成 uncut/cut 形证
  shadow 与切语义。
- 切默认：四组对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细
  条目判定），引用表读声明表（段84逐条目
  超集守卫：分类器可命名 unit 的引用不在
  表内则回退分类器引用并计数——表过期只
  多留或回退，不静默错剪），span 计 family
  span，constpool 四组 span 内归属须经对齐
  覆盖条目（族内无对齐覆盖保守 Gap，段83
  口径）。逃生 SA_EMIT_C_BLOCKLIST=0 双回
  文本法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+
  族对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查 plain unit 名边与非 sa_/SA_ 边四组
  皆 0，shadow/cut ref_fallback 全程 0，
  closure_extra 全程 1031 不变（无变体/
  unnamed 并集放大，合 probe 估 0）。
- test/test_sci.ml：blocklist100 pin 7 名
  （四组全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 5 为既有族四组
  贡献 0 钉住、decl 完整 27/26/33/25 名与
  164/166/157/141 边及二十三族名两两不
  重叠 1160、合成 uncut shadow/cut 语义、
  判定=文本判定、分账恒等 fine-ref_covered=
  uncovered 与 fine-span_covered=uncovered
  及 from_family+fallback=covered、逃生
  独立、REPORT fam/ref 字段字节不变）；
  pin98 记账随四组升 family 机械同步
  （span_piece pin98 程序 118→0）。既有
  pin86-99 程序不触发四组，无记账同步需要
  （suite A1-A3/B/尾日志与段99逐字节同
  为证）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  64646→65111/94606（68.8%，+465 与 probe
  est 逐条合：ed 29×4+ecdsa 28×5+od1 35×3+
  mem 26×4，named +437、unnamed +28），
  fam_uncovered 29960→29495，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形四组
  occ0，aligned 不变（pin 程序四组全触发，
  aligned=entries=415）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 65111（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 1031 不变）；
  span_covered 65111/94606（68.8%）不变，
  span_piece_covered 465→0（piece 组清零），
  span_exact 65111、
  ws_diff/mismatch/missing/fallback 全 0。
  fine_anchored 82644（87.4%）→83109
  （87.8%，四组 465 条全新锚定），
  fine_derived 11962→11497。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。
- shadow 双跑（切默认前，6c812b8）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（aligned 已计四组 65111，verdict/
  ref_from_family/anchored/span 记账仍
  基线值），字节与基线逐份同（十一形
  44 份、语料 1452 份 md5）。非空白差与
  空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（713832f 重建后抓取）：
  十一形四模式与段99 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例
  四模式 1452 份 md5 与段99 final 逐份同。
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

- suite：**分段定版** 2455/0/0，非 full
  一次定版，如实披露。口径同段99（A=main
  首段 33 调用计数门控四段、B=31、尾=3，
  67 调用恰覆盖一次，stdin </dev/null，
  门控补丁未入仓，test_sci.ml 已还原 pin
  版）：A 450+450+450+666=2016/0/0（段99
  A2009+pin 净增 7，A4 先行单独跑核 pin
  输出、含 blocklist100 7 名全 ok；日志
  631/631/631/847 行 md5 9d453a81/
  1ffaca1d/234c347d/42a8afea，A1-A3 与
  段99逐字节同）；B 426/0/0（428 行 md5
  c6cf2b7d 与段99同）；尾 13/0/0（15 行
  md5 e8e34230 与段99同）。无抖动异常
  （TMPDIR 全程落 .tmp/blocklist100/tmpdir）。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist100/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11
  静默0；抖动例 29755ec96b（interp 超时，
  段91/99同例）串行复跑 interp/build-c/cc/C
  四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，
  与段99定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 138->139（末条 blocklist100-
  ecdsa-ed-od1-mem-family，100339，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 e9557e8ef83baa311ddde06ec
  0ac4a046e496d726ef4d8db1f7a21ff3f269f24。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，
  锚同步 change_log139/末条 100339，
  segment 2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist100-
  evidence-20261227.jsonl 12 行（十一形双跑
  含 fam/ref/span/cp 字段+语料汇总含 sweep
  定版）md5 6db0be41d4ca25db0495852087422f6f。
  原始基线/shadow/切后/逃生/final/verify、
  语料双跑、suite 日志在 .tmp/blocklist100/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（65111）定义名/判定/引用/span
  四者皆源侧，piece 组已清零，余下派生面：
  fam_uncovered 29495 条的名/判定/引用/span、
  其余大字面量 chunk span 切分仍文本法。
  47 类型差待 BEAR。下一刀建议待 muse 裁
  （不自派）二选一：
  ①续拆 rsa/core2/fe 等中型字面量 span
  （段98 probe est78/61/60，合计 est199，
  拆前须 probe 复核；拆后沿本段形状逐族
  登记）或
  ②未登记 present 族 multipart/regex/json/
  toml/yaml/cookie/term（语料 occ0）先拆片
  后登记。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族声明维护纪律：四组字面量增删定义名时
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

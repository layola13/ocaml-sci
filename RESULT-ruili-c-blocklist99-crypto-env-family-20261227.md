# RESULT ruili-c 段99 crypto/env 逐族登记（2026-12-27）

依据 muse relay 100259「段98入账，
下一刀①crypto/env登记，段99继续。」
基线 6bd6194358a32866b6b49858b6a81d6dbc44a5ff
（段98头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 未删
未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做①crypto/env 逐族登记；②续拆
rsa/core2/fe span 不做，47 类型差待 BEAR
不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改
水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：两组逐族登记闭合且切默认，默认输出
与段98逐字节等价，闸过。** crypto
（50909B/64 片）+ env（23473B/64 片）由
段97 standalone piece group 升为完整 family
登记：源侧声明定义名 crypto 63/env 46 =
109 个（全 droppable，root 名空集，无名条目
声明 root）+ 引用表 280/211 = 491 边 +
无名并集 1/5 边，沿段83/84/88/89/91/93
family registry 形状，不新发明登记形状。
shadow 双跑对账全零差（语料 aligned
64134→64646，fam name/verdict/straddle/
declared-missing/overlap 与 ref group/
closure-missing/decl 全 0、ref_fallback 0、
ref_closure_extra_entry 1031 不变）才切
默认，带逐条目守卫回退。切后 fam_uncovered
30472→29960，fine_anchored 82160（86.8%）
→82644（87.4%），span_covered 65111
（68.8%）不变、span_piece_covered 977→465
（ecdsa/ed/od1/mem 四组仍 standalone）。
分账：两组 512 条的名/判定/引用本段真正
源侧化，span 段97已源侧化、本段只改记账
归属（piece→family）；未覆盖 29960 条的
名/判定/引用/span 仍分类器派生——如实
分账，不冒认刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 6bd6194 | 段98头 |
| checkpoint | 4181aaf | 两组源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | 01aa71d | 翻两组 fs_cut，判定/引用读声明，逐条目守卫回退；pin97 记账机械同步 |
| pin | e4f4d79 | blocklist99 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 367233b | change_log138、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist99/probe99.py，
  基线现读，完整复刻 shrink_analyze 分类器
  扫两组片，段98语料 escape 文本）：crypto
  50909B/64 片 occ语料4/十一形0 声明 63 名/
  280 边/1 unnamed 并集，env 23473B/64 片
  occ4/0 声明 46 名/211 边/5 unnamed；合计
  109 名/491 边、est 512 条（256+256，named
  436/unnamed 76）。全 named droppable、
  root 名 0、unnamed root、multi-name 0、
  paste 无、未终止 0、变体名 0、env pp 8
  为普通 chunk，与已登记十七族 940 名及
  两组间重叠 0。plain unit 名边
  （main/sys_argc/_getpid）与非 sa_/SA_ 边
  皆 0，closure_extra 估 0——无合成名、
  无重叠意外，两组全可如实声明，无部分
  登记。基线读数现读复核：fam_aligned
  64134、fam_uncovered 30472、fine_anchored
  82160（86.8%）、fine_derived 12446、
  span_covered 65111/94606（68.8%）、
  span_piece 977、ref_fallback 0、
  ref_closure_extra_entry 1031，十一形与
  语料 1452 份 md5 合段98 final。
- 选择理由：muse 裁① exactly；两组 span
  段97已源侧化，本段只需补名/判定/引用
  声明（109 名/491 边，量级小于段93四组
  158 名/848 边），fs_cut shadow 机制现成、
  pin97 程序两组全触发非空转，est 512 一刀
  闭合，fam_uncovered 预期 30472→29960。
- shadow 首轮（4181aaf）即全零差：aligned
  64646 与 probe est512 逐条合，closure_extra
  1031 不变合估 0，字节零差。无修正轮，
  未带差切换。

## 实施面

- lib/emit_c.ml：新增 crypto_decl（fam_name
  crypto_present）、env_decl（env_present），
  声明著于发射字面量旁的源码，不是运行时
  从分类器结果反推；两组发射由 emit_pieces
  改 emit_family_pieces，片与 span 登记
  段97原样。ecdsa/ed/od1/mem piece 组仍
  standalone，emit_pieces 登记器保留。
- shadow 机制沿段88/89/91/93 fs_cut：
  checkpoint cut=false，family_align 与
  ref-group 对账计数计两组，但 verdict unit
  名/判定、引用表、anchored 记账、constpool
  归属保持登记前语义，span 仍计 piece-group；
  错位条目在未切族内仍保片 span。切默认即
  翻 cut 标记。pin 合成 uncut/cut 形证
  shadow 与切语义。
- 切默认：两组对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细
  条目判定），引用表读声明表（段84逐条目
  超集守卫：分类器可命名 unit 的引用不在
  表内则回退分类器引用并计数——表过期只
  多留或回退，不静默错剪），span 计 family
  span，constpool 两组 span 内归属须经对齐
  覆盖条目（族内无对齐覆盖保守 Gap，段83
  口径）。逃生 SA_EMIT_C_BLOCKLIST=0 双回
  文本法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+
  族对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查 plain unit 名边与非 sa_/SA_ 边两组
  皆 0，shadow/cut ref_fallback 全程 0，
  closure_extra 全程 1031 不变（无变体/
  unnamed 并集放大，合 probe 估 0）。
- test/test_sci.ml：blocklist99 pin 7 名
  （两组全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 0 钉住、decl 完整
  63/46 名与 280/211 边及十九族名两两不
  重叠 1049、合成 uncut shadow/cut 语义、
  判定=文本判定、分账恒等 fine-ref_covered=
  uncovered 与 fine-span_covered=uncovered
  及 from_family+fallback=covered、逃生
  独立、REPORT fam/ref 字段字节不变）；
  pin97 记账随两组升 family 机械同步
  （span_piece pin97 程序 128→0）。既有
  pin86-98 程序不触发两组（pin98 程序
  piece 组仍四组），无记账同步需要
  （suite A1-A3/B/尾日志与段98逐字节同
  为证）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  64134→64646/94606（68.3%，+512 与 probe
  est 逐条合：crypto 64×4+env 64×4，named
  +436、unnamed +76，族实例 1191→1199=
  +8），fam_uncovered 30472→29960，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形两组
  occ0，aligned 不变（pin 程序两组全触发，
  aligned=entries=328）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 64646（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 1031 不变）；
  span_covered 65111/94606（68.8%）不变，
  span_piece_covered 977→465（ecdsa/ed/
  od1/mem 余），span_exact 65111、
  ws_diff/mismatch/missing/fallback 全 0。
  fine_anchored 82160（86.8%）→82644
  （87.4%，两组 512 条中 484 条新锚定，
  余 28 条已 anchored82），fine_derived
  12446→11962。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267
  全不变，cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，4181aaf）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（aligned 已计两组 64646，verdict/
  ref_from_family/anchored/span 记账仍
  基线值），字节与基线逐份同（十一形
  44 份、语料 1452 份 md5）。非空白差与
  空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（6bd6194 重建后抓取）：
  十一形四模式与段98 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例
  四模式 1452 份 md5 与段98 final 逐份同。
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

- suite：**分段定版** 2448/0/0，非 full
  一次定版，如实披露。口径同段98（A=main
  首段 33 调用计数门控四段、B=31、尾=3，
  67 调用恰覆盖一次，stdin </dev/null，
  门控补丁未入仓，test_sci.ml 已还原 pin
  版）：A 450+450+450+659=2009/0/0（段98
  A2002+pin 净增 7，A4 先行单独跑核 pin
  输出、含 blocklist99 7 名全 ok；日志
  631/631/631/840 行 md5 9d453a81/
  1ffaca1d/234c347d/b767c494，A1-A3 与
  段98逐字节同）；B 426/0/0（428 行 md5
  c6cf2b7d 与段98同）；尾 13/0/0（15 行
  md5 e8e34230 与段98同）。无抖动异常
  （TMPDIR 全程落 .tmp/blocklist99/tmpdir）。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist99/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11
  静默0；抖动例 29755ec96b（interp 超时，
  段91同例）串行复跑 interp/build-c/cc/C
  四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，
  与段98定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 137->138（末条 blocklist99-
  crypto-env-family，100259，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 2218373a1917098f59270c59
  eda9e98dc872157e9aa5c66e1f6ce6914fc0771e。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，
  锚同步 change_log138/末条 100259，
  segment 2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist99-
  evidence-20261227.jsonl 12 行（十一形双跑
  含 fam/ref/span/cp 字段+语料汇总含 sweep
  定版）md5 f76677f79576701f46cf6e13ea4bb72f。
  原始基线/shadow/切后/逃生/final/verify、
  语料双跑、suite 日志在 .tmp/blocklist99/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（64646）定义名/判定/引用/span
  四者皆源侧，piece 组条目 465 span 源侧
  但名/判定/引用仍派生，余下派生面：
  fam_uncovered 29960 条的名/判定/引用、
  未覆盖 span 29495 条细条目、其余大字面量
  725654B chunk span 切分仍文本法。47 类型
  差待 BEAR。下一刀建议待 muse 裁（不自派）
  二选一：
  ①ecdsa/ed/od1/mem 逐族登记（名/判定/
  引用源侧化，沿本段 family 形状；四组
  named 26/27/33/25、unnamed 2/2/2/1、
  multi 0、paste 无、est465，登记前 probe
  引用表；切后 piece 组清零）或
  ②续拆 rsa/core2/fe 等中型字面量 span
  （段98 probe est78/61/60，合计 est199，
  拆前须 probe 复核；或未登记 present 族
  multipart/regex/json/toml/yaml/cookie/
  term 语料 occ0 先拆片后登记）。字面量
  词法扫描刀五后仍保留，那是词法不是块
  边界猜测。
- 族声明维护纪律：两组字面量增删定义名时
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

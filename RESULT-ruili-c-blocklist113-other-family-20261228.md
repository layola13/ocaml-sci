# RESULT ruili-c 段113 other 小发射（2026-12-28）

依据 muse relay 101543「段112入账060b5112。
续段113 other小发射。」基线
060b5112c6c5379777a3033186ba49a996d81551
（段112头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做 other 小 emit（段112 建议「other 两
注释 chunk 并入 thr 族（需改口径）」）；extern
块 root、header 注释、47 类型差（待 BEAR）、
held 项、SAB 一律未碰；刀五删文本解析未做
（分类器保留作 shadow/回退）；BEAR 试拼期冻结
emit_c 接口与 build-c 接线，本段只做内部族
登记/判定/refs/span 源侧化（bin/ 与
lib/compile.ml 零 diff，emit_c 对外函数签名
不变，仅新增两个内部 family_decl 声明值）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c；
不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：other 两注释 chunk 登记闭合且切默认，
默认输出与段112逐字节等价，闸过，other 清零。**
probe 复核段112 未覆盖 1022 残差集：extern
块 root 649 + header 注释 363 + other 10，
与段112口径逐条合（不硬凑数）。other 恰 5 例
× 2 chunk：thr 头注释并 _WIN32 pp 行
（999 字节、classifier refs 空）与 KF-NBR-07
注释并 signal 声明（340 字节、refs
void,signal,int,void，无 sa_/SA_ 名），
anchored 全 false，chunk 首含前导空白行字节。
定刀：两 chunk 登记为段112 两族旁两单 piece
unnamed root 族 thr_other_head / thr_other_kf
（等价内部登记形状，既有两族记账不动，使
shadow 为真零差），pieces 与段112 两族拼接
= 原 literal 逐字节。shadow 首轮全零差才切
默认，带逐条目 exact 守卫回退。切后
fam_aligned 93584→93594/94606（98.9%），
fam_uncovered 1022→1012，fine_anchored
94233→94243（+10 实测），fine_derived
373→363，span_covered 93584→93594，
span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 060b511 | 段112头 |
| checkpoint | 7d1c45a | probe 构成/定刀理由/预期 + 两单 piece 族，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动） |
| 切默认 | cb7a896 | 翻 thr_other_cut，两族条目 verdict/引用/span 读声明，逐条目 exact 守卫回退 |
| pin | 1923325 | blocklist113 pin 7 名（先经 suite A4 单独跑核输出，pin112 绝对记账同步） |
| 登记+证据 | 149d146 | change_log152、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段112 rest1292 残差集扣
  thr/fd/sig 270（段112），余 1022 与段112
  定版合；按段108 分类函数复核构成。
  fam_uncovered 与未覆盖 span 仍同一集合
  （span_covered=fam_aligned 且
  ws/mismatch/missing/fallback 全 0）。
  基线现读复核：十一形默认 427630、语料
  fam_uncovered 1022，与段112 final 合。
- 构成：other 10 全在段112 的 5 例 thr 程序，
  每例 2 chunk 尺寸全同（999+340=1339 字节/
  例，合计 6695）。head chunk = thr 头注释
  并 `#if !defined(_WIN32)` pp 行，chunk 首
  含注释前两空白行字节（前接 modstate 函数
  `}`）；KF chunk = KF-NBR-07 注释并
  `void *signal(int, void *);`，chunk 首含
  write 原型后一换行。两 chunk refs 无
  sa_/SA_ 名（head 空、KF 仅
  void,signal,int,void），故 unnamed_refs
  皆空、unnamed_root true，无 droppable 名，
  declared 计数不变。
- 定刀选择与理由：不并入段112 pp 族扩
  pieces（19→21 会使 shadow 期既有 19 条
  verdict/ref/span 记账一并回退，shadow 非
  零差），改两单 piece 新族并列登记——
  等价内部形状，shadow 真零差、切默认只翻
  thr_other_cut。head piece 带尾换行
  exact_last（pp chunk span 含尾换行），
  ws_prefix=2（两空白行字节归其 span 首）；
  KF piece 普通发射，ws_prefix=1（write
  原型后换行归其 span 首）；拼接逐字节等于
  原 plain emit。触发条件原文不变（九
  extern thr_present），无触发程序不声明，
  不会 declared-missing。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 93594 与 est10 逐条合（unnamed
  +10、族 +10、declared/ref_edges 不变）、
  fam_uncovered 1012、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered
  93594、ws_diff/mismatch/missing/fallback
  0、verdict/ref_from_family/fine 记账基线
  值、span_piece_covered 10（shadow
  记账）。无修正轮，未带差切换。十一形
  th1 aligned +2、uncovered -2，其余十形
  不变。

## 实施面

- lib/emit_c.ml：thr_other_head/thr_other_kf
  两静态声明；thr_present 发射点两 plain
  emit 改两单 piece emit_family_pieces
  （cut=thr_other_cut，触发条件原文不变，
  段112 两族发射原样）。emit_c 接口与
  build-c 接线未动（BEAR 试拼期冻结，bin/
  与 lib/compile.ml 零 diff，git diff
  基线..HEAD 核）。
- shadow 机制沿段112：checkpoint
  thr_other_cut=false，对齐/引用组/span
  piece 计数计两新族，但 verdict/引用/锚定
  记账/constpool 归属仍分类器语义；切默认
  即翻 cut 标记。pin 合成守卫形证 shadow 与
  切语义。
- 切默认：两族条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），
  引用表读声明（段84逐条目 superset 守卫，
  过期表回退并计数，不静默错剪），span 计
  族 span，span_from_family 93584→93594，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist113 pin 7 名
  （sa_thr_tls_get 程序两族 pieces 1/1、
  ws_prefix 2/1、aligned 281/uncovered 2/
  named 177/unnamed 104、span 281 exact、
  fine_anchored 282/derived 1、
  closure_extra 0；条件声明三形：空程序与
  fs 单例两族皆无、sa_signal_pending 两族
  皆有且声明逐字核；合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。pin112
  绝对记账同步（aligned 279→281、uncovered
  4→2、unnamed 102→104、span 279→281、
  fine 280→282/derived 3→1、REPORT 字段），
  A4 首跑核。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  93584→93594/94606（+10，unnamed +10 至
  34975，named 58619 不变），fam_uncovered
  1022→1012，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=93594，
  fine_anchored 94233→94243（+10 实测），
  fine_derived 373→363，fam_new_anchored
  66168→66178，ref_closure_extra_entry
  1031 不变，ref_fallback 0，ref_edges_source
  453340/text_sa 277284 不变。
- span 分账：span_covered 93584（98.9%）→
  93594/94606（98.9%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  93584→93594，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，7d1c45a）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计两新族 93594，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 10），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（060b511 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 1022，与段112 final 合。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认 17616826），
  零差。逃生 SA_EMIT_C_BLOCKLIST=0：十一形
  四模式 md5 亦与基线逐份同。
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

- suite：**分段定版** 2546/0/0，非 full 一次
  定版，如实披露。口径同段112（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  22fa96ab）：A 450+450+450+757=2107/0/0
  （段112 A2100+pin 净增 7，A4 先行单独跑核
  pin 输出、含 blocklist113 7 名与同步后
  blocklist112 7 名全 ok；日志 631/631/631/938
  行 md5 9d453a81/1ffaca1d/234c347d/cd850a06，
  A1/A2/A3 与段112逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段112同）；尾
  13/0/0（15 行 md5 e8e34230 与段112同）。
  TMPDIR 全程落 .tmp/blocklist113/tmpdir。
  （A1-A3 首跑外层 timeout 540 中断 A3，
  test_sci.ml 门控版一度留盘，已 git 还原
  pin 版后 A3 单独复跑定版，如实记录。）
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist113/tmpdir）：首扫
  match344/mismatch1/emit_reject115/
  match_stub5/stub_surface3/timeout10。
  mismatch 为 clock_gettime_src
  f69b45d083 计时抖动（fails=1 对 0），单例
  复跑 3/3 match；生成 C 与基线逐字节同，
  非本段回归。与段112定版口径
  match345/mismatch0 差此一抖动例，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 151->152（末条 blocklist113-
  other-family，101543，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 a6f68431f849a5cca4719dccbeb
  56ea6619564e296f2a4c428e5c62697782228。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log152/末条 101543，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist113-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe113
  构成/pin113 读数与 sweep 定版）md5
  7c50b3fcb6aa1b93d07897e8e8b65f4c。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist113/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（93594）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  1012 条的名/判定/引用、未覆盖 span 1012
  条细条目（extern 块 root 649、header 注释
  363，other 清零）。47 类型差待 BEAR。下一刀
  建议待 muse 裁（不自派）：extern 块 root
  逐程序名动态登记（收集器形状同段109/
  110）、header 注释恒发小段，或刀五障碍
  清单逐项核销。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族登记维护纪律：thr literal 改体/改触发
  条件须同步四族声明 refs、pieces 与切分点
  （含两 other chunk 的 ws_prefix/exact_last
  几何）；触发扩面或切分点漂移时，
  declared-missing/overlap 计数先报
  （REPORT 字段+pin），条目自动回退分类器
  不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

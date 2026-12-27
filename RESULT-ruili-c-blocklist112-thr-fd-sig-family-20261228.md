# RESULT ruili-c 段112 thr/fd/sig 小发射（2026-12-28）

依据 muse relay 101471「段111入账ce58906c。
续段112 thr-fd-sig小发射。」基线
ce58906cffee17bed22b094e927a65bdd6dbc4fe
（段111头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做 thr/fd/sig 小 emit（含 head_core 后
pp/decl）；extern 块 root、header 注释、other、
47 类型差（待 BEAR）、held 项、SAB 一律未碰；
刀五删文本解析未做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部族登记/判定/refs/span 源侧化
（bin/ 与 lib/compile.ml 零 diff，emit_c 对外
函数签名不变，仅新增两个内部 family_decl
声明值）；不推送、不发 relay、不改水位/memory
（完工后 watch 核推回读汇报 muse）；不合并
ruili-c；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：thr/fd/sig 两族登记闭合且切默认，
默认输出与段111逐字节等价，闸过。**
probe 复核段111 未覆盖 1292 残差集：header
363、extern 块 root 649、runtime_prelude 280
（恰 5 例 × 56 chunk 同序，34005 字节）。按
段108 分类口径复核，runtime_prelude 280 =
thr/fd/sig 140 + head_core 后 pp/decl 130 +
other 10，与沿用口径 156+113+11 不合——
SA_CX_NOINLINE/timespec/_getpid 部分已被
guard（段108）/cond（段109）段取走，other 现为
每例 2 个注释 chunk；按实测构成定刀，不硬凑数
（checkpoint 提交信息已标 unproven 先落盘）。
thr_present literal 为九 extern（sa_thr_* 六名、
sa_fd_write、sa_last_errno、sa_signal_pending）
条件单发射，在两 other 注释 chunk（thr 头注释
并 _WIN32 pp 行、KF-NBR-07 注释并 signal 声明）
处切分：两 chunk 保持 plain emit 未登记，其余
54 chunk/例登记两静态族——pp/原型前导 19
unnamed chunk、thr/fd/sig 定义 35 chunk
（18 named 条目、16 droppable 名、thr_tls 三
pp 变体），pieces=分类器 chunk，与两 plain
emit 拼接=原 literal 逐字节。shadow 首轮全
零差才切默认，带逐条目 exact 守卫回退。切后
fam_aligned 93314→93584/94606（98.9%），
fam_uncovered 1292→1022，fine_anchored
94118→94233（+115 实测），fine_derived
488→373，span_covered 93314→93584，
span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ce58906 | 段111头 |
| checkpoint | a6075b9 | probe 构成/定刀理由/预期 + 两静态族，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动） |
| 切默认 | de699e5 | 翻 thr_fd_sig_cut，两族条目 verdict/引用/span 读声明，逐条目 exact 守卫回退 |
| pin | 97295e0 | blocklist112 pin 7 名（先经 suite A4 单独跑核输出，既有 pin 零失败无需同步） |
| 登记+证据 | 8805d3b | change_log151、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段110 rest2368 残差集扣
  argc/argv+builtin（段110）与 fs/nh/std
  （段111），余 1292 与段111 定版合；按段108
  分类函数复核构成。fam_uncovered 与未覆盖
  span 仍同一集合（span_covered=fam_aligned
  且 ws/mismatch/missing/fallback 全 0）。
  基线现读复核：十一形默认 427630、语料
  fam_uncovered 1292，与段111 final 合。
- 构成：runtime_prelude 280 全在 5 例，每例
  56 chunk 序列全同（kind/name/size/refs 逐条
  同），named 90（18/例，16 distinct 名：
  sa_cx_thr_tls ×3 pp 变体 + tls_get/set、
  futex、null_mutex/cond、mutex_lock/unlock、
  cond_wait/broadcast、fd_write、last_errno、
  sig_mask/installed/handler、signal_pending）、
  unnamed 190（38/例，pp 155/untagged 30/
  type 5 合计口径）；定尺寸全同例。目标 270
  （54/例：前导 19 + 定义 35），other 10
  （2/例）不登记。
- 定刀选择与理由：literal 文本静态、触发条件
  明确（thr_present 九 extern），静态声明只随
  实际发射登记（条件 emit_family_pieces），
  无触发程序不声明，不会 declared-missing；
  动态收集器（段109/110 形状）在此无必要。
  两 other 注释 chunk 与 pp/decl 行合并成
  chunk（分类器归属），切分点取 chunk 边界，
  plain emit 承接换行口径：前导族 exact_first
  （紧随 _WIN32 pp chunk），定义族首 piece
  ws_prefix=1（KF plain emit 尾换行归其首
  chunk），拼接逐字节等于原 literal。refs
  逐名 authored（SA_UNUSED+自名及族内引用，
  futex/cond_wait 另加 SA_CX_FUTEX_NR/
  SA_CX_THR_TS/SA_CX_THR_CLOCK_MONO），前导族
  unnamed_refs=[sa_cx_timespec]，两族
  unnamed_root true。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 93584 与 est270 逐条合（named
  +90、unnamed +180、族 +10、declared +80、
  ref_edges_source +375/text_sa +295）、
  fam_uncovered 1022、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered
  93584、ws_diff/mismatch/missing/fallback
  0、verdict/ref_from_family/fine 记账基线
  值、span_piece_covered 270（shadow
  记账）。无修正轮，未带差切换。十一形
  th1 aligned +54、uncovered -54，其余十形
  不变。

## 实施面

- lib/emit_c.ml：thr_pp_decl/thr_fd_sig_decl
  两静态声明；thr_present 发射点由单 emit
  改 plain 注释 emit + 前导族 19 pieces +
  plain KF 注释 emit + 定义族 35 pieces
  （cut=thr_fd_sig_cut，触发条件原文不变）。
  emit_c 接口与 build-c 接线未动（BEAR 试拼
  期冻结，bin/ 与 lib/compile.ml 零 diff，
  git diff 基线..HEAD 核）。
- shadow 机制沿段88 fs_cut：checkpoint
  thr_fd_sig_cut=false，对齐/引用组/span
  piece 计数计两族，但 verdict/引用/锚定
  记账/constpool 归属仍分类器语义；切默认
  即翻 cut 标记。pin 合成守卫形证 shadow 与
  切语义。既有 pin 绝对记账切后 A4 现读零
  失败，无需同步（与段109-111 不同，如实
  记录）。
- 切默认：两族条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），
  引用表读声明（段84逐条目 superset 守卫，
  过期表回退并计数，不静默错剪），span 计
  族 span，span_from_family 93314→93584，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist112 pin 7 名
  （sa_thr_tls_get 程序两族 pieces 19/35、
  aligned 279/uncovered 4/named 177/unnamed
  102、span 279 exact、fine_anchored 280/
  derived 3、closure_extra 0；条件声明三形：
  空程序与 fs 单例两族皆无、sa_signal_pending
  两族皆有且声明逐字核；合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  93314→93584/94606（+270，named +90 至
  58619，unnamed +180 至 34965），
  fam_uncovered 1292→1022，
  fam_verdict_from_family=ref_covered=
  ref_from_family=span_from_family=
  span_covered=93584，fine_anchored
  94118→94233（+115 实测），fine_derived
  488→373，fam_new_anchored 66053→66168，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source +375、
  text_sa +295。
- span 分账：span_covered 93314（98.6%）→
  93584/94606（98.9%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  93314→93584，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，a6075b9）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计两族 93584，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 270），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（ce58906 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 1292，与段111 final 合。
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

- suite：**分段定版** 2539/0/0，非 full 一次
  定版，如实披露。口径同段111（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  c3728d6f）：A 450+450+450+750=2100/0/0
  （段111 A2093+pin 净增 7，A4 先行单独跑核
  pin 输出、含 blocklist112 7 名全 ok 且既有
  pin 零失败；日志 631/631/631/931 行 md5
  9d453a81/1ffaca1d/234c347d/9954a7ff，
  A1/A2/A3 与段111逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段111同）；尾
  13/0/0（15 行 md5 e8e34230 与段111同）。
  TMPDIR 全程落 .tmp/blocklist112/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist112/tmpdir）：首扫即
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，与段111定版口径合（无抖动复跑）。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 150->151（末条 blocklist112-
  thr-fd-sig-family，101471，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 8bcd6bb1224f5e0644735085
  1b29071428ab5c6066a618e4c8d54bd52905448b。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log151/末条 101471，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist112-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe112
  构成/pin112 读数与 sweep 定版）md5
  c753a7d56050907c03cf60f39380effa。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist112/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（93584）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  1022 条的名/判定/引用、未覆盖 span 1022
  条细条目（extern 块 root 649、header 注释
  363、other 10）。47 类型差待 BEAR。下一刀
  建议待 muse 裁（不自派）：extern 块 root
  逐程序名动态登记（收集器形状同段109/
  110）、header 注释恒发小段、other 两注释
  chunk 并入 thr 族（需改口径），或刀五障碍
  清单逐项核销。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族登记维护纪律：thr literal 改体/改触发
  条件须同步两族声明 refs、pieces 与两 plain
  注释 chunk 切分点；触发扩面或切分点漂移
  时，declared-missing/overlap 计数先报
  （REPORT 字段+pin），条目自动回退分类器
  不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

# RESULT ruili-c 段109 条件 extern 原型/pp 区动态登记（2026-12-27）

依据 muse relay 101151「段108入账8e4804b8。
段109条件extern。」基线
8e4804b895d9c8a142535d258e6c5f9718c3b65c
（段108头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段做条件 extern 原型/pp 区的动态登记形状；
47 类型差待 BEAR 不做，刀五删文本解析不做
（分类器保留作 shadow/回退）；BEAR 试拼期冻结
emit_c 接口与 build-c 接线，本段只做内部登记，
未动接口/接线（bin/ 与 lib/compile.ml 零 diff，
emit_c 对外函数签名不变）；不推送、不发 relay、
不改水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：动态登记形状闭合且切默认，默认输出与
段108逐字节等价，闸过。** probe 复核段108
未覆盖 3883 残差集的发射位置：head 条件区
1515 条 = cond_extern 逐名 POSIX 原型自声明
1124（637 pp/482 decl/4 type/1 named
_getpid，171 例）+ math/mem include 块与
portability #if 行 385（math include 22、
math 注释并入 GNUC pp 22、GNUC pp 341，mem
语料 0 例）+ atomic/rdtsc #error pp 6。段108
分类口径的 1628 另含 head_core 后 thr/fd
pp/decl 113 条，留其自段，不在本段冒认。
定刀动态登记而非逐原型小族、不新发明接口：
收集器在三段 bracket 区记录实际发射行（一行
一 chunk，注释行并入后 chunk 同分类器），声明
在 close 时由同一触发条件构造（droppable
_getpid 仅声明时、unnamed sa_cx_timespec 仅
clock_gettime/nanosleep 声明时）；静态声明会
在无触发程序报 declared-missing/group-extra，
这正是动态声明要避开的。shadow 双跑全零差才
切默认，带逐条目 exact 守卫回退。切后
fam_aligned 90723→92238/94606（97.5%），
fam_uncovered 3883→2368，fine_anchored
92533→93042（+509 实测），fine_derived
2073→1564，span_covered 90723→92238，
span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 8e4804b | 段108头 |
| checkpoint | 0a3a787 | probe 构成/定刀理由/预期 + 三区动态收集器，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动；pin 同步随 cut，理由见下） |
| 切默认 | c13a29f | 翻 cond_dyn_cut，cond 条目 verdict/引用/span 读动态声明，逐条目 exact 守卫回退 |
| pin | 83b841f | blocklist109 pin 7 名 + 既有 11 pin 绝对记账同步（先经 suite A4 单独跑核输出） |
| 登记+证据 | e16a7f0 | change_log148、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段108未覆盖 7478 dump 与
  guard 区间扣除得残差 3883，按条目起点在
  语料 escape 文本中的位置（head_port 首个
  SA_UNUSED define / head_core struct
  sa_fallible 为界）复核构成；行数与段108
  定版逐条合（rest 3883、guard 3595）。
  fam_uncovered 与未覆盖 span 仍同一集合
  （span_covered=fam_aligned 且
  ws/mismatch/missing/fallback 全 0）。
- 构成：head 条件区 1515 条（上表）；其中
  cond_extern 区每例 0..34 条、171 例出现，
  sa_*/SA_* 引用仅 sa_cx_timespec（9 条
  条目引用，3 例）与 _getpid 自引用 1 条，
  其余原型/pp 引用皆非 sa 边。math 注释
  chunk 并入其后 pp chunk（mem #if 或 GNUC
  #if），是段107 head_port 起于 SA_UNUSED
  define 的同因；mem 块（mmap/signal）与
  rdtsc 在语料 0 例，由 pin 程序触发核。
- 定刀选择与理由：逐原型小族需约 80 个静态
  族表项且外层 #if/#endif、math/mem/GNUC、
  atomic/rdtsc 仍需各自形状，表 churn 大且
  注释归属易错；动态收集器只加一个内部
  registrar（emit 记录钩子 + dyn_begin/
  dyn_close），发射点零改动（cond 触发条件
  仅命名为 cond_extern_present），声明由触发
  条件构造、与发射同源。形状不新发明接口：
  family_decl/family_span/fs_cut 皆既有内部
  类型，emit_c 接口与 build-c 接线冻结面
  零改动。三区皆紧随 pp chunk，首 chunk
  exact_first 式 ws_prefix=0；pp span 含
  尾随换行，decl/func/type span 止于 ;/}，
  注释行并入后 chunk——与分类器 chunk 边界
  逐条对齐，shadow span_exact 证。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 92238 与 est1515 逐条合
  （named +1/unnamed +1514、族 +536=
  171+363+2、ref_edges_source +37=
  timespec 族内 36+_getpid 1）、
  fam_uncovered 2368、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered
  92238、ws_diff/mismatch/missing/fallback
  0、verdict/ref_from_family/fine 记账基线
  值、span_piece_covered 1515（shadow
  记账）。无修正轮，未带差切换。十一形
  shadow aligned 每形 +1（GNUC 条）、
  uncovered 每形 -1，共 +44/-44。

## 实施面

- lib/emit_c.ml：dyn_collect 记录钩子（收集
  开启时 emit 记录行偏移+文本，字节不变）；
  dyn_begin/dyn_close 收集器（chunk span 由
  记录行构造、动态声明、fs_cut=
  cond_dyn_cut）；三区 bracket——cond_extern
  （触发条件命名 cond_extern_present，声明
  _getpid/sa_cx_timespec 按 externs 触发）、
  cond_math_mem_gnuc（math/mem/GNUC 行，空
  声明，恒至少 GNUC 1 条）、
  cond_atomic_rdtsc（空声明，无触发不登记）。
  emit_c 接口与 build-c 接线未动（BEAR
  试拼期冻结，bin/ 零 diff）。
- shadow 机制沿段88 fs_cut：checkpoint
  cond_dyn_cut=false，对齐/引用组/span
  piece 计数计 cond 三族，但 verdict/引用/
  锚定记账/constpool 归属仍分类器语义；切
  默认即翻 cut 标记（一行）。pin 合成守卫
  形证 shadow 与切语义。既有 pin 绝对记账
  在切后 A4 现读 11 名失败（皆 GNUC 条
  aligned/span +1、uncovered -1 型），随
  pin 提交同步：blocklist85 partition
  exact_last 名单加三 cond 族，98/97/101/
  105 span 绝对值 +1，108/107
  aligned/uncovered/unnamed/span/report，
  106/104/103 aligned/uncovered；
  checkpoint 标 unproven 并披露。
- 切默认：cond 条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），
  引用表读声明（段84逐条目 superset 守卫，
  过期表回退并计数，不静默错剪），span 计
  族 span，span_from_family 90723→92238，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist109 pin 7 名
  （close/clock_gettime/_getpid/exp/mmap/
  signal/atomic 程序三族 pieces 11/11/3、
  aligned 220/uncovered 3/named 125/
  unnamed 95、span 220 exact、fine_anchored
  220/derived 3；动态声明触发形
  _getpid 行+sa_cx_timespec 与无触发形
  最小程序仅 cond_math_mem_gnuc 1 piece 空
  声明、close-only cond_extern 3 pieces 空
  声明；合成 shadow/切语义、判定=文本判定、
  分账恒等、逃生独立、REPORT fam/ref 字段
  字节不变）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  90723→92238/94606（+1515，named
  +1/unnamed +1514），fam_uncovered
  3883→2368，fam_verdict_from_family=
  ref_covered=ref_from_family=span_from_family=
  span_covered=92238，fine_anchored
  92533→93042（+509 实测），fine_derived
  2073→1564，fam_new_anchored
  64468→64977，ref_closure_extra_entry 1031
  不变，ref_fallback 0，ref_edges_source
  +37，ref_edges_text_sa +8。
- span 分账：span_covered 90723（95.9%）→
  92238/94606（97.5%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  90723→92238，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，0a3a787）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 cond 三族 92238，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 1515），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（8e4804b 重建后抓取）：
  十一形四模式与段108 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段108 final 逐份同，dual
  字段全同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认 17616826），
  零差。逃生 SA_EMIT_C_BLOCKLIST=0：十一形
  四模式 md5 亦与基线逐份同。登记后另重建
  HEAD 复跑十一形 44 份+语料 final，md5 逐份
  同基线、dual 同切后（现读）。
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

- suite：**分段定版** 2518/0/0，非 full 一次
  定版，如实披露。口径同段108（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+729=2079/0/0（段108 A2072+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist109 7 名全 ok；A2 首跑 core_pty
  1 FAIL，单例区间复跑 ok，抖动定版 450；
  日志 631/632/631/910 行 md5 9d453a81/
  60423ba5/234c347d/45ce9442，A1/A3 与
  段108逐字节同、A2 差 core_pty 抖动行、
  A4=段108 903 行+pin 7 行）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段108同）；尾
  13/0/0（15 行 md5 e8e34230 与段108同）。
  TMPDIR 全程落 .tmp/blocklist109/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist109/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段108定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段108定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 147->148（末条 blocklist109-
  cond-extern-dynamic-family，101151，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 56eb3119cbc2a2d7d0a7ed1522f5
  ae0375a1f4d2dc9eda1e53f04f0801f47bf3。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log148/末条 101151，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist109-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe109
  构成/pin109 读数与 sweep 定版）md5
  e8c53b2a5f146a483c89227fa55cefaf。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist109/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（92238）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  2368 条的名/判定/引用、未覆盖 span 2368
  条细条目（argc/argv 726、extern 块 root
  649、header 注释 363、fs/nh/std helpers
  278、thr/fd/sig 156 + head_core 后 pp/decl
  113、builtin externs 72、other 11，段108
  分类口径）。47 类型差待 BEAR。下一刀建议
  待 muse 裁（不自派）：argc/argv+builtin
  恒发小段整组、fs/nh/std 散布小 emit 整组、
  thr/fd/sig 小 emit（含 head_core 后 pp/decl
  113，动态收集器可复用）、extern 块 root
  逐程序名动态登记（收集器形状同本段），或
  刀五障碍清单逐项核销。字面量词法扫描刀五
  后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：cond 区新增发射行须同步
  动态声明触发条件（_getpid/timespec 形：
  新 droppable 名或 sa 边引用须入声明构造），
  否则 exact 守卫 fam/ref 计数先报（REPORT
  字段+pin），条目自动回退分类器不静默错剪；
  收集器 bracket 内不得新增非 cond 发射，
  嵌套/未开收集器 failwith 响亮报错。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

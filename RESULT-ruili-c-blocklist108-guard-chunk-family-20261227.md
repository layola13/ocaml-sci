# RESULT ruili-c 段108 未覆盖7478构成再探查后定刀（2026-12-27）

依据 muse relay 101061「seg107入账38c837f6。
seg108未覆盖7478构成再探定刀。」基线
38c837f62901224e1b815982e3f988874721cdb2
（段107头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段先 probe 未覆盖 7478 构成，再据构成定一刀
bounded 增量实施；47 类型差待 BEAR 不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部登记，未动接口/接线；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：构成再探定版，最大可安全切组为 guard
chunks 整组，47 chunk 升 family 登记闭合且切
默认，默认输出与段107逐字节等价，闸过。**
未覆盖 7478 条（2492549B）：guard chunks
3595（48.1%）、条件 extern 原型/pp 1628、
argc/argv 726、extern 块 root 649、header
注释 363、fs/nh/std helpers 278、thr/fd/sig
156、builtin externs 72、other 11；每例
4..80、中位 19。定刀 guard 47 chunk family
（59 droppable 名/262 边/unnamed_refs 0/
77 pieces），语料 est 3595（未覆盖 48.1%），
沿段83/84/88 family 形状，不新发明登记形状
（base pp 结尾用段107 exact_last/exact_first
登记器变体）。shadow 双跑对账全零差（语料
fam_aligned 87128→90723 与 est 逐条合，fam
名/判定/straddle/declared-missing/overlap 与
ref 组/closure-missing/decl 全 0，
ref_fallback 0，ref_closure_extra 1031 不变，
span ws/mismatch/missing/fallback 全 0）才切
默认，带逐条目 exact 守卫回退。切后
fam_aligned 87128→90723/94606（95.9%），
fam_uncovered 7478→3883，fine_anchored
89512→92533（97.8%，+3021 实测），
fine_derived 5094→2073，span_covered
87128→90723（95.9%），未覆盖 span
7478→3883，span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 38c837f | 段107头 |
| checkpoint | 4663b33 | probe 构成/定刀理由/预期 + guard 47 族登记，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动；pin 同步随 cut，理由见下） |
| 切默认 | c2f32a3 | 翻 fs_cut，guard 条目 verdict/引用/span 读源侧声明，逐条目 exact 守卫回退 |
| pin | 6890995 | blocklist108 pin 7 名 + r22 表检查/partition pin 同步（先经 suite A4 单独跑核输出） |
| 登记+证据 | 03678e2 | change_log147、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：临时插桩（env 门控 dump，未入仓、
  已还原）在 blocklist 分析里逐条导出
  fam_uncovered 细条目（块名/块形/条目形/定义名/
  droppable/root/anchored82/大小/首词/引用数/
  片段/起点/引用表/片段 md5），语料 363 例
  默认模式单次分析，行数 7478 恰合段107定版。
  fam_uncovered 与未覆盖 span 对应关系：
  span_covered=fam_aligned 且
  ws_diff/mismatch/missing/fallback 全 0，故
  未覆盖 span 条目 = fam_uncovered 条目同一
  集合，不是两个残差。
- 构成（条数/字节/占比/distinct 名，按发射
  区域归类，guard 区按 chunk 文本在语料
  escape 文本中的字节区间归属）：guard
  chunks（r22_guard_chunks）3595/1538724/
  48.1%/59 名；条件 extern 原型+pp guard
  1628/52320/21.8%/0 名（unnamed root）；
  argc/argv 726/24437/9.7%/2 名；extern 块
  root 649/134850/8.7%/376 名（逐程序名）；
  header 注释 363/637574/4.9%/0 名（83 文本
  变体）；fs/nh/std helpers 278/58311/6 名；
  thr/fd/sig 小 emit 156/23895/16 名；builtin
  externs 72/15672/2 名；other 11（thr 注释
  5、KF-NBR-07 注释 5、_getpid 1）。按形：
  func droppable 1966、pp 1735、decl
  droppable 1254、decl root（extern 原型）
  1042、func root 649、untagged 578、type
  254；named 3869（462 distinct 名）/unnamed
  3609，大小中位 51B、p90 912B、最大 5454B。
- 定刀选择与理由：guard chunks 是构成中最大
  且可安全切的一组——47 chunk 文本静态、
  选择是 r22 依赖闭包（逐程序动态选 chunk、
  按表序发射），每 chunk 沿既有 family 形状
  登记（作者声明+引用表+per-entry pieces，
  合计 59 名/262 边/unnamed_refs 0/77
  pieces），语料 est 3595（48.1%）。分类器
  复刻全核：chunk=piece、span exact、全
  named droppable、unnamed root、与 41 已
  登记族 1890 名重叠 0、chunk 间名重叠 0、
  closure-extra 估计 0。base chunk 以 pp 行
  （#endif）结尾用 exact_last，紧随 base 的
  chunk 用 exact_first（段107变体）；首条
  lo 与空白 run 关系语料全核（lo=start-ws，
  pp 后 lo=start）。不切更大：条件 extern
  原型/pp 区 1628 是逐名条件 emit 的 unnamed
  root、无整组静态段，整组登记需动态登记
  形状（待 muse 裁，见残差）；extern 块 root
  逐程序名；header 文本 83 变体。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 90723 与 est3595 逐条合
  （named +2053/unnamed +1542）、
  fam_uncovered 3883、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变（估计 0）、span_exact=span_covered
  90723、ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 3595（shadow 记账）。
  无修正轮，未带差切换。十一形 shadow
  aligned 10356→10540（+184=46×4 模式）、
  uncovered 792→608。

## 实施面

- lib/emit_c.ml：guard_chunk_families 表
  （47 族 family_decl 声明+pieces，作者位在
  head 三组声明之后）；r22_guard_chunks tuple
  去 text 只留（名/依赖/registry 标记），
  chunk 文本单一来源为 pieces 拼接（base
  末片带尾随换行，exact_last）；发射点逐
  selected chunk lookup 后 emit_family_pieces，
  base 后一 chunk exact_first。emit_c 接口与
  build-c 接线未动（BEAR 试拼期冻结）。
- shadow 机制沿段88 fs_cut：checkpoint 47 族
  fs_cut=false，对齐/引用组/span piece 计数计
  guard 族，但 verdict/引用/锚定记账/constpool
  归属仍分类器语义；切默认即翻 cut 标记。
  pin 合成守卫形证 shadow 与切语义。既有
  real-program pin 绝对记账在切后 A4 现读
  715/0/0 无一失败（pin 程序 guard 触发面
  不含绝对 span/aligned 断言），pin 同步仅
  r22 表检查改读 pieces 文本 + blocklist85
  partition pin exact_last 名单加 guard_base
  两处，随 pin 提交落，checkpoint 标
  unproven 并披露。
- 切默认：guard 条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），引用
  表读声明（段84逐条目 superset 守卫，过期表
  回退并计数，不静默错剪），span 计族 span，
  span_from_family 87128→90723，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist108 pin 7 名
  （printf 程序 aligned 71/uncovered 4、
  guard 四族片 7/2/1/1、声明完整 47 族/
  59 名/262 边/0 unnamed/77 pieces、88 族名
  两两不重叠 1949、合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变；pin 程序
  fine 75/anchored 72/derived 3、escape
  12454B/default 8841B）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  87128→90723/94606（+3595，named
  +2053/unnamed +1542），fam_uncovered
  7478→3883，fam_verdict_from_family=
  ref_covered=ref_from_family=span_from_family=
  span_covered=90723，fine_anchored
  89512（94.6%）→92533（97.8%，+3021 实测），
  fine_derived 5094→2073，fam_new_anchored
  61447→64468，ref_closure_extra_entry 1031
  不变，ref_fallback 0。
- span 分账：span_covered 87128（92.1%）→
  90723/94606（95.9%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  87128→90723，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，4663b33）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 guard 族 90723，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 3595），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（38c837f 重建后抓取）：
  十一形四模式与段107 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段107 final 逐份同，dual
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

- suite：**分段定版** 2511/0/0，非 full 一次
  定版，如实披露。口径同段107（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+722=2072/0/0（段107 A2065+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist108 7 名全 ok；日志
  631/631/631/903 行 md5 9d453a81/
  1ffaca1d/234c347d/afc54675，A1-A3 与
  段107逐字节同、A4=段107 896 行+pin 7
  行）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段107同）；尾 13/0/0（15 行 md5 e8e34230
  与段107同）。无 FAIL 名、无抖动复跑。
  TMPDIR 全程落 .tmp/blocklist108/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist108/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段107定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段107定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 146->147（末条 blocklist108-
  guard-chunk-family，101061，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 c9e355f7ad9b67cce1fab352d64f1f
  44eee361ccd6722d4baf64921d7672bac6。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log147/末条 101061，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist108-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe108
  构成/pin108 读数与 sweep 定版）md5
  3ff36f9db381f95403ea60434e1cdc5e。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist108/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（90723）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  3883 条的名/判定/引用、未覆盖 span 3883
  条细条目（条件 extern 原型/pp 1628、
  argc/argv 726、extern 块 root 649、header
  注释 363、fs/nh/std helpers 278、thr/fd/sig
  156、builtin externs 72、other 11）。47
  类型差待 BEAR。下一刀建议待 muse 裁
  （不自派）：条件 extern 原型/pp 区动态登记
  形状（逐名条件 emit 的 unnamed root 整组，
  发射时收集 pieces+动态声明，或逐原型小族）、
  argc/argv+builtin 恒发小段整组、fs/nh/std
  散布小 emit 整组，或刀五障碍清单逐项核销。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 族登记维护纪律：guard chunk 增删定义时须
  同步 guard_chunk_families 声明表与 pieces，
  否则 exact 守卫 fam/ref 计数先报（REPORT
  字段+pin），条目自动回退分类器不静默错剪；
  r22 表与 guard 表同序由 pin 断言。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

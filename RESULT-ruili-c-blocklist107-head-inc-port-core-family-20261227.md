# RESULT ruili-c 段107 未覆盖29258构成探查后定刀（2026-12-27）

依据 muse relay 100963「段106入账e5f56d44。
段107未覆盖29258构成探查后定刀。」基线
e5f56d44741f0221bab3ac3151e278a1352726fb
（段106头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段先 probe 未覆盖 29258 构成，再据构成定一刀
bounded 增量实施；47 类型差待 BEAR 不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部登记，未动接口/接线；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）；不合并 ruili-c；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：构成探查定版，最大可安全切组为恒发
head 脚手架三组，登记闭合且切默认，默认输出与
段106逐字节等价，闸过。** 未覆盖 29258 条
（4237490B）：prelude pp 17344（59.3%）、
droppable func 5596（77 名）、droppable decl
2706（21 名）、extern 原型 1042、untagged 941、
extern 块 root func 649、type 617、header 注释
363；每例 64..140、中位 79。定刀 head_inc
（8 pp）+head_port（24 pp）+head_core（28 条、
12 名/34 边/46 unnamed）=60 条/程序，语料
est 21780（未覆盖 74.4%），沿段83/84/88 family
形状，不新发明登记形状（pp 结尾两组用内部
exact_last/exact_first 登记器变体，见实施面）。
shadow 双跑对账全零差（语料 fam_aligned
65348→87128 与 est 逐条合，fam 名/判定/
straddle/declared-missing/overlap 与 ref 组/
closure-missing/decl 全 0，ref_fallback 0，
ref_closure_extra 1031 不变，span ws/mismatch/
missing/fallback 全 0）才切默认，带逐条目
exact 守卫回退。切后 fam_aligned 65348→87128/
94606（92.1%），fam_uncovered 29258→7478，
fine_anchored 83341→89512（94.6%，+6171 实测），
fine_derived 11265→5094，span_covered
65348→87128（92.1%），未覆盖 span 29258→7478，
span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | e5f56d4 | 段106头 |
| checkpoint | 6e833fb | probe 构成/定刀理由/预期 + 三组 family 登记，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动；pin 同步随 cut，理由见下） |
| 切默认 | 909c650 | 翻 fs_cut，三组 verdict/引用读源侧声明，逐条目 exact 守卫回退 |
| pin | 8bfa04c | blocklist107 pin 7 名 + 绝对记账同步 8 处（先经 suite A4 单独跑核输出） |
| 登记+证据 | 15ab3a3 | change_log146、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：临时插桩（env 门控 dump，未入仓、
  已还原）在 blocklist 分析里逐条导出
  fam_uncovered 细条目（块名/块形/条目形/定义名/
  droppable/root/anchored82/大小/首词/引用数/
  片段），语料 363 例默认模式单次分析，行数
  29258 恰合段106定版。fam_uncovered 与未覆盖
  span 对应关系：span_covered=fam_aligned 且
  ws_diff/mismatch/missing/fallback 全 0，故
  未覆盖 span 条目 = fam_uncovered 条目同一集合，
  不是两个残差。
- 构成（条数/字节）：prelude pp 17344/406926
  （#define 5154、#endif 3876、#if 3095、
  #include 2991、#else 1108、#elif 746、
  #ifndef 372、#error 2）；droppable func
  5596/2635243（77 distinct 名）；droppable
  decl 2706/184758（21 名）；extern 原型
  1042/44409；untagged 941/169740；extern 块
  root func 649/134850（SA_CORE_LINK 581+
  SA_WEAK 68，逐程序名）；type 617/23990；
  header 注释 chunk 363/637574。named 8951/
  unnamed 20307，distinct 定义名 474、distinct
  片段 652，大小中位 32B、p90 335B、最大
  5454B。anchored82 未覆盖 17993（pp 17344+
  extern 块 649），derived 未覆盖 11265 =
  fine_derived 全量（即 fine_anchored 缺口全在
  未覆盖集内）。
- 定刀选择与理由：恒发 head 脚手架是构成中
  最大且可安全切的一组——head_inc（stddef..
  process.h endif，8 pp）+head_port（SA_UNUSED
  等 define+alloca，24 pp）+head_core
  （sa_fallible+sa_f64/sa_bits/sa_f32/sa_bits32/
  sa_sext+panic 三名+SA_CX_DATA_MAX+glock，
  28 条/12 名/34 边/unnamed_refs [sa_fallible]）
  合计 60 条/程序、语料 est 21780（74.4%）。
  三段静态文本在 363 语料+11 十一形逐字节同
  （probe 分类器全复刻：chunk=piece、span
  exact、全 named droppable、unnamed root、
  plain unit 名边 0、与 38 已登记族 1878 名
  重叠 0、closure-extra 估计 0）。不切更大：
  条件 extern 原型/pp guard 区（1042+大部 pp）
  发射随程序变、不能静态 piece；散布
  guard/builtin/helper droppable 小 emit 在族间
  交错、无整组静态段；extern 块 root 是逐
  程序名。head_inc 起于 stddef（stdint 并入
  header 注释 chunk）、head_port 起于首个
  SA_UNUSED define（__GNUC__ #if 在 22 例并入
  math 注释 chunk），避开 chunk 合并边界。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 87128 与 est21780 逐条合
  （named +5082/unnamed +16698）、
  fam_uncovered 7478、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变（估计 0）、span_exact=span_covered
  87128、ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 21780（shadow 记账）。
  无修正轮，未带差切换。注：首轮 span_ws_diff
  3/程序（族首片 ws 前缀多算 1：pp chunk 已
  占尾随换行），以 exact_first 变体修正后
  shadow 定版全零，checkpoint 即修正版。

## 实施面

- lib/emit_c.ml：三组 family_decl 声明
  （head_inc_decl/head_port_decl/head_core_decl，
  名/判定/引用表/unnamed union）作者位同既有
  声明；三处发射由逐条 emit 改 emit_family_pieces
  静态片（拼接逐字节同原发射）。emit_c 接口与
  build-c 接线未动（BEAR 试拼期冻结）。
- 登记器内部变体（本段新增、披露）：
  exact_last（pp 结尾族末片自带尾随换行、
  不再加换行、末片 core_stop=piece stop，
  使 pp chunk span exact 而非 ws-diff 回退）+
  exact_first（紧随 pp chunk 的族 ws 前缀为 0）。
  既有族默认参数不变，字节与记账不受影响
  （十一形/语料 md5 与计数为证）；partition
  pin 对 exact_last 两族末片断言同步为 fs_stop。
- shadow 机制沿段88 fs_cut：checkpoint 三组
  fs_cut=false，对齐/引用组/span piece 计数计
  三组，但 verdict/引用/锚定记账/constpool
  归属仍分类器语义；切默认即翻 cut 标记。
  pin 合成守卫形证 shadow 与切语义。head 每
  程序触发，checkpoint shadow 下既有
  real-program pin 断言 span_piece_covered=0/
  绝对 span 计数按设计失败（A4 实测 67 名），
  pin 记账同步随 cut 一次落（绝对 span/aligned
  +60、uncovered -60 共 8 处），不双 churn
  约 50 pin；checkpoint 标 unproven 并披露。
- 切默认：三组条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），引用
  表读声明（段84逐条目 superset 守卫，过期表
  回退并计数，不静默错剪），span 计族 span，
  span_from_family 65348→87128，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist107 pin 7 名
  （最小 main 程序 aligned 60/uncovered 4、
  片 8/24/28、声明完整 0/0/12 名与 0/0/34 边
  与 0/0/1 unnamed、41 族名两两不重叠 1890、
  合成 shadow/切语义、判定=文本判定、分账
  恒等、逃生独立、REPORT fam/ref 字段字节
  不变；pin 程序 fine 64/anchored 61/derived
  3、escape 6741B/default 3128B）。绝对记账
  同步 8 处（blocklist85 partition exact_last、
  97/98/101/105 span +60、103/104/106
  aligned +60/uncovered -60）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  65348→87128/94606（+21780：60×363，named
  +5082/unnamed +16698），fam_uncovered
  29258→7478，fam_verdict_from_family=
  ref_covered=ref_from_family=span_from_family=
  span_covered=87128，fine_anchored
  83341（88.1%）→89512（94.6%，+6171 实测），
  fine_derived 11265→5094，fam_new_anchored
  55276→61447，ref_closure_extra_entry 1031
  不变，ref_fallback 0。
- span 分账：span_covered 65348（69.1%）→
  87128/94606（92.1%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  65348→87128，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，6e833fb）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计三组 87128，verdict/ref_from_family/
  fine 记账仍基线值，span_piece 21780），字节
  与基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，未带差
  切换。

## 等价证据（零字节变化）

- 改前基线现读复核（e5f56d4 重建后抓取）：
  十一形四模式与段106 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段106 final 逐份同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认 17616826），
  零差。逃生 SA_EMIT_C_BLOCKLIST=0：十一形
  四模式 md5 亦与基线逐份同。登记后另重建
  HEAD 复跑十一形 44 份+语料 final，md5 逐份
  同基线（现读）。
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

- suite：**分段定版** 2504/0/0，非 full 一次
  定版，如实披露。口径同段106（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+715=2065/0/0（段106 A2058+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist107 7 名全 ok；日志
  631/631/631/896 行 md5 9d453a81/
  1ffaca1d/234c347d/50c20f7b，A1-A3 与
  段106逐字节同、A4=段106 889 行+pin 7
  行）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段106同）；尾 13/0/0（15 行 md5 e8e34230
  与段106同）。无 FAIL 名、无抖动复跑
  （A1-A3 合跑一次撞单次 540s 上限被杀，
  A3 单独重跑定版 450/0/0，披露）。
  TMPDIR 全程落 .tmp/blocklist107/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist107/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段106定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段106定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 145->146（末条 blocklist107-
  head-inc-port-core-family，100963，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 f5516e7ab0d7f24071def02f79056
  c1699503ef087dddc40cd81ce252335d964。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log146/末条 100963，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist107-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe107
  构成/pin107 读数与 sweep 定版）md5
  b93dcf6257c840fbc2ab8c49090a1453。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist107/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（87128）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  7478 条的名/判定/引用、未覆盖 span 7478
  条细条目（构成以条件 extern 原型/pp guard、
  散布 guard/builtin/helper droppable、extern
  块 root、header 注释、argc/argv 等为主，
  精确构成待再探查）。47 类型差待 BEAR。
  下一刀建议待 muse 裁（不自派）：未覆盖
  7478 条构成再探查后定刀（条件区动态登记
  形状、散布小 emit 整组、或 header/argc
  等恒发小段），或刀五障碍清单逐项核销。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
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

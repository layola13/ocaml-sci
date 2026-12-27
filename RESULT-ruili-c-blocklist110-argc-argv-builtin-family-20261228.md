# RESULT ruili-c 段110 argc/argv 恒发全局 + builtin extern 定义登记（2026-12-28）

依据 muse relay 101269「段109入账62818e82。
段110 argc/argv+builtin小段开工。」基线
62818e821aa095e41193d7206ead80e5e8312c57
（段109头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段做 argc/argv 恒发全局与 builtin extern
定义的源侧登记整组；47 类型差待 BEAR 不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部登记，未动接口/接线（bin/ 与
lib/compile.ml 零 diff，emit_c 对外函数签名
不变，仅新增内部 argc_argv_decl 声明值）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c；
不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：两组恒发小段登记闭合且切默认，默认
输出与段109逐字节等价，闸过。** probe 复核
段109 未覆盖 2368 残差集：argc/argv 726
（sa_argc_g 363 + sa_argv_g 363，decl
droppable，每例恒发，一行两 chunk，第二
chunk 含分隔空格，首 chunk 31..34 字节随
ws 前缀）+ builtin extern 定义 72
（sa_print_bytes 71 + sys_argc 1，func
droppable，72 例；其余六 builtin 语料 0 例，
由 pin 程序触发全八，含 sys_write_file/
sys_read_file 多行体）。定刀：argc/argv 静态
两片族（pieces 拼接=原行逐字节，pp 结尾
guard chunk 后 exact_first 式 ws_prefix 0，
否则前置换行归首 chunk）；builtin 走段109
动态收集器泛化（dyn_close 新增 cut/
ws_prefix/unnamed_root/group_braces 参数，
cond 三区调用不变），声明由同一 externs 表
构造（droppable 名与 refs 表按 present
builtin），ws_prefix 1 承 argc 行尾换行，
花括号分组多行体为一 chunk。shadow 双跑
全零差才切默认，带逐条目 exact 守卫回退。
切后 fam_aligned 92238→93036/94606（98.3%），
fam_uncovered 2368→1570，fine_anchored
93042→93840（+798 实测），fine_derived
1564→766，span_covered 92238→93036，
span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 62818e8 | 段109头 |
| checkpoint | fd3c524 | probe 构成/定刀理由/预期 + argc 两片族与 builtin 动态收集，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动；pin 同步随 cut） |
| 切默认 | 1a65316 | 翻 argc_builtin_cut，argc/builtin 条目 verdict/引用/span 读声明，逐条目 exact 守卫回退 |
| pin | b293774 | blocklist110 pin 7 名 + 既有 13 pin 绝对记账同步（先经 suite A4 单独跑核输出） |
| 登记+证据 | 93e50b8 | change_log149、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段109 rest3883 残差集扣
  cond 区 1515（header 363 条在 s=0 不属
  cond 区，扣除后余 2368 与段109定版合），
  按定义名复核两组构成。fam_uncovered 与
  未覆盖 span 仍同一集合（span_covered=
  fam_aligned 且 ws/mismatch/missing/fallback
  全 0）。
- 构成：argc/argv 726 条全 decl droppable、
  363 例全覆盖，refs 皆 [SA_UNUSED; 自名]；
  builtin 72 条全 func droppable，sa_print_bytes
  refs [SA_CX_DATA_MAX; sa_cx_stage; sa_panic;
  自名]、sys_argc [sa_argc_g; sys_argc]。其余
  六 builtin（sys_print/sys_exit/sa_sys_exit/
  sys_argv/sys_write_file/sys_read_file）语料
  0 例，refs 表按发射体逐名 authored，pin
  程序全触发核（多行体分组、判定、refs
  group/closure 全 0）。
- 定刀选择与理由：argc 行拆两 emit 会多一
  换行改字节，故两片 pieces 拼接保字节，
  第二片前导空格即分类器 chunk 边界；builtin
  子集/顺序随 externs 表，静态声明会在无
  触发程序报 declared-missing，故动态声明
  与发射同源（段109形状）。dyn_close 泛化
  四参数皆带默认值，cond 三区行为不变
  （语料 cond 读数与字节全程零差证）。
  花括号分组对 builtin 体精确（体内字符串
  无花括号）；收集器 bracket 内只有 builtin
  发射，嵌套/未开收集器 failwith 响亮报错
  沿段109。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 93036 与 est798 逐条合（named
  +798、族 +435=363+72、declared +798、
  ref_edges_source +1738、ref_edges_text_sa
  +1737）、fam_uncovered 1570、fam 名/判定/
  straddle/declared-missing/overlap 条目/名/
  span 全 0、ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered
  93036、ws_diff/mismatch/missing/fallback
  0、verdict/ref_from_family/fine 记账基线
  值、span_piece_covered 798（shadow
  记账）。无修正轮，未带差切换。十一形
  shadow aligned 七形 +3（argc2+sa_print1）、
  四形 +2（仅 argc），uncovered 对应 -3/-2。

## 实施面

- lib/emit_c.ml：argc_argv_decl 静态声明
  （droppable sa_argc_g/sa_argv_g，refs 表，
  unnamed_root false）；argc 行改
  emit_family_pieces 两片（cut=
  argc_builtin_cut，exact_first=!guard_prev_pp）；
  builtin 发射 bracket dyn_begin/dyn_close
  （name builtin_externs，声明由 externs 表
  构造，ws_prefix 1，unnamed_root false，
  group_braces true）；dyn_close 泛化
  cut/ws_prefix/unnamed_root/group_braces
  可选参数。emit_c 接口与 build-c 接线未动
  （BEAR 试拼期冻结，bin/ 与 lib/compile.ml
  零 diff）。
- shadow 机制沿段88 fs_cut：checkpoint
  argc_builtin_cut=false，对齐/引用组/span
  piece 计数计两族，但 verdict/引用/锚定
  记账/constpool 归属仍分类器语义；切默认
  即翻 cut 标记。pin 合成守卫形证 shadow 与
  切语义。既有 pin 绝对记账在切后 A4 现读
  13 名失败（皆 argc +2 aligned/-2 uncovered
  型，相关 pin 源无 builtin；blocklist85
  partition exact_last 名单加 builtin_externs），
  随 pin 提交同步：98/97/101/105 span 绝对值
  +2，109/108/107 aligned/named/span/fine +2
  uncovered/derived -2 及 109/108 report 字段，
  106/104/103 aligned +2 uncovered -2；
  checkpoint 标 unproven 并披露。
- 切默认：argc/builtin 条目 verdict unit 名/
  判定读声明（段83守卫，错位回退细条目
  判定），引用表读声明（段84逐条目 superset
  守卫，过期表回退并计数，不静默错剪），
  span 计族 span，span_from_family
  92238→93036，span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist110 pin 7 名
  （八 builtin 程序两族 pieces 2/8、
  aligned 208/uncovered 1/named 142/
  unnamed 66、span 208 exact、fine_anchored
  208/derived 1；动态声明全八 droppable/refs
  表与无 builtin 形仅 argc_argv_always
  2 pieces、sys_argc 单例 builtin 1 piece；
  合成 shadow/切语义、判定=文本判定、分账
  恒等、逃生独立、REPORT fam/ref 字段字节
  不变）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  92238→93036/94606（+798，named +798，
  unnamed 不变 34785），fam_uncovered
  2368→1570，fam_verdict_from_family=
  ref_covered=ref_from_family=span_from_family=
  span_covered=93036，fine_anchored
  93042→93840（+798 实测），fine_derived
  1564→766，fam_new_anchored 64977→65775，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source +1738，
  ref_edges_text_sa +1737。
- span 分账：span_covered 92238（97.5%）→
  93036/94606（98.3%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  92238→93036，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，fd3c524）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计两族 93036，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 798），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（62818e8 重建后抓取）：
  十一形四模式与段109 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段109 final 逐份同，dual
  字段全同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认 17616826），
  零差。逃生 SA_EMIT_C_BLOCKLIST=0：十一形
  四模式 md5 亦与基线逐份同。登记前另重建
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

- suite：**分段定版** 2525/0/0，非 full 一次
  定版，如实披露。口径同段109（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+736=2086/0/0（段109 A2079+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist110 7 名全 ok 与 13 既有 pin 同步
  前失败，同步后 A4 736/0/0；日志
  631/631/631/917 行 md5 9d453a81/
  1ffaca1d/234c347d/4b611c93，A1/A3 与
  段109逐字节同、A2 差 core_pty 抖动行
  （段109首跑 FAIL、本段 ok））；B 426/0/0
  （428 行 md5 c6cf2b7d 与段109同）；尾
  13/0/0（15 行 md5 e8e34230 与段109同）。
  TMPDIR 全程落 .tmp/blocklist110/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist110/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段109定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段109定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 148->149（末条 blocklist110-
  argc-argv-builtin-family，101269，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 9aa6603aa36b112024ee3e36a3
  a650cf4f468e0a55c6901755d5e43a4a607ff5。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log149/末条 101269，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist110-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe110
  构成/pin110 读数与 sweep 定版）md5
  794533b20cff8bf828576c169ceae53f。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist110/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（93036）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  1570 条的名/判定/引用、未覆盖 span 1570
  条细条目（extern 块 root 649、header 注释
  363、fs/nh/std helpers 278、thr/fd/sig 156
  + head_core 后 pp/decl 113、other 11，段108
  分类口径）。47 类型差待 BEAR。下一刀建议
  待 muse 裁（不自派）：fs/nh/std 散布小 emit
  整组、thr/fd/sig 小 emit（含 head_core 后
  pp/decl 113，动态收集器可复用）、extern 块
  root 逐程序名动态登记（收集器形状同段109/
  110）、header 注释恒发小段，或刀五障碍清单
  逐项核销。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族登记维护纪律：builtin 新增名/改体须
  同步动态声明 refs 表（新 sa 边引用须入
  声明构造），收集器 bracket 内不得新增非
  builtin 发射，花括号分组要求体内字符串
  无花括号；否则 exact 守卫 fam/ref 计数
  先报（REPORT 字段+pin），条目自动回退
  分类器不静默错剪。argc 行改形须同步两片
  pieces 与声明。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

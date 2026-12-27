# RESULT ruili-c 段114 header 注释族（2026-12-28）

依据 muse relay 101628「段113入账dad52b22。
续段114。」基线
dad52b22969cca630798dd78d59c9ad4e6bee65b
（段113头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
muse 未指定取哪项，本段 probe 两项构成后选一刀：
header 注释（extern 块 root 暂缓，理由下）。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；刀五删文本解析未做（分类器保留作
shadow/回退）；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，本段只做内部族登记（bin/ 与
lib/compile.ml 零 diff，emit_c 对外函数签名
不变，仅新增一个内部 family_decl 声明值）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c。

**结论：header 注释 chunk 登记闭合且切默认，
默认输出与段113逐字节等价，闸过，header 清零，
fine_derived 清零。** probe 复核段113 未覆盖
1012 残差集：extern 块 root 649 + header 注释
363，与段113口径逐条合（不硬凑数）。定刀
header：363 例每例恰 1 chunk、offset 0、五注释
加可选 declared-core 签名注释并入
`#include <stdint.h>` pp 行、classifier refs
全空、unnamed、anchored 全 false，静态单 piece
unnamed root 族即可，span 在既有 emit 后登记，
不移字节不移 seg79 header 块边界，shadow 真
零差。extern 暂缓：649 条/108 例/376 名
（SA_CORE_LINK 581、SA_WEAK 68，anchored 全
true，多行体，582 条 refs 含自名与 link 宏外
sa 名），per-body sa 引用表源侧无著录
（emit_core/weak-stub 体），dyn_close 无
root_names 通道，从发射文本派生 refs 违著录
声明纪律——待收集器能按发射条件声明 root 名
与 refs。切后 fam_aligned 93594→93957/94606
（99.3%），fam_uncovered 1012→649，
fine_anchored 94243→94606（+363 实测），
fine_derived 363→0，span_covered
93594→93957，span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | dad52b2 | 段113头 |
| checkpoint | c4ac17e | probe 两项构成/定刀理由/预期 + header 单 piece 族，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动） |
| 切默认 | 3abf36c | 翻 header_cut，header 条目 verdict/引用/span 读声明，逐条目 exact 守卫回退 |
| pin | 8e2852c | blocklist114 pin 7 名（先经 suite A4 单独跑核输出，旧 pin 绝对记账同步，见下） |
| 登记+证据 | 014982b | change_log153、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段113 rest1022 残差集扣
  other 10（段113），余 1012 与段113 定版合；
  header 几何逐例对新鲜基线语料 escape.c 复核
  （offset 0、chunk 尾 stdint pp 行、次行
  stddef、refs 空、unnamed、anchored false，
  全 363 例合）。基线现读复核：十一形默认
  427630、语料 fam_aligned 93594/uncovered
  1012，与段113 final 合。
- header 构成：1613 字节 262 例（无 declared
  core），declared-core 签名注释变体 101 例，
  distinct sizes 80，合计 637574 字节。
  declared-core 行在注释内，故声明静态、
  unnamed_refs 空、无 droppable 名、declared
  计数不变。
- extern 构成：649 条/108 例/376 名，root
  SA_CORE_LINK 581/SA_WEAK 68，anchored 全
  true，体全多行（≥3 换行），sa/SA refs 每条
  2–18 个 distinct，582 条含自名、link 宏、
  sa_p* 外的 sa 名（helper 引用）。这些引用
  只存在于 emit_core/weak-stub 发射体文本，
  源侧无著录表；dyn_close 声明形状只有
  droppable/refs/unnamed_refs，无 root_names，
  硬登记只能把 root 名塞 droppable（verdict
  必错位回退）或从文本派生 refs（违段83/84
  著录纪律）。故本段不取。
- 定刀形状：header 单 piece unnamed root 族
  （ws_prefix 0，span [header_start, stdint 行
  尾)），登记点在既有 header emit 与
  close_seg79 之后、head_inc 之前，发射字节与
  seg79 块边界（stdint 行前）原样，shadow 为
  真零差、切默认只翻 header_cut。无条件声明
  （每程序恰一），不会 declared-missing。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 93957 与 est363 逐条合（unnamed
  +363、族 +363、declared/ref_edges 不变）、
  fam_uncovered 649、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 93957、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 363（shadow 记账）。无
  修正轮，未带差切换。十一形每形 aligned +1、
  uncovered -1。

## 实施面

- lib/emit_c.ml：header_decl 静态声明；
  header 发射点后登记单 piece family_span
  （cut=header_cut，发射原文不变）。emit_c
  接口与 build-c 接线未动（BEAR 试拼期冻结，
  bin/ 与 lib/compile.ml 零 diff，git diff
  基线..HEAD 核 0 行）。
- shadow 机制沿段113：checkpoint
  header_cut=false，对齐/引用组/span piece
  计数计 header 族，但 verdict/引用/锚定
  记账/constpool 归属仍分类器语义；切默认
  即翻 cut 标记。pin 合成守卫形证 shadow 与
  切语义。
- 切默认：header 条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），
  引用表读声明（段84逐条目 superset 守卫，
  过期表回退并计数，不静默错剪），span 计
  族 span，span_from_family 93594→93957，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist114 pin 7 名
  （sa_thr_tls_get 程序 header piece 1、
  ws_prefix 0、start 0、span 首尾字节核、
  aligned 282/uncovered 1/named 177/unnamed
  105、span 282 exact、fine_anchored 283/
  derived 0、closure_extra 0；无条件声明三形：
  空程序 plain、thr 与 fs 程序 declared-core
  变体，声明逐字核；合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。header 在
  每程序，旧 pin 绝对记账同步 +1 aligned/
  unnamed/span/fine_anchored、-1 uncovered/
  derived：pin113/112 与 blocklist83（hello
  uncovered >0 改 =0）、85（header 入
  exact_last piece 划分名单）、97/98/101/103/
  104/105/106/107/108/109/110/111 covers 与
  report 检查。A4 首跑 745/19 暴露这批旧绝对
  读数（含 pin114 自身注释长 44/45 笔误一处），
  同步后 A4 复跑 764/0/0 定版，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  93594→93957/94606（+363，unnamed +363 至
  35338，named 58619 不变），fam_uncovered
  1012→649，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=93957，
  fine_anchored 94243→94606（+363 实测，
  fine_entries 全锚定），fine_derived 363→0，
  fam_new_anchored 66178→66541，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source 453340/
  text_sa 277284 不变。
- span 分账：span_covered 93594（98.9%）→
  93957/94606（99.3%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  93594→93957，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，c4ac17e）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 header 族 93957，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 363），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（dad52b2 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 1012，与段113 final 合。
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

- suite：**分段定版** 2553/0/0，非 full 一次
  定版，如实披露。口径同段113（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  8f7b62f9）：A 450+450+450+764=2114/0/0
  （段113 A2107+pin 净增 7，A4 先行单独跑核
  pin 输出、含 blocklist114 7 名与同步后旧
  pin 全 ok，首跑 745/19 与同步过程见上；
  日志 631/631/631/945 行 md5
  9d453a81/1ffaca1d/234c347d/1592f85c，
  A1/A2/A3 与段113逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段113同）；尾
  13/0/0（15 行 md5 e8e34230 与段113同）。
  TMPDIR 全程落 .tmp/blocklist114/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist114/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11。
  timeout 较段113 定版多 1 例 29755ec96b
  （interp 计时抖动 timeout，c_rc 0），单例
  复跑 3/3 match；段113 的 clock_gettime_src
  抖动例本轮 match。生成 C 与基线逐字节同，
  非本段回归，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 152->153（末条 blocklist114-
  header-family，101628，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 5ded12ae9a24d329c933213cd26
  da3e7591b2f94da3126d9179ab1afd060ce92。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log153/末条 101628，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist114-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe114
  构成/pin114 读数与 sweep 定版）md5
  32fa0424fec555d13cce19d60a97c0ed。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist114/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（93957）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 649 条的名/判定/引用、未覆盖
  span 649 条细条目（extern 块 root 649 唯一
  残差，header 与 other 清零）。47 类型差待
  BEAR。下一刀建议待 muse 裁（不自派）：
  extern 块 root 逐程序名动态登记——收集器须
  先扩 root_names 通道，且 refs 按发射条件
  著录（emit_core/weak-stub 每名引用表，或
  发射点逐名声明），不可文本派生；或刀五
  障碍清单逐项核销。字面量词法扫描刀五后仍
  保留，那是词法不是块边界猜测。
- 族登记维护纪律：header 注释或 stdint 行
  改体须同步 header 族 span 几何（declared-
  core 行在注释内不影响声明）；漂移时
  declared-missing/overlap 与 span 计数先报
  （REPORT 字段+pin），条目自动回退分类器
  不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

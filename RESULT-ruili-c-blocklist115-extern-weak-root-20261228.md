# RESULT ruili-c 段115 extern weak root 动态登记（2026-12-28）

依据 muse relay 101699「段114入账1d91843a。
续段115。」基线
1d91843ae0ef43a559e2d112a81328eb24c5dcef
（段114头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；刀五删文本解析未做（分类器保留作
shadow/回退）；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，本段只做内部族登记（bin/ 与
lib/compile.ml 零 diff，git diff 基线..HEAD
核 0 行；dyn_close/emit_weak_stub 均为
emit_c.ml 内部函数，无 .mli 接口面）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c。

**结论：extern weak root 68 登记闭合且切默认，
收集器 root_names 通道打通，默认输出与段114
逐字节等价，闸过，weak 清零。** probe 复核
段114 未覆盖 649 残差集：SA_CORE_LINK 581
（101 例/309 名）+ SA_WEAK 68（8 例/67 名），
anchored 全 true，与段114口径逐条合（不硬
凑数）。定刀 weak 先行：refs 公式（SA_WEAK
+ 自名 + 每参 sa_p<i> + fallible 时
sa_fallible，c_type 无 sa 名）68/68 exact，
逐体 extern_weak 动态族、root 名与 refs 按
sig 发射条件著录、不扫发射文本，shadow 真
零差。core 581 暂缓：emit_core 约 1172 臂
（1123  arity 守卫），per-arm refs 著录为
同 root_names 通道的多批刀，一刀过大；
通道本段已通，后续分批不再有收集器障碍。
切后 fam_aligned 93957→94025/94606
（99.4%），fam_uncovered 649→581，
named 58619→58687，declared/families/entries
各 +68，ref_edges_source/text_sa 各 +348，
fine_anchored 94606/fine_derived 0 不变
（extern 条目 anchored82 本真）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1d91843 | 段114头 |
| checkpoint | 120c5f7 | probe 649 构成/定刀理由/预期 + dyn_close root_names 通道 + extern_weak 逐体族，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动） |
| 切默认 | a9a9fc4 | 翻 extern_weak_cut，weak 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | b9f2b47 | blocklist115 pin 7 名（先经 suite A4 单独跑核输出，旧 pin 绝对记账同步，见下） |
| 登记+证据 | 8c6f0aa | change_log154、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：段114 rest1012 残差集扣 header
  363，余 649 与段114 定版合；weak 几何逐例
  对新鲜基线语料 escape.c 复核（chunk 换行+
  SA_WEAK 起、} 止、次字节换行，68/68 合）。
  基线现读复核：十一形默认 427630、语料
  fam_aligned 93957/uncovered 649，与段114
  final 合。
- weak 构成：68 条/8 例/67 名（sa_ts_* 33、
  quic/http3/dtls/http2/keyring 等 ruled 前缀
  与 sa_std_missing_*），refs 每条 2–13 个、
  合计 348，字节合计 19039，fallible 1 例
  （sa_std_missing_fallible），参数 0–11 个。
  refs 公式由 sig 条件完全决定：header 的
  SA_WEAK/自名/sa_p<i>/sa_fallible(fallible
  时)，体 (void)sa_p<i> 行，fprintf/exit/
  sentinel 行字符串外无 sa_*/SA_* 名，
  c_type/extern_ret_type 除 sa_fallible 外
  无 sa 名——著录在发射点按条件声明，
  与段109/110 动态族同纪律，非文本派生。
- core 构成：581 条/101 例/309 名，refs 每条
  3–18 个，字节 115811，fallible 6 例。
  emit_core 为约 1172 臂 match（prelude+value
  字符串、arity 守卫、fmt_text/proc_arm 等
  动态拼装），per-arm refs 须逐臂著录并按
  arity/fallible/return_ty 条件组装，量级
  为多批刀；本段只通通道 + weak 子集，
  core 留下一刀分批（建议按族批：每批
  emit_core 臂 refs 著录 + extern_core 逐体
  root 登记，shadow 零差再切）。
- 定刀形状：dyn_close 新增可选 root_names
  参数（默认 []，既有调用不变），分析层
  本已支持 root 名（判定 root、refs 按名
  查表、declared-missing/overlap 计 root 名），
  本段为首个 root_names 用户。每 weak stub
  一个 extern_weak 动态族（同名多族，
  fam_name 相同不计 overlap），droppable []、
  root_names [sanitize 名]、refs 单行、
  unnamed_root false、group_braces 单 piece。
  ws_prefix 发射点实测前置空白 run（语料
  全 1；空白行族尾后为 2，pp 前置扣除其
  换行——段107 exact_first 形），A4 首跑
  暴露固定 1 在 blocklist92 程序（arity
  fallback 弱桩、空白行后）ws-diff 1，
  改实测后 span exact 全合，修正归
  checkpoint 提交、shadow/cut 双跑复核。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94025 与 est68 逐条合（named
  +68、declared/families/entries +68、
  ref_edges 双侧 +348、字节 +19039）、
  fam_uncovered 581、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94025、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 68（shadow 记账）。无
  修正轮，未带差切换。十一形无 weak stub，
  读数不变（std/th1/ta1/detach uncovered
  为 core 名）。

## 实施面

- lib/emit_c.ml：dyn_close root_names 通道；
  weak_stub_refs 公式声明（emit_weak_stub
  旁）；extern 循环 weak 分支 dyn_begin/
  dyn_close 包裹（发射字节与 seg79 per-extern
  块边界原样）。emit_c 接口与 build-c 接线
  未动（BEAR 试拼期冻结，bin/ 与
  lib/compile.ml 零 diff）。
- shadow 机制沿段114：checkpoint
  extern_weak_cut=false，对齐/引用组/span
  piece 计数计 extern_weak 族，但 verdict/
  引用/锚定记账/constpool 归属仍分类器
  语义；切默认即翻 cut 标记。pin 合成
  守卫形证 shadow 与切语义（anchored82
  本真，shadow fine_anchored 亦 1）。
- 切默认：weak 条目 verdict unit 名/判定
  读声明（root，段83守卫，错位回退细条目
  判定），引用表读声明（段84逐条目
  superset 守卫，过期表回退并计数，不静默
  错剪），span 计族 span，span_from_family
  93957→94025，span_piece_covered 0。
  逃生 SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist115 pin 7 名
  （thr core + ruled sentinel + ruled
  fallible + unknown 非 sa 名程序，
  extern_weak 声明逐字核 root_names/refs/
  piece 1/ws 1、aligned 285/uncovered 1
  （core 残差）/named 180/unnamed 105/
  families 17/declared 162、span 285 exact、
  fine_anchored 286/derived 0、
  closure_extra 0；条件声明：空/core-only/
  builtin 程序不登记；合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。旧 pin
  程序含 weak stub（arity fallback/未镜像
  名），绝对记账按程序 weak 数实测同步：
  blocklist98 span +4、97 +1、101 +3、
  106 aligned +3/uncovered 3→0、105 span +3、
  104 aligned +2/uncovered 2→0、103 aligned
  +7/uncovered 7→0。A4 首跑 748/23 暴露
  ws_prefix 固定 1 与这批旧绝对读数（含
  pin115 自身末字节断言一处），ws 改实测
  + 同步后 A4 复跑 771/0/0 定版，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  93957→94025/94606（+68，named +68 至
  58687，unnamed 35338 不变），fam_uncovered
  649→581，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94025，
  fam_declared_names 54450→54518，
  fam_families 5273→5341，fine_anchored
  94606 不变，fine_derived 0，
  fam_new_anchored 66541 不变，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  453340→453688、text_sa 277284→277632
  （双侧 +348，公式 exact 的直接读数）。
- span 分账：span_covered 93957（99.3%）→
  94025/94606（99.4%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  93957→94025，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，120c5f7）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_weak 族 94025，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 68），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（1d91843 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 649，与段114 final 合。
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

- suite：**分段定版** 2559/1/0，非 full 一次
  定版，如实披露。口径同段114（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  aa784f8a）：A 450+449/1+450+771=2120/1/0
  （段114 A2114+pin 净增 7-1 fail；A4 先行
  单独跑核 pin 输出、含 blocklist115 7 名与
  同步后旧 pin 全 ok，首跑 748/23 与同步
  过程见上；日志 631/632/631/952 行 md5
  9d453a81/c927b9bb/234c347d/506289db，
  A1/A3 与段114逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段114同）；尾
  13/0/0（15 行 md5 e8e34230 与段114同）。
  唯一 fail emit_c core_http_client
  （code=1 out=[err]）：单例 range533 复跑
  同 fail，基线 1d91843 emit_c 单例复跑
  亦同 fail——既有/环境问题，非本段回归，
  如实记录不掩盖。TMPDIR 全程落
  .tmp/blocklist115/tmpdir。注：A 段整跑
  一次被外层 timeout 540 截断（a3 中途，
  test_sci.ml 变体残留），已还原 pin 版
  md5 aa784f8a 后分段重跑定版，截断轮
  读数不计。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist115/tmpdir）：首扫
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10。
  timeout 较段114 定版少 1 例 29755ec96b
  （段114 计时抖动例本轮 match），其余
  10 例同。生成 C 与基线逐字节同，
  非本段回归，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 153->154（末条 blocklist115-
  extern-weak-root-family，101699，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 fcc41c293c1f3484995785cd
  f41f5e5090a36d5de9baf2cacbbf5de52a382e35。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log154/末条 101699，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist115-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe115
  构成/pin115 读数与 sweep 定版）md5
  b2d3404258b469379d55c02f1517696b。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist115/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94025）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 581 条的名/判定/引用、未覆盖
  span 581 条细条目（extern core-link root
  581 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一刀建议待 muse 裁
  （不自派）：core-link 分批登记——通道已通，
  每批 emit_core 一族臂 refs 逐臂著录
  （prelude/value 标识符 + sa_p<i>/sa_fallible/
  sa_fr 按 arity/fallible 条件）+ extern_core
  逐体 root 登记，shadow 零差再切；或刀五
  障碍清单逐项核销。字面量词法扫描刀五后仍
  保留，那是词法不是块边界猜测。
- 族登记维护纪律：weak stub 发射形改体
  （header/参数/哨兵行）须同步 weak_stub_refs
  公式；漂移时 group/closure/span 计数先报
  （REPORT 字段+pin），条目自动回退分类器
  不静默错剪。ws_prefix 实测依赖前置空白
  run 与 pp 扣除规则，前置 chunk 形新增
  （如注释 chunk 紧邻 stub）时 span 计数
  先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

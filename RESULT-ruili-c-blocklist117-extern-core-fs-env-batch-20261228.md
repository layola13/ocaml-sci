# RESULT ruili-c 段117 extern core-link root 分批登记第二批（2026-12-28）

依据 muse relay 101888「段116入账249926bb。
续段117。」基线
249926bb8a5102233eb229a8389363eaecb6e077
（段116头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169、ococ hello 等）、SAB、
47 类型差（待 BEAR）一律未碰；刀五删文本
解析未做（分类器保留作 shadow/回退）；BEAR
试拼期冻结 emit_c 接口与 build-c 接线，本段
只做内部登记（bin/ 与 lib/compile.ml 零 diff，
git diff 基线..HEAD 核 0 行；core_batch_refs
扩表与 extern_core_fs_env_cut 均为 emit_c.ml
内部，无 .mli 接口面）；不推送、不发 relay、
不改水位/memory（完工后 watch 核推回读汇报
muse）；不合并 ruili-c。

**结论：extern core-link 第二批 sa_fs+sa_env
61 登记闭合且切默认，默认输出与段116逐字节
等价，闸过。** probe 复核段116 残差 497：
core-link 497 条/87 例/303 名，refs 2884，
字节 94601，fallible/sa_fr 6 例，anchored 全
true，与段116口径逐条合（不硬凑数）。定批
段116建议的 sa_fs+sa_env 合批：sa_env 23 臂
全组 + sa_fs metadata-status 4 / metadata-
field 37 / metadata_free / read_buffer 3 /
path_op 12 / two_path 4 = 84 名（fs file/
read/write/dir/watch 余 42 名留后批，sa_std
别名不入），语料 61 条/13 例/33 名，refs
公式（SA_CORE_LINK + 自名 + helper(s) +
每参 sa_p<i> + sa_fallible iff fallible-or-
status + sa_fr iff status）61/61 exact，逐体
extern_core 动态族、root 名与 refs 按臂
发射条件著录、不扫发射文本，shadow 真零差。
切后 fam_aligned 94109→94170/94606
（99.5%），fam_uncovered 497→436，named
58771→58832，declared/families/entries
各 +61，ref_edges_source/text_sa 各 +278，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 249926b | 段116头 |
| checkpoint | e459028 | probe 497 构成/定批理由/预期 + core_batch_refs 逐臂扩表（84 名）+ 独立 cut 标记 extern_core_fs_env_cut，shadow only（标 unproven 先落盘，global 批 shadow 期保持 cut，未切默认判定/引用/锚定记账不动） |
| 切默认 | 0b71d73 | 翻 extern_core_fs_env_cut，fs/env 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | 7448d28 | blocklist117 pin 7 名 + 旧 pin blocklist97 绝对读数同步 1 处（先经 suite A4 单独跑核输出，见下） |
| 登记+证据 | 7f92f6f | change_log156、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 84 得 497，
  与段116 定版合；批几何逐例对基线语料
  escape.c 复核（chunk 换行+SA_CORE_LINK 起、
  } 止、次字节换行，61/61 合；首例前空白行
  ws run 2 共 10 条、其余 1 共 51 条）。基线
  现读复核：十一形默认 427630、语料
  fam_aligned 94109/uncovered 497，与段116
  final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_http 91/15/85、sa_fs 34/9/16、
  sa_net 28/2/28、sa_env 27/4/17、sa_thr
  18/4/6、sa_fmt 9/3/8、sa_rsa 8/5/6、
  sa_modstate 8/2/4 等 25 组（depth2）；
  depth3 sa_std_ssh 140/16/26、sa_std_tls
  50/3/42、sa_http_client 46/10/40、
  sa_http_server 36/5/36、sa_fs_metadata
  26/6/10。refs 形状：SA_CORE_LINK + 自名 +
  sa_p<i>（header 全部声明参）+ fallible 时
  sa_fallible/sa_fr（status 名单 18 名，本批
  fs 四名）+ prelude/value 标识符；extra refs
  （上述外）每条 1 个 492 条、2–4 个 5 条
  （fmt 预备 sa_tmp/sa_tl 等），即绝大多数臂
  为单 helper value 形，分批以同形状臂组
  推进、逐臂著录 helper 与条件项。
- 定批理由：段116建议 sa_fs 34+sa_env 27
  合批，probe 显示形状合：env 23 臂连排
  单 helper 无 prelude；fs 语料 16 名落在
  metadata-status/field/free、read_buffer、
  path_op、two_path 六个同形状臂组，按臂组
  整组登记 61 名（非只登记语料名，pin 以
  84 名全量合成程序核 refs exact），fs 余
  file/read/write/dir/watch 42 名（零 helper
  flush/watch 形、read status 三名等）留后批
  切分。refs 公式由臂条件完全决定：header
  的 SA_CORE_LINK/自名/sa_p<i>（全部声明参，
  臂读前 guard 个）/sa_fallible（fallible 时
  header+return；status 四名 prelude 恒声明
  struct sa_fallible sa_fr，故 sa_fallible+
  sa_fr 与 fallible 无关恒入），value/prelude
  helper（read_buffer_len/free 双 helper
  sa_cx_fs_i63+sa_fmt_len/free），slot_type 与
  return cast 无 sa_*/SA_* 名——著录在发射点
  按条件声明，与段109/110/115/116 动态族
  同纪律，非文本派生。arity 守卫逐臂镜像
  emit_core（env 0–4、fs 1–4，逐名核臂面
  guard/helper），守卫下 core_batch_refs=None
  走 weak stub 登记（段115形）。
- 定批形状：每 fs/env 体一个 extern_core
  动态族（同名多族，fam_name 相同不计
  overlap），droppable []、root_names
  [sanitize 名]、refs 单行、unnamed_root
  false、group_braces 单 piece；ws_prefix
  发射点实测前置空白 run（preceding_ws_prefix
  共用，段116形）。cut 标记独立
  extern_core_fs_env_cut（core_batch_refs 回
  refs+批 cut 标记），shadow 期 global 批
  保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94170 与 est61 逐条合（named
  +61、declared/families/entries +61、
  ref_edges 双侧 +278、字节 +9482）、
  fam_uncovered 436、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94170、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 61（shadow 记账）。无
  修正轮，未带差切换。十一形无 fs/env，
  读数不变（std/th1/ta1/detach uncovered
  为其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_fs_env_cut 标记；
  core_batch_refs 逐臂著录表扩 84 名并回
  (refs, cut)（后批逐臂扩此表）；extern 循环
  core 分支按批 cut 标记 dyn_close（发射字节
  与 seg79 块边界原样，守卫下/非 batch 名
  原路径）。emit_c 接口与 build-c 接线未动
  （BEAR 试拼期冻结，bin/ 与 lib/compile.ml
  零 diff）。
- shadow 机制沿段115/116：checkpoint
  extern_core_fs_env_cut=false，对齐/引用组/
  span piece 计数计 extern_core 族，但
  verdict/引用/锚定记账/constpool 归属仍
  分类器语义；切默认即翻 cut 标记。pin 合成
  守卫形（metadata status 形）证 shadow 与
  切语义。
- 切默认：fs/env 条目 verdict unit 名/判定
  读声明（root，段83守卫，错位回退细条目
  判定），引用表读声明（段84逐条目
  superset 守卫，过期表回退并计数，不静默
  错剪），span 计族 span，span_from_family
  94109→94170，span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist117 pin 7 名
  （env home/get + fs metadata fallible/
  metadata_json 非 fallible status/
  read_buffer_len 双 helper/symlink 程序，
  extern_core 声明逐字核 root_names/refs/
  piece 1/ws 2,1,1,1,1,1、aligned 898/
  uncovered 1（thr core 残差）/named 526/
  unnamed 372/families 26/declared 505、
  span 898 exact、fine_anchored 899/derived 0、
  closure_extra 3；arity-fallback env_set_var
  登记 weak 非 core；条件声明：空/thr-only/
  arity-fallback 程序不登记 extern_core，且
  84 名全量合成程序（guard 参、metadata
  fallible）roots=84 名、aligned 975/
  uncovered 1/families 103/declared 582、
  ref 组 missing/extra 0——非语料名 refs
  亦 exact；合成 shadow/切语义、判定=文本
  判定、分账恒等、逃生独立、REPORT fam/ref
  字段字节不变）。旧 pin 绝对记账同步 1 处：
  A4 首跑 784/1 唯一 fail 为 blocklist97
  span_covered 408（sa_env_argc 入族应 409，
  REPORT 现读核），同步后 A4 复跑 785/0/0
  定版，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94109→94170/94606（+61，named +61 至
  58832，unnamed 35338 不变），fam_uncovered
  497→436，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94170，
  fam_declared_names 54602→54663，
  fam_families 5425→5486，fine_anchored
  94606 不变，fine_derived 0，
  fam_new_anchored 66541 不变，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  454262→454540、text_sa 278206→278484
  （双侧 +278，公式 exact 的直接读数）。
- span 分账：span_covered 94109（99.5%）→
  94170/94606（99.5%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94109→94170，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，e459028）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94170，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 61），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（249926b 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 497，与段116 final 合。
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

- suite：**分段定版** 2574/0/0，非 full 一次
  定版，如实披露。口径同段116（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  38696050）：A 450+450+450+785=2135/0/0
  （段116 A2128 + pin 净增 7；A4 先行单独跑
  核 pin 输出、含 blocklist117 7 名全 ok，
  首跑 784/1 与 pin97 同步过程见上；日志
  631/631/631/966 行 md5 9d453a81/1ffaca1d/
  234c347d/79b5c455，A1/A2/A3 与段116逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段116同）；尾 13/0/0（15 行 md5 e8e34230
  与段116同）。TMPDIR 全程落
  .tmp/blocklist117/tmpdir。注：A 段整跑
  一次被外层 timeout 560 截断（a3 中途、
  test_sci.ml 变体残留），已按 genpin+pin97
  同步重建 pin 版 md5 38696050 后分段重跑
  a3/a4 定版，截断轮读数不计。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist117/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11，
  timeout 11 例与段116首扫逐例同。timeout
  较定版多 1 例 29755ec96b（interp 计时抖动，
  c_rc 0），单例复跑 3/3 match（interp/c
  rc0 输出逐字节同）定版 match345/timeout10，
  其余 10 例同。生成 C 与基线逐字节同，
  非本段回归，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 155->156（末条 blocklist117-
  extern-core-fs-env-batch，101888，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 0eb79e6596d20d8ecabc4e777
  f96f57974f9be7cc746037169ddc5118c26c86a。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log156/末条 101888，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist117-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe117
  构成/pin117 读数与 sweep 定版）md5
  2e6ae817b425b8f7b30bb7351818e5da。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist117/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94170）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 436 条的名/判定/引用、未覆盖
  span 436 条细条目（extern core-link root
  436 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如
  sa_http_client 46、sa_net 28+sa_thr 18、
  fs 余 42 名 file/read/write/dir/watch；
  含 fallible/status 名单臂时 refs 加 sa_fr
  条件、含 prelude 臂时著录 sa_tmp/sa_tl 等
  局部名、零 helper 臂 flush/watch 只著录
  header/参/fallible），每批 shadow 零差再切；
  或刀五障碍清单逐项核销。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：env/fs 臂 value/helper/
  arity 守卫/status 名单改体须同步
  core_batch_refs；漂移时 group/closure/span
  计数先报（REPORT 字段+pin），条目自动回退
  分类器不静默错剪。ws_prefix 实测依赖前置
  空白 run 与 pp 扣除规则，前置 chunk 形新增
  （如注释 chunk 紧邻 core 体）时 span 计数
  先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

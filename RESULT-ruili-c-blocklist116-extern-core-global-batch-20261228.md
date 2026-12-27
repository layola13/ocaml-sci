# RESULT ruili-c 段116 extern core-link root 分批登记首批（2026-12-28）

依据 muse relay 101786「段115入账4da463be。
续段116。」基线
4da463bef6ca2aa26db0e1e148f6462b54dc60a2
（段115头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169 等）、SAB、47 类型差（待 BEAR）
一律未碰；刀五删文本解析未做（分类器保留作
shadow/回退）；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，本段只做内部登记（bin/ 与
lib/compile.ml 零 diff，git diff 基线..HEAD
核 0 行；core_batch_refs/preceding_ws_prefix
均为 emit_c.ml 内部函数，无 .mli 接口面）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c。

**结论：extern core-link 首批 sa_global 84
登记闭合且切默认，默认输出与段115逐字节
等价，闸过。** probe 复核段115 残差 581：
core-link 581 条/101 例/309 名，refs 3458，
字节 115811，fallible 6 例，anchored 全
true，与段115口径逐条合（不硬凑数）。定批
sa_global 族：6 条连排 emit_core 臂（单
helper value、无 prelude），84 条 = 6 名 ×
14 例，refs 公式（SA_CORE_LINK + 自名 +
每参 sa_p<i> + 唯一 helper + fallible 时
sa_fallible，无 sa_fr）84/84 exact，逐体
extern_core 动态族、root 名与 refs 按臂
发射条件著录、不扫发射文本，shadow 真零差。
切后 fam_aligned 94025→94109/94606
（99.5%），fam_uncovered 581→497，named
58687→58771，declared/families/entries
各 +84，ref_edges_source/text_sa 各 +574，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 4da463b | 段115头 |
| checkpoint | bb814a0 | probe 581 构成/定批理由/预期 + core_batch_refs 逐臂著录 + extern_core 逐体族 + preceding_ws_prefix 与 weak 共用，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动） |
| 切默认 | 1670856 | 翻 extern_core_cut，global 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | e294b8d | blocklist116 pin 7 名（先经 suite A4 单独跑核输出，旧 pin 无绝对记账同步，见下） |
| 登记+证据 | a543212 | change_log155、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581，与段115 定版合；global
  几何逐例对基线语料 escape.c 复核（chunk
  换行+SA_CORE_LINK 起、} 止、次字节换行，
  84/84 合；首例前空白行 ws run 2，其余 1，
  共 14/70）。基线现读复核：十一形默认
  427630、语料 fam_aligned 94025/uncovered
  581，与段115 final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_http 91/15/85、sa_global
  84/14/6、sa_fs 34/9/16、sa_net 28/2/28、
  sa_env 27/4/17、sa_thr 18/4/6、sa_fmt
  9/3/8、sa_rsa 8/5/6、sa_modstate 8/2/4
  等 26 组（depth2）。refs 形状：SA_CORE_LINK
  + 自名 + sa_p<i>（header 全部声明参）+
  fallible 时 sa_fallible/sa_fr（status 名单
  18 名）+ prelude/value 标识符；extra refs
  （上述外）每条 1 个 576 条、2–4 个 5 条
  （fmt 预备 sa_tmp/sa_tl 等），即绝大多数臂
  为单 helper value 形，分批以同形状臂组
  推进、逐臂著录 helper 与条件项。
- 定批理由：sa_global 仅 6 臂连排、单
  helper、无 prelude、语料 fallible 0，84 条
  量级参照段115 的 68 上下（条数高因 14 例
  重复同 6 名，臂面最小）；sa_std_ssh 140 条
  /26 名、sa_std_tls 50 条/42 名臂面大，
  留后批。refs 公式由臂条件完全决定：
  header 的 SA_CORE_LINK/自名/sa_p<i>（全部
  声明参，臂读前 guard 个）/sa_fallible
  （fallible 时，header+return；global 名
  不在 sa_fr status 名单故无 sa_fr），value
  唯一 helper，slot_type 与 return cast 无
  sa_*/SA_* 名——著录在发射点按条件声明，
  与段109/110/115 动态族同纪律，非文本派生。
  arity 守卫镜像臂（u64_add/set_once/
  bytes_set ≥4、u64_set/get ≥3、bytes_get
  ≥5），守卫下 core_batch_refs=None 走 weak
  stub 登记（段115形）。
- 定批形状：每 global 体一个 extern_core
  动态族（同名多族，fam_name 相同不计
  overlap），droppable []、root_names
  [sanitize 名]、refs 单行、unnamed_root
  false、group_braces 单 piece；ws_prefix
  发射点实测前置空白 run（与 weak 共用新
  抽 preceding_ws_prefix，pp 前置扣除其
  换行——段107 exact_first 形，weak 行为
  不变由 shadow 双跑复核）。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94109 与 est84 逐条合（named
  +84、declared/families/entries +84、
  ref_edges 双侧 +574、字节 +21210）、
  fam_uncovered 497、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94109、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 84（shadow 记账）。无
  修正轮，未带差切换。十一形无 global，
  读数不变（std/th1/ta1/detach uncovered
  为其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_cut 标记；
  core_batch_refs 逐臂著录表（emit_weak_stub
  旁，后批逐臂扩此表）；preceding_ws_prefix
  抽共用（weak 内联改调用）；extern 循环
  core 分支 batch 名 dyn_begin/dyn_close
  包裹 emit_core（发射字节与 seg79 块边界
  原样，守卫下/非 batch 名原路径）。emit_c
  接口与 build-c 接线未动（BEAR 试拼期
  冻结，bin/ 与 lib/compile.ml 零 diff）。
- shadow 机制沿段115：checkpoint
  extern_core_cut=false，对齐/引用组/span
  piece 计数计 extern_core 族，但 verdict/
  引用/锚定记账/constpool 归属仍分类器
  语义；切默认即翻 cut 标记。pin 合成
  守卫形证 shadow 与切语义（anchored82
  本真，shadow fine_anchored 亦 1）。
- 切默认：global 条目 verdict unit 名/判定
  读声明（root，段83守卫，错位回退细条目
  判定），引用表读声明（段84逐条目
  superset 守卫，过期表回退并计数，不静默
  错剪），span 计族 span，span_from_family
  94025→94109，span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist116 pin 7 名
  （global u64_get/bytes_get + fallible
  u64_set 程序，extern_core 声明逐字核
  root_names/refs/piece 1/ws 2,1,1、
  aligned 402/uncovered 1（thr core 残差）/
  named 286/unnamed 116/families 23/
  declared 268、span 402 exact、
  fine_anchored 403/derived 0、
  closure_extra 0；arity-fallback u64_add
  登记 weak 非 core；条件声明：空/thr-only/
  arity-fallback 程序不登记 extern_core；
  合成 shadow/切语义、判定=文本判定、分账
  恒等、逃生独立、REPORT fam/ref 字段字节
  不变）。旧 pin 绝对记账无同步：A4 首跑
  777/1 唯一 fail 为 pin116 自身末字节断言
  （fs_stop-1 为换行，改 fs_stop-2 两字节
  "}\n" 形同段115），修正后 A4 复跑
  778/0/0 定版，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94025→94109/94606（+84，named +84 至
  58771，unnamed 35338 不变），fam_uncovered
  581→497，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94109，
  fam_declared_names 54518→54602，
  fam_families 5341→5425，fine_anchored
  94606 不变，fine_derived 0，
  fam_new_anchored 66541 不变，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  453688→454262、text_sa 277632→278206
  （双侧 +574，公式 exact 的直接读数）。
- span 分账：span_covered 94025（99.4%）→
  94109/94606（99.5%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94025→94109，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，bb814a0）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94109，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 84），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（4da463b 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 581，与段115 final 合。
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

- suite：**分段定版** 2567/0/0，非 full 一次
  定版，如实披露。口径同段115（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  8b3c6fb2）：A 450+450+450+778=2128/0/0
  （段115 A2120/1 + pin 净增 7 + 唯一 fail
  本轮通过 1；A4 先行单独跑核 pin 输出、
  含 blocklist116 7 名全 ok，首跑 777/1 与
  修正过程见上；日志 631/631/631/959 行 md5
  9d453a81/1ffaca1d/234c347d/5691eb12，
  A1/A3 与段115逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段115同）；尾
  13/0/0（15 行 md5 e8e34230 与段115同）。
  段115 唯一 fail emit_c core_http_client
  （code=1 out=[err]）本轮 A2 段内通过、
  无 fail——既有/环境抖动，非本段回归，
  如实记录不掩盖。TMPDIR 全程落
  .tmp/blocklist116/tmpdir。注：A 段整跑
  一次被外层 timeout 560 截断（a3 中途）、
  一次运行重启中断 a4（test_sci.ml 变体
  残留），均已还原 pin 版 md5 8b3c6fb2 后
  分段重跑定版，截断轮读数不计。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist116/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11。
  timeout 较段115 定版多 1 例 29755ec96b
  （interp 计时抖动，c_rc 0），单例复跑
  3/3 match 定版 match345/timeout10，其余
  10 例同。生成 C 与基线逐字节同，
  非本段回归，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 154->155（末条 blocklist116-
  extern-core-global-batch，101786，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 cfe6c8866cdc149b80129f37791
  c9dda9bcde6bfee682e3cf494d562c65ae615。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log155/末条 101786，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist116-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe116
  构成/pin116 读数与 sweep 定版）md5
  ade6a8b7a7fd2693db40984dd2205665。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist116/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94109）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 497 条的名/判定/引用、未覆盖
  span 497 条细条目（extern core-link root
  497 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如 sa_fs
  34+sa_env 27 合批、sa_http_client 46、
  sa_net 28+sa_thr 18；含 fallible/status
  名单臂时 refs 加 sa_fr 条件、含 prelude
  臂时著录 sa_tmp/sa_tl 等局部名），每批
  shadow 零差再切；或刀五障碍清单逐项核销。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 族登记维护纪律：global 臂 value/helper/
  arity 守卫改体须同步 core_batch_refs；
  漂移时 group/closure/span 计数先报
  （REPORT 字段+pin），条目自动回退分类器
  不静默错剪。ws_prefix 实测依赖前置空白
  run 与 pp 扣除规则，前置 chunk 形新增
  （如注释 chunk 紧邻 core 体）时 span 计数
  先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

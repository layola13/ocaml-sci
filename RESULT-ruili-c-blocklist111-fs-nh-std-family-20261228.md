# RESULT ruili-c 段111 fs/nh/std 小 emit 整组（2026-12-28）

依据 muse relay 101380「段110入账f57e040b。
段111 fs/nh/std小emit开工。」基线
f57e040b240038ba4714a0a647dc067eba8c4c13
（段110头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
本段只做 fs/nh/std helpers 278 散布小 emit
整组；thr/fd/sig、extern 块 root、header 注释、
47 类型差（待 BEAR）、held 项、SAB 一律未碰；
刀五删文本解析未做（分类器保留作 shadow/回退）；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部族登记/判定/refs/span 源侧化
（bin/ 与 lib/compile.ml 零 diff，emit_c 对外
函数签名不变，仅新增三个内部 family_decl
声明值）；不推送、不发 relay、不改水位/memory
（完工后 watch 核推回读汇报 muse）；不合并
ruili-c；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：fs/nh/std 三对条件小 emit 登记闭合且
切默认，默认输出与段110逐字节等价，闸过。**
probe 复核段110 未覆盖 1570 残差集：fs/nh/std
278（sa_fs_next/sa_fs_alloc 67+67、sa_nh_next/
sa_nh_alloc 40+40、sa_cx_std_last_error/
sa_cx_finish_std 32+32，全 runtime_prelude
droppable decl+func 对，每对同例，78 例，
58311 字节，定尺寸 336/69、414/111、212/106）。
三对皆条件发射（fs：probe/regex/json/string/
fs/proc/net/http/term 在场；nh：multipart/
toml/yaml/compress/cookie/crypto/string/env/
js/task/http/term 在场；std：fs/proc/net/
http/term/parse_iso 在场且无 io+time，io+time
族已登记同名），故三静态两片族（注释+decl、
func；pieces 拼接=原 literal 逐字节）只在
实际发射处登记，不恒发冒充，不需动态收集器；
refs 逐名 authored（SA_UNUSED+自名，alloc/
finish 加计数器/状态名），unnamed_root false。
shadow 首轮全零差才切默认，带逐条目 exact
守卫回退。切后 fam_aligned 93036→93314/94606
（98.6%），fam_uncovered 1570→1292，
fine_anchored 93840→94118（+278 实测），
fine_derived 766→488，span_covered
93036→93314，span_piece_covered 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f57e040 | 段110头 |
| checkpoint | d4660d4 | probe 构成/定刀理由/预期 + 三静态两片族，shadow only（标 unproven 先落盘，未切默认判定/引用/锚定记账不动；pin 同步随 cut） |
| 切默认 | 02e98c5 | 翻 fs_nh_std_cut，三族条目 verdict/引用/span 读声明，逐条目 exact 守卫回退 |
| pin | aec8935 | blocklist111 pin 7 名 + 既有 4 pin 绝对记账同步（先经 suite A4 单独跑核输出） |
| 登记+证据 | 5fd5303 | change_log150、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定刀

- probe 手法：复用段110 rest2368 残差集扣
  argc/argv 726 + builtin 72（余 1570 与段110
  定版合），按定义名复核 fs/nh/std 构成
  （段108 分类口径六名）。fam_uncovered 与
  未覆盖 span 仍同一集合（span_covered=
  fam_aligned 且 ws/mismatch/missing/fallback
  全 0）。基线现读复核：十一形默认 427630、
  语料 fam_uncovered 1570，与段110 final 合。
- 构成：三对各 decl+func 两条目，refs 皆
  [SA_UNUSED; 自名]（alloc/finish 另加
  sa_fs_next/sa_nh_next/sa_cx_std_last_error），
  每对同例同现（67/40/32 例），无 unnamed
  条目。std 对在 io+time 在场时由 io_time
  族发射并登记（同名同 refs），本段只登记
  无 io+time 时的共享发射点，两发射点互斥
  不重叠。
- 定刀选择与理由：三对文本静态、触发条件
  明确，静态声明只随实际发射登记（条件
  emit_family_pieces），无触发程序不声明，
  不会 declared-missing；动态收集器（段109/
  110 形状）在此无必要，逐名/逐组 authored
  即可。pieces 切分：首片注释+decl 行（std
  首片含前导换行，与原 literal 同），次片
  前导换行+func 体，拼接逐字节等于原
  literal（emit 尾换行口径不变）。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 93314 与 est278 逐条合（named
  +278、族 +139=67+40+32、declared +278、
  ref_edges_source/text_sa 各 +695）、
  fam_uncovered 1292、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered
  93314、ws_diff/mismatch/missing/fallback
  0、verdict/ref_from_family/fine 记账基线
  值、span_piece_covered 278（shadow
  记账）。无修正轮，未带差切换。十一形
  44 报告 aligned 合计 +24、uncovered -24。

## 实施面

- lib/emit_c.ml：fs_counter_decl/
  nh_counter_decl/std_last_error_decl 三静态
  声明（droppable 各两名，refs 表，
  unnamed_root false）；三处条件 emit 改
  emit_family_pieces 两片（cut=fs_nh_std_cut，
  触发条件原文不变）。emit_c 接口与 build-c
  接线未动（BEAR 试拼期冻结，bin/ 与
  lib/compile.ml 零 diff，git diff 基线..HEAD
  核）。
- shadow 机制沿段88 fs_cut：checkpoint
  fs_nh_std_cut=false，对齐/引用组/span
  piece 计数计三族，但 verdict/引用/锚定
  记账/constpool 归属仍分类器语义；切默认
  即翻 cut 标记。pin 合成守卫形证 shadow 与
  切语义。既有 pin 绝对记账在切后 A4 现读
  4 名失败（皆三族触发型，CLI report 逐核）：
  blocklist98 span 488→490、97 span
  404→406（nh +2），104 aligned 271→273/
  uncovered 5→3（nh +2），103 aligned
  1508→1514/uncovered 14→8（fs+nh+std +6），
  随 pin 提交同步；checkpoint 标 unproven
  并披露。
- 切默认：三族条目 verdict unit 名/判定读
  声明（段83守卫，错位回退细条目判定），
  引用表读声明（段84逐条目 superset 守卫，
  过期表回退并计数，不静默错剪），span 计
  族 span，span_from_family 93036→93314，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist111 pin 7 名
  （fs+multipart 无 io+time 程序三族 pieces
  2/2/2、aligned 824/uncovered 3/named 493/
  unnamed 331、span 824 exact、fine_anchored
  826/derived 1、closure_extra 3；条件声明
  四形：空程序无三族、fs 单例 fs+std、
  multipart 单例 nh、fs+io_time 仅 fs（std
  归 io_time 族）；合成 shadow/切语义、
  判定=文本判定、分账恒等、逃生独立、
  REPORT fam/ref 字段字节不变）。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  93036→93314/94606（+278，named +278，
  unnamed 不变 34785），fam_uncovered
  1570→1292，fam_verdict_from_family=
  ref_covered=ref_from_family=span_from_family=
  span_covered=93314，fine_anchored
  93840→94118（+278 实测），fine_derived
  766→488，fam_new_anchored 65775→66053，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source/text_sa
  各 +695。
- span 分账：span_covered 93036（98.3%）→
  93314/94606（98.6%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  93036→93314，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，d4660d4）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计三族 93314，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 278），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（f57e040 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 1570，与段110 final 合。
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

- suite：**分段定版** 2532/0/0，非 full 一次
  定版，如实披露。口径同段110（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  f6e6327f）：A 450+450+450+743=2093/0/0
  （段110 A2086+pin 净增 7，A4 先行单独跑核
  pin 输出、含 blocklist111 7 名全 ok 与
  4 既有 pin 同步前失败，同步后 A4
  743/0/0；日志 631/631/631/924 行 md5
  9d453a81/1ffaca1d/234c347d/532a28bd，
  A1/A2/A3 与段110逐字节同）；B 426/0/0
  （428 行 md5 c6cf2b7d 与段110同）；尾
  13/0/0（15 行 md5 e8e34230 与段110同）。
  TMPDIR 全程落 .tmp/blocklist111/tmpdir。
  注：A 段首跑外层 timeout 560 截断 a3/a4
  且 seg.py 还原了截断版 test_sci.ml，已
  git checkout 后重放 pin+同步脚本复原
  （md5 核），a3/a4/B/尾逐段重跑定版，
  读数如上。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist111/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0，
  与段110定版差 1 例 29755ec96b（interp 5s
  超时），单例复跑 interp rc0/C rc0、输出等
  （皆空），抖动定版 match345/mismatch0/
  timeout10 静默0 未解释0，与段110定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 149->150（末条 blocklist111-
  fs-nh-std-family，101380，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 d702cad988dd88205b949d2a
  84178bbd5c49584b8e983bedc8a35462991c40c9。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log150/末条 101380，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist111-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe111
  构成/pin111 读数与 sweep 定版）md5
  268d2c02098d9505efd92d79401a32d3。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist111/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（93314）定义名/判定/引用/span
  四者皆源侧，余下派生面：fam_uncovered
  1292 条的名/判定/引用、未覆盖 span 1292
  条细条目（extern 块 root 649、header 注释
  363、thr/fd/sig 156 + head_core 后 pp/decl
  113、other 11，段108 分类口径）。47 类型差
  待 BEAR。下一刀建议待 muse 裁（不自派）：
  thr/fd/sig 小 emit（含 head_core 后 pp/decl
  113，动态收集器可复用）、extern 块 root
  逐程序名动态登记（收集器形状同段109/
  110）、header 注释恒发小段，或刀五障碍清单
  逐项核销。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族登记维护纪律：三对改体/改触发条件须
  同步声明 refs 与 pieces；触发扩面或 std
  两发射点互斥被破坏时，declared-missing/
  overlap 计数先报（REPORT 字段+pin），
  条目自动回退分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

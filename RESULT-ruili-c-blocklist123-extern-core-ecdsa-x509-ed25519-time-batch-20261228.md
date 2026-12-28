# RESULT ruili-c 段123 extern core-link root 分批登记第八批（2026-12-28）

依据 muse relay 102646「段122入账aef071d4。
段123裁定：ecdsa7+x509 5+ed25519 5+time5合批，
komodo回复即插队跑hello。——muse」基线
aef071d41f437fc08b5e700286eab67abdd7be4e
（段122头，开工现读复核 branch/HEAD 合、
tracked 干净，仅既有 untracked scratch 保留
未删未入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
komodo hello/C链冒烟由主会话 worker 负责，
本段未碰 komodo 对接。held 项（resweep99
收尾、residual11/21/24/25、inventory166/169、
ococ hello 等）、SAB、47 类型差（待 BEAR）
一律未碰；刀五删文本解析未做（分类器保留作
shadow/回退）；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，本段只做内部登记（bin/ 与
lib/compile.ml 零 diff，git diff 基线..HEAD
核 0 行；core_batch_refs 扩表与
extern_core_ecdsa_x509_ed25519_time_cut 均为
emit_c.ml 内部，无 .mli 接口面）；不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不合并 ruili-c。

**结论：extern core-link 第八批 ecdsa7+
x509 5+ed25519 5+time5 登记闭合且切默认，
默认输出与段122逐字节等价，闸过。** probe
复核段122残差 267：core-link 267 条/51 例/
126 名，refs 1549，字节 47593，fallible/
sa_fr 0 例，anchored 全 true，与段122口径
逐条合（不硬凑数）。定批 muse 裁的 ecdsa7+
x509 5+ed25519 5+time5 合批：19 臂逐臂著录
（ecdsa 6 语料名、x509 5、ed25519 5、time 3
语料名，spki/subject 与 instant/cpu 共享
helper，全单 helper value、无 prelude、无
status、无条件名），语料 22 条/9 例/19 名，
refs 公式（SA_CORE_LINK + 自名 + helper +
每参 sa_p<i> + sa_fallible iff
fallible-or-status + sa_fr iff status）22/22
exact，逐体 extern_core 动态族、root 名与
refs 按臂发射条件著录、不扫发射文本，
shadow 真零差。切后 fam_aligned 94339→94361
/94606（99.7%），fam_uncovered 267→245，
named 59001→59023，declared/families/entries
各 +22，ref_edges_source/text_sa 各 +137，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | aef071d | 段122头 |
| checkpoint | bfb7df2 | probe 267 构成/定批理由/预期 + core_batch_refs 逐臂扩表（19 名）+ 独立 cut 标记 extern_core_ecdsa_x509_ed25519_time_cut，shadow only（标 unproven 先落盘，段116-122 批 shadow 期保持 cut，未切默认判定/引用/锚定记账不动） |
| 切默认 | d179c27 | 翻 extern_core_ecdsa_x509_ed25519_time_cut，ecdsa/x509/ed25519/time 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | 48ab310 | blocklist123 pin 7 名 + 旧 pin122 绝对记账同步（先经 suite A4 单独跑核输出，见下） |
| 登记+证据 | 38a71af | change_log162、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 84 与段117
  批 84 名与段118 批 53 名与段119 批 54 名
  与段120 批 69 名与段121 批 25 名与段122
  批 17 名得 267，与段122 定版合；批几何
  逐例对基线语料 escape.c 复核（chunk 换行+
  SA_CORE_LINK 起、} 止、次字节换行，22/22
  合；首例前空白行 ws run 2 共 8 条、其余 1
  共 14 条）。基线现读复核：十一形默认
  427630、语料 fam_aligned 94339/uncovered
  267，与段122 final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_ecdsa 7/4/6、sa_x509 5/1/5、
  sa_ed25519 5/2/5、sa_time 5/3/3 等 16 组
  （depth2）；depth3 sa_std_ssh 140/16/26、
  sa_std_tls 50/3/42、sa_std_process 11/4/5、
  sa_std_ws 9/2/9、sa_ecdsa_p256 5/3/4、
  sa_std_http2 5/1/5、sa_std_net 5/3/5。
  refs 形状：SA_CORE_LINK + 自名 + sa_p<i>
  （header 全部声明参）+ fallible/status 时
  sa_fallible + status 时 sa_fr + prelude/
  value 标识符；extra refs（上述外）每条 1
  个 267 条，即全部臂为单 helper value 形，
  分批以同形状臂组推进、逐臂著录 helper 与
  条件项。
- 定批理由：muse 裁 ecdsa7+x509 5+ed25519
  5+time5，probe 证明合批：sa_ecdsa 语料
  6 臂（p256 spki/sign/verify/
  verify_prehashed、signature der/raw 互转）、
  sa_x509 5 臂（spki/subject 共享 helper、
  subject_cn、public_key、validity）、
  sa_ed25519 5 臂（spki/pkcs8/public_key/
  sign/verify）、sa_time 语料 3 臂
  （instant/cpu 共享 helper、sleep_ms），
  全单 helper value、无 prelude、无 status、
  无条件名（ptr_p/int_p 只带 sa_p<i>）。
  按语料名登记 19 名（语料名恰为 19 名，
  pin 以 19 名全量合成程序核 refs exact）。
  refs 公式由臂条件完全决定：header 的
  SA_CORE_LINK/自名/sa_p<i>（全部声明参，
  臂读 guard 内子集）/sa_fallible（fallible
  时 header+return，status 时 prelude 恒有）/
  sa_fr（status prelude 恒有，本批无 status
  臂），value helper，slot_type 与 return
  cast 无 sa_*/SA_* 名——著录在发射点按条件
  声明，与段109/110/115-122 动态族同纪律，
  非文本派生。arity 守卫逐臂镜像 emit_core
  （0–6），守卫下 core_batch_refs=None 走
  weak stub 登记（段115形）。
- 定批形状：每 ecdsa/x509/ed25519/time 体
  一个 extern_core 动态族（同名多族，
  fam_name 相同不计 overlap），droppable []、
  root_names [sanitize 名]、refs 单行、
  unnamed_root false、group_braces 单 piece；
  ws_prefix 发射点实测前置空白 run
  （preceding_ws_prefix 共用，段116形）。
  cut 标记独立
  extern_core_ecdsa_x509_ed25519_time_cut
  （core_batch_refs 回 refs+批 cut 标记），
  shadow 期段116-122 批保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94361 与 est22 逐条合（named
  +22、declared/families/entries +22、
  ref_edges 双侧 +137、字节 +4935）、
  fam_uncovered 245、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94361、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 22（shadow 记账）。无
  修正轮，未带差切换。十一形无本批条目，
  读数不变（std uncovered 1、th1/ta1/detach
  uncovered 为其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_ecdsa_x509_
  ed25519_time_cut 标记；core_batch_refs
  逐臂著录表扩 19 名并回 (refs, cut)（后批
  逐臂扩此表）；extern 循环 core 分支按批
  cut 标记 dyn_close（发射字节与 seg79 块
  边界原样，守卫下/非 batch 名原路径）。
  emit_c 接口与 build-c 接线未动（BEAR
  试拼期冻结，bin/ 与 lib/compile.ml 零
  diff）。
- shadow 机制沿段115-122：checkpoint
  extern_core_ecdsa_x509_ed25519_time_cut
  =false，对齐/引用组/span piece 计数计
  extern_core 族，但 verdict/引用/锚定记账/
  constpool 归属仍分类器语义；切默认即翻
  cut 标记。pin 合成守卫形（time_sleep_ms
  形）证 shadow 与切语义。
- 切默认：ecdsa/x509/ed25519/time 条目
  verdict unit 名/判定读声明（root，段83
  守卫，错位回退细条目判定），引用表读声明
  （段84逐条目 superset 守卫，过期表回退并
  计数，不静默错剪），span 计族 span，
  span_from_family 94339→94361，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist123 pin 7 名
  （ecdsa p256_sign/der_to_raw、ed25519_sign、
  time instant_ns/sleep_ms、x509 spki/
  validity 程序，extern_core 声明逐字核
  root_names/refs/piece 1/ws 2,1,1,1,1,1,1
  （sorted 序）、aligned 500/uncovered 1
  （aes_gcm core 残差）/named 367/unnamed
  133/families 27/declared 351、span 500
  exact、fine_anchored 501/derived 0、
  closure_extra 0；arity-fallback
  x509_subject 登记 weak 非 core；条件声明：
  空/aes-only/arity-fallback 程序不登记
  extern_core，且 19 名全量合成程序
  roots=19 名、aligned 511/uncovered 1/
  families 38/declared 362、ref 组
  missing/extra 0——整组 refs exact；合成
  shadow/切语义、判定=文本判定、分账恒等、
  逃生独立、REPORT fam/ref 字段字节不变）。
  旧 pin122 程序用 sa_ed25519_sign 作残差，
  绝对记账同步：+1 aligned/named/families/
  declared/span、uncovered 1→0、
  fine_anchored 不变（pin122 933→934、
  all17 942→943）；A4 首跑 827/0 含新 7 名
  与同步后旧 pin 全 ok，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94339→94361/94606（+22，named +22 至
  59023，unnamed 35338 不变），fam_uncovered
  267→245，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94361，
  fam_declared_names 54832→54854，
  fam_families 5655→5677，fine_anchored
  94606 不变，fine_derived 0，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  455597→455734、text_sa 279541→279678
  （双侧 +137，公式 exact 的直接读数）。
- span 分账：span_covered 94339（99.7%）→
  94361/94606（99.7%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94339→94361，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，bfb7df2）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94361，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 22），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（aef071d 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 267，与段122 final 合。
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
  text_only 0/list_only 0、name_mismatch 1 例
  （const_fill constructor 文本名
  __attribute__ 伪影，段79登记延续）、
  drop_mismatch 0、ambig 403 chunk/10694
  字节不变。

## 测试与门禁口径

- suite：**分段定版** 2616/0/0，非 full 一次
  定版，如实披露。口径同段122（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  4f751967）：A 450+450+450+827=2177/0
  （段122 A2169/1 + pin 净增 7 + loopback
  fail 未复现 1；A4 先行单独跑核 pin 输出，
  首跑 827/0 含 blocklist123 7 名与同步旧
  pin122 全 ok；日志 623/631/631/1008 行
  md5 5c417366/1ffaca1d/234c347d/d1cb6f2a，
  A3 与段122逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段122同）；尾 13/0/0
  （15 行 md5 e8e34230 与段122同）。A2 段122
  唯一失败 emit_c core_http_client（loopback
  python server 例）本轮 450/0 未复现，生成
  C 与基线逐字节同，如实记录。A1-A3 首轮
  外层 timeout 590 在 A3 中途截断（A1/A2 已
  定版 450/0），test_sci.ml 暂留门控版，已由
  基线版+genpin123 重建并核 md5 4f751967，
  A3 单独重跑 450/0。TMPDIR 全程落
  .tmp/blocklist123/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist123/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11
  （29755ec96b interp 超时，段122为 match），
  复扫定版 match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10，
  timeout 10 例与段122定版逐例同、分类逐例
  同。生成 C 与基线逐字节同，非本段回归，
  如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 161->162（末条 blocklist123-
  extern-core-ecdsa-x509-ed25519-time-batch，
  102646，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  27c23efdcecde3682302c027a88e3e99cfcec1d2f50
  f9f54fb61b1e613da0022。
  validate（--probes known-fork-
  registry-negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log162/末条 102646，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist123-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe123
  构成/pin123 读数与 sweep 定版）md5
  bc605f868b63ecec45e86e9c9dbb80a7。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist123/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94361）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 245 条的名/判定/引用、未覆盖
  span 245 条细条目（extern core-link root
  245 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如 fs 余
  42 名 file/read/write/dir/watch、sa_std_ssh
  140/sa_std_tls 50 切分、pthread/fd/signal/
  aes/bcrypt/io 小组合批；含 prelude/条件臂
  时著录 sa_tmp/sa_tl 等局部名与条件名），
  每批 shadow 零差再切；或刀五障碍清单逐项
  核销。字面量词法扫描刀五后仍保留，那是
  词法不是块边界猜测。
- 族登记维护纪律：ecdsa/x509/ed25519/time
  臂 value/helper/arity 守卫改体须同步
  core_batch_refs；漂移时 group/closure/span
  计数先报（REPORT 字段+pin），条目自动
  回退分类器不静默错剪。ws_prefix 实测依赖
  前置空白 run 与 pp 扣除规则，前置 chunk
  形新增（如注释 chunk 紧邻 core 体）时
  span 计数先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

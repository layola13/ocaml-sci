# RESULT ruili-c 段121 extern core-link root 分批登记第六批（2026-12-28）

依据 muse relay 102341「段120入账86aefe40。
段121=sa_http余9+sa_fmt9合批，shadow零差再切
默认。——muse」基线
86aefe40b07689fffe8c3e0fe1c66ab704dfc178
（段120头，开工现读复核 branch/HEAD 合、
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
扩表与 extern_core_http_fmt_cut 均为
emit_c.ml 内部，无 .mli 接口面）；不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不合并 ruili-c。

**结论：extern core-link 第六批 sa_http 余9+
sa_fmt9 登记闭合且切默认，默认输出与段120
逐字节等价，闸过。** probe 复核段120 残差
308：core-link 308 条/64 例/160 名，refs 1837，
字节 57747，fallible/sa_fr 0 例，anchored 全
true，与段120口径逐条合（不硬凑数）。定批
muse 裁的 sa_http 余9+sa_fmt9 合批：25 臂逐臂
著录（http 9 fetch_bytes+websocket 单 helper，
fmt 16 整组 producer/buffer/_into 含 fmt_text
预备局部名 sa_tmp/sa_tl 与 float_p sa_f64 条件
名），语料 18 条/6 例/17 名，refs 公式
（SA_CORE_LINK + 自名 + helper(s)/局部名 +
每参 sa_p<i> + sa_fallible iff
fallible-or-status + sa_fr iff status）18/18
exact，逐体 extern_core 动态族、root 名与
refs 按臂发射条件著录、不扫发射文本，
shadow 真零差。切后 fam_aligned 94298→94316
/94606（99.7%），fam_uncovered 308→290，
named 58960→58978，declared/families/entries
各 +18，ref_edges_source/text_sa 各 +130，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 86aefe4 | 段120头 |
| checkpoint | 1cb1729 | probe 308 构成/定批理由/预期 + core_batch_refs 逐臂扩表（25 名）+ 独立 cut 标记 extern_core_http_fmt_cut，shadow only（标 unproven 先落盘，段116-120 批 shadow 期保持 cut，未切默认判定/引用/锚定记账不动） |
| 切默认 | 237a05b | 翻 extern_core_http_fmt_cut，http/fmt 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | 99cec0d | blocklist121 pin 7 名（先经 suite A4 单独跑核输出，见下；旧 pin112-120 绝对读数不受本批影响，无同步差） |
| 登记+证据 | b8df37a | change_log160、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 84 与段117
  批 84 名与段118 批 53 名与段119 批 54 名
  与段120 批 69 名得 308，与段120 定版合；
  批几何逐例对基线语料 escape.c 复核
  （chunk 换行+SA_CORE_LINK 起、} 止、次字节
  换行，18/18 合；首例前空白行 ws run 2 共
  4 条、其余 1 共 14 条）。基线现读复核：
  十一形默认 427630、语料
  fam_aligned 94298/uncovered 308，与段120
  final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_http 9/3/9、sa_fmt 9/3/8、
  sa_rsa 8/5/6、sa_modstate 8/2/4、sa_ecdsa
  7/4/6、sa_netx 7/1/7 等 21 组（depth2）；
  depth3 sa_std_ssh 140/16/26、sa_std_tls
  50/3/42、sa_std_process 11/4/5、sa_std_ws
  9/2/9、sa_http_websocket 8/2/8、sa_ecdsa_p256
  5/3/4、sa_std_http2 5/1/5、sa_std_net 5/3/5。
  refs 形状：SA_CORE_LINK + 自名 + sa_p<i>
  （header 全部声明参）+ fallible/status 时
  sa_fallible + status 时 sa_fr + prelude/value
  标识符；extra refs（上述外）每条 1 个 305
  条、3–4 个 3 条（fmt 预备 sa_tmp/sa_tl 等），
  即绝大多数臂为单 helper value 形，分批以
  同形状臂组推进、逐臂著录 helper 与条件项。
- 定批理由：muse 裁 sa_http 余9+sa_fmt9，
  probe 证明合批：sa_http 余9 = websocket
  8/2/8 + fetch_bytes 1（client/server 已在
  段118/119 登记），9 臂单 helper value、无
  prelude、无 status；sa_fmt 整组 16 臂
  （f64/i64/u64/f64_shortest/bool/bytes
  producer、buffer data/len/free/write_to、
  六 _into 形），其中 fmt_text 预备臂
  （i64/u64/f64_shortest 及 _into 形）声明
  局部名 sa_tmp/sa_tl，float_p(0) 四臂
  （f64/f64_shortest/f64_into/
  f64_shortest_into）在参0 非 F64/F32 时
  发射 sa_f64(...)、是 float 时不发——refs
  按同一类型条件著录（语料 f64 参为 double
  故无 sa_f64，pin 全量合成参0 ptr 形四臂
  sa_f64 入 refs 且 ref 组差 0）。按臂组整组
  登记 25 名（非只登记语料名，pin 以 25 名
  全量合成程序核 refs exact）。refs 公式由
  臂条件完全决定：header 的 SA_CORE_LINK/
  自名/sa_p<i>（全部声明参，臂读 guard 内
  子集；fmt i64/u64 base 参、f64 prec 参
  条件读，refs 仍按全部声明参）/
  sa_fallible（fallible 时 header+return，
  status 时 prelude 恒有）/sa_fr（status
  prelude 恒有，本批无 status 臂），value
  helper 与预备局部名，slot_type 与 return
  cast 无 sa_*/SA_* 名——著录在发射点按条件
  声明，与段109/110/115-120 动态族同纪律，
  非文本派生。arity 守卫逐臂镜像 emit_core
  （1–5），守卫下 core_batch_refs=None 走
  weak stub 登记（段115形）。
- 定批形状：每 http/fmt 体一个 extern_core
  动态族（同名多族，fam_name 相同不计
  overlap），droppable []、root_names
  [sanitize 名]、refs 单行、unnamed_root
  false、group_braces 单 piece；ws_prefix
  发射点实测前置空白 run（preceding_ws_prefix
  共用，段116形）。cut 标记独立
  extern_core_http_fmt_cut（core_batch_refs
  回 refs+批 cut 标记），shadow 期段116-120
  批保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94316 与 est18 逐条合（named
  +18、declared/families/entries +18、
  ref_edges 双侧 +130、字节 +4531）、
  fam_uncovered 290、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94316、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 18（shadow 记账）。无
  修正轮，未带差切换。十一形 std 含 4 fmt
  条目 aligned 227→231/uncovered 7→3
  （ref_edges +19、字节 +781），其余十形
  读数不变（th1/ta1/detach uncovered 为
  其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_http_fmt_cut
  标记；core_batch_refs 逐臂著录表扩 25 名
  并回 (refs, cut)（后批逐臂扩此表；float
  四臂 helpers 按参0 类型条件加 sa_f64）；
  extern 循环 core 分支按批 cut 标记
  dyn_close（发射字节与 seg79 块边界原样，
  守卫下/非 batch 名原路径）。emit_c 接口
  与 build-c 接线未动（BEAR 试拼期冻结，
  bin/ 与 lib/compile.ml 零 diff）。
- shadow 机制沿段115-120：checkpoint
  extern_core_http_fmt_cut=false，对齐/
  引用组/span piece 计数计 extern_core 族，
  但 verdict/引用/锚定记账/constpool 归属
  仍分类器语义；切默认即翻 cut 标记。pin
  合成守卫形（fmt_i64_into 预备形）证 shadow
  与切语义。
- 切默认：http/fmt 条目 verdict unit 名/
  判定读声明（root，段83守卫，错位回退细
  条目判定），引用表读声明（段84逐条目
  superset 守卫，过期表回退并计数，不静默
  错剪），span 计族 span，span_from_family
  94298→94316，span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist121 pin 7 名
  （http fetch_bytes/websocket_read_v2/
  websocket_free、fmt i64_into 预备局部名/
  f64_shortest_into float 条件+局部名/
  bool_into/buffer_len 程序，extern_core
  声明逐字核 root_names/refs/piece 1/ws
  1,1,1,1,2,1,1（sorted 序）、aligned 923/
  uncovered 1（netx core 残差）/named 593/
  unnamed 330/families 24/declared 573、
  span 923 exact、fine_anchored 924/derived
  0、closure_extra 8；arity-fallback
  fmt_bytes_into 登记 weak 非 core；条件
  声明：空/netx-only/arity-fallback 程序不
  登记 extern_core，且 25 名全量合成程序
  （guard 参、参0 ptr 形 float 四臂 sa_f64
  入 refs）roots=25 名、aligned 1044/
  uncovered 1/families 42/declared 688、ref
  组 missing/extra 0——非语料名 refs 亦
  exact；合成 shadow/切语义、判定=文本判定、
  分账恒等、逃生独立、REPORT fam/ref 字段
  字节不变）。旧 pin112-120 程序不用本批名，
  绝对读数不受影响：A4 首跑 813/0 含新 7 名
  全 ok，无同步差，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94298→94316/94606（+18，named +18 至
  58978，unnamed 35338 不变），fam_uncovered
  308→290，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94316，
  fam_declared_names 54791→54809，
  fam_families 5614→5632，fine_anchored
  94606 不变，fine_derived 0，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  455309→455439、text_sa 279253→279383
  （双侧 +130，公式 exact 的直接读数）。
- span 分账：span_covered 94298（99.7%）→
  94316/94606（99.7%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94298→94316，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，1cb1729）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94316，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 18），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（86aefe4 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 308，与段120 final 合。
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

- suite：**分段定版** 2602/0/0，非 full 一次
  定版，如实披露。口径同段120（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  9e4a50c6）：A 450+450+450+813=2163/0/0
  （段120 A2156 + pin 净增 7；A4 先行单独跑
  核 pin 输出，首跑 813/0 含 blocklist121
  7 名全 ok、旧 pin 无同步差；日志
  631/631/631/994 行 md5 9d453a81/1ffaca1d/
  234c347d/559990ae，A1/A2/A3 与段120逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段120同）；尾 13/0/0（15 行 md5 e8e34230
  与段120同）。TMPDIR 全程落
  .tmp/blocklist121/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist121/tmpdir）：首扫即
  定版 match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10，
  timeout 10 例与段120定版逐例同、分类逐例
  同。生成 C 与基线逐字节同，非本段回归，
  如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 159->160（末条 blocklist121-
  extern-core-http-fmt-batch，102341，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256 5d8f4a910f4ff73c70c
  4f858d92575b0f24503e85a82bf0285bb025874896a70。
  validate（--probes known-fork-
  registry-negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log160/末条 102341，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist121-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe121
  构成/pin121 读数与 sweep 定版）md5
  f2c5e8443e3eaa5599413c17591e5cb6。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist121/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94316）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 290 条的名/判定/引用、未覆盖
  span 290 条细条目（extern core-link root
  290 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如 sa_netx
  7 + sa_rsa 8 + sa_modstate 8 小组合批、fs
  余 42 名 file/read/write/dir/watch、
  sa_std_ssh 140/sa_std_tls 50 切分；含
  prelude/条件臂时著录 sa_tmp/sa_tl 等局部名
  与条件名），每批 shadow 零差再切；或刀五
  障碍清单逐项核销。字面量词法扫描刀五后仍
  保留，那是词法不是块边界猜测。
- 族登记维护纪律：http/fmt 臂 value/helper/
  arity 守卫/fmt_text 预备/float_p 条件改体
  须同步 core_batch_refs；漂移时
  group/closure/span 计数先报（REPORT 字段+
  pin），条目自动回退分类器不静默错剪。
  ws_prefix 实测依赖前置空白 run 与 pp 扣除
  规则，前置 chunk 形新增（如注释 chunk
  紧邻 core 体）时 span 计数先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

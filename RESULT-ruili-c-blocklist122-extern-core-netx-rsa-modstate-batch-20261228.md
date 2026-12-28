# RESULT ruili-c 段122 extern core-link root 分批登记第七批（2026-12-28）

依据 muse relay 102468「段121入账9fcce544。
段122裁定：sa_netx7+sa_rsa8+sa_modstate8合批。
——muse」基线
9fcce544a82600a8a48a405bc34248468626c994
（段121头，开工现读复核 branch/HEAD 合、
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
扩表与 extern_core_netx_rsa_modstate_cut 均为
emit_c.ml 内部，无 .mli 接口面）；不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不合并 ruili-c。

**结论：extern core-link 第七批 sa_netx7+
sa_rsa8+sa_modstate8 登记闭合且切默认，默认
输出与段121逐字节等价，闸过。** probe 复核
段121残差 290：core-link 290 条/58 例/143 名，
refs 1707，字节 53216，fallible/sa_fr 0 例，
anchored 全 true，与段121口径逐条合（不硬
凑数）。定批 muse 裁的 sa_netx7+sa_rsa8+
sa_modstate8 合批：17 臂逐臂著录（netx 7 整组、
rsa 6 整组、modstate 4 整组 get/set 对共享
helper，全单 helper value、无 prelude、无
status、无条件名），语料 23 条/8 例/17 名，
refs 公式（SA_CORE_LINK + 自名 + helper +
每参 sa_p<i> + sa_fallible iff
fallible-or-status + sa_fr iff status）23/23
exact，逐体 extern_core 动态族、root 名与
refs 按臂发射条件著录、不扫发射文本，
shadow 真零差。切后 fam_aligned 94316→94339
/94606（99.7%），fam_uncovered 290→267，
named 58978→59001，declared/families/entries
各 +23，ref_edges_source/text_sa 各 +158，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9fcce54 | 段121头 |
| checkpoint | b86e47b | probe 290 构成/定批理由/预期 + core_batch_refs 逐臂扩表（17 名）+ 独立 cut 标记 extern_core_netx_rsa_modstate_cut，shadow only（标 unproven 先落盘，段116-121 批 shadow 期保持 cut，未切默认判定/引用/锚定记账不动） |
| 切默认 | 491148b | 翻 extern_core_netx_rsa_modstate_cut，netx/rsa/modstate 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | 559af38 | blocklist122 pin 7 名 + 旧 pin120/121 绝对记账同步（先经 suite A4 单独跑核输出，见下） |
| 登记+证据 | a58a480 | change_log161、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 84 与段117
  批 84 名与段118 批 53 名与段119 批 54 名
  与段120 批 69 名与段121 批 25 名得 290，
  与段121 定版合；批几何逐例对基线语料
  escape.c 复核（chunk 换行+SA_CORE_LINK 起、
  } 止、次字节换行，23/23 合；首例前空白行
  ws run 2 共 8 条、其余 1 共 15 条）。基线
  现读复核：十一形默认 427630、语料
  fam_aligned 94316/uncovered 290，与段121
  final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_rsa 8/5/6、sa_modstate
  8/2/4、sa_ecdsa 7/4/6、sa_netx 7/1/7、
  sa_x509 5/1/5、sa_ed25519 5/2/5、sa_time
  5/3/3 等 19 组（depth2）；depth3 sa_std_ssh
  140/16/26、sa_std_tls 50/3/42、
  sa_std_process 11/4/5、sa_std_ws 9/2/9、
  sa_ecdsa_p256 5/3/4、sa_std_http2 5/1/5、
  sa_std_net 5/3/5、sa_rsa_pkcs1 4/3/2、
  sa_modstate_get 4/2/2、sa_modstate_set
  4/2/2。refs 形状：SA_CORE_LINK + 自名 +
  sa_p<i>（header 全部声明参）+ fallible/
  status 时 sa_fallible + status 时 sa_fr +
  prelude/value 标识符；extra refs（上述外）
  每条 1 个 290 条，即全部臂为单 helper
  value 形，分批以同形状臂组推进、逐臂
  著录 helper 与条件项。
- 定批理由：muse 裁 sa_netx7+sa_rsa8+
  sa_modstate8，probe 证明合批：sa_netx
  整组 7 臂（init/listen/recv_ticket/
  push_outbound/broadcast/close_slot/
  shutdown）、sa_rsa 整组 6 臂（jwk/spki、
  pkcs1 sign/verify、oaep decrypt、keygen）、
  sa_modstate 整组 4 臂（get/set 对共享
  helper），全单 helper value、无 prelude、
  无 status、无条件名（ptr_p/int_p 只带
  sa_p<i>）。按臂组整组登记 17 名（语料
  名恰为整组 17 名，pin 以 17 名全量合成
  程序核 refs exact）。refs 公式由臂条件
  完全决定：header 的 SA_CORE_LINK/自名/
  sa_p<i>（全部声明参，臂读 guard 内子集）/
  sa_fallible（fallible 时 header+return，
  status 时 prelude 恒有）/sa_fr（status
  prelude 恒有，本批无 status 臂），value
  helper，slot_type 与 return cast 无
  sa_*/SA_* 名——著录在发射点按条件声明，
  与段109/110/115-121 动态族同纪律，非文本
  派生。arity 守卫逐臂镜像 emit_core
  （0–9），守卫下 core_batch_refs=None 走
  weak stub 登记（段115形）。
- 定批形状：每 netx/rsa/modstate 体一个
  extern_core 动态族（同名多族，fam_name
  相同不计 overlap），droppable []、
  root_names [sanitize 名]、refs 单行、
  unnamed_root false、group_braces 单 piece；
  ws_prefix 发射点实测前置空白 run
  （preceding_ws_prefix 共用，段116形）。
  cut 标记独立
  extern_core_netx_rsa_modstate_cut
  （core_batch_refs 回 refs+批 cut 标记），
  shadow 期段116-121 批保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94339 与 est23 逐条合（named
  +23、declared/families/entries +23、
  ref_edges 双侧 +158、字节 +5623）、
  fam_uncovered 267、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94339、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 23（shadow 记账）。无
  修正轮，未带差切换。十一形 std 含 2
  modstate 条目 aligned 231→233/uncovered
  3→1（ref_edges +9、字节 +273），其余十形
  读数不变（th1/ta1/detach uncovered 为
  其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_netx_rsa_
  modstate_cut 标记；core_batch_refs 逐臂
  著录表扩 17 名并回 (refs, cut)（后批逐臂
  扩此表）；extern 循环 core 分支按批 cut
  标记 dyn_close（发射字节与 seg79 块边界
  原样，守卫下/非 batch 名原路径）。emit_c
  接口与 build-c 接线未动（BEAR 试拼期
  冻结，bin/ 与 lib/compile.ml 零 diff）。
- shadow 机制沿段115-121：checkpoint
  extern_core_netx_rsa_modstate_cut=false，
  对齐/引用组/span piece 计数计 extern_core
  族，但 verdict/引用/锚定记账/constpool
  归属仍分类器语义；切默认即翻 cut 标记。
  pin 合成守卫形（modstate_get 形）证 shadow
  与切语义。
- 切默认：netx/rsa/modstate 条目 verdict
  unit 名/判定读声明（root，段83守卫，错位
  回退细条目判定），引用表读声明（段84逐
  条目 superset 守卫，过期表回退并计数，
  不静默错剪），span 计族 span，
  span_from_family 94316→94339，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist122 pin 7 名
  （netx broadcast/shutdown、rsa jwk_to_spki/
  pkcs1_sign/generate_keypair、modstate get/
  set_u64 程序，extern_core 声明逐字核
  root_names/refs/piece 1/ws 1,1,2,1,1,1,1
  （sorted 序）、aligned 933/uncovered 1
  （ed25519 core 残差）/named 610/unnamed
  323/families 27/declared 591、span 933
  exact、fine_anchored 934/derived 0、
  closure_extra 3；arity-fallback
  rsa_spki_to_jwk 登记 weak 非 core；条件
  声明：空/ed25519-only/arity-fallback 程序
  不登记 extern_core，且 17 名全量合成程序
  roots=17 名、aligned 942/uncovered 1/
  families 36/declared 600、ref 组
  missing/extra 0——整组 refs exact；合成
  shadow/切语义、判定=文本判定、分账恒等、
  逃生独立、REPORT fam/ref 字段字节不变）。
  旧 pin120/121 程序用 sa_netx_shutdown 作
  残差，绝对记账同步：+1 aligned/named/
  families/declared/span、uncovered 1→0、
  fine_anchored 不变（pin121 923→924、
  all25 1044→1045，pin120 841→842、all69
  963→964）；A4 首跑 820/0 含新 7 名与同步
  后旧 pin 全 ok，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94316→94339/94606（+23，named +23 至
  59001，unnamed 35338 不变），fam_uncovered
  290→267，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94339，
  fam_declared_names 54809→54832，
  fam_families 5632→5655，fine_anchored
  94606 不变，fine_derived 0，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  455439→455597、text_sa 279383→279541
  （双侧 +158，公式 exact 的直接读数）。
- span 分账：span_covered 94316（99.7%）→
  94339/94606（99.7%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94316→94339，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，b86e47b）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94339，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 23），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（9fcce54 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 290，与段121 final 合。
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

- suite：**分段定版** 2608/1/0，非 full 一次
  定版，如实披露。口径同段121（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  98541af0）：A 450+449/1+450+820=2169/1
  （段121 A2163 + pin 净增 7；A4 先行单独跑
  核 pin 输出，首跑 820/0 含 blocklist122
  7 名与同步旧 pin120/121 全 ok；日志
  631/632/631/1001 行 md5 9d453a81/c927b9bb/
  234c347d/5a82bcee，A1/A3 与段121逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段121同）；尾 13/0/0（15 行 md5 e8e34230
  与段121同）。A2 唯一失败 emit_c
  core_http_client（loopback python server
  例，code=1 out=[err]）：A2 复跑两次同
  失败，单例 533 在本段与基线 emit_c 下
  亦同失败、去代理变量亦同失败，生成 C 与
  基线逐字节同，非本段回归，如实记录不
  掩盖。TMPDIR 全程落 .tmp/blocklist122/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist122/tmpdir）：首扫即
  定版 match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10，
  timeout 10 例与段121定版逐例同、分类逐例
  同。生成 C 与基线逐字节同，非本段回归，
  如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 160->161（末条 blocklist122-
  extern-core-netx-rsa-modstate-batch，
  102468，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  5511eaa4994ca46598896ec58f06556afce65e7d62c
  120456a7dbf1689c06f05。
  validate（--probes known-fork-
  registry-negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log161/末条 102468，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist122-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe122
  构成/pin122 读数与 sweep 定版）md5
  df2b1c9384bb3a7459ca88eefaa64eec。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist122/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94339）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 267 条的名/判定/引用、未覆盖
  span 267 条细条目（extern core-link root
  267 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如 sa_ecdsa
  7 + sa_x509 5 + sa_ed25519 5 + sa_time 5
  小组合批、fs 余 42 名 file/read/write/dir/
  watch、sa_std_ssh 140/sa_std_tls 50 切分；
  含 prelude/条件臂时著录 sa_tmp/sa_tl 等
  局部名与条件名），每批 shadow 零差再切；
  或刀五障碍清单逐项核销。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：netx/rsa/modstate 臂
  value/helper/arity 守卫改体须同步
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

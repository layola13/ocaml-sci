# RESULT ruili-c 段119 extern core-link root 分批登记第四批（2026-12-28）

依据 muse relay 102080「段118入账198fd1da，
fam 99.6%。段119裁sa_http_server36，
shadow零差再切默认。——muse」基线
198fd1dac1f12481acf57043e01addd9436185d9
（段118头，开工现读复核 branch/HEAD 合、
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
扩表与 extern_core_http_server_cut 均为
emit_c.ml 内部，无 .mli 接口面）；不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不合并 ruili-c。

**结论：extern core-link 第四批 sa_http_server
36 登记闭合且切默认，默认输出与段118逐字节
等价，闸过。** probe 复核段118 残差 390：
core-link 390 条/70 例/230 名，refs 2290，
字节 73774，fallible/sa_fr 0 例，anchored 全
true，与段118口径逐条合（不硬凑数）。定批
muse 裁的 sa_http_server 整组：emit_core 连排
整块 54 臂（new/start/accept/req/resp/hist/
free/serve/websocket），语料 36 条/5 例/36 名，refs 公式（SA_CORE_LINK + 自名 +
helper + 每参 sa_p<i> + sa_fallible iff
fallible，无 status 臂故无 sa_fr）36/36
exact，逐体 extern_core 动态族、root 名与
refs 按臂发射条件著录、不扫发射文本，
shadow 真零差。切后 fam_aligned 94216→94252
/94606（99.6%），fam_uncovered 390→354，
named 58878→58914，declared/families/entries
各 +36，ref_edges_source/text_sa 各 +215，
fine_anchored 94606/fine_derived 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 198fd1d | 段118头 |
| checkpoint | bd8a1fb | probe 390 构成/定批理由/预期 + core_batch_refs 逐臂扩表（54 名）+ 独立 cut 标记 extern_core_http_server_cut，shadow only（标 unproven 先落盘，global/fs-env/http_client 批 shadow 期保持 cut，未切默认判定/引用/锚定记账不动） |
| 切默认 | 3051afd | 翻 extern_core_http_server_cut，http_server 条目 verdict/引用/span 读声明，逐条目守卫回退 |
| pin | c22f704 | blocklist119 pin 7 名（先经 suite A4 单独跑核输出，见下；无旧 pin 绝对读数同步） |
| 登记+证据 | 9649f6c | change_log158、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 84 与段117
  批 84 名与段118 批 53 名得 390，与段118
  定版合；批几何逐例对基线语料 escape.c
  复核（chunk 换行+SA_CORE_LINK 起、} 止、
  次字节换行，36/36 合；首例前空白行 ws
  run 2 共 5 条、其余 1 共 31 条）。基线现读
  复核：十一形默认 427630、语料 fam_aligned
  94216/uncovered 390，与段118 final 合。
- core 构成（前缀组 条/例/名）：sa_std
  222/30/94、sa_http 45/8/45、sa_net
  28/2/28、sa_thr 18/4/6、sa_fmt 9/3/8、
  sa_rsa 8/5/6、sa_modstate 8/2/4 等 23 组
  （depth2）；depth3 sa_std_ssh 140/16/26、
  sa_std_tls 50/3/42、sa_http_server
  36/5/36、sa_net_udp 19/1/19、sa_std_process
  11/4/5、sa_std_ws 9/2/9、sa_http_websocket
  8/2/8。refs 形状：SA_CORE_LINK + 自名 +
  sa_p<i>（header 全部声明参）+ fallible 时
  sa_fallible（本残差 0 例，status 名单无
  http_server 名）+ prelude/value 标识符；
  extra refs（上述外）每条 1 个 387 条、
  3–4 个 3 条（fmt 预备 sa_tmp/sa_tl 等），
  即绝大多数臂为单 helper value 形，分批以
  同形状臂组推进、逐臂著录 helper 与条件项。
- 定批理由：muse 裁 sa_http_server36，probe
  证明合批：54 臂连排（netx_shutdown 与
  http_client_new 之间逐臂断言全 http_server
  且顺序合）、逐臂单 helper 无 prelude、无
  status 臂，表逐臂 guard/helper 解析
  emit_core 臂面核对全合；按臂组整组登记
  54 名（非只登记语料名，pin 以 54 名全量
  合成程序核 refs exact）。refs 公式由臂条件
  完全决定：header 的 SA_CORE_LINK/自名/
  sa_p<i>（全部声明参，臂读 guard 内子集；
  hist_v2 零参 helper、websocket_write 条件
  ptr_p4、resp_send_file 跳 p4 等形 refs 仍
  按全部声明参）/sa_fallible（fallible 时
  header+return），value helper，slot_type 与
  return cast 无 sa_*/SA_* 名——著录在发射点
  按条件声明，与段109/110/115-118 动态族同
  纪律，非文本派生。arity 守卫逐臂镜像
  emit_core（1–6），守卫下 core_batch_refs=None
  走 weak stub 登记（段115形）。
- 定批形状：每 http_server 体一个 extern_core
  动态族（同名多族，fam_name 相同不计
  overlap），droppable []、root_names
  [sanitize 名]、refs 单行、unnamed_root
  false、group_braces 单 piece；ws_prefix
  发射点实测前置空白 run（preceding_ws_prefix
  共用，段116形）。cut 标记独立
  extern_core_http_server_cut（core_batch_refs
  回 refs+批 cut 标记），shadow 期 global/
  fs-env/http_client 批保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94252 与 est36 逐条合（named
  +36、declared/families/entries +36、
  ref_edges 双侧 +215、字节 +7818）、
  fam_uncovered 354、fam 名/判定/straddle/
  declared-missing/overlap 条目/名/span 全 0、
  ref 组 missing/extra/mismatch、
  closure-missing、decl-missing 全 0、
  ref_fallback 0、ref_closure_extra_entry
  1031 不变、span_exact=span_covered 94252、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family/fine 记账基线值、
  span_piece_covered 36（shadow 记账）。无
  修正轮，未带差切换。十一形无 http_server，
  读数不变（std/th1/ta1/detach uncovered
  为其它 core 名）。

## 实施面

- lib/emit_c.ml：extern_core_http_server_cut
  标记；core_batch_refs 逐臂著录表扩 54 名
  并回 (refs, cut)（后批逐臂扩此表）；extern
  循环 core 分支按批 cut 标记 dyn_close
  （发射字节与 seg79 块边界原样，守卫下/
  非 batch 名原路径）。emit_c 接口与 build-c
  接线未动（BEAR 试拼期冻结，bin/ 与
  lib/compile.ml 零 diff）。
- shadow 机制沿段115-118：checkpoint
  extern_core_http_server_cut=false，对齐/
  引用组/span piece 计数计 extern_core 族，
  但 verdict/引用/锚定记账/constpool 归属
  仍分类器语义；切默认即翻 cut 标记。pin
  合成守卫形（websocket_write_v2 fallible 形）
  证 shadow 与切语义。
- 切默认：http_server 条目 verdict unit 名/
  判定读声明（root，段83守卫，错位回退细
  条目判定），引用表读声明（段84逐条目
  superset 守卫，过期表回退并计数，不静默
  错剪），span 计族 span，span_from_family
  94216→94252，span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist119 pin 7 名
  （http_server new_v2/hist_v2/
  resp_send_file_v2/websocket_write_v2
  fallible/serve_threaded/free_v2 程序，
  extern_core 声明逐字核 root_names/refs/
  piece 1/ws 2,1,1,1,1,1（发射序）、aligned
  908/uncovered 1（thr core 残差）/named
  548/unnamed 360/families 26/declared 527、
  span 908 exact、fine_anchored 909/derived 0、
  closure_extra 3；arity-fallback start_v2
  登记 weak 非 core；条件声明：空/thr-only/
  arity-fallback 程序不登记 extern_core，且
  54 名全量合成程序（guard 参、new fallible）
  roots=54 名、aligned 955/uncovered 1/
  families 73/declared 574、ref 组
  missing/extra 0——非语料名 refs 亦 exact；
  合成 shadow/切语义、判定=文本判定、分账
  恒等、逃生独立、REPORT fam/ref 字段字节
  不变）。旧 pin 绝对记账无同步：A4 首跑
  799/0 含 blocklist119 7 名全 ok，如实记录。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94216→94252/94606（+36，named +36 至
  58914，unnamed 35338 不变），fam_uncovered
  390→354，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94252，
  fam_declared_names 54709→54745，
  fam_families 5532→5568，fine_anchored
  94606 不变，fine_derived 0，
  fam_new_anchored 66541 不变，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  454856→455071、text_sa 278800→279015
  （双侧 +215，公式 exact 的直接读数）。
- span 分账：span_covered 94216（99.6%）→
  94252/94606（99.6%），span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94216→94252，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，bd8a1fb）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （fam 已计 extern_core 族 94252，verdict/
  ref_from_family/fine 记账仍基线值，
  span_piece 36），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非空白
  差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（198fd1d 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 390，与段118 final 合。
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

- suite：**分段定版** 2588/0/0，非 full 一次
  定版，如实披露。口径同段118（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  2ab1169e）：A 450+450+450+799=2149/0/0
  （段118 A2142 + pin 净增 7；A4 先行单独跑
  核 pin 输出、含 blocklist119 7 名全 ok，
  首跑即 799/0 无旧 pin 同步；日志
  631/631/631/980 行 md5 9d453a81/1ffaca1d/
  234c347d/e9f757e0，A1/A2/A3 与段118逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段118同）；尾 13/0/0（15 行 md5 e8e34230
  与段118同）。TMPDIR 全程落
  .tmp/blocklist119/tmpdir。注：A2 首跑 1 FAIL
  emit_c core_http_client_sse（本地服务器
  计时抖动），区间 530-540 复跑 sse ok 而
  core_http_client 抖动 FAIL（换名失败），
  A2 整段复跑 450/0 定版（日志 md5 1ffaca1d
  与段118同），抖动轮读数不计定版、如实记录。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist119/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11，
  timeout 11 例与段118首扫逐例同、分类逐例
  同。timeout 较定版多 1 例 29755ec96b（interp
  计时抖动，c_rc 0），单例复跑 3/3 match
  （interp/c rc0 输出逐字节同）定版
  match345/timeout10，其余 10 例同。生成 C
  与基线逐字节同，非本段回归，如实记录。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 157->158（末条 blocklist119-
  extern-core-http-server-batch，102080，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256 c07cb9ecb2821bd598
  afdcc2a75204739018160f2d9895a12e7b2d3db31
  c4ed8。validate（--probes known-fork-
  registry-negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138，锚
  同步 change_log158/末条 102080，segment
  1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist119-
  evidence-20261228.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 probe119
  构成/pin119 读数与 sweep 定版）md5
  9910e07ba875142f529d1b9477909701。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist119/
  （scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（94252）定义名/判定/引用/span
  四者皆源侧，fine_derived 清零，余下派生面：
  fam_uncovered 354 条的名/判定/引用、未覆盖
  span 354 条细条目（extern core-link root
  354 唯一残差，weak/header/other 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：core 分批续——同形状单 helper
  臂组逐批扩 core_batch_refs 表（如 sa_net
  28+sa_thr 18、sa_http 余 9 websocket、
  fs 余 42 名 file/read/write/dir/watch、
  sa_std_ssh 140/sa_std_tls 50 切分；含
  fallible/status 名单臂时 refs 加 sa_fr
  条件、含 prelude 臂时著录 sa_tmp/sa_tl 等
  局部名、零 helper 臂 flush/watch 只著录
  header/参/fallible），每批 shadow 零差再切；
  或刀五障碍清单逐项核销。字面量词法扫描刀五
  后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：http_server 臂 value/
  helper/arity 守卫/status 名单改体须同步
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

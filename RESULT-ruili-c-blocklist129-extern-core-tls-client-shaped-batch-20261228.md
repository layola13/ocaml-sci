# RESULT ruili-c 段129 extern core-link root 分批登记第九批（2026-12-28）

依据 muse relay 103383「段128入账e041db6f,
下一段自选开工。」基线
e041db6f1a6e7cc5ddb77d5b553579b30b05fc4a
（段128头，开工现读 branch/HEAD 合、tracked
干净，仅既有 untracked scratch 保留未删未
入仓），分支 ruili-c-panic-residual-design，
工作区 ~/workspace/ocaml-sci-panic-residual-design。
用户 2026-12-28 排法：分批清零后紧随刀五；
本段只做第九批，不做刀五。muse 103535
裁定的流式读入+separate units 接口、cap
不抬为段129 收口后下一段事，本段未展开。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；接口面零新增（emit_c_files_opt
签名不动，bin/ 与 lib/compile.ml 相对基线
diff 0 行，lib/emit_c.ml 仅内部登记表）；
不合并 ruili-c、不动 BEAR 分支；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）。

**结论：extern core-link 第九批 tls_client+
tls_shaped 登记闭合且切默认，默认输出与
段128 逐字节等价，闸过。** probe 复核残差
245：core-link 245 条/42 例/107 名，refs
1412，字节 42658，fallible/sa_fr 0，
anchored 全 true，extra refs 每条恰 1
（全单 helper value 形）。段123 建议的 fs
余 42 名已不存在（fs 仅 1 条），如实更正。
定批 sa_std_tls 切分第一刀：tls_client
11 名 + tls_shaped 14 名 = 25 臂，语料
27 条/2 例/25 名（client 11/1/11 refs62
字节2221，shaped 16/2/14 refs90 字节2693），
refs 公式（SA_CORE_LINK + 自名 + helper +
每参 sa_p<i> + sa_fallible iff
fallible-or-status + sa_fr iff status）27/27
exact，shadow 真零差。切后 fam_aligned
94361→94388/94606（99.8%），fam_uncovered
245→218，named 59023→59050，declared/
families/entries 各 +27，ref_edges 双侧
各 +152，fine_anchored 94606/fine_derived 0
不变。tls_server 23 条留下一批。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | e041db6 | 段128头 |
| checkpoint | 0bacb46 | DESIGN：probe 245 构成/定批/验证口径 |
| shadow | 39fd80c | core_batch_refs 逐臂扩 25 名 + 独立 cut 标记 extern_core_tls_client_shaped_cut=false，shadow only（标 unproven；段116-124 批保持 cut） |
| 切默认 | 1c5368f | 翻 extern_core_tls_client_shaped_cut，tls_client/shaped 条目 verdict/refs/span 读声明，逐条目守卫回退 |
| pin | 6ae34dc | blocklist129 pin 7 名 |
| 登记+证据 | 1b55323 | change_log168、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

每提交带 relay 103383。

## probe 构成与定批

- probe 手法：段115 rest649 残差集取
  SA_CORE_LINK 581 去 sa_global 与段117-123
  批名得 245，与段128 final 合。构成
  （depth3 条/例/名）：sa_std_ssh 140/16/26、
  sa_std_tls 50/3/42、sa_std_process 11/4/5、
  sa_std_ws 9/2/9、sa_std_http2 5/1/5、
  sa_std_net 5/3/5，小名（pthread/fd/signal/
  aes/bcrypt/io/last/unicode/sha256/fs/close）
  23。基线现读复核：十一形默认 427630、
  语料 fam_aligned 94361/uncovered 245，
  与段128 final 合。
- 定批理由：sa_std_tls 切分第一刀，
  tls_client 11 语料名（connect/
  connect_config/start_tls/add_ca_file/read/
  write/close/status_json/buffer_data/len/
  free）+ tls_shaped 14 语料名（start_tls/
  read/write/close/negotiated/peer/
  session_blob/ja3/ja3_string/ja4/
  buffer_data/len/free/supported），逐臂著录
  emit_core 守卫/helper（connect 系
  oe1/of1、rw/close oe1、add_ca oi1、json
  of1_json、hello of1_hello、status/buffer
  probe 系、supported oc1_supported），全单
  helper value、无 prelude、无 status、无
  条件名。批几何 26 条单换行头、1 条双
  换行头，} 止次字节换行全合。arity 守卫
  逐臂镜像 emit_core，守卫下
  core_batch_refs=None 走 weak stub 登记
  （段115形）。
- 定批形状：每 tls_client/shaped 体一个
  extern_core 动态族，droppable []、
  root_names [sanitize 名]、refs 单行、
  unnamed_root false、group_braces 单 piece；
  ws_prefix 发射点实测前置空白 run。cut
  标记独立 extern_core_tls_client_shaped_cut，
  shadow 期段116-124 批保持 cut 不回退。
- shadow 首轮即全零差：字节零差（十一形
  44 份+语料 1452 份 md5 合基线），语料
  fam_aligned 94388 与 est27 逐条合（named
  +27、declared/families/entries +27、
  ref_edges 双侧 +152、字节 +4914）、
  fam_uncovered 218、fam 名/判定/straddle/
  declared-missing/overlap、ref 组
  missing/extra/mismatch、closure-missing、
  decl-missing 全 0、ref_fallback 0、
  ref_closure_extra_entry 1031 不变、
  span_exact=span_covered 94388、
  ws_diff/mismatch/missing/fallback 0、
  verdict/ref_from_family 记账基线值、
  span_piece_covered 27（shadow 记账）。
  无修正轮，未带差切换。十一形无本批
  条目，读数不变。

## 实施面

- lib/emit_c.ml：extern_core_tls_client_
  shaped_cut 标记；core_batch_refs 逐臂
  著录表扩 25 名（后批逐臂扩此表）；extern
  循环 core 分支按批 cut 标记 dyn_close
  （发射字节与块边界原样，守卫下/非 batch
  名原路径）。emit_c 接口与 build-c 接线
  未动（bin/ 与 lib/compile.ml 相对基线
  diff 0 行）。
- 切默认：tls_client/shaped 条目 verdict
  unit 名/判定读声明（root，段83 守卫，
  错位回退细条目判定），引用表读声明
  （段84 逐条目 superset 守卫，过期表回退
  并计数，不静默错剪），span 计族 span，
  span_from_family 94361→94388，
  span_piece_covered 0。逃生
  SA_EMIT_C_BLOCKLIST=0 回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+
  族对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist129 pin 7 名
  （client connect/add_ca_file/status_json+
  shaped start_tls/negotiated_json/hello_ja3/
  supported 程序，extern_core 声明逐字核
  aligned 307/uncovered 1（aes_gcm core
  残差）/named 235/unnamed 72/families 22/
  declared 218/span 307 exact/fine_anchored
  308/derived 0/closure_extra 5、pieces 全 1、
  ws [1,2,1,1,1,1,1]；arity-fallback
  client_read 登记 weak 非 core；条件声明：
  空/aes-only/arity-fallback 程序不登记
  extern_core，且 25 名全量合成程序
  roots=25 名、aligned 324/uncovered 1/
  families 39/declared 235、ref 组差 0——
  整组 refs exact；合成 shadow/切语义
  （shaped_supported 形）、判定=文本判定、
  分账恒等、逃生独立、REPORT fam/ref 字段
  字节不变）。旧 pin 无 tls 名残差，绝对
  记账无同步。

## 测量读数

- 族/引用/锚定（语料 363 例）：fam_aligned
  94361→94388/94606（+27，named +27 至
  59050，unnamed 35338 不变），fam_uncovered
  245→218，fam_verdict_from_family=
  ref_covered=ref_from_family=
  span_from_family=span_covered=94388，
  fam_declared_names 54854→54881，
  fam_families 5677→5704，fine_anchored
  94606 不变，fine_derived 0，
  ref_closure_extra_entry 1031 不变，
  ref_fallback 0，ref_edges_source
  455734→455886、text_sa 279678→279830
  （双侧 +152，公式 exact 的直接读数）。
- span 分账：span_covered 94361→94388/
  94606，span_exact=span_covered，
  span_piece_covered 0，span_from_family
  94361→94388，ws_diff/mismatch/missing/
  fallback 全 0。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53 全不变，
  cp_byte_eq 全真。
- shadow 双跑（切默认前，39fd80c）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全
  零差（fam 已计 extern_core 族 94388，
  verdict/ref_from_family 记账仍基线值，
  span_piece 27），字节与基线逐份同
  （十一形 44 份、语料 1452 份 md5）。非
  空白差与空白归属差均为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（e041db6 重建后抓取）：
  十一形四模式默认总量 427630、语料
  fam_uncovered 245，与段128 final 合。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32390255/shrink_only
  17620004/pool_only 32385693/默认
  17616826），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。

## 测试与门禁口径

- suite：**分段定版** 2651/0/0，非 full 一次
  定版，如实披露。口径同段128（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用
  恰覆盖一次，stdin </dev/null，门控补丁
  未入仓，test_sci.ml 还原 pin 版 md5
  5b74c64d 与 HEAD 同）：A 450+450+450+862
  =2212/0（段128 A2205 + pin 净增 7；日志
  631/631/631/1043 行 md5 9d453a81/
  1ffaca1d/234c347d/ab7e2551，A1/A2/A3 与
  段128 逐字节同，A4 含 blocklist129 7 名
  全 ok）；B 426/0（428 行 md5 c6cf2b7d 与
  段128 同）；尾 13/0（15 行 md5 e8e34230
  与段128 同）。A2 首跑 449/1，唯一失败
  emit_c core_http_client（loopback 例），
  重跑 450/0 未复现，生成 C 与基线逐字节
  同，如实记录。TMPDIR 全程落
  .tmp/blocklist129/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3 并发，
  HEAD 二进制重建复核后跑）：match345/
  mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout10，silent 0，与段128
  有效口径 match345/timeout10 同。生成 C
  与基线逐字节同，非本段回归。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 167->168（末条 blocklist129-
  extern-core-tls-client-shaped-batch，103383，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256
  4a41fea5797917472a23181e85d414149fca77467
  fb4abba56a28c16d354d2fc。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图
  后 check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness S6/T6/U6
  全 PASS（证据行 73/104/138，锚同步
  change_log168/末条 103383，segment1/2/3
  证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist129-
  evidence-20261228.jsonl 12 行（十一形双跑
  含 fam/ref/span/cp 字段+语料汇总含
  probe129 构成/pin129 读数与 sweep 定版）
  md5 e1781a531961e20fe176bc0088e87afa。
  原始基线/shadow/切后/逃生/final、语料
  双跑、suite 日志、478 sweep 在
  .tmp/blocklist129/（scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量更新：
  fam_uncovered 218 条的名/判定/引用、未
  覆盖 span 218 条细条目（extern core-link
  root 218 唯一残差，weak/header/other
  清零，fine_derived 清零）。47 类型差待
  BEAR。下一批建议待 muse 裁（不自派）：
  tls_server 23 条、sa_std_ssh 140 切分、
  process/ws/http2/net/小名组合批，逐臂扩
  core_batch_refs 表，shadow 零差再切；
  或按 muse 103535 先做流式读入+separate
  units 接口（cap 不抬）。字面量词法扫描
  刀五后仍保留，那是词法不是块边界猜测。
- 族登记维护纪律：tls_client/shaped 臂
  value/helper/arity 守卫改体须同步
  core_batch_refs；漂移时 group/closure/span
  计数先报（REPORT 字段+pin），条目自动
  回退分类器不静默错剪。ws_prefix 实测依赖
  前置空白 run 与 pp 扣除规则，前置 chunk
  形新增时 span 计数先报。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C 字节
  与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

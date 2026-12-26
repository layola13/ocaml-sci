# RESULT ruili-c 段88 逐族扩 *_present helper 族登记（core/probe/string 三族）（2026-12-27）

依据 muse relay 98926「段87入账485d11c suite2374
覆盖63.7%。裁①逐族扩present helper，段88。」
基线 485d11c14594220e9159e0b4c0cfcdbf3dbc181f
（段87头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做①逐族扩 *_present helper 族登记的
bounded 第一增量（core/probe/string 三族）；
②中型组合 http_client+http_server 续拆不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三族登记闭合且切默认，默认输出与段87
逐字节等价，闸过。** core/probe/string 三个
*_present helper 族由段86 standalone piece group
升为完整 family 登记：源侧声明定义名 166 个
（core 25/probe 43/string 98，全 droppable，
root 名空集，无名条目声明 root）+ 引用表 765 边
（101/152/512）+ 无名并集 8 边，沿段83/84
family registry 形状，不新发明登记形状。
shadow 双跑对账全零差（十一形 aligned +100、
语料 aligned 38095→43021，fam name/verdict/
straddle/declared-missing/overlap 与 ref
group/closure/decl 全 0）才切默认，带逐条目
守卫回退。切后 fam_uncovered 56511→51585，
fine_anchored 62955（66.5%）→67881（71.8%），
span_covered 60269（63.7%）不变。分账：三族
4926 条的名/判定/引用本段真正源侧化，span
段86已源侧化、本段只改记账归属（piece→family）；
shared 17248 条与未覆盖 51585 条的名/判定/引用
仍分类器派生——如实分账，不冒认刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 485d11c | 段87头 |
| checkpoint | c803de2 | 三族源侧声明+fs_cut shadow 标记（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | cb0d393 | 翻 fs_cut，三族判定/引用读声明，逐条目守卫回退；pin86/87 记账机械同步 |
| pin | f2237cc | blocklist88 pin 7 名 |
| 登记+证据 | 41d3a1e | change_log127、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist88/probe88.py，
  基线现读，复刻分类器切分/取名/判定扫源侧
  字面量与片）：*_present 变量 35 个；need_*
  六族已登记（132 名，fam 条目 38095，
  fam_uncovered 56511）。四 piece 组语料条目
  est 合计 22174，与 span_piece_covered 逐条合：
  core 25 片/6594B/25 名/101 边 occ101 est2525、
  probe 45 片/27654B/43 名/152 边 occ21 est945、
  string 104 片/38513B/98 名/512 边 occ14
  est1456、shared 539 片/190818B/287 名/1645 边
  occ32 est17248。四组全 named droppable、
  root 名 0、multi-name 片 0、paste 宏片 0、
  unnamed root 合规、与 need_* 六族及组间名
  重叠 0。余大字面量 ≥2000B 共 55 个
  1189794B、est 约 7003 条（http_client
  87209B/127 chunk/115 名 occ10 est1270、
  shared-JSON 11642B occ31 est589、task/der/
  io_time/http_server/proc est300-492、
  yaml/toml/cookie/json/regex/term/multipart/
  compress/js 语料 occ0 shadow 空转）。
- 选择理由：core+probe+string 是段86已拆片、
  span 已源侧的三族，登记只需补名/判定/引用
  声明（166 名/765 边，量级同段84 六族
  132 名/674 边），est 4926 条，语料 occ
  101/21/14 且 pin86 程序三族全触发，shadow
  非空转，一刀可闭合。shared 单族 287 名/
  1645 边/est17248、pp 片 204、变体名 2 个
  （sa_cx_fs_intern、sa_cx_fs_loud_store，
  引用须取并集），留作下一刀单族增量，
  不与本段混切。

## 实施面

- lib/emit_c.ml：新增 core_decl/probe_decl/
  string_decl（fam_name core_present/
  probe_present/string_present），声明著于
  发射字面量旁的源码，不是运行时从分类器
  结果反推；三族发射由 emit_pieces 改
  emit_family_pieces，片与 span 登记段86原样。
- shadow 机制：family_span 新增 fs_cut 标记，
  emit_family_pieces 可选参数 cut（默认 true，
  need_* 六族不变）。checkpoint 三族
  cut=false：family_align 与 ref-group 对账
  计数计三族，但 verdict unit 名/判定、引用表、
  anchored 记账、constpool 归属保持登记前
  语义，span 仍计 piece-group（span_piece
  记账不变）；错位条目在未切族内仍保片 span。
  切默认即翻三处 cut 标记。pin 合成
  uncut/cut 形证 shadow 与切语义。
- 切默认：三族对齐条目的 verdict unit 名/判定
  读声明（段83 守卫：错位条目回退细条目判定），
  引用表读声明表（段84 逐条目超集守卫：
  分类器可命名 unit 的引用不在表内则回退
  分类器引用并计数——表过期只多留或回退，
  不静默错剪），span 计 family span，
  constpool 三族 span 内归属须经对齐覆盖
  条目（族内无对齐覆盖保守 Gap，段83 口径）。
  逃生 SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist88 pin 7 名
  （三族全触发对齐零错位且 verdict/ref/span
  全读声明、decl 完整 25/43/98 名与
  101/152/512 边及九族名两两不重叠 298、
  合成 uncut shadow/cut 语义、判定=文本判定、
  分账恒等 fine-ref_covered=fam_uncovered 与
  from_family+fallback=covered、逃生独立、
  REPORT fam/ref 字段字节不变）；pin86/87
  记账随三族升 family 机械同步（piece 组
  只剩 shared，span_piece 174→0/564→539，
  partition 检查改查三族片），合成
  family_span 五处补 fs_cut=true。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  38095→43021/94606（+4926，与 probe est
  逐条合：named +4800=25×101+43×21+98×14、
  unnamed +126=2×21+6×14、族实例
  953→1089=+101+21+14），fam_uncovered
  56511→51585，fam_name_mismatch/
  fam_verdict_mismatch/fam_straddle/
  fam_declared_missing/fam_overlap_entries/
  fam_overlap_names/fam_span_overlap **全 0**。
  十一形 aligned 1274→1374（core 25×4 形，
  probe/string 形 occ0，pin 程序全触发）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 43021（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing/extra_entry、
  ref_decl_missing 全 0）；span_covered
  60269/94606（63.7%）不变，span_piece_covered
  22174→17248（仅 shared），span_exact
  60269、ws_diff/mismatch/missing/fallback
  全 0。fine_anchored 62955（66.5%）→67881
  （71.8%，三族 4926 条全为新锚定），
  fine_derived 31651→26725（28.2%）；
  十一形 anchored +100。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。
- shadow 双跑（切默认前，c803de2）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （aligned 已计三族 43021，verdict/ref_from_
  family/anchored/span 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（485d11c 重建后抓取）：
  十一形四模式与段87 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段87 final 逐份同。
- shadow/切后/HEAD 重建 final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同（切后与 final 各一轮）。
- 双跑报告 final 复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/list_only 0、
  ws 393/22（span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，段79
  登记延续）、drop_mismatch 0、ambig 403
  chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2381/0/0，非 full 一次
  定版，如实披露。口径同段87（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+592=1942/0/0（段87 A1935+pin
  净增 7，A4 含 blocklist88 7 名全 ok；日志
  631/631/631/773 行 md5 9d453a81/1ffaca1d/
  234c347d/1a78b60c，A1-A3 与段87 逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段87 同）；尾 13/0/0（15 行 md5 e8e34230
  与段87 同）。过程披露：外层 timeout 570
  截断 seg 脚本时 A3 test 进程成孤儿自行跑完
  450/0（日志 md5 与段87 同），确认进程退出
  后 test 文件以 git checkout+pin 脚本重建
  pin 版、未重复派发，A4 单独复跑 592/0。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist88/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段83/88 同例）串行复跑
  interp/build-c/cc/C 四步 rc0 输出等，定版
  match345/mismatch0/timeout10 静默0 未解释0，
  与段87 定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 126->127（末条 blocklist88-
  present-family，98926，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  1eb19cb200ef808254559b646e43e3e922810f3f24d9
  fccf859b0c12f08ccf4b。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log127/
  末条 98926，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist88-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 1cdcbeb848326fd0f81d23816a2565e1。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist88/（scratch
  保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（43021）定义名/判定/引用/span
  四者皆源侧，shared piece-group 条目
  （17248）仅 span 源侧，余下派生面：
  fam_uncovered 51585 条的名/判定/引用、
  未覆盖 span 34337 条细条目、其余大字面量
  1143849B chunk span 切分仍文本法。下一刀
  建议待 muse 裁（不自派）：①shared 族登记
  （287 名/1645 边/est17248，fam_uncovered
  51585→34337，anchored 率再升约 18 个
  百分点，pp 204 unnamed 与变体 2 名引用
  并集为主要对账面，fs_cut shadow 机制现成）；
  ②其余大字面量 span 续拆中型组合
  （http_client 87209B/127 chunk occ10
  est1270 + http_server 49970B occ5 est375，
  或 der/task/io_time/proc 等；拆片后可再
  逐族登记，如 http_client 115 名/der 36 名）
  或未登记 present 族先拆片后登记。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 族声明维护纪律：三族字面量增删定义名时须
  同步 decl，否则对齐校验 name_mismatch/
  declared_missing/ref_group 计数先报
  （REPORT 字段+pin），判定/引用自动回退
  分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

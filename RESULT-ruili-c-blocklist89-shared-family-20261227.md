# RESULT ruili-c 段89 shared 族登记（2026-12-27）

依据 muse relay 98998「段88入账0b147088
suite2381。裁①shared族登记，段89。」
基线 0b1470880aa9806bd1565f7de16b74fd618ddf75
（段88头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做①shared 族登记；②中型组合续拆
（http_client+http_server 等）不做，刀五删
文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：shared 族登记闭合且切默认，默认输出
与段88逐字节等价，闸过。** shared
fs/proc/net/http/term 字面量由段87 standalone
piece group 升为完整 family 登记：源侧声明
定义名 287 个（全 droppable，root 名空集，
无名条目声明 root）+ 引用表 1646 边
（1645 条 sa_*/SA_* 边 + plain unit 名
_getpid 一边）+ 无名并集 18 边，沿段83/84/88
family registry 形状，不新发明登记形状。
shadow 双跑对账全零差（语料 aligned
43021→60269，fam name/verdict/straddle/
declared-missing/overlap 与 ref group/
closure-missing/decl 全 0）才切默认，带逐条目
守卫回退。切后 fam_uncovered 51585→34337，
fine_anchored 67881（71.8%）→78857（83.4%），
span_covered 60269（63.7%）不变。分账：
shared 17248 条的名/判定/引用本段真正源侧化，
span 段87已源侧化、本段只改记账归属
（piece→family）；未覆盖 34337 条的名/判定/
引用仍分类器派生——如实分账，不冒认刀五
障碍消失。无 standalone piece group 剩余。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 0b14708 | 段88头 |
| checkpoint | b04f815 | shared 源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | a994480 | 翻 fs_cut，shared 判定/引用读声明，逐条目守卫回退；_getpid 边补齐+ref-group 对账口径修正；pin87 记账机械同步 |
| pin | ff25ed0 | blocklist89 pin 7 名 |
| 登记+证据 | 962b17b | change_log128、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist89/probe89.py，
  基线现读，复刻分类器切分/取名/判定扫源侧
  字面量与片）：shared 为最后 piece 组，
  539 片/190818B、287 名/1645 条 sa_*/SA_*
  边+18 条 unnamed 并集边、语料 occ32
  est17248、十一形 occ0；全 named droppable、
  root 名 0、multi-name 片 0、paste 宏片 0、
  unnamed root 合规（含 pp 204 片）、与已登记
  九族 298 名重叠 0。变体名 2 个：
  sa_cx_fs_intern ×2（引用取并集，一变体多
  4 边）、sa_cx_fs_loud_store ×3（引用同）。
  余大字面量 ≥2000B 共 55 个 1189794B、
  est 约 7003 条（http_client 87209B/127 chunk
  occ10 est1270、shared-JSON 11642B occ31
  est589、task/der/io_time/http_server/proc
  est300-492，其余多 occ0 shadow 空转）。
- 选择理由：shared 的 span 段87已源侧化，
  本段只需补名/判定/引用声明（287 名/1646 边，
  单族量级大于段88三族合计 166 名/765 边，
  但 fs_cut shadow 机制现成、pin87 程序触发
  shared 非空转），est 17248 条一刀闭合，
  fam_uncovered 预期 51585→34337。

## 实施面

- lib/emit_c.ml：新增 shared_decl（fam_name
  shared_present），声明著于发射字面量旁的
  源码，不是运行时从分类器结果反推；shared
  发射由 emit_pieces 改 emit_family_pieces，
  片与 span 登记段87原样。无 standalone piece
  group 剩余，emit_pieces 登记器删除（构建
  warning 26 为证），piece-group 分析路径
  保留合成守卫/未来拆片。
- shadow 机制沿段88 fs_cut：checkpoint
  cut=false，family_align 与 ref-group 对账
  计数计 shared，但 verdict unit 名/判定、
  引用表、anchored 记账、constpool 归属保持
  登记前语义，span 仍计 piece-group；错位条目
  在未切族内仍保片 span。切默认即翻 cut 标记。
  pin 合成 uncut/cut 形证 shadow 与切语义。
- 切默认：shared 对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细条目
  判定），引用表读声明表（段84逐条目超集
  守卫：分类器可命名 unit 的引用不在表内则
  回退分类器引用并计数——表过期只多留或
  回退，不静默错剪），span 计 family span，
  constpool shared span 内归属须经对齐覆盖
  条目（族内无对齐覆盖保守 Gap，段83口径）。
  逃生 SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- 首切根因定位（不静默接受）：首切 ref_fallback
  32（每语料实例 1 条）、ref_from_family
  60237，字节不变。定位为
  sa_cx_net_unix_peer_cred 引用 plain unit 名
  _getpid，不在 sa_*/SA_* 声明行内，超集守卫
  正确回退。声明行补 _getpid（边 1645→1646），
  ref-group 对账声明侧同口径过滤 sa 边（plain
  边不计 group-extra）；复跑 fallback 0、
  group 全 0。pin 合成形带 _getpid 边钉住。
- test/test_sci.ml：blocklist89 pin 7 名
  （shared 全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 3 钉变体并集、decl
  完整 287 名/1646 边/18 unnamed 及十族名
  两两不重叠 585、合成 uncut shadow/cut 语义
  含 _getpid、判定=文本判定、分账恒等
  fine-ref_covered=fam_uncovered 与
  from_family+fallback=covered、逃生独立、
  REPORT fam/ref 字段字节不变）；pin87 记账随
  shared 升 family 机械同步（piece 组清零，
  span_piece 539→0，partition 检查改查
  shared_present 片）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  43021→60269/94606（+17248，与 probe est
  逐条合：named +9280=290×32、unnamed
  +7968=249×32、族实例 1089→1121=+32），
  fam_uncovered 51585→34337，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形 shared
  occ0，aligned 不变（pin 程序全触发）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 60269（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 96=3 条 verdict-unit
  边×32，sa_cx_fs_intern 变体并集预期方向，
  字节零差为证）；span_covered 60269/94606
  （63.7%）不变，span_piece_covered
  17248→0，span_exact 60269、
  ws_diff/mismatch/missing/fallback 全 0。
  fine_anchored 67881（71.8%）→78857
  （83.4%，shared 17248 条中 10976 条新锚定，
  余 6272 条段82已锚定），fine_derived
  26725→15749。constpool 候选 10456/fine
  10456/coarse 0/gap 0/入池 53/替换 267
  全不变，cp 六向差 0、cp_byte_eq 全真。
- shadow 双跑（切默认前，b04f815）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （aligned 已计 shared 60269，verdict/ref_from_
  family/anchored/span 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（0b14708 重建后抓取）：
  十一形四模式与段88 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段88 final 逐份同。
- shadow/切后/HEAD 重建 final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。
- 双跑报告 final 复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/list_only 0、
  ws 393/22（span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，段79
  登记延续）、drop_mismatch 0、ambig 403
  chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2388/0/0，非 full 一次
  定版，如实披露。口径同段88（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+599=1949/0/0（段88 A1942+pin
  净增 7，A4 含 blocklist89 7 名全 ok；日志
  631/631/631/780 行 md5 9d453a81/1ffaca1d/
  234c347d/fd95afea，A1-A3 与段88逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段88同）；
  尾 13/0/0（15 行 md5 e8e34230 与段88同）。
  无孤儿/timeout 异常（A1-A3 一轮 567.7s 内
  完成，A4 单独先行 599/0）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist89/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段83/88/89 同例）串行
  复跑 interp/build-c/cc/C 四步 rc0 输出等，
  定版 match345/mismatch0/timeout10 静默0
  未解释0，与段88定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 127->128（末条 blocklist89-
  shared-family，98998，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  d4380b1d981124ba1c0de36ae7bbdadfb6eef0f96a0
  cc9d9ee4e8de60531b2f6。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log128/
  末条 98998，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist89-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 4c79988fe871ae1d3610ba0f07568502。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist89/（scratch
  保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（60269）定义名/判定/引用/span
  四者皆源侧，无 piece-group 条目剩余，余下
  派生面：fam_uncovered 34337 条的名/判定/
  引用、未覆盖 span 34337 条细条目、其余
  大字面量 1143849B chunk span 切分仍文本法。
  下一刀建议待 muse 裁（不自派）：②其余
  大字面量 span 续拆中型组合（http_client
  87209B/127 chunk occ10 est1270 +
  http_server 49970B occ5 est375，或
  der/task/io_time/proc 等；拆片后可再逐族
  登记，如 http_client 115 名/der 36 名）
  或未登记 present 族先拆片后登记。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 族声明维护纪律：shared 字面量增删定义名时
  须同步 decl，否则对齐校验 name_mismatch/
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

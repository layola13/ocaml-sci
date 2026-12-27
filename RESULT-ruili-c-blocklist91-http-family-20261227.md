# RESULT ruili-c 段91 三组逐族登记（2026-12-27）

依据 muse relay 99306「段90入账b4306ba
suite2395 span66.0%，段91裁①三组逐族登记。」
基线 b4306ba004a805a1dc23eca60c96c24d6e893132
（段90头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做①三组逐族登记；②续拆
task/der/io_time/proc 中型 span 不做，刀五删
文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三组逐族登记闭合且切默认，默认输出
与段90逐字节等价，闸过。** shared_json
（11642B/18 片）+ http_server（49970B/74 片）+
http_client（87209B/126 片）由段90 standalone
piece group 升为完整 family 登记：源侧声明
定义名 shared_json 14/http_server 68/
http_client 115 = 197 个（全 droppable，root
名空集，无名条目声明 root）+ 引用表 63/355/
605 = 1023 边 + 无名并集 3/6/11 边，沿
段83/84/88/89 family registry 形状，不新发明
登记形状。shadow 双跑对账全零差（语料 aligned
60269→62457，fam name/verdict/straddle/
declared-missing/overlap 与 ref group/
closure-missing/decl 全 0、ref_fallback 0）才
切默认，带逐条目守卫回退。切后 fam_uncovered
34337→32149，fine_anchored 78857（83.4%）→
81045（85.7%），span_covered 62457（66.0%）
不变、span_piece_covered 2188→0。分账：三组
2188 条的名/判定/引用本段真正源侧化，span
段90已源侧化、本段只改记账归属
（piece→family）；未覆盖 32149 条的名/判定/
引用/span 仍分类器派生——如实分账，不冒认
刀五障碍消失。无 standalone piece group 剩余。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | b4306ba | 段90头 |
| checkpoint | 8f337ff | 三组源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/选择理由/预期在提交信息） |
| 切默认 | ec573d4 | 翻三组 fs_cut，判定/引用读声明，逐条目守卫回退；pin86/88/90 记账机械同步 |
| pin | 9b937e2 | blocklist91 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | 8751c97 | change_log130、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist91/probe91.py，
  基线现读，复刻分类器切分/取名/判定扫三组
  片，段90语料 escape 文本）：shared_json
  11642B/18 片 occ31（probe||json||http_client
  触发）声明 14 名/63 边/3 unnamed 并集，
  http_server 49970B/74 片 occ5 声明 68 名/
  355 边/6 unnamed，http_client 87209B/126 片
  occ10 声明 115 名/605 边/11 unnamed；合计
  197 名/1023 边、est 2188 条（558+370+1260，
  与段90 span 增量逐条合）。全 named
  droppable、root 名 0、multi-name 片 0、
  paste 宏 0、pp 0、unnamed root、plain
  unit 名边 0、与已登记十族 585 名及三组间
  重叠 0。变体名 1 个：sa_cx_jparse_value ×2
  （引用取并集，首变体多 5 条 verdict-unit
  边）。基线读数现读复核：fam_aligned 60269、
  fam_uncovered 34337、fine_anchored 78857
  （83.4%）、fine_derived 15749、span_covered
  62457（66.0%）、span_piece_covered 2188、
  ref_fallback 0、ref_closure_extra_entry 96，
  十一形与语料 1452 份 md5 合段90 final。
- 选择理由：muse 裁① exactly；三组 span
  段90已源侧化，本段只需补名/判定/引用声明
  （197 名/1023 边，量级介于段88三族
  166 名/765 边与段89 shared 287 名/1646 边
  之间），fs_cut shadow 机制现成、pin90 程序
  三组全触发非空转，est 2188 条一刀闭合，
  fam_uncovered 预期 34337→32149。

## 实施面

- lib/emit_c.ml：新增 shared_json_decl
  （fam_name shared_json）、http_server_decl
  （http_server_present）、http_client_decl
  （http_client_present），声明著于发射字面量
  旁的源码，不是运行时从分类器结果反推；
  三组发射由 emit_pieces 改 emit_family_pieces，
  片与 span 登记段90原样。无 standalone piece
  group 剩余，emit_pieces 登记器删除（构建无
  warning），piece-group 分析路径保留合成
  守卫/未来拆片。
- shadow 机制沿段88/89 fs_cut：checkpoint
  cut=false，family_align 与 ref-group 对账
  计数计三组，但 verdict unit 名/判定、引用
  表、anchored 记账、constpool 归属保持登记
  前语义，span 仍计 piece-group；错位条目在
  未切族内仍保片 span。切默认即翻 cut 标记。
  pin 合成 uncut/cut 形证 shadow 与切语义。
- 切默认：三组对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细条目
  判定），引用表读声明表（段84逐条目超集
  守卫：分类器可命名 unit 的引用不在表内则
  回退分类器引用并计数——表过期只多留或
  回退，不静默错剪），span 计 family span，
  constpool 三组 span 内归属须经对齐覆盖
  条目（族内无对齐覆盖保守 Gap，段83口径）。
  逃生 SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查 plain unit 名边（main/sys_argc/
  _getpid）三组皆 0，shadow/cut ref_fallback
  全程 0，无段89 _getpid 型补边。变体并集
  closure_extra 96→251（+155=5 边×31 实例，
  预期方向）：两变体同名、by_name 同标记，
  第二变体文本引用已含该 5 边，字节零差
  为证。
- test/test_sci.ml：blocklist91 pin 7 名
  （三组全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 8=shared 变体 3+
  shared_json 变体 5 钉住、decl 完整
  14/68/115 名与 63/355/605 边及十三族名
  两两不重叠 782、合成 uncut shadow/cut
  语义、判定=文本判定、分账恒等
  fine-ref_covered=uncovered 与
  fine-span_covered=uncovered 及
  from_family+fallback=covered、逃生独立、
  REPORT fam/ref 字段字节不变）；pin86/88/90
  记账随三组升 family 机械同步（piece 组
  清零，span_piece pin90 程序 218→0、probe
  触发 shared_json 处 18→0）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  60269→62457/94606（66.0%，+2188 与 probe
  est 逐条合：shared_json 18×31+http_server
  74×5+http_client 126×10，named +1955、
  unnamed +233，族实例 1121→1167=+46），
  fam_uncovered 34337→32149，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形三组
  occ0，aligned 不变（pin 程序全触发）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 62457（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 251=96+155，
  sa_cx_jparse_value 变体并集预期方向，字节
  零差为证）；span_covered 62457/94606
  （66.0%）不变，span_piece_covered
  2188→0，span_exact 62457、
  ws_diff/mismatch/missing/fallback 全 0。
  fine_anchored 78857（83.4%）→81045
  （85.7%，三组 2188 条全数新锚定），
  fine_derived 15749→13561。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。
- shadow 双跑（切默认前，8f337ff）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （aligned 已计三组 62457，verdict/ref_from_
  family/anchored/span 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（b4306ba 重建后抓取）：
  十一形四模式与段90 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段90 final 逐份同。
- shadow/切后/final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同（总量逃生 32383311/shrink_only
  17618702/pool_only 32378749/默认
  17615524），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。收尾另重建 HEAD 复跑
  十一形 44 份，md5 逐份同基线（现读）。
- 双跑报告 final 复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/list_only 0、
  ws 393/22（span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，段79
  登记延续）、drop_mismatch 0、ambig 403
  chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2402/0/0，非 full 一次
  定版，如实披露。口径同段90（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+613=1963/0/0（段90 A1956+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist91 7 名全 ok；日志 631/631/631/794
  行 md5 9d453a81/1ffaca1d/234c347d/d3fb73af，
  A1-A3 与段90逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段90同）；尾 13/0/0（15 行
  md5 e8e34230 与段90同）。无抖动/tmpfs 满
  异常（TMPDIR 全程落 .tmp/blocklist91/tmpdir）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist91/tmpdir）：首扫
  match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段83/88/89/91 同例）
  串行复跑 interp/build-c/cc/C 四步 rc0 输出
  等，定版 match345/mismatch0/timeout10 静默0
  未解释0，与段90定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 129->130（末条 blocklist91-
  http-family，99306，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  f826a7e2b5950eb419a948d918342ae719f1817bf80
  8c4c26b5962546c5aa119。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log130/
  末条 99306，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist91-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 24c8d20806a8868b184b88dcf272f434。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist91/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（62457）定义名/判定/引用/span
  四者皆源侧，无 piece-group 条目剩余，余下
  派生面：fam_uncovered 32149 条的名/判定/
  引用/span、其余大字面量 995028B chunk span
  切分仍文本法。下一刀建议待 muse 裁
  （不自派）：②续拆 task/der/io_time/proc 等
  中型字面量 span（est492/456/370/296；task
  带 paste 宏+未终止片 1、io_time/proc pp 片
  多，拆前须 probe 复核；拆片后可再逐族
  登记）或未登记 present 族先拆片后登记。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 族声明维护纪律：三组字面量增删定义名时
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

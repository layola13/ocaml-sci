# RESULT ruili-c 段93 四组逐族登记（2026-12-27）

依据 muse relay 99506「段92入账6ebd7a64
span67.8%，段93四组逐族登记。」
基线 6ebd7a642877fe3113f08cece6cad7249801f186
（段92头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做 task/der/io_time/proc 四组逐族登记；
续拆 crypto/env 不做，刀五删文本解析不做
（分类器保留作 shadow/回退）；不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held（residual11/21/
24/25、inventory166/169、resweep99、ococ
hello、SAB）。

**结论：四组逐族登记闭合且切默认，默认输出
与段92逐字节等价，闸过。** der（23556B/38 片）+
io_time（11619B/74 片）+ task（32612B/185 片）+
proc（21496B/74 片）由段92 standalone piece
group 升为完整 family 登记：源侧声明定义名
der 36/io_time 17/task 81/proc 24 = 158 个
（全 droppable，root 名空集，无名条目声明
root）+ 引用表 178/82/453/135 = 848 边 +
无名并集 2/1/13/1 边，沿段83/84/88/89/91
family registry 形状，不新发明登记形状。
task paste 宏合成名先 probe 后登记（段92
披露）：22 个 SA_CX_TK_WRAP1/2/3 调用片各
定义合成对 sa_cx_tk_<name> +
sa_cx_tk_<name>_impl 且 droppable（段77
规则，any_fallback 假），两合成名均可源侧
如实声明，调用引用（合成对/宏名/参数类型）
并入两行，49 个变体名（sa_cx_tk_tls ×3
余 ×2）引用取并集——无组需部分登记，无
伪造声明。shadow 双跑对账全零差（语料
aligned 62457→64134，fam name/verdict/
straddle/declared-missing/overlap 与 ref
group/closure-missing/decl 全 0、ref_fallback
0）才切默认，带逐条目守卫回退。切后
fam_uncovered 32149→30472，fine_anchored
81045（85.7%）→82160（86.8%），span_covered
64134（67.8%）不变、span_piece_covered
1677→0。分账：四组 1677 条的名/判定/引用
本段真正源侧化，span 段92已源侧化、本段
只改记账归属（piece→family）；未覆盖 30472
条的名/判定/引用/span 仍分类器派生——如实
分账，不冒认刀五障碍消失。无 standalone
piece group 剩余。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 6ebd7a6 | 段92头 |
| checkpoint | 181b145 | 四组源侧声明+fs_cut shadow（标 unproven 先落盘，未切默认判定/引用不动；probe 证据/task paste 合成名结论/选择理由/预期在提交信息） |
| 切默认 | 843303b | 翻四组 fs_cut，判定/引用读声明，逐条目守卫回退；pin92 记账机械同步 |
| pin | ebf6e71 | blocklist93 pin 7 名（先经 suite A4 单独跑核输出） |
| 登记+证据 | ff0b487 | change_log132、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist93/probe93.py，
  基线现读，完整复刻 shrink_analyze 分类器含
  段77 paste 宏调用切分/合成名/合成引用，
  段92语料 escape 文本）：der 23556B/38 片
  occ12 声明 36 名/178 边/2 unnamed 并集，
  io_time 11619B/74 片 occ5 声明 17 名/82 边/
  1 unnamed，task 32612B/185 片 occ3（十一形
  th1/ta1/detach 3）声明 81 名/453 边/13
  unnamed，proc 21496B/74 片 occ4 声明 24 名/
  135 边/1 unnamed；合计 158 名/848 边、est
  1677 条（456+370+555+296，named 940/
  unnamed 737）。全 named droppable、root 名
  0、unnamed root、与已登记十三族 782 名及
  四组间重叠 0。plain unit 边：proc
  sa_cx_proc_id_field→_getpid、task unnamed
  并集 _getpid，均已声明，无其他非 sa_/SA_
  边。pp 片 io_time 54/task 62/proc 32。
  基线读数现读复核：fam_aligned 62457、
  fam_uncovered 32149、fine_anchored 81045
  （85.7%）、fine_derived 13561、span_covered
  64134（67.8%）、span_piece_covered 1677、
  ref_fallback 0、ref_closure_extra_entry 251，
  十一形与语料 1452 份 md5 合段92 final。
- task paste 合成名 probe 结论（期望写进
  checkpoint 提交信息）：22 个调用片为
  multi-name 片，合成对两名皆 droppable；
  _impl 名另有显式定义片、wrapper 名另有
  原型片，49 变体名引用取并集，预期
  closure_extra 方向增大（probe 按已知 unit
  集估 181/task 实例，实测 260/实例，全文本
  unit 集更大所致，shadow 实测为准）；
  其余三组 multi-name 0、paste 0、变体 0。
- 选择理由：muse 裁四组逐族登记 exactly；
  四组 span 段92已源侧化，本段只需补名/
  判定/引用声明（158 名/848 边，量级小于
  段91三组 197 名/1023 边），fs_cut shadow
  机制现成、pin92 程序四组全触发非空转，
  est 1677 条一刀闭合，fam_uncovered 预期
  32149→30472。

## 实施面

- lib/emit_c.ml：新增 der_decl（fam_name
  der_present）、io_time_decl（io_time_present）、
  task_decl（task_present）、proc_decl
  （proc_present），声明著于发射字面量旁的
  源码，不是运行时从分类器结果反推；四组
  发射由 emit_pieces 改 emit_family_pieces，
  片与 span 登记段92原样。无 standalone piece
  group 剩余，emit_pieces 登记器删除（构建无
  warning），piece-group 分析路径保留合成
  守卫/未来拆片。
- shadow 机制沿段88/89/91 fs_cut：checkpoint
  cut=false，family_align 与 ref-group 对账
  计数计四组，但 verdict unit 名/判定、引用
  表、anchored 记账、constpool 归属保持登记
  前语义，span 仍计 piece-group；错位条目在
  未切族内仍保片 span。切默认即翻 cut 标记。
  pin 合成 uncut/cut 形证 shadow 与切语义。
- 切默认：四组对齐条目的 verdict unit 名/
  判定读声明（段83守卫：错位条目回退细条目
  判定），引用表读声明表（段84逐条目超集
  守卫：分类器可命名 unit 的引用不在表内则
  回退分类器引用并计数——表过期只多留或
  回退，不静默错剪），span 计 family span，
  constpool 四组 span 内归属须经对齐覆盖
  条目（族内无对齐覆盖保守 Gap，段83口径）。
  逃生 SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- ref fallback 根因预查（不静默接受）：probe
  先查 plain unit 名边（main/sys_argc/
  _getpid），proc 与 task-unnamed 两条
  _getpid 边已声明入表，shadow/cut
  ref_fallback 全程 0。变体/unnamed 并集
  closure_extra 251→1031（+780=260×3 task
  实例，预期方向）：同名多片 by_name 同
  标记、unnamed 并集同族共享，字节零差为证。
- test/test_sci.ml：blocklist93 pin 7 名
  （四组全触发对齐零错位且 verdict/ref/span
  全读声明、closure_extra 263=task 260+3
  钉住、decl 完整 36/17/81/24 名与
  178/82/453/135 边及十七族名两两不重叠
  940、paste 合成对行互引经 SA_CX_TK_WRAP1
  与 _getpid 边钉住、合成 uncut shadow/cut
  语义、判定=文本判定、分账恒等
  fine-ref_covered=uncovered 与
  fine-span_covered=uncovered 及
  from_family+fallback=covered、逃生独立、
  REPORT fam/ref 字段字节不变）；pin92 记账
  随四组升 family 机械同步（piece 组清零，
  span_piece pin92 程序 371→0）。既有
  pin86-91 程序不触发四组，无记账同步需要
  （suite A1/A3/B/尾日志与段92逐字节同为证）。

## 测量读数

- 族覆盖（语料 363 例）：fam_aligned
  62457→64134/94606（67.8%，+1677 与 probe
  est 逐条合：der 38×12+io_time 74×5+task
  185×3+proc 74×4，named +940、unnamed
  +737，族实例 1167→1191=+24），
  fam_uncovered 32149→30472，
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**。十一形 task
  三形 aligned +185（th1/ta1 188→373、
  detach 162→347），其余形 occ0 不变
  （pin 程序四组全触发）。
- 引用/判定/span 分账：fam_verdict_from_family
  = ref_covered = ref_from_family =
  span_from_family = 64134（ref_fallback 0，
  ref_group_missing/extra/mismatch、
  ref_closure_missing、ref_decl_missing 全 0；
  ref_closure_extra_entry 1031=251+780，task
  变体/unnamed 并集预期方向，字节零差为证）；
  span_covered 64134/94606（67.8%）不变，
  span_piece_covered 1677→0，span_exact
  64134、ws_diff/mismatch/missing/fallback
  全 0。fine_anchored 81045（85.7%）→82160
  （86.8%，四组 1677 条中 1115 条新锚定，
  余 562 条 pp 等已 anchored82），
  fine_derived 13561→12446。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。
- shadow 双跑（切默认前，181b145）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （aligned 已计四组 64134，verdict/ref_from_
  family/anchored/span 记账仍基线值），字节与
  基线逐份同（十一形 44 份、语料 1452 份
  md5）。非空白差与空白归属差均为零，
  未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（6ebd7a6 重建后抓取）：
  十一形四模式与段92 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段92 final 逐份同。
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

- suite：**分段定版** 2416/0/0，非 full 一次
  定版，如实披露。口径同段92（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+627=1977/0/0（段92 A1970+pin
  净增 7，A4 先行单独跑核 pin 输出、含
  blocklist93 7 名全 ok；日志 631/631/631/808
  行 md5 9d453a81/1ffaca1d/234c347d/425c3be8，
  A1-A3 与段92逐字节同）；B 426/0/0（428 行
  md5 c6cf2b7d 与段92同）；尾 13/0/0（15 行
  md5 e8e34230 与段92同）。抖动披露：A2 首跑
  emit_c core_http_client FAIL 449/1，干净
  复跑 450/0 定版且日志与段92逐字节同；
  A1-A3 合跑曾被外层 570s 超时截断 A3
  （test 变体已还原），A3 单独复跑 450/0；
  B 首跑被服务重启截断，单独复跑 426/0。
  TMPDIR 全程落 .tmp/blocklist93/tmpdir，
  无 tmpfs 满异常。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发，
  TMPDIR=.tmp/blocklist93/tmpdir）：首扫
  match344/mismatch1/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默1；
  抖动例 f69b45d083 clock_gettime（fails=1
  计时敏感，段92同扫该例为 match、抖动在
  29755ec96b）串行复跑 interp/build-c/cc/C
  三轮 rc0 输出等 fails=0，定版
  match345/mismatch0/timeout10 静默0 未解释0，
  与段92定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 131->132（末条 blocklist93-
  task-der-io-time-proc-family，99506，type
  改，entry_id -），layers A24/B12/C5 不变，
  registry_sha256 ecf5e70a7bc20b383b576534e
  5041783245ce4732b2800ab2728dc16e37e8920。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，锚
  同步 change_log132/末条 99506，segment
  2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist93-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/ref/span/cp 字段+语料汇总含 sweep 定版）
  md5 fcfdccf729cbaf94af0bb45ce53e21ea。原始
  基线/shadow/切后/逃生/final/verify、语料
  双跑、suite 日志在 .tmp/blocklist93/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（64134）定义名/判定/引用/span
  四者皆源侧，无 piece-group 条目剩余，余下
  派生面：fam_uncovered 30472 条的名/判定/
  引用/span、其余大字面量 905745B chunk span
  切分仍文本法。下一刀建议待 muse 裁
  （不自派）：续拆 crypto/env 等中型字面量
  span（段92 probe est256/256，拆前须 probe
  复核）后逐族登记，或未登记 present 族先
  拆片后登记。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族声明维护纪律：四组字面量增删定义名时
  须同步 decl（task 新增 WRAP 调用须同时
  声明合成对两名并同步拆片），否则对齐校验
  name_mismatch/declared_missing/ref_group
  计数先报（REPORT 字段+pin），判定/引用
  自动回退分类器不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

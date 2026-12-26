# RESULT ruili-c 段84 引用表源侧化（2026-12-27）

依据 muse relay 98591「段83入账5cbdf7e suite2346。
下一刀②引用表源侧化/逐定义拆。」基线
5cbdf7e1fa49d899a8f1aded31cbc36cf2818edc（段83头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②引用表源侧化（need_* 六族内条目的
引用表）；①逐族扩 *_present helper 族不做，
刀五删文本解析不做；不推送、不发 relay、
不改水位/memory（完工后 watch 核推回读汇报
muse）；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：引用表源侧化闭合且切默认，默认输出与
段83逐字节等价，闸过。** need_* 六族源侧声明
引用表（132 名逐名声明定义引用的 sa_*/SA_*
标识符 674 边 + 无名条目并集 8 边），shadow
双跑与文本派生引用表逐项对账全零差（组
missing/extra/mismatch、closure missing/extra、
decl_missing 全 0），切后族对齐条目 38095/94606
的 verdict unit 引用表读声明表（fallback 0，
带逐条目守卫回退）。未覆盖 56511 条引用与
chunk span 切分仍文本分类器派生——如实分账，
不冒认刀五障碍消失；fine_anchored 66.5% 口径
不变，引用表覆盖另计 40.3%。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 5cbdf7e | 段83头 |
| checkpoint | 2e21fc0 | 六族源侧引用表+shadow 对账计数+REPORT ref_* 字段（标 unproven 先落盘，默认判定不动；probe-before 证据与期望在提交信息） |
| 切默认 | aec4e39 | 族对齐条目 unit 引用表读声明表，逐条目超集守卫+计数回退 |
| pin | cf4745d | blocklist84 pin 7 名 |
| 登记+证据 | 8508e73 | change_log123、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml `family_decl` 新增 `fam_refs`
  （逐 droppable 名 → 其定义引用的 sa_*/SA_*
  标识符，条件变体 _Thread_local/__thread/普通
  三形同名取并集）与 `fam_unnamed_refs`（无名
  条目并集：registry struct 类型 5 名、fast
  packed 类型 3 名，其余四族空）。六族共 674 边
  （registry 396/frame 28/stage 27/out 104/
  checked 97/fast 22）+ 无名 8 边，目标标识符
  150 个，其中 18 个在声明名外（SA_* 宏 5、
  struct/packed 类型 8、族外定义 helper
  sa_cx_glock/sa_cx_gunlock/sa_panic/sa_sext/
  sa_next_page 5）。表著于发射字面量旁的源码，
  不是运行时从分类器结果反推。probe-before
  （.tmp/blocklist84/gen_refs.py 复刻分类器切分/
  取名扫六族字面量）：132 名全有 chunk、stray
  名 0、多名 chunk 0、声明无 chunk 0，期望
  shadow 全零差，写进 checkpoint 提交信息。
- 对账口径（`blocklist_analyze_families` shadow
  计数，REPORT ref_* 只读字段）：按（族,定义名）
  组与族无名组比分类器 sa_*/SA_* 边并集对声明
  表（ref_group_missing/extra/mismatch）；
  ref_closure_missing 计分类器引用中命名 verdict
  unit 而表缺者（任意标识符形，危险方向）；
  ref_closure_extra_entry 计表边命名 unit 而该
  条目分类器无者（变体并集效应）；
  ref_decl_missing 计对齐条目名无表行；
  ref_fallback 计切后守卫回退条目。非 sa_*/SA_*
  标识符（关键字/局部/libc 名）不入表：生成
  文本 unit 名仅 sa_*/main/sys_argc/_getpid，
  closure_missing 计数守此口径（语料 plain unit
  名仅此三者，族字面量代码中均不引用）。
- 切默认：族对齐条目的 verdict unit 引用表读
  声明表（命名条目取其名表行并集，无名取族
  无名并集），逐条目守卫：分类器引用中可命名
  unit 者（sa_*/SA_* 或 main/sys_argc/_getpid）
  不在表内则该条目回退分类器引用并计数——表
  过期只多留或回退，不静默错剪（pin 合成 stale
  形证 fallback 触发）。未对齐条目保持分类器
  引用；chunk span 仍分类器切分。逃生
  SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist84 pin 7 名（hello
  引用表覆盖=族对齐全集且对账全零、六族声明
  表完整 132 行、合成 stale 表 fallback/fresh
  表 from_family、族引用判定=文本判定、边数
  分账恒等 fine-ref_covered=fam_uncovered、
  逃生独立、REPORT ref 字段字节不变）；段83
  合成 decl 两处补新字段空表。

## 测量读数

- 引用表覆盖（语料 363 例）：ref_covered
  38095/94606 细条目（40.3%，= 族对齐全集；
  named 32255/unnamed 5840），ref_from_family
  38095，ref_fallback 0；ref_edges_source
  180568（逐条目变体并集口径）/
  ref_edges_text_sa 158650（逐条目分类器
  sa_*/SA_* 边去重口径），差为变体条目各带
  并集表；ref_group_missing/extra/mismatch、
  ref_closure_missing/extra_entry、
  ref_decl_missing **全 0**。十一形同口径
  （单跑口径 ref_covered 1274，named 1092/
  unnamed 182，边 5929/5263）全零差。
- shadow 双跑（切默认前，2e21fc0）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零，
  字节与基线逐份同（十一形 44 份、语料
  1912 份 md5）。非空白/非归属差为零，未带差
  切换。
- 锚定分账（口径同段83）：fine_anchored
  62955（66.5%）/fine_derived 31651（33.5%）
  不变——本段锚定的是引用表，另计 ref_covered
  38095（40.3%）；未覆盖 56511 条的定义名/
  判定/引用仍派生。constpool 候选 10456/
  fine 10456/coarse 0/gap 0/入池 53/替换 267
  全不变，cp 六向差 0、cp_byte_eq 全真。

## 等价证据（零字节变化）

- 改前基线现读复核（5cbdf7e 重建后抓取）：
  十一形四模式与段83 final 逐形逐模式 md5
  全同（默认总量 427630）。
- shadow/切后/HEAD 重建 final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  段83 final 逐份同（总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524），零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式 md5
  亦与基线逐份同。
- 双跑报告切后复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/list_only 0、
  ws 393/22（span 归属度量，输出差 0）、
  name_mismatch 1 例 29755ec96b（const_fill
  constructor 文本名 __attribute__ 伪影，段79
  登记延续）、drop_mismatch 0、ambig 403
  chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2353/0/0，非 full 一次
  定版，如实披露。口径同段83（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+564=1914/0/0（段83 A1907+pin
  净增 7，A4 含 blocklist84 7 名全 ok；日志
  631/631/631/745 行 md5 9d453a81/1ffaca1d/
  234c347d/8544e291，A1-A3 与段83 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段83 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段83 同）。
  过程披露：A2 首跑 core_http_client FAIL
  449/1，串行复跑 450/0 定抖动；B 首跑 /tmp
  tmpfs（512M）被历次测试 scratch 填满，
  wss bad101 No space left FAIL 且尾构建失败，
  清自有 /tmp 测试 scratch 目录后 B/尾复跑
  定版（首跑日志 suite-*-first.log 保留）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match343/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout12 静默0；
  抖动例 29755ec96b+9167d8f1f9（后者段83首扫
  为 match）串行 5s 口径复跑 interp/build-c/
  cc/C 四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，与段83
  定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 122->123（末条 blocklist84-
  family-refs，98591，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  4a31a90fb2ea6354e37f4b2a4a07b9a5264b3b5cf9
  186ba6be1650df75f07f49。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/96/138，锚同步 change_log123/
  末条 98591，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist84-
  evidence-20261227.jsonl 12 行（十一形双跑含
  ref/fam/cp 字段+语料汇总含 sweep 定版）
  md5 ecff9826cd60df45c1a3e92df0c74c94。原始
  基线/shadow/改后/逃生/final、语料双跑、
  suite 日志（含首跑失败日志）在
  .tmp/blocklist84/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（38095）定义名/判定/引用三者皆
  源侧，余下派生面：未覆盖 56511 条细条目
  （族外 prelude *_present helper 块、
  per-extern core/weak、header 等）元数据+
  引用仍分类器派生，且全域 chunk span 切分
  仍文本法（族内亦然）。下一刀建议二选一待
  muse 裁：①逐族登记扩到 *_present helper
  族（fs/net/proc 等条件块，声明+对齐+引用
  表同法，diff 中、覆盖率可测地再升）；②源
  侧逐定义拆大字面量（diff 大，直攻 span
  切分派生）。字面量词法扫描刀五后仍保留，
  那是词法不是块边界猜测。
- 族声明维护纪律：need_* 字面量增删定义名
  或引用时须同步族声明与引用表，否则对齐/
  对账计数（name_mismatch/declared_missing/
  group_missing/closure_missing，REPORT 字段+
  pin）先报，判定/引用自动回退不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

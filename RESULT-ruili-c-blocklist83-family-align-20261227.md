# RESULT ruili-c 段83 逐族登记 span 对齐校验（2026-12-27）

依据 muse relay 98472「段82入账549b797 suite2339。
下一刀②逐族登记span对齐校验。」基线
549b797dd303d93313789a28cab7947350c2ff7e（段82头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②逐族登记清单（need_* 族为单位声明
定义名/可剪性，span 靠条目对齐校验）；①源侧逐
定义拆大字面量不做，刀五删文本解析不做；不
推送、不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）；不碰 held（residual11/21/
24/25、inventory166/169、resweep99、ococ hello、
SAB）。

**结论：逐族登记闭合且切默认，默认输出与段82
逐字节等价，闸过；源锚定率 29.7%→66.5%。**
need_* 六族（registry/frame/stage/out/checked/
fast）源侧声明定义名集合与可剪性/根属性，族
发射 span 在 emit 时记录，段82细条目按 span
对齐校验：语料族条目 38095/94606 全部对齐，
错位/跨界/声明缺失/重叠全零。切后族对齐条目
判定读族声明，constpool 归属在族 span 内须经
对齐覆盖条目。族锚定的是定义名集与可剪/root
判定；chunk span 与引用表仍文本分类器派生，
未覆盖 56511 条仍派生——如实分账，不冒认
刀五障碍消失。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 549b797 | 段82头 |
| checkpoint | 2d827ec | 六族源侧声明+span 记录+对齐校验+REPORT fam_* 字段（标 unproven 先落盘，默认判定不动） |
| 切默认 | f0685e8 | 族对齐条目判定读声明、constpool 族内归属查对齐、锚定并集，逃生独立 |
| pin | e8f923d | blocklist83 pin 7 名 |
| 登记+证据 | 0037ed2 | change_log122、harness 锚、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml 族声明 `family_decl`（fam_name/
  fam_droppable_names/fam_root_names/
  fam_unnamed_root）：六族共声明 132 个 droppable
  定义名（registry 77/frame 7/stage 6/out 21/
  checked 17/fast 4），root 名空集，无名条目
  （struct 类型/pp 行/注释碎片）声明为根。
  声明著于发射字面量旁的源码，不是运行时从
  分类器结果反推；条件变体（_Thread_local/
  __thread/普通三形同名）只声明一次。
  `emit_family` 在 emit 时记录族 span
  （emit 本身不变，字节恒等）；
  `emit_c_full_blocks_families` 带出族 span 表，
  旧名 wrapper 保留。
- 对齐校验 `family_align`：细条目按首非空白
  字节归族（条目 span 带上一 chunk 尾换行）；
  对齐=恰一族包含、无非空白跨界、定义名全在
  族声明内、droppable/root 与声明类一致
  （无名须 root）。未覆盖（族外条目）、多族
  重叠条目、跨族同名声明、族 span 重叠、名
  错位、判定错位、跨界、声明名无条目
  （declared_missing）各计数，REPORT 新增
  fam_* 只读字段，不影响输出字节（pin 覆盖）。
- 切默认：`blocklist_analyze_families` 中族对齐
  条目的判定 unit 读族声明（声明名∩条目名、
  声明 droppable/root 类），未对齐条目保持
  段82细条目判定（保守回退）；引用表与 chunk
  span 仍分类器派生。constpool
  `constpool_c_blocklist_fine_families`：族 span
  内出现须经对齐覆盖条目才 Fine（pp 对齐条目
  仍 Gap），族内无对齐覆盖保守 Gap，族外
  段82归属不变，无族时段82行为精确不变；
  旧名 wrapper 保留。`emit_c_opt` 全路径带族
  （shrink/pool_only/REPORT 双跑），逃生
  SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- 锚定分账：fine_anchored 改为段82锚定类
  （pp+per-extern 主名）与族对齐条目的并集，
  REPORT 另报 fine_anchored82 与
  fam_new_anchored、fam_verdict_from_family，
  口径可对照。
- test/test_sci.ml：blocklist83 pin 7 名（hello
  族覆盖全对齐零错位、对齐校验合成错位形
  name/verdict/straddle/missing/uncovered/
  overlap 全触发证校验器非空转、族判定=文本
  判定、constpool 族归属对齐 Fine/未对齐 Gap/
  无族段82精确、锚定并集分账、逃生独立、
  REPORT fam 字段字节不变）。

## 测量读数

- 族覆盖（语料 363 例）：族 span 953 个
  （每例 0-6 族，分布 0:84/1:40/2:8/3:121/
  4:27/5:72/6:11），声明名次 29033；族条目
  38095/94606（40.3%），字节 15301352/
  30400111（50.3%，含尾换行归属）；全部对齐
  38095（named 32255/unnamed 5840），
  fam_name_mismatch/fam_verdict_mismatch/
  fam_straddle/fam_declared_missing/
  fam_overlap_entries/fam_overlap_names/
  fam_span_overlap **全 0**；未覆盖 56511 条
  为仍派生残差。十一形同口径全对齐零错位
  （hello 3 族/声明 104 名/条目 137 全对齐，
  未覆盖 65；poolshape 1 族/100 条全对齐）。
- 锚定率（口径同段82，细条目总数 94606）：
  fine_anchored 28065（29.7%）→62955（66.5%），
  fam_new_anchored 34890（named 32255+无名
  非 pp 2635），fine_derived 66541→31651
  （33.5%）。fam_verdict_from_family 38095，
  即语料判定 unit 中 38095 个读族声明。
  constpool 候选 10456/fine 10456/coarse 0/
  gap 0/入池 53/替换 267 全不变。
- shadow 双跑（切默认前，2d827ec）：十一形
  REPORT 44 行 + 语料 363 例，text_only/
  list_only 0、cp 六向差 0、cp_byte_eq 全真、
  族对齐错位全零，字节与基线逐份同。非空白/
  非归属差为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（549b797 重建后抓取）：
  十一形四模式与段82 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  总量逃生 32383311/shrink_only 17618702/
  pool_only 32378749/默认 17615524 合段82。
- 切后 + HEAD 重建 final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  语料 363 例四模式 1452 份 md5 与基线逐份
  同，零差。逃生 SA_EMIT_C_BLOCKLIST=0：
  十一形四模式 md5 亦与基线逐份同。
- 双跑报告切后复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606、coarse_delegated_shrink 0、gap_bytes
  0、text_only 0/list_only 0、ws 393/22（span
  归属度量，输出差 0）、name_mismatch 1 例
  29755ec96b（const_fill constructor 文本名
  __attribute__ 伪影，段79登记延续）、
  drop_mismatch 0、ambig 403 chunk/10694
  字节不变、coll 保留量全 0 不变。

## 测试与门禁口径

- suite：**分段定版** 2346/0/0，非 full 一次
  定版，如实披露。口径同段82（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+557=1907/0/0（段82 A1900+pin
  净增 7，A4 含 blocklist83 7 名全 ok；日志
  631/631/631/738 行 md5 9d453a81/1ffaca1d/
  234c347d/2a74314a，A1-A3 与段82 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段82 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段82 同）。
  过程披露：外层 timeout 570 截断 seg 脚本时
  A4 test 进程成孤儿自行跑完 557/0，确认进程
  退出后才继续、未重复派发，test 文件还原
  pin 版（门控变体未入仓）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段81/82 同例）串行复跑
  interp/build-c/cc/C 四步 rc0 输出等，定版
  match345/mismatch0/timeout10 静默0 未解释0，
  与段82定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 121->122（末条 blocklist83-
  family-align，98472，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  957a3aed8145c9d7b342a002be64f11eadab916871
  ca1342303832afaf36cd57。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log122/
  末条 98472，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist83-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fam/cp 字段+语料汇总含 sweep 定版）
  md5 c41b5e1ddd28c08b385a8234c91d8a77。原始
  基线/shadow/改后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist83/（scratch
  保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  派生细条目 66541→31651（33.5%），未覆盖
  56511 条是族外部分（prelude 的 *_present
  helper 块、per-extern core/weak、header 等）
  元数据仍分类器派生；且族内条目的 chunk
  span 切分与引用表仍文本法。下一刀建议
  二选一待 muse 裁：①逐族登记扩到 *_present
  helper 族（fs/net/proc 等条件块，同法声明
  +对齐，diff 中、锚定率可测地再升）；②引用
  表源侧化或源侧逐定义拆大字面量（diff 大，
  直攻 span/refs 派生）。字面量词法扫描刀五后
  仍保留，那是词法不是块边界猜测。
- 族声明维护纪律：need_* 字面量增删定义名
  时须同步族声明，否则对齐校验
  name_mismatch/declared_missing 先报（REPORT
  字段+pin），判定自动回退细条目不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

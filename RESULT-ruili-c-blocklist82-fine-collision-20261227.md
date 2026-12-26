# RESULT ruili-c 段82 emit_core 细登记 + 同名撞名测量（2026-12-27）

依据 muse relay 98370「段81入账f49dc7ed suite2332。
下一段emit_core细登记+同名撞名测量。」基线
f49dc7edcb9337948d4cdc0095c464028b92d2f3（段81头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做粗段细登记 + 同名撞名测量；不做刀五删
文本解析、不全量重构 C AST；不推送、不发 relay、
不改水位/memory（完工后 watch 核推回读汇报
muse）；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：细登记闭合且切默认，默认输出与段81逐
字节等价，闸过；撞名保守保留量实测为零。**
粗段（header/runtime_prelude/per-extern core/weak，
即 emit_core 大字面量所在面）内部多块逐 chunk
物化细登记条目（块名/定义名/依赖/可剪性/root/
kind/span）；shrink 判定读细条目、constpool
归属先查细登记，粗段委托面 shrink
94606→0 chunk、constpool 粗候选 8883→0（语料
口径）。来源如实分账：源锚定 28065 条（pp chunk
+ per-extern 登记主名定义 chunk），分类器派生
66541 条（元数据仍来自文本 chunk 分类器）——
判定面收敛了，刀五障碍（派生元数据 + chunk
切分仍文本法）没有冒认消失。同名局部/字段撞
helper 名的保守保留十一形+语料全零，不做字段
引用收紧切默认（收益零）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | f49dc7e | 段81头 |
| checkpoint | a5a303f | 细登记物化+撞名反事实测量+REPORT fine/coll 字段（标 unproven 先落盘，默认判定不动） |
| 切默认 | 28087b8 | shrink 判定读细条目、constpool 归属查细登记，逃生独立 |
| pin | 8be512e | blocklist82 pin 7 名 + 字段定义出现计 field 类 |
| 登记+证据 | b616c13 | change_log121、harness 锚、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml `blocklist_analyze`：粗段 chunk
  逐条物化 `bla_fine_entries`（bname/bnames/
  bdeps=sc_refs/bdroppable/broot/span=chunk 发射
  span 含上一 chunk 尾换行/bkind 按首词与花括号
  派生 pp/type/decl/func/untagged/bcoarse=false），
  并计来源 `bla_fine_anchored/derived`：锚定=
  pp chunk 或定义名含 per-extern 粗块登记主名，
  其余派生。shrink verdict unit 对粗源 chunk 读
  细条目字段（名/可剪/root/依赖），发射仍整
  chunk span，尾换行归属不变。
- constpool：`constpool_c_blocklist_fine ~map
  ~fine` 归属先查细登记（二分查覆盖条目）：
  pp 细条目保守 Gap（字面量词法本就跳 pp 行）、
  其余细条目 Fine、无覆盖细条目的粗块才残差
  Coarse、gap/Untagged 保留；旧名
  `constpool_c_blocklist` 作 ~fine:[] wrapper
  保留（段81 pin 不改）。`shrink_c_blocklist_
  map_fine` 带出细条目，旧名 wrapper 保留。
  `emit_c_opt`：shrink 开走细条目；shrink 关+
  pool 开时对全文本跑 blocklist_analyze 取细
  条目（该模式多一次 O(n) 分析，如实披露）；
  逃生 SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记，
  三逃生各自独立不变。
- 撞名测量 `collision_measure`（REPORT 只读，
  不进默认判定）：剥注释/字面量后扫定义名出现，
  分类字段访问（.name/->name）、类型 chunk 内
  字段定义、同名局部/参数声明遮蔽（声明点及
  其后出现，声明前出现仍真实引用；声明识别为
  披露的启发式：前 token 标识符非控制关键字 +
  后字符 ;,=[) 之一）；反事实闭包两口径（仅
  字段 / 字段+局部）移除「全部出现皆撞名」的
  chunk 引用，粘贴合成引用无文本出现永不移除、
  chunk 自身定义名永不移除；可剪且真实可达而
  反事实不可达的 chunk/字节即撞名保守保留量。
  REPORT 新增 fine_*/coarse_delegated_shrink/
  coll_* 只读字段，不影响输出字节（pin 覆盖）。
- test/test_sci.ml：blocklist82 pin 7 名（细
  登记覆盖+来源分账、细判定=文本判定、constpool
  细归属、pp Gap/粗残差合成形、撞名 field 合成
  形、撞名 local 遮蔽合成形含声明前真实引用
  不误报、REPORT fine/coll 字段字节不变）。

## 测量读数

- 细登记覆盖（切前粗委托 → 切后）：语料 363
  例粗 chunk 94606/97681 全部物化细条目
  94606 条（droppable 58619/root 35987，
  fine_bytes 30400111 含尾换行归属；kind
  func 42289/pp 27416/decl 18937/untagged
  3382/type 2582）；来源 anchored 28065
  （29.7%）/derived 66541（70.3%）。shrink
  coarse_delegated 94606→0；constpool 候选
  10456 不变，cp_fine 1573→10456、cp_coarse
  8883→0、cp_gap 0、入池 53/替换 267 不变。
  十一形：细条目 2787（droppable 1750/root
  1037，anchored 846/derived 1941），cp 候选
  156 全 fine、coarse 0。
- 同名撞名：十一形 + 语料 363 例
  coll_field_occ/coll_shadow_occ/
  coll_field_names/coll_local_names/
  coll_retained_field_chunks/bytes/
  coll_retained_chunks/bytes **全 0**（占比
  0/94606 chunk、0 字节）。合成形 pin 证测量
  器非空转：字段撞名与局部遮蔽各测得保留
  1 chunk，声明前真实调用不误报。保留量为零，
  字段引用收紧（语义安全但收益零、默认路径
  加扫描）不切，挂账建议见残差。
- shadow 双跑（切默认前，a5a303f）：十一形
  REPORT 44 行 + 语料 363 例，text_only/
  list_only 0、cp 六向差 0、cp_byte_eq 全真、
  撞名全零，字节与基线逐份同。非空白/非归属
  差为零，未带差切换。

## 等价证据（零字节变化）

- 改前基线现读复核（f49dc7e 重建后抓取）：
  十一形四模式与段81 final 逐形逐模式 md5
  全同（默认总量 427630）。
- 切后 + HEAD 重建 final 复跑：十一形四模式
  44 份 md5 与基线逐份同（默认 427630）；
  478 语料 363 例四模式总量逃生 32383311/
  shrink_only 17618702/pool_only 32378749/
  默认 17615524，1452 份 md5 与段81逐份同，
  零差。逃生 SA_EMIT_C_BLOCKLIST=0：十一形
  四模式 md5 亦与基线逐份同。
- 双跑报告切后复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606（粗源计数保留）、coarse_delegated_
  shrink 0、gap_bytes 0、text_only 0/
  list_only 0、ws 393/22（span 归属度量，
  输出差 0）、name_mismatch 1 例 29755ec96b
  （const_fill constructor 文本名 __attribute__
  伪影，段79登记延续）、drop_mismatch 0、
  ambig 403 chunk/10694 字节不变。

## 测试与门禁口径

- suite：**分段定版** 2339/0/0，非 full 一次
  定版，如实披露。口径同段81（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 tracked 干净）：A
  450+450+450+550=1900/0/0（段81 A1893+pin
  净增 7，A4 含 blocklist82 7 名全 ok；日志
  631/631/631/731 行 md5 9d453a81/1ffaca1d/
  234c347d/f001f918，A1-A3 与段81 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段81 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段81 同）。
  过程披露：A4 首跑 collision_field_synthetic
  FAIL 549/1（struct 字段定义出现未计 field
  类，测量口径修后 A4 单段干净复跑 550/0；
  首跑日志留 .tmp/blocklist82/suite-a4of4-
  first.log）；外层 timeout 截断 seg 脚本时
  A4 test 进程成孤儿自行跑完，确认进程退出
  后才继续，未重复派发。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b（段81 match）串行复跑
  interp/build-c/cc/C 四步 rc0 输出等，定版
  match345/mismatch0/timeout10 静默0 未解释0，
  与段81定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 120->121（末条 blocklist82-
  fine-collision，98370，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  68b07191cf8de980e6a944ed5514a450dbbb79281
  8c3b24c95fb9e4bc881a2fc。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log121/
  末条 98370，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist82-
  evidence-20261227.jsonl 12 行（十一形双跑含
  fine/coll/cp 字段+语料汇总含 sweep 定版）
  md5 4b7dda76cf4139da2d696cc9ba13f8cf。原始
  基线/shadow/改后/逃生/final、语料双跑、
  suite 日志在 .tmp/blocklist82/（scratch
  保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  判定面粗委托已归零（shrink/constpool 两面），
  但细条目 66541/94606（70.3%）元数据仍
  分类器派生、chunk 切分本身仍文本法——删
  文本解析的实际障碍是这部分。下一刀建议
  二选一待 muse 裁：①源侧逐定义拆 prelude/
  emit_core 大字面量为逐块 emit+登记（diff
  大、机械、锚定率可测地升）；②逐族登记
  清单（need_* 族为单位声明定义名/可剪性，
  span 仍靠条目对齐校验，diff 中）。字面量
  词法扫描刀五后仍保留，那是词法不是块边界
  猜测。
- 撞名保留量实测零：字段引用收紧不切（收益
  零）；若未来语料出现 coll_retained>0，
  REPORT 字段会先报，届时再议收紧。ambig
  回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

# RESULT ruili-c 段85 源侧逐定义拆大字面量（span 切分源侧化）（2026-12-27）

依据 muse relay 98703「段84入账d9b28b5 suite2353。
下一刀②逐定义拆span。」基线
d9b28b5f31ce026b9dd06588484ad6477d152919（段84头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②源侧逐定义拆大字面量（bounded 第一
增量：need_* 六族全覆盖）；① *_present helper
族扩登记不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改水位/
memory（完工后 watch 核推回读汇报 muse）；不碰
held（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：六族 span 切分源侧化闭合且切默认，默认
输出与段84逐字节等价，闸过。** need_* 六族
字面量（68139B）按逐定义拆成 180 片源侧结构化
发射（每片发射时登记 span/边界），shadow 双跑
与文本切分逐项对账全 exact（十一形 1274/1274、
语料 38095/38095，ws_diff/mismatch/missing 全
0），切后族对齐条目 38095/94606 的 verdict unit
span、细条目 span 与发射段读源侧片登记
（span_from_family 38095，fallback 0，带逐条目
守卫回退）。全域其余大字面量与未覆盖 56511 条
细条目的 span 仍文本分类器派生——如实分账，
不冒认刀五障碍消失；fine_anchored 66.5% 口径
不变，span 源侧覆盖另计 40.3%。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d9b28b5 | 段84头 |
| checkpoint | 1e2981b | 六族拆 180 片+发射时片 span 登记+shadow 计数+REPORT span_* 字段（标 unproven 先落盘，默认 span 不动；probe 证据与期望在提交信息） |
| 切默认 | d8863ef | 族对齐条目 unit/细条目/发射段 span 读源侧片登记，逐条目 exact 守卫+计数回退 |
| pin | cbd8dfe | blocklist85 pin 7 名 |
| 登记+证据 | 140d6b6 | change_log124、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist85/probe85.py）：
  全域 91 个大字面量共 1498232B，46 个 ≥2000B
  计 1470206B，最大 unicode 235554B、shared
  190818B、yaml 98647B、http_client 87209B 等
  *_present helper 族字面量；一刀全域拆 diff
  过大（约 143 万B字面量逐定义拆），按任务面界
  做 bounded 第一增量：need_* 六族全覆盖
  （68139B，族对齐条目 38095 条的 span 全部
  源侧化），剩余 span 派生面如实分账（残差节）。
- 六族拆片（复刻分类器切分于著录时，同段84
  引用表著录法；运行时不反推）：180 片
  （registry100/frame17/stage16/out21/
  checked17/fast9），命名片 152（含条件变体
  _Thread_local/__thread/普通同名多片）、无名片
  28（pp 行/类型/注释），尾空白并入末片；
  片拼接与原字面量逐字节同（脚本断言）。

## 实施面

- lib/emit_c.ml：六族发射由单字面量
  `emit_family decl {|...|}` 改为逐片列表
  `emit_family_pieces decl [ {|片1|}; ... ]`，
  每片一定义/pp 行/类型块，前导注释与空白随
  其后定义片。`emit_family_pieces` 发射时登记
  每片 `family_piece{fp_start,fp_stop,
  fp_core_stop}` 与族前空白前缀 `fs_ws_prefix`
  （buffer 中族前紧邻空白字节数）；拼接加尾
  换行与原 `emit` 逐字节同。源侧 span 口径：
  首片以 fs_ws_prefix 向前延（空白归属随首片，
  同 chunk 约定），末片以 fp_core_stop 截尾
  空白（归下一 chunk），pp 片尾换行属本片
  （core_stop 只截末片）。
- 对账口径（`blocklist_analyze_families` shadow
  计数，REPORT span_* 只读字段）：族对齐条目
  首非空白字节所在片为其源侧片；span_covered
  计有片条目，span_exact 计源侧 span 与分类器
  chunk span 逐字节等，span_ws_diff 计仅空白
  字节差，span_mismatch 计其余差（危险方向），
  span_missing 计对齐但无片，span_from_family
  计切后 span 读源侧条目，span_fallback 计守卫
  回退条目。过程披露：shadow 首版 pp 片尾换行
  被 core_stop 误剥致 ws_diff 128 例（十一形
  口径），修为仅末片截尾后全 exact，未带差
  切换。
- 切默认：族对齐条目的 verdict unit span、细
  条目 span（constpool 归属与 aligned_starts
  随之）与 shrink 发射段读源侧片登记
  （bla_span_map 供发射查段），逐条目守卫：
  源侧 span 与 chunk span 不逐字节等
  （ws_diff/mismatch/无片）则该条目回退 chunk
  span 并计数——片切分过期只回退，不静默错剪
  （pin 合成 missing/ws-diff 形证 fallback，
  exact 形证 from_family）。未对齐条目保持
  分类器 span。逃生 SA_EMIT_C_BLOCKLIST=0 双回
  文本法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist85 pin 7 名（hello
  span 覆盖=族对齐全集且对账全零、片划分族
  span 恒等、合成 missing/ws-diff fallback 与
  exact from_family、族 span 判定=文本判定、
  分账恒等 fine-span_covered=fam_uncovered 与
  exact+ws+mismatch=covered、逃生独立、REPORT
  span 字段字节不变）；段83/84 合成 family_span
  四处补新字段空片表。

## 测量读数

- span 源侧覆盖（语料 363 例）：span_covered
  38095/94606 细条目（40.3%，= 族对齐全集；
  named 32255/unnamed 5840），span_exact
  38095，span_from_family 38095；span_ws_diff/
  span_mismatch/span_missing/span_fallback
  **全 0**。十一形同口径（单跑口径
  span_covered 1274）全 exact 零差。
- shadow 双跑（切默认前，1e2981b）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （exact=covered），字节与基线逐份同（十一形
  44 份、语料 1452 份 md5）。非空白差与空白
  归属差均为零，未带差切换。
- 锚定分账（口径同段84）：fine_anchored
  62955（66.5%）/fine_derived 31651（33.5%）
  不变——本段锚定的是 span，另计 span_covered
  38095（40.3%）；未覆盖 56511 条的定义名/
  判定/引用/span 仍派生。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。ref_* 读数全不变（ref_covered/
  from_family 38095，group/closure/decl/
  fallback 全 0）。

## 等价证据（零字节变化）

- 改前基线现读复核（d9b28b5 重建后抓取）：
  十一形四模式与段84 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段84 final 逐份同。
- shadow/切后/HEAD 重建 final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例四模式 1452 份 md5 与
  基线逐份同（总量逃生 32383311/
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

- suite：**分段定版** 2360/0/0，非 full 一次
  定版，如实披露。口径同段84（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+571=1921/0/0（段84 A1914+pin
  净增 7，A4 含 blocklist85 7 名全 ok；日志
  631/631/631/752 行 md5 9d453a81/1ffaca1d/
  234c347d/52cda27b，A1-A3 与段84 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段84 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段84 同）。
  过程披露：A2 首跑 core_http_client_ws FAIL
  449/1，串行复跑 450/0 定抖动（首跑日志
  suite-a2of4-first.log 保留）；运行环境重启
  致 A3 首跑中断、门控变体一度留在工作树，
  已还原 pin 版后 A3 串行补跑 450/0 定版。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b 串行 5s 口径复跑 interp/
  build-c/cc/C 四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，与段84
  定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 123->124（末条 blocklist85-
  family-span，98703，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  66936dd5eb1bdf8577f5faa3f4d5fab2bcb7ee63b4
  a61ec7ae095f4de2041725。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/96/138，锚同步 change_log124/
  末条 98703，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist85-
  evidence-20261227.jsonl 12 行（十一形双跑含
  span/ref/fam/cp 字段+语料汇总含 sweep 定版）
  md5 f5aa949cfa16877f8b8170c6093c108e。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志（含首跑失败日志）在
  .tmp/blocklist85/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（38095）定义名/判定/引用/span
  四者皆源侧，余下派生面：未覆盖 56511 条
  细条目（族外 prelude *_present helper 块、
  per-extern core/weak、header 等）元数据+
  引用+span 仍分类器派生，且其余大字面量
  （约 143 万B，unicode/shared/yaml/
  http_client 等 *_present 族单字面量）chunk
  span 切分仍文本法。下一刀建议二选一待 muse
  裁：①逐族登记扩到 *_present helper 族
  （声明+对齐+引用表+逐定义拆片同法，diff 中、
  覆盖率可测地再升）；②续拆其余大字面量
  span（逐字面量逐定义拆片、直攻 span 派生
  字节面，diff 大、可按字面量大小分增量）。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 片维护纪律：need_* 片增删定义或改边界时须
  同步族声明、引用表与片切分，否则对齐/对账
  计数（name_mismatch/declared_missing/
  span_mismatch/span_missing，REPORT 字段+
  pin）先报，span 自动回退不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

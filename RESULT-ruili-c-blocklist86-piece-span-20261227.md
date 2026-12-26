# RESULT ruili-c 段86 续拆其余大字面量 span（bounded 增量）（2026-12-27）

依据 muse relay 98753「段85入账472c88f suite2360。
下一刀②续拆大字面量span。」基线
472c88feb61cc11a636a3f596cd746c4025322c7（段85头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②续拆其余大字面量 span（bounded 增量：
core/probe/string 三字面量）；① *_present helper
族扩登记不做，刀五删文本解析不做（分类器保留作
shadow/回退）；不推送、不发 relay、不改水位/
memory（完工后 watch 核推回读汇报 muse）；不碰
held（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：三字面量 span 切分源侧化闭合且切默认，
默认输出与段85逐字节等价，闸过。** core/probe/
string 三大字面量（72761B）按逐定义拆成 174 片
源侧结构化发射（每片发射时登记 span/边界），
shadow 双跑与文本切分逐项对账全 exact（十一形
1374/1374、语料 43021/43021，ws_diff/mismatch/
missing 全 0），切后 span 源侧覆盖
43021/94606（45.5%，段85 38095/94606=40.3%），
span_from_source 43021、fallback 0，带逐条目
守卫回退。piece-group 条目的定义名/判定/引用
仍分类器派生（未扩 family 登记），其余大字面量
1334667B 与未覆盖 51585 条细条目的 span 仍派生
——如实分账，不冒认刀五障碍消失；
fine_anchored 66.5% 口径不变，span 源侧覆盖另计
45.5%。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 472c88f | 段85头 |
| checkpoint | e14b77c | 三字面量拆 174 片+piece_group 发射时登记+shadow 计数+REPORT span_piece_*/span_from_source 字段（标 unproven 先落盘，默认 span 不动 piece_cut=false；probe 证据/选择理由/预期/残差在提交信息） |
| 切默认 | a8e2f2c | piece-group 条目 unit/细条目/发射段 span 读源侧片登记，逐条目 exact 守卫+计数回退 |
| pin | 64e4930 | blocklist86 pin 7 名 |
| 登记+证据 | 8c4d9a0 | change_log125、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist86/probe86.py）：
  段85后余 42 个 ≥2000B 大字面量共 1407428B，
  按大小/族排序：unicode 235554B/15 片（语料
  出现 1 例）、shared（fs/proc/net/http/term
  共用）190818B/539 片（32 例）、yaml 98647B
  （0 例）、http_client 87209B（10 例）、toml
  59044B/cookie 56736B/json 50522B/regex
  45491B（皆 0 例）等 *_present 族单字面量；
  一刀全域拆 diff 过大（约 141 万B），按任务面
  界选 bounded 增量：core 6594B/25 片（101 例）
  + probe 27654B/45 片（21 例）+ string
  38513B/104 片（14 例）= 72761B/174 片，规模
  参照段85（68139B）略大；三者语料均有出现，
  shadow 非空转，pp 片仅 1/174，预期语料
  piece 条目约 4926（25×101+45×21+104×14）；
  残差大字面量 1334667B 仍派生（残差节）。
  未选理由：unicode 字节最大但仅 15 片/1 例，
  覆盖收益近零；shared 单增量 190818B 超
  bounded 界；yaml/toml/cookie/json/regex
  语料 0 例，shadow 空转。
- 三字面量拆片（复刻分类器切分于著录时，同段85
  著录法；运行时不反推）：174 片
  （core25/probe45/string104），命名片
  25+43+98=166、无名片 1+3+7=11（pp/类型/
  注释，含尾空白片合并口径差），尾空白并入
  末片；片拼接与原字面量逐字节同（脚本断言）。

## 实施面

- lib/emit_c.ml：新增独立 piece_group 登记
  （pg_name/pg_start/pg_stop/pg_pieces/
  pg_ws_prefix），三字面量发射由单字面量
  `emit {|...|}` 改为逐片列表
  `emit_pieces "core"|"probe"|"string" [ {|片1|};
  ... ]`，每片一定义/pp 行/类型块，前导注释与
  空白随其后定义片。`emit_pieces` 与段85
  `emit_family_pieces` 共享发射时片 span 登记
  逻辑（emit_pieces_record），拼接加尾换行与原
  `emit` 逐字节同；源侧 span 口径同段85（首片
  以 pg_ws_prefix 向前延、末片以 fp_core_stop
  截尾空白、pp 片尾换行属本片）。
  `emit_c_full_blocks_pieces` 返回
  (text, blocks, families, piece_groups)，旧
  `emit_c_full_blocks_families` 保留为包装；
  分析/dual/shrink/constpool-dual 以可选参数
  `~piece_groups` 透传，旧调用口径不变（段83-85
  pin 不受影响）。
- 不扩 family 登记：piece_group 不声明定义名/
  判定类/引用表，piece-group 条目的名/判定/
  引用仍分类器派生，fam_aligned/fam_uncovered/
  ref_* 读数全不变；只有 span 源侧化。
- 对账口径（`blocklist_analyze_families` shadow
  计数，REPORT span_* 只读字段）：span_covered/
  exact/ws_diff/mismatch/missing/fallback 沿段85
  字段并合计族对齐+piece-group 条目；新增
  span_piece_covered（piece-group 部分）、
  span_from_source（span 读源侧合计）、
  span_piece_from_source（其 piece-group 部分）；
  span_from_family 仍只计族对齐。条目首非空白
  字节所在片为其源侧片；族对齐优先，piece-group
  次之，不双计；pos 在组内但无片计 missing。
- 切默认：piece-group 条目的 verdict unit span、
  细条目 span（constpool 归属随之）与 shrink
  发射段读源侧片登记（bla_span_map 供发射查
  段），逐条目守卫：源侧 span 与 chunk span 不
  逐字节等（ws_diff/mismatch/无片）则该条目
  回退 chunk span 并计数——片切分过期只回退，
  不静默错剪（pin 合成 missing/ws-diff 形证
  fallback，exact 形证 piece_from_source）。
  无 home 条目保持分类器 span。逃生
  SA_EMIT_C_BLOCKLIST=0 双回文本法、
  SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist86 pin 7 名
  （core+probe+string 同触发程序 piece 覆盖
  174=全片且对账全零、片划分组 span 恒等、
  合成 missing/ws-diff fallback 与 exact
  piece_from_source、piece span 判定=文本判定、
  分账恒等 fine-span_covered=
  fam_uncovered-piece_covered 与
  from_source+fallback=covered+missing、
  逃生独立、REPORT span_piece 字段字节不变）。

## 测量读数

- span 源侧覆盖（语料 363 例）：span_covered
  43021/94606 细条目（45.5%，段85
  38095/94606=40.3%；piece 新增 4926，与
  probe 预期逐条合），span_exact 43021，
  span_from_source 43021（from_family 38095 +
  piece_from_source 4926）；span_ws_diff/
  span_mismatch/span_missing/span_fallback
  **全 0**。十一形同口径 span_covered 1374
  （piece 100=core 25 片×4 形）全 exact 零差。
  未覆盖 span 残差 51585 条（段85 56511）。
- shadow 双跑（切默认前，e14b77c）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （exact=covered），字节与基线逐份同（十一形
  44 份、语料 1452 份 md5）。非空白差与空白
  归属差均为零，未带差切换。
- 锚定分账（口径同段85）：fine_anchored
  62955（66.5%）/fine_derived 31651（33.5%）
  不变——本段锚定的是 span，另计 span_covered
  43021（45.5%）；fam_aligned 38095/
  fam_uncovered 56511 不变，piece-group 条目
  4926 条的名/判定/引用仍派生。constpool 候选
  10456/fine 10456/coarse 0/gap 0/入池 53/
  替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。ref_* 读数全不变（ref_covered/
  from_family 38095，group/closure/decl/
  fallback 全 0）。

## 等价证据（零字节变化）

- 改前基线现读复核（472c88f 重建后抓取）：
  十一形四模式与段85 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段85 final 逐份同。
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

- suite：**分段定版** 2367/0/0，非 full 一次
  定版，如实披露。口径同段85（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+578=1928/0/0（段85 A1921+pin
  净增 7，A4 含 blocklist86 7 名全 ok；日志
  631/631/631/759 行 md5 9d453a81/1ffaca1d/
  234c347d/33b04307，A1-A3 与段85 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段85 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段85 同）。
  过程披露：外层 timeout 590s 杀 A4 首跑并留
  门控变体在工作树，已还原 pin 版后 A4 串行
  补跑 578/0 定版；tail 构建首跑 ocamlopt
  I/O error（/tmp tmpfs 512M 满，suite 产物
  堆积），TMPDIR 改 .tmp/blocklist86/tmpdir
  后串行复跑 13/0 定版，首跑失败日志保留。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match344/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout11 静默0；
  抖动例 29755ec96b 串行 5s 口径复跑 interp/
  build-c/cc/C 四步 rc0 输出等，定版 match345/
  mismatch0/timeout10 静默0 未解释0，与段85
  定版口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 124->125（末条 blocklist86-
  piece-span，98753，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  a659dfd5e04cecaa5edac3e3743a059d7f6e6773e0
  ad4508833702375a924420。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log125/
  末条 98753，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist86-
  evidence-20261227.jsonl 12 行（十一形双跑含
  span/ref/fam/cp 字段+语料汇总含 sweep 定版）
  md5 e658f468760298960b9325f7288dec7d。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志（含首跑失败日志）在
  .tmp/blocklist86/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（38095）定义名/判定/引用/span
  四者皆源侧，piece-group 条目（4926）仅 span
  源侧，余下派生面：未覆盖 span 51585 条细
  条目、fam_uncovered 56511 条的名/判定/引用、
  其余大字面量 1334667B（shared 190818B/
  unicode 235554B/yaml 98647B/http_client
  87209B 等）chunk span 切分仍文本法。下一刀
  建议二选一待 muse 裁：①逐族登记扩到
  *_present helper 族（声明+对齐+引用表同法，
  直攻 fam_uncovered 56511 条名/判定/引用，
  diff 中、覆盖率可测地再升）；②续拆其余大
  字面量 span（shared 单增量 190818B/539 片、
  语料 32 例预期约 17248 条，为最大单增量但
  超本段 bounded 界；或 http_client+http_server
  等中型组合约 137KB；yaml/toml/cookie/json/
  regex 语料 0 例须配 pin 程序才有 shadow）。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 片维护纪律：core/probe/string 片增删定义或
  改边界时须同步片切分，否则对账计数
  （span_mismatch/span_missing，REPORT 字段+
  pin）先报，span 自动回退不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

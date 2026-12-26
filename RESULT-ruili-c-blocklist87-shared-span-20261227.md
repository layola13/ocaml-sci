# RESULT ruili-c 段87 续拆 shared 大字面量 span（bounded 放宽一刀）（2026-12-27）

依据 muse relay 98838「段86入账ef6a71b suite2367。
裁②续拆shared大增量，bounded放宽一刀，段87。」
基线 ef6a71b9bc9ba69f39fef718a95a9737f6499b94
（段86头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做②续拆 shared 大字面量 span（bounded
放宽一刀）；① *_present helper 族扩登记不做，
刀五删文本解析不做（分类器保留作 shadow/回退）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：shared 字面量 span 切分源侧化闭合且
切默认，默认输出与段86逐字节等价，闸过。**
shared（fs/proc/net/http_server/http_client/
term 共用）大字面量 190818B 按逐定义拆成
539 片源侧结构化发射（每片发射时登记
span/边界，piece_group 登记扩 shared 组），
shadow 双跑与文本切分逐项对账全 exact（十一形
1374/1374、语料 60269/60269，
ws_diff/mismatch/missing/fallback 全 0），切后
span 源侧覆盖 60269/94606（63.7%，段86
43021/94606=45.5%），span_from_source 60269、
fallback 0，带逐条目 exact 守卫回退。
piece-group 条目的定义名/判定/引用仍分类器
派生（未扩 family 登记），其余大字面量
1143849B 与未覆盖 34337 条细条目的 span 仍
派生——如实分账，不冒认刀五障碍消失；
fine_anchored 66.5% 口径不变，span 源侧覆盖
另计 63.7%。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ef6a71b | 段86头 |
| checkpoint | 56e12a5 | shared 拆 539 片+piece_group shared 组发射时登记+per-home shadow 守卫（标 unproven 先落盘，shared 默认 span 不动 piece_cut=false，段85/86 切保持；probe 证据/选择理由/预期/残差在提交信息） |
| 切默认 | ac1e848 | shared 条目 unit/细条目/发射段 span 读源侧片登记，逐条目 exact 守卫+计数回退 |
| pin | df616ea | blocklist87 pin 7 名 |
| 登记+证据 | 0763cee | change_log126、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## probe 与增量界定

- probe-before（.tmp/blocklist87/probe87.py，
  基线现读）：shared 字面量 190818B/539 片
  （命名 290/无名 250/pp 204，multi 0，
  unterm 仅尾片，head_ws 1/trail_ws 1），语料
  出现 32 例、十一形 0 例，预期语料 piece
  条目约 17248（539×32），为段86报告登记的
  最大单增量，原超 bounded 界，muse 98838
  明示 bounded 放宽一刀专拆此字面量；shadow
  语料非空转，pp 片 204/539 为迄今拆片中
  最高占比，对账口径同段85/86（pp 片尾换行
  属本片）。残差大字面量（段86口径
  1334667B 减 shared）1143849B 仍派生
  （残差节）：unicode 235554B/15 片 occ1、
  yaml 98647B occ0、http_client 87209B/126 片
  occ10、toml/cookie/json/regex occ0 等。
- shared 拆片（复刻分类器切分于著录时，同
  段85/86 著录法；运行时不反推）：539 片，
  命名/无名/pp 片皆登记，尾空白并入末片；
  片拼接与原字面量逐字节同（脚本断言），
  片内无 `{|`/`|}`。

## 实施面

- lib/emit_c.ml：shared 发射由单字面量
  `emit {|...|}` 改为逐片列表
  `emit_pieces "shared" [ {|片1|}; ... ]`，
  每片一定义/pp 行/类型块，前导注释与空白
  随其后定义片；`emit_pieces` 发射时登记片
  span（段86 piece_group 机制原样扩组，拼接
  加尾换行与原 `emit` 逐字节同，源侧 span
  口径同段85/86：首片以 pg_ws_prefix 向前
  延、末片以 fp_core_stop 截尾空白、pp 片尾
  换行属本片）。
- 不扩 family 登记：shared 组不声明定义名/
  判定类/引用表，shared 条目的名/判定/引用
  仍分类器派生，fam_aligned/fam_uncovered/
  ref_* 读数全不变；只有 span 源侧化。
- shadow 守卫：span_home 携带 per-home
  piece_cut 标记（族与段86三组为 true，
  checkpoint 时 shared 为 false），shadow 期
  shared 条目只对账计数、默认 span 不动；
  切默认即翻该标记为 true。对账字段沿段86
  （span_covered/exact/ws_diff/mismatch/
  missing/fallback、span_piece_covered、
  span_from_source、span_piece_from_source），
  无新字段。
- 切默认：shared 条目的 verdict unit span、
  细条目 span（constpool 归属随之）与 shrink
  发射段读源侧片登记，逐条目守卫：源侧 span
  与 chunk span 不逐字节等（ws_diff/mismatch/
  无片）则该条目回退 chunk span 并计数——片
  切分过期只回退，不静默错剪（pin 合成
  missing/ws-diff 形证 fallback，exact 形证
  piece_from_source）。无 home 条目保持分类器
  span。逃生 SA_EMIT_C_BLOCKLIST=0 双回文本
  法、SA_EMIT_C_CONSTPOOL=0 只关池、
  SA_EMIT_C_SHRINK=0 池归属查全文本细登记+族
  对齐，三逃生各自独立不变。
- test/test_sci.ml：blocklist87 pin 7 名
  （shared+core 同触发程序 piece 覆盖
  564=539+25 全片且对账全零、片划分组 span
  恒等、合成 missing/ws-diff fallback 与 exact
  piece_from_source、piece span 判定=文本判定、
  分账恒等 fine-span_covered=
  fam_uncovered-piece_covered 与
  from_source+fallback=covered+missing、
  逃生独立、REPORT span_piece 字段字节不变）。

## 测量读数

- span 源侧覆盖（语料 363 例）：span_covered
  60269/94606 细条目（63.7%，段86
  43021/94606=45.5%；shared 新增 17248，与
  probe 预期逐条合），span_exact 60269，
  span_from_source 60269（from_family 38095 +
  piece_from_source 22174）；span_ws_diff/
  span_mismatch/span_missing/span_fallback
  **全 0**。十一形同口径 span_covered 1374
  （piece 100，shared 形 occ0）全 exact 零差。
  未覆盖 span 残差 34337 条（段86 51585）。
- shadow 双跑（切默认前，56e12a5）：十一形
  REPORT 44 行 + 语料 363 例，对账计数全零差
  （exact=covered，span_from_source 仍
  43021），字节与基线逐份同（十一形 44 份、
  语料 1452 份 md5）。非空白差与空白归属差
  均为零，未带差切换。
- 锚定分账（口径同段86）：fine_anchored
  62955（66.5%）/fine_derived 31651（33.5%）
  不变——本段锚定的是 span，另计 span_covered
  60269（63.7%）；fam_aligned 38095/
  fam_uncovered 56511 不变，piece-group 条目
  22174 条的名/判定/引用仍派生。constpool
  候选 10456/fine 10456/coarse 0/gap 0/入池
  53/替换 267 全不变，cp 六向差 0、cp_byte_eq
  全真。ref_* 读数全不变（ref_covered/
  from_family 38095，group/closure/decl/
  fallback 全 0）。

## 等价证据（零字节变化）

- 改前基线现读复核（ef6a71b 重建后抓取）：
  十一形四模式与段86 final 逐形逐模式 md5
  全同（默认总量 427630）；语料 363 例四模式
  1452 份 md5 与段86 final 逐份同。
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

- suite：**分段定版** 2374/0/0，非 full 一次
  定版，如实披露。口径同段86（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版）：A
  450+450+450+585=1935/0/0（段86 A1928+pin
  净增 7，A4 含 blocklist87 7 名全 ok；日志
  631/631/631/766 行 md5 9d453a81/1ffaca1d/
  234c347d/d1b0f57e，A1-A3 与段86 逐字节
  同）；B 426/0/0（428 行 md5 c6cf2b7d 与
  段86 同）；尾 13/0/0（15 行 md5 e8e34230
  与段86 同）。过程披露：A2 首跑 447/3
  （emit_c core_http_client/_ws/_sse
  code=1 out err；生成 C 与基线逐字节同，
  非字节变更），干净串行复跑 450/0/0 且日志
  md5 与段86 同，首跑日志保留
  .tmp/blocklist87/suite-a2of4-first.log；
  pin 首版接缝缺分号构建失败一轮，修复后
  重跑（日志 build-a.log 覆盖为成功轮）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match332/cc_fail13/stub_surface2/
  timeout11 静默0，cc_fail 的 cc_err 全为
  /tmp No space left（tmpfs 512M 满，suite
  产物堆积）；TMPDIR 改 .tmp/blocklist87/
  tmpdir 后干净复跑定版 match345/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout10 静默0 未解释0，与段86 定版口径
  合。首扫日志保留 sweep-first.log。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 125->126（末条 blocklist87-
  shared-span，98838，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  13b5a1d9cd1a4b246d158ec6cad5d91c935677fd26
  bbe4169d93dff7149536a5。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log126/
  末条 98838，segment 1/2/3 证据文件已还原
  未入仓；首轮 harness 三跑死于 /tmp tmpfs
  满，TMPDIR 改后复跑全 PASS）。
- 证据：known-fork-registry-blocklist87-
  evidence-20261227.jsonl 12 行（十一形双跑含
  span/ref/fam/cp 字段+语料汇总含 sweep 定版）
  md5 9a0b164c224e5ac522cb60776d783926。原始
  基线/shadow/切后/逃生/final、语料双跑、
  suite 日志（含首跑失败日志）在
  .tmp/blocklist87/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）仍未做。障碍量更新：
  族内条目（38095）定义名/判定/引用/span
  四者皆源侧，piece-group 条目（22174）仅
  span 源侧，余下派生面：未覆盖 span 34337
  条细条目、fam_uncovered 56511 条的名/判定/
  引用、其余大字面量 1143849B（unicode
  235554B/yaml 98647B/http_client 87209B 等）
  chunk span 切分仍文本法。下一刀建议待 muse
  裁（不自派）：①逐族登记扩到 *_present
  helper 族（声明+对齐+引用表同法，直攻
  fam_uncovered 56511 条名/判定/引用，diff
  中、覆盖率可测地再升）；②续拆其余大字面量
  span 中型组合（http_client 87209B/126 片
  occ10 预期 1260 + http_server 49970B/74 片
  occ5 预期 370，合计约 137KB；或 task
  32612B/164 片 occ3+形3、der 23556B occ12
  等小组合；unicode 235554B 仅 15 片 occ1
  性价比低，yaml/toml/cookie/json/regex/term
  语料 occ0 须配 pin 程序才有 shadow）。
  字面量词法扫描刀五后仍保留，那是词法不是
  块边界猜测。
- 片维护纪律：shared 片增删定义或改边界时须
  同步片切分，否则对账计数（span_mismatch/
  span_missing，REPORT 字段+pin）先报，span
  自动回退不静默错剪。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与
  二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

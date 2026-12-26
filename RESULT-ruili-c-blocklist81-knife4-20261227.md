# RESULT ruili-c 段81 块清单刀四（2026-12-27）

依据 muse relay 98274「段80入账2f575731 suite2325。
裁定刀四constpool走清单继续，刀五删文本解析待粗段
障碍解」。基线 2f57573107854953a0eddc85971629cd93a8a2e9
（段80头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
本段只做刀四 constpool 走清单；不做刀五删文本
解析（粗段障碍未解，muse 明示待解）、不做
emit_core 细粒度登记、不全量重构；不推送、不发
relay、不改水位/memory（完工后 watch 核推回读
汇报 muse）；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：刀四闭合，默认输出与段80文本法逐字节
等价，闸过。** constpool 候选识别/作用域/保留
判定改走块清单：细段按登记归属、粗段委托文本
法（同刀三口径）、gap/Untagged 保守保留；
先 shadow 双跑对拍零差才切默认；逃生
SA_EMIT_C_BLOCKLIST=0 与 SA_EMIT_C_CONSTPOOL=0
各自独立。十一形四模式 44 份 + 478 语料 363 例
四模式 1452 份 md5 与改前基线逐份同，逃生亦同。
constpool 净省仍 0.018% 量级，不宣称体积收益。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 2f57573 | 段80头 |
| checkpoint | d98d6ca | constpool shadow 双跑+REPORT cp 字段（标 unproven 先落盘，默认仍文本池） |
| 切默认 | e5929bd | constpool 归属默认走清单，逃生独立 |
| pin | b227893 | blocklist81 pin 7 名 |
| 登记+证据 | 24fd0d6 | change_log120、harness 锚、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml：`shrink_c_blocklist` 抽
  `shrink_c_blocklist_map`，额外返回保留 chunk
  映射（out_start, full_start, length），旧名作
  wrapper 保留。`constpool_c` 抽共享
  `constpool_gen ~classify`：字面量词法扫描不变
  （注释/char/预处理行/前缀字面量排除、
  SA_CPOOL_ 撞名整池跳过、未终止字面量 bail），
  变化只在归属——classify 把出现点判为
  Fine/Coarse/Gap，Gap 不计数、不替换（保留），
  入池正收益门槛仍段77精确核算
  （saving = v*len - define_line - v*name_len > 0），
  未放松。`constpool_c` = 全 Fine 分类（文本法，
  逃生路径）；`constpool_c_blocklist ~map blocks`
  经保留 chunk 映射回全文本再查 block_entry
  登记：细段 Fine、粗段 Coarse（委托）、无登记/
  跨 chunk 或块边界/pp 块 Gap（保守保留）。
  `constpool_dual` 在规范作用域（清单 shrink 后
  文本）双跑文本法 vs 清单法，对拍候选集/入池
  集/替换点/保留集与字节。
- `emit_c_opt`：清单开时 shrink 走清单并带映射，
  constpool 走清单归属（shrink 关时映射为恒等，
  归属查全文本登记块）；`SA_EMIT_C_BLOCKLIST=0`
  逃生 shrink+constpool 双回文本法；
  `SA_EMIT_C_CONSTPOOL=0` 只关池、清单 shrink
  保留；`SA_EMIT_C_SHRINK=0` 池归属仍走清单。
  三逃生各自独立，pin+全量覆盖。
  `SA_EMIT_C_BLOCKLIST_REPORT` 双跑报告保留，
  行内合并 cp_* 字段（候选/细/粗/gap/入池/替换/
  保留与六向差+cp_byte_eq，规范作用域、四模式
  一致），只读不影响输出字节（pin 覆盖）。
- test/test_sci.ml：blocklist81 pin 7 名（默认
  清单池=文本池+dual 零差、逃生独立、gap 保守
  保留、粗段委托入池、exportonly extra_roots
  dual、正收益门槛不变细段形、REPORT cp 字段
  字节不变）。

## 等价证据（零字节变化）

- 改前基线现读复核（2f57573 重建后抓取）：
  十一形四模式与段80 final 逐形逐模式 md5 全同
  （默认总量 427630）；478 语料 363 例四模式
  总量逃生 32383311/shrink_only 17618702/
  pool_only 32378749/默认 17615524，1452 份 md5
  与段80基线全同。对得上才开工。
- shadow 双跑（切默认前，d98d6ca）：十一形
  REPORT 44 行 + 语料 363 例，候选/入池/替换
  六向差全 0、cp_byte_eq 全真。语料汇总：
  候选 10456 = 细段 1573 + 粗段委托 8883 +
  gap 0，入池 53 字面量、替换 267 点、保留
  10189。非空白/非归属差为零，未带差切换。
  粗委托占比 8883/10456 如实披露：刀四收敛的
  是归属判定面，粗段内部仍文本法（刀五障碍）。
- 切后（默认清单归属）：十一形四模式 44 份
  md5 与基线逐份同（默认 427630，HEAD 重建后
  final 复跑仍全同、report 44 行 cp 差和 0）；
  478 语料四模式总量同上，363 例×4 模式 1452
  份 md5 与改前逐份同，零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式与语料
  四模式 md5 亦与基线逐份同。
  SA_EMIT_C_CONSTPOOL=0（poolshape）：回
  shrink_only 基线字节且清单 shrink 保留；
  SA_EMIT_C_SHRINK=0：回 pool_only 基线字节。
- 双跑报告切后复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606 委托、gap_bytes 0、text_only 0/
  list_only 0、ws 393/22（span 归属度量，输出
  差 0）、name_mismatch 1 例 29755ec96b
  （const_fill constructor 文本名 __attribute__
  伪影，段79登记延续）、drop_mismatch 0；
  cp 汇总同 shadow（候选 10456/细 1573/粗
  8883/gap 0/入池 53/替换 267/差全 0）。

## 测试与门禁口径

- suite：**分段定版** 2332/0/0，非 full 一次
  定版，如实披露。口径同段80（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 tracked 干净）：A
  450+450+450+543=1893/0/0（段80 A1886+pin
  净增 7，A4 含 blocklist81 7 名全 ok；日志
  631/631/631/724 行 md5 9d453a81/1ffaca1d/
  234c347d/3b8c831e，A1-A3 与段80 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段80 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段80 同）。
  过程披露：A 首跑 A2 core_http_client FAIL
  449/1，A3/A4 因 /tmp tmpfs（512M）被历次
  suite 临时目录填满报 No space left on device
  且留孤儿 test_sci.exe 进程；确认并清理孤儿
  进程与自有 suite 临时目录后，A2/A3/A4 单段
  干净复跑 450/450/543 定版（首跑日志留
  .tmp/blocklist81/suite-a2of4-first.log 与
  suite-a3of4-diskfull.log）。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，与段80定版口径合，无抖动例需
  串行复跑。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 119->120（末条 blocklist81-knife4，
  98274，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  bf70d559ff85accbff2abb56aa95fd8b0ff9a230f6d
  9dc12117789884a67472c。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log120/
  末条 98274，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist81-
  evidence-20261227.jsonl 12 行（十一形双跑含
  cp 字段+语料汇总含 sweep 定版）md5
  268b3bd85d3d529ad6ba04bd7a2ad020。原始
  基线/shadow/改后/逃生、语料双跑、suite 日志
  在 .tmp/blocklist81/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀五（删文本解析）未做，待粗段障碍解
  （muse 98274 明示）。刀五前置委托量更新：
  shrink 粗段 94606/97681 chunk 仍文本判定，
  constpool 粗候选 8883/10456 仍委托文本法；
  emit_core 大字面量内部多块细粒度登记未做
  ——这是删文本解析的实际障碍，收益是误剪/
  误池风险收敛非字节。字面量词法扫描（注释/
  char/预处理行排除）刀五后仍需保留，那是
  词法不是块边界猜测。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- 同名局部/字段撞 helper 名保守保留量未测
  （段78登记延续）；ambig 回收上界 0.04%
  不作体积宣称；constpool 净省 0.018% 量级
  不宣称收益。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

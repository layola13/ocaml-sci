# RESULT ruili-c 段80 块清单刀三（2026-12-27）

依据 muse relay 98175「段79入账7dc0ea5e suite2319，
刀三继续」。基线 7dc0ea5ecde11ab12fde9894333783f58471adc7
（段79头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
按段78刀序③实施：shrink 判定默认切清单法。
不做刀四 constpool 走清单、不做刀五删文本解析、
不做 emit_core 细粒度登记、不全量重构；不推送、
不发 relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）。

**结论：刀三闭合，默认输出与段79文本法逐字节
等价，闸过。** 清单判定为默认（细段按登记名/
可剪/root，粗段委托文本 chunk 切分，gap 作
Untagged 根，extra_roots 显式登记）；空白归属
定版为整 chunk span 输出，ws 输出差归零；
逃生 env SA_EMIT_C_BLOCKLIST=0 回文本法；
双跑报告保留。十一形四模式 44 份 + 478 语料
363 例四模式 1452 份 md5 与改前基线逐份同，
逃生 env 亦同。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 7dc0ea5 | 段79头 |
| checkpoint | 05fa819 | 清单判定默认+逃生 env（标 unproven 先落盘） |
| pin | 542a377 | blocklist80 pin 6 名，形状/语料等价 |
| 登记+证据 | 6f7e301 | change_log119、harness 锚、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml：段79 `blocklist_dual` 的清单判定
  抽为共享 `blocklist_analyze`（units+闭包+统计，
  双跑报告与默认判定同源，不双写判定逻辑）；
  `blocklist_dual` 改为 analyze + 逐字节对拍，
  JSON 字段不变。新增 `shrink_c_blocklist`：
  按整 text-chunk span 输出，chunk 归属同双跑
  口径（首非空白字节定块；粗段/gap chunk 自成
  unit，细段 chunk 取块判定；未归属保守保留）。
  `emit_c_opt` shrink 路径默认走清单判定，
  `SA_EMIT_C_BLOCKLIST=0`（仅精确值 "0"，与
  SA_EMIT_C_SHRINK/SA_EMIT_C_BLOCKLIST_REPORT
  命名一致）回纯文本 `shrink_c` 一版。
  `SA_EMIT_C_BLOCKLIST_REPORT` 双跑报告保留
  可用，切后仍报 text/list diff，只读不影响
  输出字节（pin 覆盖）。
- 空白归属定版：chunk 带上一 chunk 尾换行，
  整 chunk span 输出即复刻文本法尾换行归属，
  默认输出与段79文本法逐字节等价（下节证据），
  无需定版新空白形。双跑报告 ws_text_only/
  ws_list_only 字段保留，仍是块 span vs chunk
  span 的归属度量（语料 393/22 不变），不是
  输出差——输出空白差为 0。
- test/test_sci.ml：blocklist80 pin 6 名（默认
  清单字节=文本字节 hello、逃生 env 文本字节
  且与默认同、空白归属 pure 逐字节、exportonly
  extra_roots 清单判定保留 sa_helper 且无
  extra_roots 时剪除、gap 无登记全保留
  Untagged 根、粗段委托计数+报告切后零 diff
  且输出不变）。

## 等价证据（零字节变化）

- 改前基线现读复核（7dc0ea5 重建后抓取）：
  十一形四模式与段79 final 逐形逐模式 md5 全同
  （默认总量 427630）；478 语料 363 例四模式
  总量逃生 32383311/shrink_only 17618702/
  pool_only 32378749/默认 17615524，与段79
  定版逐字节合，双跑 text_only 0/list_only 0。
- 改后（默认清单判定）：十一形四模式 44 份
  md5 与基线逐份同（默认 427630，HEAD 重建后
  复跑仍全同、report 44 行 diff 和 0）；478
  语料四模式总量同上，363 例×4 模式 1452 份
  md5 与改前逐份同，零差。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式与语料
  四模式 md5 亦与基线逐份同（逃生字节=段79
  基线，pin+全量双覆盖）。
- 双跑对拍切后复跑：语料汇总 blocks 4083、
  units 97677、chunks 97681、coarse_chunks
  94606 委托、gap_bytes 0、text_keep 17618702、
  list_keep 17618331、非空白 text_only 0/
  list_only 0 全 363 例，ws 393/22（span 归属
  度量，输出差 0），straddle 363，ambig
  403 块/10694B，name_mismatch 1 例
  29755ec96b（const_fill constructor 文本名
  __attribute__ 伪影，段79登记延续，登记名
  正确、块为 root、判定无差），drop_mismatch
  0；四模式 report 逐例一致。非空白判定差
  全程为零，未带差切换。

## 测试与门禁口径

- suite：**分段定版** 2325/0/0，非 full 一次
  定版，如实披露。口径同段79（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 tracked 干净）：A
  450+450+450+536=1886/0/0（段79 A1880+pin
  净增 6，A4 含 blocklist80 6 名全 ok；日志
  631/631/631/717 行 md5 9d453a81/1ffaca1d/
  234c347d/cfd3d4e0，A1-A3 与段79 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段79 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段79 同）。
  过程披露：A 首跑外层 timeout 570s 在 A4
  中途杀 seg.py，test_sci.exe 孤儿进程续跑并
  与 A4 复跑交错写同一日志（536/0 与 535/1
  两汇总并存、无 FAIL 行）；确认无残留进程后
  A4 干净复跑 536/0 定版，交错日志留
  .tmp/blocklist80/suite-a4of4-contended.log。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：
  首扫 match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0
  未解释0，与段79定版口径合，无抖动例需
  串行复跑（29755ec96b 本次首扫即 match）。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 118->119（末条 blocklist80-knife3，
  98175，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  804535284707707e3b7b56a89ed9a2f28640a7a6e3
  02252861db916c47d67776。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、generate 视图后
  check-view diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log119/
  末条 98175，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist80-
  evidence-20261227.jsonl 12 行（十一形双跑+
  语料汇总含 sweep 定版）md5
  d6663e298b21ac8c83f1fc983e61239c。原始
  基线/改后/逃生、语料双跑、suite 日志在
  .tmp/blocklist80/（scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀四（constpool 走清单）与刀五（删文本解析）
  未做，待 muse 裁。刀五前置：粗段委托量
  94606/97681 chunk 仍文本判定（header/
  runtime_prelude/per-extern core/weak 内部
  helper 名靠委托），emit_core 大字面量内部
  多块细粒度登记未做——这是删文本解析的
  实际障碍，收益是误剪风险收敛非字节。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留一版，
  刀五时随文本判定一并删。
- 同名局部/字段撞 helper 名保守保留量未测
  （段78登记延续）；ambig 回收上界 0.04%
  不作体积宣称。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

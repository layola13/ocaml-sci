# RESULT ruili-c 段79 块清单刀一+刀二合并（2026-12-26）

依据 muse relay 98037「ruili段78入账，刀一二合并
一段」。基线 392c995d686735774dc61c5ecf5b145b3eadd8c5
（段78头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
按段78 RESULT 刀序①②实施，不做刀三（shrink 切
清单判定）、不做 constpool 走清单、不删文本解析、
不全量重构 C AST；不推送、不发 relay、不改水位/
memory（完工后 watch 核推回读汇报 muse）；不碰
held（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：刀一+刀二闭合，零行为变化实测，闸过。**
清单 shadow 登记覆盖生成 C 全文（gap 0），双跑
对拍十一形+478 语料 363 例非空白 diff 全零
（text_only 0 / list_only 0），十一形四模式与
478 四模式总量逐字节同基线/段77。差异只剩已
分类三形：空白归属、边界 straddle、1 例文本
名提取伪影（见对拍节），无一藏匿。刀三切换的
前置证据齐：细段登记名/可剪性与文本判定一致
（drop_mismatch 0，name_mismatch 仅伪影 1 例）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 392c995 | 段78头 |
| checkpoint | 2b4b6f3 | 清单+双跑初版（标 unproven 先落盘） |
| 刀一+二 | ba06fde | 登记归属/ambig 口径修，pin 8 名，十一形四模式字节同基线 |
| 登记+证据 | 36000ef | change_log118、harness 锚、双跑证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml 刀一：`block_kind`
  （Pp/Type/Func/Decl/Macro_inv/Const/User_func/
  Main/Untagged）+ `block_entry {bname; bnames;
  bdeps; bdroppable; broot; bstart; bstop; bkind;
  bcoarse}`（段78 定价字段 + bcoarse 粗/细标）。
  `emit_c_full` 拆为 `emit_c_full_blocks` 返回
  (text, blocks)，原签名为其 fst。约 10 个分段
  入口 `close_seg79` 打标：header（Pp 粗）、
  runtime_prelude（Func 粗）、per-extern core/
  weak（Func 粗，名=sanitize fname，root）、
  defined 原型（Decl 细，droppable）、const
  （Const 细，droppable）、const_fill（Func 细，
  root，含 constructor 名）、sa_reg_init（Func
  细，droppable）、user 函数（User_func 细，
  exported 为 root 余 droppable）、main wrapper
  （Main 细，root）。span 首尾相接、空 span
  （跳过 extern/无 const_fill）不登记；bdeps
  登记时为空、双跑时由 span 内 chunk 引用填充
  口径（登记不猜依赖）。只登记不参与判定。
- 刀二：`shrink_c` 拆 `shrink_analyze`（chunks+
  reachable）复用文本判定；`blocklist_dual`
  清单判定=细段按登记名/可剪/root、粗段委托
  文本 chunk 切分、未登记 gap 作 Untagged 根、
  extra_roots 由 emit_c_opt 显式登记（段78
  probe 缺口在此闭合：exportonly 双跑 diff 0，
  extra_roots=2）。闭包后与文本判定逐字节比：
  text_only（清单会剪文本留，危险向）/list_only
  （清单多留，保守向）按 kind 分类，空白字节
  单列 ws_*（chunk 尾换行归属差）；另报细段
  登记名/可剪性与重叠文本 chunk 的一致性
  （name/drop mismatch+例），登记错了即使闭包
  偶合也会露。chunk 按首非空白字节归属块
  （chunk 首含上一 chunk 尾换行，不修则细段
  全体错位一格，实测修后 name_mismatch 归零）。
  env `SA_EMIT_C_BLOCKLIST_REPORT=path` 门控
  append JSON 行，只读，输出字节与 env 无关
  （pin 覆盖）。
- test/test_sci.ml：blocklist79 pin 8 名（覆盖
  相接/kind 登记/细段名与 droppable/dual hello
  零 diff/exportonly extra_roots/pure 零 diff/
  report env shadow 字节等价/四组合字节）。

## 等价证据（零行为变化）

- 十一形（hello/fib/vtable/pure/std/empty/
  exportonly/th1/ta1/detach/poolshape）四模式
  （默认双开/双逃生 --shrink=0 --constpool=0/
  shrink_only/pool_only）共 44 份 C，改后与
  基线 392c995 改前抓取逐形逐模式 md5 全同
  （默认总量 427630，hello 默认 35049/逃生
  58323 md5 1c66a424 与段77 同）；HEAD 重建后
  复跑仍全同、report 44 行 diff 和 0。
- 478 语料 363 例有 C，四模式总量：逃生
  32383311、shrink_only 17618702、pool_only
  32378749、默认双开 17615524，与段77 定版
  逐字节合（-45.60% 对逃生口径不变）。

## 双跑对拍（差异逐例分类）

- 十一形：text_only 0、list_only 0（非空白），
  gap 0、name/drop mismatch 0；ws_text_only
  1-3/形、ws_list_only 0-2/形（尾换行归属）；
  straddle 1/形；ambig（root 无名非 pp/非
  type/非注释）hello 等 1 块/24B（syscall
  原型形），th1 9/385、ta1 6/268、detach
  6/268，皆粗段委托文本判定保留。
- 478 语料 363 例汇总：blocks 4083（pp 363、
  func 1292、decl 451、const 1163、user_func
  451、main 363）、units 97677、chunks 97681
  （与段78 probe 97681 合）、coarse_chunks
  94606 委托、gap_bytes 0、text_keep 17618702
  （=shrink_only 总量）、list_keep 17618331，
  差 371=ws_text_only 393-ws_list_only 22，
  非空白 text_only 0/list_only 0 全 363 例
  无一例外；四模式 report 逐例一致。
- 差异分类（全量披露）：
  1. 空白归属 ws 393/22：chunk 尾换行在文本
     判定随 chunk 保留、在清单判定随块 span
     剪除，反之亦然；非空白判定无差，刀三
     切换时输出空白形需单独定版（登记）。
  2. straddle 363（1/例）：1 个 chunk 跨块
     边界（按首非空白归属，unit span 取 chunk
     span），判定不受影响；系尾部残片/段界
     chunk 形。
  3. name_mismatch 1 例 29755ec96b：const_fill
     细段登记名 [sa_const_ctor, sa_const_fill,
     sa_const_filled] vs 文本 chunk 名
     [__attribute__, sa_const_fill,
     sa_const_filled]——constructor 行
     `__attribute__((constructor)) static ...`
     文本函数名提取取 __attribute__，系文本
     提取伪影，登记名正确；该块 root，判定
     无差。drop_mismatch 0。
  4. ambig 403 块/10694B：与段78 probe
     774/13537 口径不同（如实披露）：本口径
     不含每例尾部 1B 残片（363）与注释块，
     余为非 static 原型等保守保留，粗段内
     委托文本判定，刀三前不回收（段78 上界
     0.04% 口径不变）。
  5. extra_roots：语料 363 例皆有 main 故
     合计 0；exportonly 形 extra_roots=2
     双跑 diff 0，段78 的 -26998 文本不可见
     缺口在清单侧已闭合。

## 测试与门禁口径

- suite：**分段定版** 2319/0/0，非 full 一次
  定版，如实披露。口径同段76/77（A=main 首段
  33 调用计数门控四段、B=31、尾=3，67 调用恰
  覆盖一次，stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 tracked 干净）：A
  450+450+450+530=1880/0/0（段77 A1872+pin
  净增 8，A4 含 blocklist79 8 名全 ok；日志
  631/631/631/711 行 md5 9d453a81/1ffaca1d/
  234c347d/1114fb40，A1-A3 与段77 逐字节同）；
  B 426/0/0（428 行 md5 c6cf2b7d 与段77 同）；
  尾 13/0/0（15 行 md5 e8e34230 与段77 同）。
  过程披露：B 首跑因 /tmp tmpfs 512M 被 suite
  scratch 填满 FAIL（No space left，tls cross
  chain asm），清自有 scratch 后 B/尾复跑过，
  非代码失败。
- 478 全扫（默认双开，corpus 475+examples 3，
  interp 对 build-c+cc，单例 5s，3 并发）：首扫
  match344/mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout11 静默0；差异 1 例
  29755ec96b（段77 同为抖动例）interp 超时，
  串行复跑 3 次 interp/C 均 rc0 stdout 同，
  定版 match345/mismatch0/timeout10 静默0
  未解释0，与段77 口径合。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 117->118（末条
  blocklist79-shadow-dual，98037，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 9b4b9788bf04d6ee1be02113daf
  33a636595d7dcbd5598808a5fce430c21018b。
  validate（--probes negative-probes）
  violations []、generate 视图后 check-view
  diffs []、gate --expect 23,0,18 --untested 0
  ok；harness S6/T6/U6 全 PASS（证据行
  73/104/138，锚同步 change_log118/末条
  98037，segment 1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist79-
  evidence-20261226.jsonl 12 行（十一形双跑+
  语料汇总含 sweep 定版）md5
  85b04d4283ad3f7007a94d99fa5e9f09。原始
  A/B、语料双跑、suite 日志在 .tmp/blocklist79/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 刀三（shrink 切清单判定）未做，待 muse 裁：
  前置证据已齐（细段名/可剪一致、双跑零差），
  切换时须定版空白归属（ws 393/22）与粗段
  委托的保留形态，逃生 env 回文本法一版
  （段78 刀序③）。constpool 走清单（④）与
  删文本解析（⑤）后置。
- emit_core 大字面量内部多块细粒度登记未做
  （粗段委托文本切分，94606/97681 chunk 仍
  文本判定）；per-extern 粗段登记名仅主名，
  内部 helper 名靠委托。细粒度化是刀三后
  收益面（误剪风险收敛），非字节收益。
- 同名局部/字段撞 helper 名保守保留量未测
  （段78 登记延续）；ambig 回收上界 0.04%
  不作体积宣称。
- held 项与 SAB 维持登记，未动。suite full
  未跑（分段定版如上披露）。

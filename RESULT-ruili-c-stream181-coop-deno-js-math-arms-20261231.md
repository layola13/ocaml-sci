# RESULT 段181 sa_coop/deno/js/math 12 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段181
（合并 SPEC181-184 四小族共12名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `a1d3b1a`
（段180 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报）

| 提交 | 内容 |
|---|---|
| `0e5fcdc` | DESIGN：盘点（无臂 662 名）、选族、红探针、字节不变证明 |
| `16c3513` | 实现：`core_batch_refs` 加 12 臂（lib/emit_c.ml +39 行） |
| `7d76c2d` | pin：blocklist181 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `2952f5c` | registry change_log 219->220 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream181-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 555 名，
**无登记臂 662 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选合并四小族全12名：sa_coop_* 全3名
finish/take_result/run_main（core_externs 967-969 行）、
sa_deno_* 全3名 btoa/atob/random_uuid（909-911 行）、
sa_js_* 全3名 make_callback/callback_poll/value_release
（917-919 行）、sa_math_* 全3名 hypot/log2/random
（365、912 行），无一已登记。helper 闭包已由既有
js/tk 族承载；12 名不在 stream145 provider/override
名单。coop_finish 共臂 task/thread 3 名未混入。
本段后无臂残余 650 名（完工 fresh 盘点：
登记臂 567 名、core-简单臂 660 含 10 特殊臂，
残余 650）。

## 登记臂

`core_batch_refs` sa_std_pidfd 臂后加 12 臂，guard
镜像 emit_core（coop 58923-59056、deno/js/math_random
58860-58896、math hypot/log2 56841-56848）：
finish `n>=0` 空引用臂 Some([],false)；take_result
`n>=1`、run_main `n>=2`、btoa/atob `n>=2`、
random_uuid `n>=0`、make_callback `n>=1`、
callback_poll `n>=3`、value_release `n>=1`、
random `n>=0` 各经对应单 helper；
**hypot `n>=2`/log2 `n>=1` 为 Some(["sa_f64"],false)，
与 SPEC184 原拟空引用臂不同**：空臂实测删去
`sa_f64` 定义（逐名 -86B、合源 -86B），生成 C 仍
调用 sa_f64 而损坏、byte-identical 门不过；登记
sa_f64 引用后逐名 md5 同基线。四小族全12名至此
全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；coop3 同形
aligned413/families12/declared226/named270/unnamed143/
ref_edges2440，deno/js/math_random7 同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921，hypot/log2 同形
aligned227/families10/declared143/named159/unnamed68/
ref_edges787。C md5 coop_finish
`83cff053805b9b84421cc86613ceacda` 16456B、take_result
`e7650199d68d7e243d1f3fd8cb1f7172` 42020B、run_main
`c1f54cc73c39819d03fbfe73187befd2` 16791B、deno_btoa
`d01a94c17db0735132f961c90cd08eca` 30774B、deno_atob
`450d54bbea7c8d34fb420b1f092b7936` 31016B、
deno_random_uuid `b7bf8df8337bedb8dd5bf5d17bb440d5`
29195B、js_make_callback
`cf9e7398c675b94930dec0b9d429f859` 9979B、
js_callback_poll `7cca4668bd76dded2cd6ad5254a3caac`
36639B、js_value_release
`8ccb9f4507dbcae7de8bdc2ba767a4ff` 9890B、math_hypot
`8d4e5851c2a092a598d69bf2ec12df33` 8933B、math_log2
`f79fc95c309dae6c896f47021232baf0` 8793B、math_random
`f3da5891ef8eec6d5ea54162d6034546` 9778B；12 名合源
aligned442/uncovered1（仅 coop_finish 一条 untagged：
12 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 12 冒称）/families13/declared249/
named293/unnamed149/ref_edges2569，C 54689B md5
`c1a84285f45d4d025f7c4eaf2db481fd`。

补臂后：逐名 uncovered0，coop3 aligned414 全/
families13/declared227/named271/unnamed143/
ref_edges2442/2444/2445，deno/js/math_random7
aligned257/families13/declared169/named185/unnamed72/
ref_edges926/926/924/925/927/925/924，hypot/log2
aligned228/families11/declared144/named160/unnamed68/
ref_edges792/791，**C md5 逐名同基线**；合源
aligned454/uncovered0/families25/declared261/
named305/unnamed149/ref_edges2619，**C md5 同基线**。
语义变化明示：12 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist181 7 检单独跑范围 2206-2212
7/0 全绿；对基线 emit_c（a1d3b1a）同范围跑
3 过/4 红（merged12_family_covers、
merged12_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段180 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段180
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段180 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream181/tmpdir`，judge
  by failing names）：A 450+450+450+1184、B 426、
  tail 13，合计 **2973 passed / 0 failed / 0 skipped**
  （基线 2966 + pin181 新增 7 = 2973 检，A4 含 7 名
  全 ok）。`emit_c core_http_client` 本轮 a2 过
  （环境 loopback flake，段178 基线复现红）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `df5ee12c`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段180）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段180 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 219->220（合并段只进一位），
  末条 stream181-merged12-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream181-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `621a975ed4147777e02c432f330960a057e0d47df1d19cdf314435075fc04fac`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 650 名（本段盘点
   662 - 本批 12；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_coop/deno/js/math 全12名登记已闭合
   （coop_finish 共臂 task/thread 3 名不在本段面）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream181/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

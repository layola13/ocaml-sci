# RESULT 段185 url/os/pthread/ee/fd 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段185
（合并 SPEC207-216 十小族共10名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `2941231`
（段184 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `7dbd411` | DESIGN：盘点（无臂 619 名）、选族、红探针、字节不变证明 |
| `17b4ca0` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +44 行） |
| `eb2c800` | pin：blocklist185 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `5ad7853` | registry change_log 223->224 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream185-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 598 名
（简单臂588 + 特殊臂10），**无登记臂 619 名**（含
`sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1，残余面远未清。选合并十小族
全10名：sa_std_url_parse（core_externs 358 行）、
os_user_info（844 行）、pthread_spawn_detached
（978 行）、ee_emit（916 行）、ee_max_listeners
（914 行）、ee_new（913 行）、ee_on（915 行）、
fd_close/fd_open/fd_read（1604 行），无一已登记
（ee 全4名、fd 全3名收官）。helper 闭包已由既有
core2/env/task/js 族承载；10 名不在 stream145
provider/override 名单。本段后无臂残余 609 名
（完工 fresh 盘点：登记臂 608 名 = 简单臂597 +
特殊臂10 + ee_emit 条件臂1，core-简单臂 620
含特殊/条件臂11，残余 609）。

## 登记臂

`core_batch_refs` ui_username 臂后加 10 臂，guard
镜像 emit_core（url_parse 56931、os_user_info
58907、pthread_spawn_detached 59190、ee_emit
59015、ee_max_listeners 59008、ee_new 59006、
ee_on 59010、fd_open/fd_read 56887、fd_close
56891）：url_parse `n>=12` 经 sa_cx_url_parse；
os_user_info `n>=0` 经 sa_cx_os_user_info；
pthread_spawn_detached `n>=2` 经
sa_cx_tk_pthread_detached；ee_emit `n>=4` 经
sa_cx_js_ee_emit + 条件 sa_f64 引用（下）；ee_new
`n>=0` 经 sa_cx_js_ee_new；ee_on `n>=4` 经
sa_cx_js_ee_on；ee_max_listeners `n>=0` 空引用臂
（常数 "10" 体）；fd_close/fd_open/fd_read `n>=0`
空引用臂（解释器常数 0/3/3 体、逐参忽略）。
5 名单 helper value、1 名 helper+条件引用、
4 名空引用、无 status 臂。规格偏差一处明示：
SPEC210 ee_emit 臂形记 Some([sa_cx_js_ee_emit],
false)，但 emit_core 体为 float_p 3，非 F64/F32
参时体调用 sa_f64，规格臂漏该引用——照规格臂
实测 ee_emit minim C -86B（13612->13526，
sa_f64 定义被丢而体仍调用，C 损坏，段181
hypot/log2 同形），故臂改参3 非 F64/F32 时加
sa_f64 的条件引用（仿 sa_fmt 臂形），补后 C md5
同基线。其余九名与 SPEC207-216 臂形一致。
十小族全10名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；url_parse
aligned287/families11/declared195/named211/
unnamed76/ref_edges1059，os_user_info
aligned292/families12/declared191/named207/
unnamed85/ref_edges1093，pthread_spawn_detached
aligned413/families12/declared226/named270/
unnamed143/ref_edges2440，ee 四名同形
aligned256/families12/declared168/named184/
unnamed72/ref_edges921，fd 三名同形
aligned226/families10/declared143/named159/
unnamed67/ref_edges787。C md5 url_parse
`8a3d2227e23d6e42a8e73b4ee00c8851` 42187B、
os_user_info `fe01bceefe1cbfad5340f3f62560e0ca`
12607B、pthread_spawn_detached
`601c551da76eafb4d751f3734193f1be` 18243B、
ee_emit `1560062da05942b9b85bed75ca26bb74`
13612B、ee_max_listeners
`b86034ec8a6947cfce29670c985624a1` 9061B、
ee_new `546b69347f7460d2adcfa4560ee55988`
10037B、ee_on `121e7a6db7a3f95235955debbcedc969`
13098B、fd_close `199ba55d4219aeaf193dea94d9056683`
8465B、fd_open `124ff957fa4a869bd2c817bbb44d319d`
8462B、fd_read `a676f98bcac408f25ef29d98f90886ca`
8462B；10 名合源 aligned566/uncovered1（仅
sa_std_url_parse 一条 untagged：10 个 body 连续
发射、细块记账只首个落 untagged 条，如实登记
不按 10 冒称）/families15/declared347/named391/
unnamed175/ref_edges3142，C 61244B md5
`4a82d8c422f2f15d15301032cab9f586`。

补臂后：逐名 uncovered0，url_parse
aligned288/families12/declared196/named212/
ref_edges1074，os_user_info
aligned293/families13/declared192/named208/
ref_edges1096，pthread_spawn_detached
aligned414/families13/declared227/named271/
ref_edges2445，ee 四名 aligned257/families13/
declared169/named185（ref_edges ee_emit 929、
ee_max_listeners 923、ee_new 924、ee_on 928），
fd 三名 aligned227/families11/declared144/
named160/ref_edges789，**C md5 逐名同基线**；
合源 aligned576/uncovered0/families25/declared357/
named401/unnamed175/ref_edges3191，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist185 7 检单独跑范围 2234-2240
7/0 全绿；对基线 emit_c（2941231）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段184 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段184
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段184 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream185/tmpdir`，judge
  by failing names）：A 450+450+450+1212、B 426、
  tail 13，合计 **3001 检**（基线 2994 + pin185 新增
  7 = 3001 检，A4 含 7 名全 ok），全绿无红名
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮均过，无 flake）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `167f786d`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段184）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段184 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 223->224（合并段只进一位），
  末条 stream185-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream185-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `fe3ca86702316f2371341cb6a4d0dd002e3b009bac32d138b88c16487c5181da`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 609 名（本段盘点
   619 - 本批 10；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. url/os/pthread/ee/fd 全10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream185/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

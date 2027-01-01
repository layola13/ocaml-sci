# RESULT 段207 fs/http2 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段206已完工推回读
（头 c3c93b6b7b5ee77f9a0c7059a5a9dd1c24a52ea6、登记臂818、
无臂残余399、suite3148分段全绿、478 mismatch0、
change_log245）。本轮只收段207
（自盘点定族承 sa_std_fs_read_dir_entries 起 residual
字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `c3c93b6`
（段206 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `22342ce` | DESIGN：盘点（无臂 399 名）、选族、红探针、字节不变证明 |
| `4a9b864` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +44 行） |
| `519587e` | pin：blocklist207 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `7f5bb88` | registry change_log 245->246 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream207-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 818 名
（简单臂801 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 399 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_fs_open_write 之后，跳过已登记特殊/
条件/三引用臂）：
sa_std_fs_read_dir_entries（1097 行）、
sa_std_fs_read_dir_json（1098 行）、
sa_std_fs_read_file（1033 行）、
sa_std_fs_read_file_base64（1035 行）、
sa_std_fs_read_link（1137 行）、
sa_std_fs_read_to_string（1034 行）、
sa_std_fs_remove（1133 行）、
sa_std_fs_try_exists（1135 行）、
sa_std_http2_constants_json（410 行）、
sa_std_http2_get_default_settings_json（411 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 389 名（完工 fresh 盘点：
登记臂 828 名 = 简单臂811 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 406 含特殊/
条件/三引用臂17，残余 389；其后首名
sa_std_http2_nghttp2_version_json）。

## 登记臂

`core_batch_refs` sa_std_fs_open_write 臂后加
10 臂，guard 镜像 emit_core
（sa_std_fs_read_dir_entries 60647、
sa_std_fs_read_dir_json 60652、
sa_std_fs_read_file 60339、
sa_std_fs_read_file_base64 60351、
sa_std_fs_read_link 60819、
sa_std_fs_read_to_string 60345、
sa_std_fs_remove 60667、
sa_std_fs_try_exists 60809、
sa_std_http2_constants_json 58104、
sa_std_http2_get_default_settings_json 58110，
均为基线行号）：
sa_std_fs_read_dir_entries `n>=4` 经
sa_cx_fs_std_read_dir；
sa_std_fs_read_dir_json `n>=4` 经
sa_cx_fs_std_read_dir；
sa_std_fs_read_file `n>=4` 经
sa_cx_fs_std_read_whole；
sa_std_fs_read_file_base64 `n>=4` 经
sa_cx_fs_std_read_whole；
sa_std_fs_read_link `n>=3` 经
sa_cx_fs_read_link；
sa_std_fs_read_to_string `n>=4` 经
sa_cx_fs_std_read_whole；
sa_std_fs_remove `n>=2` 经
sa_cx_fs_path_op；
sa_std_fs_try_exists `n>=3` 经
sa_cx_fs_exists；
sa_std_http2_constants_json `n>=1` 经
sa_cx_probe_const；
sa_std_http2_get_default_settings_json `n>=1` 经
sa_cx_probe_const。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；fs 8 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935，http2 2 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029。C md5
sa_std_fs_read_dir_entries
`8ddd195bc6e1eb8ed9f805da4f0a314b` 62281B、
sa_std_fs_read_dir_json
`bcd7c544b593462f7279a62396225dc9` 62272B、
sa_std_fs_read_file
`8da4df6bc12f991305c4b9aca8250c14` 60166B、
sa_std_fs_read_file_base64
`d80b0ca390ed1a8c4422a5f9c42a9bba` 60187B、
sa_std_fs_read_link
`030ca5197ddc8bee2aa86f896b128944` 56617B、
sa_std_fs_read_to_string
`ee3e2623d161fdfad93461eb7e6ca81f` 60181B、
sa_std_fs_remove
`de2a57fd658412f6f2922f03ab3b7c33` 49345B、
sa_std_fs_try_exists
`4b0c7a0e603ca74cfba3aa4224b190ae` 55238B、
sa_std_http2_constants_json
`3fec7d7fd43ba9902f07b15e47776591` 39593B、
sa_std_http2_get_default_settings_json
`781df2e4e6a6d76d87c3bb54b4db1c5e` 39138B；
10 名合源 aligned832/uncovered1（仅
sa_std_fs_read_dir_entries 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared491/
named511/unnamed321/ref_edges7172，
C 79781B md5
`71e87b92ceab70928eb56684266bbbe0`。

补臂后：逐名 uncovered0，fs 8 名 aligned770/
families14/declared435/named454/unnamed316
（ref_edges fs_remove 6940、
fs_read_link/fs_try_exists 6941、其余五名 6942），
http2 2 名 aligned292/families14/declared203/
named220/unnamed72/ref_edges1033，
**C md5 逐名同基线**；合源
aligned842/uncovered0/families25/declared501/
named521/unnamed321/ref_edges7232，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist207 7 检单独跑范围 2388-2394
7/0 全绿；对基线 emit_c（c3c93b6）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段206 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段206
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段206 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream207/tmpdir`，judge
  by failing names）：A 450+450+450+1366、B 426、
  tail 13，合计 **3155 检**（基线 3148 + pin207 新增
  7 = 3155 检，A4 含 7 名全 ok），**3155 全绿**，
  无环境红。偏差登记：A 整段外层 560s 超时截断 a3
  （a1/a2 已各 450 绿），test 变体残留已 git checkout
  恢复，a3/a4 以 SEG_ONLY 单跑补齐（450/1366 全绿）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `2c79fa1c`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段206）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 三例解决
  （interp/C rc0 stdout 同），
  有效口径 match348/timeout7，与段206 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 245->246（合并段只进一位），
  末条 stream207-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream207-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `97a77bb2e458afe21e454b599cf13145b2782fc3800b9943e260c3658433ff63`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 389 名（本段盘点
   399 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. fs/http2 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream207/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

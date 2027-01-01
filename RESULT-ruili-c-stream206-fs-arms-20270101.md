# RESULT 段206 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay112425
派段206；段205已完工推回读（头 b17542e、登记臂808、
无臂残余409、suite3141分段全绿、478 mismatch0、
change_log244）。本轮只收段206
（自盘点定族承 sa_std_fs_file_write_all_at 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `b17542e`
（段205 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `3ddd6ca` | DESIGN：盘点（无臂 409 名）、选族、红探针、字节不变证明 |
| `9105c9a` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +46 行） |
| `d78db3f` | pin：blocklist206 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `592beea` | registry change_log 244->245 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream206-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 808 名
（简单臂791 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 409 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_fs_file_write 之后，跳过已登记特殊/
条件/三引用臂）：
sa_std_fs_file_write_all_at（1030 行）、
sa_std_fs_file_write_at（1029 行）、
sa_std_fs_len（1032 行）、
sa_std_fs_metadata（1078 行）、
sa_std_fs_metadata_free（1080 行）、
sa_std_fs_metadata_json（1079 行）、
sa_std_fs_open_create_excl（1023 行）、
sa_std_fs_open_options（1022 行）、
sa_std_fs_open_read（1020 行）、
sa_std_fs_open_write（1021 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
9 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）；sa_std_fs_open_options 在 override 名单
（17412 行，provider 模式 only），带引号 5 处，
已有 12 名 override 名带登记臂先例，同形登记。
本段后无臂残余 399 名（完工 fresh 盘点：
登记臂 818 名 = 简单臂801 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 416 含特殊/
条件/三引用臂17，残余 399；其后首名
sa_std_fs_read_dir_entries）。

## 登记臂

`core_batch_refs` sa_std_fs_file_write 臂后加
10 臂，guard 镜像 emit_core
（sa_std_fs_file_write_all_at 60276、
sa_std_fs_file_write_at 60269、
sa_std_fs_len 60288、
sa_std_fs_metadata 60536、
sa_std_fs_metadata_free 60532、
sa_std_fs_metadata_json 60541、
sa_std_fs_open_create_excl 60234、
sa_std_fs_open_options 60227、
sa_std_fs_open_read 60217、
sa_std_fs_open_write 60222，均为基线行号）：
sa_std_fs_file_write_all_at `n>=4` 经
sa_cx_fs_std_file_write_all_at；
sa_std_fs_file_write_at `n>=4` 经
sa_cx_fs_std_file_write_at；
sa_std_fs_len `n>=3` 经
sa_cx_fs_std_len；
sa_std_fs_metadata `n>=3` 经
sa_cx_fs_std_metadata；
sa_std_fs_metadata_free `n>=1` 经
sa_cx_fs_meta_free；
sa_std_fs_metadata_json `n>=3` 经
sa_cx_fs_std_metadata；
sa_std_fs_open_create_excl `n>=3` 经
sa_cx_fs_open_create_excl；
sa_std_fs_open_options `n>=6` 经
sa_cx_fs_open_options；
sa_std_fs_open_read `n>=3` 经
sa_cx_fs_open_read；
sa_std_fs_open_write `n>=4` 经
sa_cx_fs_open_write。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_std_fs_file_write_all_at
`391016931f62fb407ef7b7d5cd527dbd` 47248B、
sa_std_fs_file_write_at
`00a2188056f9930d0042eba215dc42d4` 54851B、
sa_std_fs_len
`1c3903014367d71143a9f382e19c8733` 54567B、
sa_std_fs_metadata
`1bea4f2a89a79e9f1dd4aef280c88918` 60718B、
sa_std_fs_metadata_free
`ef561ae94eb384bf347b546940d809d6` 27121B、
sa_std_fs_metadata_json
`aa0920649aa60b78080d8a1df04c97cd` 60733B、
sa_std_fs_open_create_excl
`7e397b2bd8865997c9012dcdfe45a059` 57895B、
sa_std_fs_open_options
`4ccf46534257ba05930396170cdf9526` 58337B、
sa_std_fs_open_read
`309382adeba29ddb8511d456689fc3a7` 56484B、
sa_std_fs_open_write
`5da8c27527329d9311e933637166184b` 56688B；
10 名合源 aligned769/uncovered1（仅
sa_std_fs_file_write_all_at 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 74504B md5
`891051fefe41602c9feb100b1632293f`。

补臂后：逐名 uncovered0，10 名 aligned770/
families14/declared435/named454/unnamed316
（ref_edges fs_metadata_free 6939、
fs_len/fs_metadata/fs_metadata_json/
fs_open_create_excl/fs_open_read 6941、
file_write_all_at/file_write_at/fs_open_write
6942、fs_open_options 6944），
**C md5 逐名同基线**；合源
aligned779/uncovered0/families23/declared444/
named463/unnamed316/ref_edges6999，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist206 7 检单独跑范围 2381-2387
7/0 全绿；对基线 emit_c（b17542e）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。
偏差如实登记：pin 初版 decl_conditional 对照名
沿用段205 的 sa_std_fs_file_read_at（不在本批，
roots 过滤只留本批名）致该检红一检，探针逐名
核 guard 下界全对后定位，改对照为本批
sa_std_fs_open_options 7 参后 7/0；实现臂本身
未改。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段205 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段205
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段205 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream206/tmpdir`，judge
  by failing names）：A 450+450+450+1359、B 426、
  tail 13，合计 **3148 检**（基线 3141 + pin206 新增
  7 = 3148 检，A4 含 7 名全 ok），**3148 全绿**，
  无环境红。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `cf510775`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段205）。
- 478 全扫（interp vs C）：原始 match343 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout12，silent0；单跑 30s 复核
  29755ec96b/9167d8f1f9/acfa451075/ad9bab9cfa/
  e4bc24474d 五例解决（interp/C rc0 stdout 同），
  有效口径 match348/timeout7，与段205 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 244->245（合并段只进一位），
  末条 stream206-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream206-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `46763e7b886899cf8e7e55ae8a1c118f41a6f12c6a46043d24f3925b35936211`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 399 名（本段盘点
   409 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. fs 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream206/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

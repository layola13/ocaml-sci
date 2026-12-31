# RESULT 段184 http3/last/md5/parse/pbkdf2/pem/sha/ui 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段184
（合并 SPEC197-206 十小族共10名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `f4e864f`
（段183 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报）

| 提交 | 内容 |
|---|---|
| `3a8786e` | DESIGN：盘点（无臂 629 名）、选族、红探针、字节不变证明 |
| `dc62a28` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +32 行） |
| `e620ecf` | pin：blocklist184 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `fe1028a` | registry change_log 222->223 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream184-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 588 名，
**无登记臂 629 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选合并十小族全10名（各1名）：sa_std_http3_constants_json
（core_externs 408 行）、sa_std_last_error（902 行）、
sa_md5（728 行）、sa_parse_float（1604 行）、
sa_pbkdf2_hmac_sha256（738 行）、sa_pem_decode
（742 行）、sa_sha1（729 行）、sa_sha384（731 行）、
sa_sha512（732 行）、ui_username（869 行），
无一已登记。helper 闭包已由既有 probe/io_time/crypto/
core2/env 族承载；10 名不在 stream145 provider/override
名单。本段后无臂残余 619 名（完工 fresh 盘点：
登记臂 598 名、core-简单臂 629 含 10 特殊臂，
残余 619）。

## 登记臂

`core_batch_refs` sa_host_is_bun 臂后加 10 臂，guard
镜像 emit_core（http3 57123、last_error 58960、
md5 58562、parse_float 56863、pbkdf2 58599、
pem 58616、sha1 58565、sha384 58571、sha512
58574、ui_username 58877）：http3 `n>=1` 经
sa_cx_probe_const；last_error `n>=0` 经变量
sa_cx_std_last_error（体为变量、无调用，特别核：
补臂后 C md5 同基线）；md5/sha1/sha384/sha512
`n>=3` 经 sa_cx_cr_hash；parse_float `n>=2` 经
sa_cx_parse_float；pbkdf2 `n>=7` 经
sa_cx_cr_pbkdf2；pem_decode `n>=7` 经
sa_cx_cr_pem_decode；ui_username `n>=4` 经
sa_cx_ui_username。10 名单 helper value、无空引用臂、
无 status 臂，与 SPEC197-206 臂形一致；唯一字面偏差
pbkdf2/pem 第6参 emit_core 现读 ptr_p、规格记
int_p，helper 同、不影响臂形，已在 DESIGN 登记。
十小族全10名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；http3
aligned291/families13/declared202/named219/unnamed72/
ref_edges1029，last_error
aligned300/families11/declared160/named176/unnamed124/
ref_edges926，md5/pbkdf2/pem/sha1/sha384/sha512
6名同形 aligned343/families14/declared256/named272/
unnamed71/ref_edges1313，parse_float
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059，ui_username
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093。C md5 http3
`37aae611e3c1c9e87bc0a2d1d90d57c2` 39008B、
last_error `6925094a32993873535993b9c99e6b44`
11798B、md5 `e321009420781acb22b6c693970824dc`
50173B、parse_float
`7cd952cabf31d5571f191257f1397409` 29929B、
pbkdf2 `d3fb1efafd03e3b7c3977340aaa61c24`
53268B、pem_decode
`b2c02b96fa8abe4c3bc1604d3b8f7851` 41553B、
sha1 `4aaaa3286598adfb7948d472500d25f3` 50176B、
sha384 `b2619125ae2d04d6184831e8aecf8bec`
50182B、sha512
`2e85b01e3380fa287631e5d4cba7faed` 50182B、
ui_username `dcded30fa89e2634e1b8cfaf0307d981`
39016B；10 名合源 aligned607/uncovered1（仅
sa_std_http3_constants_json 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 10 冒称）/families20/declared430/
named447/unnamed160/ref_edges2267，C 76030B md5
`395331a60d72a9b2579e633e8b8c5029`。

补臂后：逐名 uncovered0，http3
aligned292/families14/declared203/named220/
ref_edges1033，last_error
aligned301/families12/declared161/named177/
ref_edges929，md5/sha1/sha384/sha512
aligned344/families15/declared257/named273/
ref_edges1319，parse_float
aligned288/families12/declared196/named212/
ref_edges1064，pbkdf2/pem ref_edges1323，
ui_username aligned293/families13/declared192/
named208/ref_edges1100，**C md5 逐名同基线**；
合源 aligned617/uncovered0/families30/declared440/
named457/unnamed160/ref_edges2330，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist184 7 检单独跑范围 2227-2233
7/0 全绿；对基线 emit_c（f4e864f）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段183 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段183
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段183 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream184/tmpdir`，judge
  by failing names）：A 450+450+450+1205、B 426、
  tail 13，合计 **2994 检**（基线 2987 + pin184 新增
  7 = 2994 检，A4 含 7 名全 ok），全绿无红名
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮均过，无 flake）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `d6276c3f`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段183）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段183 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 222->223（合并段只进一位），
  末条 stream184-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream184-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `79d0336a151419432d1d455fac964affaa32bd4153980400158d68dfa12c4700`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 619 名（本段盘点
   629 - 本批 10；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. http3/last/md5/parse/pbkdf2/pem/sha/ui 全10名登记
   已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream184/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

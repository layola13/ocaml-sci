# RESULT 段186 hash/cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段186
（SPEC207-216 已在段185 用尽，自盘点定族承 fd_read
之后 residual 字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `15ff0a6`
（段185 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `1b4ea52` | DESIGN：盘点（无臂 609 名）、选族、红探针、字节不变证明 |
| `7971e9c` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +35 行） |
| `bb0b334` | pin：blocklist186 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `3dbaefd` | registry change_log 224->225 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream186-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 608 名
（简单臂597 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 609 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承 fd_read 之后）：
hash_digest、hash_new、hash_update（core_externs
748-750 行）、sa_cookie_clear_expiry（696 行）、
sa_cookie_domain（683 行）、sa_cookie_domain_match
（702 行）、sa_cookie_expires（687 行）、
sa_cookie_flags（689 行）、sa_cookie_free（680 行）、
sa_cookie_header_pair_at（705 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有
cookie/crypto 族承载；10 名不在 stream145
provider/override 名单。本段后无臂残余 599 名
（完工 fresh 盘点：登记臂 618 名 = 简单臂607 +
特殊臂10 + ee_emit 条件臂1，core-简单臂 610
含特殊/条件臂11，残余 599；其后首名
sa_cookie_header_pair_count）。

## 登记臂

`core_batch_refs` fd_read 臂后加 10 臂，guard
镜像 emit_core（hash_digest 58724、hash_new
58719、hash_update 58721、sa_cookie_clear_expiry
58516、sa_cookie_domain 58451、
sa_cookie_domain_match 58546、sa_cookie_expires
58471、sa_cookie_flags 58481、sa_cookie_free
58436、sa_cookie_header_pair_at 58561）：
hash_digest `n>=1` 经 sa_cx_cr_hash_digest；
hash_new `n>=0` 经 sa_cx_cr_hash_new；
hash_update `n>=3` 经 sa_cx_cr_hash_update；
sa_cookie_clear_expiry `n>=1` 经
sa_cx_cookie_set_expiry；sa_cookie_domain `n>=3`
经 sa_cx_cookie_read_string；
sa_cookie_domain_match `n>=5` 经
sa_cx_cookie_match；sa_cookie_expires `n>=2` 经
sa_cx_cookie_read_expiry；sa_cookie_flags `n>=4`
经 sa_cx_cookie_flags；sa_cookie_free `n>=1` 经
sa_cx_cookie_free；sa_cookie_header_pair_at
`n>=3` 经 sa_cx_cookie_header_pair_at。
10 名单 helper value、无空引用、无条件引用
（参数形只有 u64_p/ptr_p/int_p 纯铸型，无
float_p，故无 sa_f64 条件引用形）、无 status 臂。
无规格偏差（本段无现成规格，臂形逐名现读
emit_core 镜像并以 minim byte-identical 实测
为准，10 名全合）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；hash 三名同形
aligned343/families14/declared256/named272/
unnamed71/ref_edges1313，cookie 七名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5 hash_digest
`ab442e4a58e74e01cdcfeccee39bb18e` 10921B、
hash_new `23a2c60f51a8fc9db2e96443f174c363`
10758B、hash_update
`42dc654f6ccd12aa9ff0ad97fdfe668e` 13598B、
sa_cookie_clear_expiry
`3e31446db5d8616b91aaeb0f6a92086c` 11230B、
sa_cookie_domain
`dd4d5c6af74fbc526df611e42d1c32e9` 50240B、
sa_cookie_domain_match
`e7df4b10e37621ef73d4b5ec90539d47` 40439B、
sa_cookie_expires
`7d5f3f8aa3887233c7a999fbebb24e32` 37967B、
sa_cookie_flags
`1280f54d73c1b100bb2ea00396e61877` 37919B、
sa_cookie_free
`e277e00fe3bee078cd7f1dc51cd7f54e` 10859B、
sa_cookie_header_pair_at
`3fb999423a09ab2895bba698f4e78f53` 34811B；
10 名合源 aligned445/uncovered1（仅
hash_digest 一条 untagged：10 个 body 连续
发射、细块记账只首个落 untagged 条，如实登记
不按 10 冒称）/families15/declared350/
named366/unnamed79/ref_edges1818，C 66207B md5
`418b2cadcd5a83ddf25eb00c697ce50d`。

补臂后：逐名 uncovered0，hash 三名
aligned344/families15/declared257/named273
（ref_edges hash_digest 1317、hash_new 1316、
hash_update 1319），cookie 七名
aligned331/families13/declared240/named256
（ref_edges clear_expiry 1301、domain 1303、
domain_match 1305、expires 1302、flags 1304、
free 1301、header_pair_at 1303），
**C md5 逐名同基线**；合源
aligned455/uncovered0/families25/declared360/
named376/unnamed79/ref_edges1871，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist186 7 检单独跑范围 2241-2247
7/0 全绿；对基线 emit_c（15ff0a6）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段185 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段185
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段185 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream186/tmpdir`，judge
  by failing names）：A 450+450+450+1219、B 426、
  tail 13，合计 **3008 检**（基线 3001 + pin186 新增
  7 = 3008 检，A4 含 7 名全 ok），全绿无红名
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮均过，无 flake）。A 段 580s 包装超时于 a3
  （a1/a2 已完，a3/a4 单独续跑，test 变体已恢复，
  如实登记）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `8e8906fb`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段185）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段185 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 224->225（合并段只进一位），
  末条 stream186-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream186-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `369793fdf8dc008bcd37edc7d4287a9a2320f7a0b645ecb0b4ee6ec3a6842a59`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 599 名（本段盘点
   609 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. hash/cookie 全10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream186/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

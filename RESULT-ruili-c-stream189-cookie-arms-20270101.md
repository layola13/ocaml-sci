# RESULT 段189 cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段189
（自盘点定族承 sa_cookie_name 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `5ff77f6`
（段188 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `76f535c` | DESIGN：盘点（无臂 579 名）、选族、红探针、字节不变证明 |
| `70f522a` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +38 行） |
| `22dcdb0` | pin：blocklist189 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `06b7e7b` | registry change_log 227->228 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream189-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 638 名
（简单臂627 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 579 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_cookie_name 之后）：
sa_cookie_new（679 行）、
sa_cookie_parse_set_cookie（678 行）、
sa_cookie_path（684 行）、
sa_cookie_path_match（703 行）、
sa_cookie_same_site（690 行）、
sa_cookie_serialize（685 行）、
sa_cookie_serialize_pair（686 行）、
sa_cookie_set_domain（692 行）、
sa_cookie_set_expires（694 行）、
sa_cookie_set_http_only（698 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有
cookie 族承载；10 名不在 stream145
provider/override 名单。本段后无臂残余 569 名
（完工 fresh 盘点：登记臂 648 名 = 简单臂637 +
特殊臂10 + ee_emit 条件臂1，core-简单臂 580
含特殊/条件臂11，残余 569；其后首名
sa_cookie_set_max_age）。

## 登记臂

`core_batch_refs` sa_cookie_name 臂后加
10 臂，guard 镜像 emit_core
（sa_cookie_new 58542、
sa_cookie_parse_set_cookie 58537、
sa_cookie_path 58567、sa_cookie_path_match
58662、sa_cookie_same_site 58597、
sa_cookie_serialize 58572、
sa_cookie_serialize_pair 58577、
sa_cookie_set_domain 58607、
sa_cookie_set_expires 58617、
sa_cookie_set_http_only 58637）：
sa_cookie_new `n>=4` 经
sa_cx_cookie_new；
sa_cookie_parse_set_cookie `n>=2` 经
sa_cx_cookie_parse_set_cookie；
sa_cookie_path `n>=3` 经
sa_cx_cookie_read_string；
sa_cookie_path_match `n>=5` 经
sa_cx_cookie_match；
sa_cookie_same_site `n>=2` 经
sa_cx_cookie_read_flag；
sa_cookie_serialize `n>=3` 经
sa_cx_cookie_read_string；
sa_cookie_serialize_pair `n>=3` 经
sa_cx_cookie_read_string；
sa_cookie_set_domain `n>=3` 经
sa_cx_cookie_set_domain；
sa_cookie_set_expires `n>=2` 经
sa_cx_cookie_set_expiry；
sa_cookie_set_http_only `n>=2` 经
sa_cx_cookie_set_flag。
10 名单 helper value、无空引用、无条件引用
（参数形只有 u64_p/ptr_p/int_p 纯铸型，无
float_p，故无 sa_f64 条件引用形）、无 status 臂。
无规格偏差（本段无现成规格，臂形逐名现读
emit_core 镜像并以 minim byte-identical 实测
为准，10 名全合）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5
sa_cookie_new
`a0e828a72bf71266c13dee5982388fa7` 33657B、
sa_cookie_parse_set_cookie
`69032d43fbc9fe041d97d70d7c1b0358` 43765B、
sa_cookie_path
`42478c16271be8da550476fece0ecf66` 50234B、
sa_cookie_path_match
`b7da5218152c6659dd0b3439b0627ef6` 40433B、
sa_cookie_same_site
`1585b3bd0b78274a1c523bfc3d09b39a` 37635B、
sa_cookie_serialize
`0035b4a6a0ecdcce8c338300845dad9e` 50249B、
sa_cookie_serialize_pair
`6b6ef9d588b967c06065822a0abc9cc5` 50264B、
sa_cookie_set_domain
`7b30aa8d16eddea285bf65be96da0f6b` 32145B、
sa_cookie_set_expires
`5713888a28827df90f41b6f9834ddda7` 11314B、
sa_cookie_set_http_only
`c5f0861d860cd91163beffcb02c3a799` 11231B；
10 名合源 aligned330/uncovered1（仅
sa_cookie_new 一条 untagged：10 个
body 同 cookie 族连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families12/
declared239/named255/unnamed75/ref_edges1297，
C 73552B md5
`d80cad9ee766e4296d344b35a9968b0f`。

补臂后：逐名 uncovered0，10 名
aligned331/families13/declared240/named256
（ref_edges new 1304、parse 1302、
path 1303、path_match 1305、same_site 1302、
serialize 1303、serialize_pair 1303、
set_domain 1303、set_expires 1302、
set_http_only 1302），
**C md5 逐名同基线**；合源
aligned340/uncovered0/families22/declared249/
named265/unnamed75/ref_edges1356，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist189 7 检单独跑范围 2262-2268
7/0 全绿；对基线 emit_c（5ff77f6）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段188 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段188
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段188 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream189/tmpdir`，judge
  by failing names）：A 450+450+450+1240、B 426、
  tail 13，合计 **3029 检**（基线 3022 + pin189 新增
  7 = 3029 检，A4 含 7 名全 ok），全绿无红名
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮均过，无 flake）。A 分段跑（a1+a2/a3+a4，
  test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `d4f1ede7`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段188）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b/
  9167d8f1f9 本轮全扫已 match），有效口径
  match348/timeout7，与段188 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 227->228（合并段只进一位），
  末条 stream189-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream189-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `53ae1f8c7aa17a0347d5ec53055e86af9fd903698875ae86f3609b2002fb072f`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 569 名（本段盘点
   579 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. cookie 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream189/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

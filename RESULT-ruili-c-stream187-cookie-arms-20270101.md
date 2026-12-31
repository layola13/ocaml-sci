# RESULT 段187 cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段187
（自盘点定族承 sa_cookie_header_pair_at 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `da78a7f`
（段186 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `350de0a` | DESIGN：盘点（无臂 599 名）、选族、红探针、字节不变证明 |
| `3adb25d` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +36 行） |
| `6529e93` | pin：blocklist187 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `b95b06f` | registry change_log 225->226 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream187-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 618 名
（简单臂607 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 599 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_cookie_header_pair_at 之后）：
sa_cookie_header_pair_count（704 行）、
sa_cookie_is_expired（701 行）、
sa_cookie_is_host_only（691 行）、
sa_cookie_jar_at（713 行）、
sa_cookie_jar_clear（714 行）、
sa_cookie_jar_count（712 行）、
sa_cookie_jar_evict_expired（715 行）、
sa_cookie_jar_free（707 行）、
sa_cookie_jar_header（711 行）、
sa_cookie_jar_load（717 行），无一已登记、
无一在 held 名单（残余名单中无 opendir/recvfrom/
readv/recvmsg 形名）。helper 闭包已由既有
cookie 族承载；10 名不在 stream145
provider/override 名单。本段后无臂残余 589 名
（完工 fresh 盘点：登记臂 628 名 = 简单臂617 +
特殊臂10 + ee_emit 条件臂1，core-简单臂 600
含特殊/条件臂11，残余 589；其后首名
sa_cookie_jar_new）。

## 登记臂

`core_batch_refs` sa_cookie_header_pair_at 臂后加
10 臂，guard 镜像 emit_core
（sa_cookie_header_pair_count 58591、
sa_cookie_is_expired 58576、
sa_cookie_is_host_only 58526、sa_cookie_jar_at
58633、sa_cookie_jar_clear 58638、
sa_cookie_jar_count 58628、
sa_cookie_jar_evict_expired 58643、
sa_cookie_jar_free 58603、sa_cookie_jar_header
58623、sa_cookie_jar_load 58653）：
sa_cookie_header_pair_count `n>=3` 经
sa_cx_cookie_header_pair_count；
sa_cookie_is_expired `n>=3` 经
sa_cx_cookie_is_expired；sa_cookie_is_host_only
`n>=2` 经 sa_cx_cookie_read_flag；
sa_cookie_jar_at `n>=2` 经 sa_cx_cookie_jar_at；
sa_cookie_jar_clear `n>=1` 经
sa_cx_cookie_jar_clear；sa_cookie_jar_count
`n>=2` 经 sa_cx_cookie_jar_count；
sa_cookie_jar_evict_expired `n>=3` 经
sa_cx_cookie_jar_evict_expired；
sa_cookie_jar_free `n>=1` 经
sa_cx_cookie_jar_free；sa_cookie_jar_header
`n>=6` 经 sa_cx_jar_header_at；
sa_cookie_jar_load `n>=4` 经
sa_cx_cookie_jar_load。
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
sa_cookie_header_pair_count
`451132bb2a00f606ec5bc6145135e3a8` 41534B、
sa_cookie_is_expired
`5eb440ba8c0f78f99e9d969ac34b25c4` 37663B、
sa_cookie_is_host_only
`521bf57d2870a989f639092c1623e4e7` 37644B、
sa_cookie_jar_at
`f2001df669a2a0efa3dd780184c7ff0b` 13271B、
sa_cookie_jar_clear
`29db344906e7ba52f2e0e03d4aed6619` 10851B、
sa_cookie_jar_count
`2f49376b7ca957409d25daf3cd2319e4` 37720B、
sa_cookie_jar_evict_expired
`e24bf9f161f117b7a656715fa3dde0a2` 38345B、
sa_cookie_jar_free
`454e845cd07baa8114518b8d4a4feaf7` 10842B、
sa_cookie_jar_header
`a33dc354672903044042d5098fb1d677` 58604B、
sa_cookie_jar_load
`173a3df632030be02e08903d2dbe0dce` 49935B；
10 名合源 aligned330/uncovered1（仅
sa_cookie_header_pair_count 一条 untagged：10 个
body 同 cookie 族连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families12/
declared239/named255/unnamed75/ref_edges1297，
C 80331B md5
`ae8983e0c25ff389147bd4ec32625b66`。

补臂后：逐名 uncovered0，10 名
aligned331/families13/declared240/named256
（ref_edges header_pair_count 1303、is_expired
1303、is_host_only 1302、jar_at 1302、
jar_clear 1301、jar_count 1302、
jar_evict_expired 1303、jar_free 1301、
jar_header 1306、jar_load 1304），
**C md5 逐名同基线**；合源
aligned340/uncovered0/families22/declared249/
named265/unnamed75/ref_edges1354，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist187 7 检单独跑范围 2248-2254
7/0 全绿；对基线 emit_c（da78a7f）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段186 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段186
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段186 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream187/tmpdir`，judge
  by failing names）：A 450+450+450+1226、B 426、
  tail 13，合计 **3015 检**（基线 3008 + pin187 新增
  7 = 3015 检，A4 含 7 名全 ok），全绿无红名
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮均过，无 flake）。A 分段跑（a1+a2/a3/a4，
  test 变体已恢复）。日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `fb055df5`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段186）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段186 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 225->226（合并段只进一位），
  末条 stream187-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream187-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `27dfd628cd2c2ad2d58ce3585da5effb1e0aa0b999102135e057d6e96e2475cd`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 589 名（本段盘点
   599 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream187/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

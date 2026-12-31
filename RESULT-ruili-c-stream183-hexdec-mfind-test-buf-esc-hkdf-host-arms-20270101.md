# RESULT 段183 sa_hexdec/mfind/test/buf/esc/hkdf/host 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段183
（合并 SPEC190-196 七小族共10名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `670951e`
（段182 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报）

| 提交 | 内容 |
|---|---|
| `b862117` | DESIGN：盘点（无臂 639 名）、选族、红探针、字节不变证明 |
| `d779446` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +32 行） |
| `31de224` | pin：blocklist183 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `905e6a7` | registry change_log 221->222 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream183-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 578 名，
**无登记臂 639 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选合并七小族全10名：sa_hexdec 全2名
sa_hexdec/sa_hexdec_simd（core_externs 356-357 行）、
sa_mfind 全2名 sa_mfind_u8/sa_mfind_u32（357 行）、
sa_test_* 全2名 sa_test_debug_i64/
sa_test_fallible_i32_value（922-923 行）、buf 全1名
buf_length（751 行）、esc 全1名 sa_esc_html
（357 行）、hkdf 全1名 sa_hkdf_sha256（739 行）、
host 全1名 sa_host_is_bun（868 行），
无一已登记。helper 闭包已由既有 core2/crypto/js
族承载；10 名不在 stream145 provider/override 名单。
本段后无臂残余 629 名（完工 fresh 盘点：
登记臂 588 名、core-简单臂 639 含 10 特殊臂，
残余 629）。

## 登记臂

`core_batch_refs` sa_crypto 臂后加 10 臂，guard
镜像 emit_core（hexdec 56800、mfind 56805/56810、
esc 56815、hkdf 58572、buf 58618、host 58850、
test 58972/58977）：hexdec/simd `n>=3` 经
sa_cx_hexdec；mfind_u8 `n>=4` 经 sa_cx_mfind_u8、
mfind_u32 `n>=3` 经 sa_cx_mfind_u32；
test_debug_i64 `n>=3` 经 sa_cx_js_test_debug；
test_fallible_i32_value `n>=1` 空引用臂（体 p 0）；
buf_length `n>=1` 经 sa_cx_cr_buf_length；
esc_html `n>=3` 经 sa_cx_esc_html；
hkdf_sha256 `n>=8` 经 sa_cx_cr_hkdf；
host_is_bun `n>=0` 空引用臂（常数 "0" 体、
无 helper 引用，特别核：minim 生成体
`return (uint64_t)(0);` 无参，补臂后 C md5
同基线）。8 名单 helper value、2 名空引用臂、
无 status 臂，与 SPEC190-196 臂形一致，无偏差。
七小族全10名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；hexdec/simd/mfind/esc
5名同形 aligned287/families11/declared195/named211/
unnamed76/ref_edges1059，test2 同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921，buf/hkdf 同形
aligned343/families14/declared256/named272/unnamed71/
ref_edges1313，host_is_bun
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093。C md5 hexdec
`cb56b22c3d7459767d6343981257d240` 36509B、
hexdec_simd `ebcfabf4f715b136a326412700967b1f`
36524B、mfind_u8 `9a065f5e7f39b8387338cc82e91542b9`
28878B、mfind_u32
`4eff465af71830fefea3e138695de07c` 28637B、
test_debug_i64 `0ebb38be7a843a0dac8d3368e535c096`
11146B、test_fallible_i32_value
`7cf6759568da533058e4dda73be974a8` 9143B、
buf_length `4b17d5adf1926abcbbc1c8995a1eee7d`
10069B、esc_html `def124997e7154b3afea6c3eef782f92`
36884B、hkdf_sha256
`4db2f2ab3981ff800e559e14b3ab816e` 53307B、
host_is_bun `7cebc66294add6938060a81fc518c2fe`
11137B；10 名合源 aligned496/uncovered1（仅
sa_hexdec 一条 untagged：10 个 body 连续发射、
细块记账只首个落 untagged 条，如实登记不按 10
冒称）/families17/declared377/named393/unnamed103/
ref_edges2015，C 66712B md5
`b80528ea01c0b33c44732ddc0865c293`。

补臂后：逐名 uncovered0，hexdec/simd/esc
aligned288/families12/declared196/named212/
ref_edges1065，mfind_u8 ref_edges1066、mfind_u32
ref_edges1065，test_debug aligned257/families13/
declared169/named185/ref_edges927、test_fallible
ref_edges924，buf aligned344/families15/declared257/
named273/ref_edges1317、hkdf ref_edges1324，
host aligned293/families13/declared192/named208/
ref_edges1095，**C md5 逐名同基线**；合源
aligned506/uncovered0/families27/declared387/
named403/unnamed103/ref_edges2072，**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist183 7 检单独跑范围 2220-2226
7/0 全绿；对基线 emit_c（670951e）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段182 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段182
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段182 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream183/tmpdir`，judge
  by failing names）：A 450+450+450+1198、B 426、
  tail 13，合计 **2987 检**（基线 2980 + pin183 新增
  7 = 2987 检，A4 含 7 名全 ok）。a1/a2 首跑绿
  （`emit_c core_pty`、`emit_c core_http_client`
  本轮 a2 均过，无 flake）；外层包装超时截断 a3，
  a3/a4 单独续跑绿（test 文件已还原纯 pin 版，
  tracked 干净，仅既有 untracked scratch）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `fa1e5461`、b `c6cf2b7d`、
  tail `e8e34230`（a1/a3/b/tail 同段182）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径 match348/timeout7，
  与段182 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 221->222（合并段只进一位），
  末条 stream183-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream183-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `b981aa06b11d1f24b7f44d66957ff914d720c0a5c76aaaa9e2b1508ca5a7994b`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 629 名（本段盘点
   639 - 本批 10；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_hexdec/mfind/test/buf/esc/hkdf/host 全10名登记
   已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream183/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

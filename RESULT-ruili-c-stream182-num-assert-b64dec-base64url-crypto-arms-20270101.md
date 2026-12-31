# RESULT 段182 sa_num/assert/b64dec/base64url/crypto 11 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段182
（合并 SPEC185-189 五小族共11名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `8a8ad52`
（段181 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报）

| 提交 | 内容 |
|---|---|
| `d552024` | DESIGN：盘点（无臂 650 名）、选族、红探针、字节不变证明 |
| `162c438` | 实现：`core_batch_refs` 加 11 臂（lib/emit_c.ml +31 行） |
| `1f26cca` | pin：blocklist182 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `cd53f84` | registry change_log 220->221 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream182-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 567 名，
**无登记臂 650 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选合并五小族全11名：sa_num_* 全3名
add_checked/sub_checked/mul_checked（core_externs
829-831 行）、sa_assert_* 全2名 eq_i64/eq_i64_at
（920-921 行）、sa_b64dec 全2名 sa_b64dec/sa_b64dec_simd
（356 行）、sa_base64url_* 全2名 encode/decode
（355-356 行）、sa_crypto_* 全2名
random_bytes/timing_safe_equal（740-741 行），
无一已登记。helper 闭包已由既有 st/js/core2/crypto
族承载；11 名不在 stream145 provider/override 名单。
本段后无臂残余 639 名（完工 fresh 盘点：
登记臂 578 名、core-简单臂 649 含 10 特殊臂，
残余 639）。

## 登记臂

`core_batch_refs` sa_math 臂后加 11 臂，guard
镜像 emit_core（num 58731-58736、assert 58936、
b64dec 56764、base64url 56754/56759、crypto
58546/58549）：num 3名 `n>=2` 经
sa_cx_st_num_checked；assert 2名 `n>=3` 经
sa_cx_js_assert_eq；b64dec/simd `n>=3` 经
sa_cx_b64dec；base64url encode/decode `n>=5` 经
sa_cx_base64url_encode/decode；crypto
random_bytes `n>=2` 经 sa_cx_cr_random、
timing_safe_equal `n>=5` 经 sa_cx_cr_timing_equal。
全11名单 helper value、无空引用臂、无 status 臂，
与 SPEC185-189 臂形一致，无偏差。五小族全11名
至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；num3 同形
aligned334/families13/declared245/named261/unnamed73/
ref_edges1345，assert2 同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921，b64dec/base64url4 同形
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059，crypto2 同形
aligned343/families14/declared256/named272/unnamed71/
ref_edges1313。C md5 num_add_checked
`b173abf086119241922b248e45f3ff88` 13170B、
num_sub_checked `b5661752e24d2539b8c85b856a5daf8c`
13170B、num_mul_checked
`69bab88ce8a38017a926014e85e66b33` 13170B、
assert_eq_i64 `6c12189fdab901ba608ecc520a8d8fe8`
11486B、assert_eq_i64_at
`e26eccbaf1f0100574dc2863d724fa23` 11495B、
b64dec `e43577bc1db2f0f52c05c9e4be1d34fb` 36897B、
b64dec_simd `20e1171cd258ea12a498a08e60afc5c7`
36912B、base64url_encode
`2b8a2b95f442cfc2c8f711d1da60530f` 40568B、
base64url_decode `815fd16e75ad5eb880b953003611dfca`
40862B、crypto_random_bytes
`d1d5b80e19bbe70d92a0472e735f5939` 30091B、
crypto_timing_safe_equal
`b1b79c74117fa2f48f3fdb2a8c872d6c` 37109B；11 名合源
aligned538/uncovered1（仅 num_add_checked 一条
untagged：11 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 11 冒称）/families18/
declared431/named447/unnamed91/ref_edges2267，
C 55428B md5 `e391f90ae48b837452b029d73e0205ed`。

补臂后：逐名 uncovered0，num3 aligned335 全/
families14/declared246/named262/unnamed73/
ref_edges1350，assert2 aligned257/families13/
declared169/named185/unnamed72/ref_edges927，
b64dec/base64url4 aligned288/families12/declared196/
named212/unnamed76/ref_edges1065/1065/1067/1067，
crypto2 aligned344/families15/declared257/named273/
unnamed71/ref_edges1318/1321，**C md5 逐名同基线**；
合源 aligned549/uncovered0/families29/declared442/
named458/unnamed91/ref_edges2335，**C md5 同基线**。
语义变化明示：11 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist182 7 检单独跑范围 2213-2219
7/0 全绿；对基线 emit_c（8a8ad52）同范围跑
3 过/4 红（merged11_family_covers、
merged11_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。旧 pin 无一
需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段181 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段181
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段181 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream182/tmpdir`，judge
  by failing names）：A 450+450+450+1191、B 426、
  tail 13，合计 **2980 检**（基线 2973 + pin182 新增
  7 = 2980 检，A4 含 7 名全 ok）。a2 首跑 449/1，
  唯一红 `emit_c core_pty`，单检范围 538 重跑 ok
  （环境 flake）；`emit_c core_http_client` 本轮 a2 过。
  日志 md5：a1 `9d453a81`、a2 `60423ba5`、a3 `234c347d`、
  a4 `1f841e84`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段181）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同；29755ec96b 本轮全扫
  直接 match），有效口径 match348/timeout7，
  与段181 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 220->221（合并段只进一位），
  末条 stream182-merged11-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream182-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `50163d123de0b54d306eb7bcb039e8bc8f80abaaa703c37651d111806e0b588c`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 639 名（本段盘点
   650 - 本批 11；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_num/assert/b64dec/base64url/crypto 全11名登记
   已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后 watch 核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream182/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

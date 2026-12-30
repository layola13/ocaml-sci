# RESULT 段166 sa_bytes_buffer_* 7 名登记臂（2026-12-30）

依据：muse relay 108753 派单「下一段自取未覆盖面真实现
带测试，推报号」，watch relay 108755 认领段166。工作树
`~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头 `a0c241d`（段165
RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `a9a5ad6` | DESIGN：盘点（无臂 774 名）、选族、红探针、字节不变证明 |
| `6c6a031` | 实现：`core_batch_refs` 加 7 臂（lib/emit_c.ml +23 行） |
| `90a07b8` | pin：blocklist166 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `b3612a9` | registry change_log 204->205 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108753/108755。`bin/main.ml`、
`lib/compile.ml` 相对基线 diff0。改动文件全清单：DESIGN
本段文件、`lib/emit_c.ml`、`test/test_sci.ml`、
`known-fork-registry.json`、`known-fork-registry.md`、
`known-fork-registry-stream166-evidence-20261230.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 443 名，
**无登记臂 774 名**（759 名 emit_core 有字面真发射臂，
15 名 `sa_std_process_*_command_ext*` 通用臂本段不碰）：
478 语料 uncovered0 只是语料触发面，语料外无臂名 minim
仍 uncovered=1，残余面远未清。选完整小族
`sa_bytes_buffer_*` 全 7 名（new/append/append_byte/
data/len/clear/free，core_externs 与 string_externs 同列
7 名、无一已登记），单 helper value、无 prelude、无
status 臂，helper `sa_cx_st_bbuf_*` 闭包已由 string_decl
（string_present）承载。本段后无臂残余 767 名。

## 登记臂

`core_batch_refs` compress 臂后加 7 臂，guard 镜像
emit_core：new `n>=0`、append `n>=3`、append_byte
`n>=2`、data/len/clear/free `n>=1`，helper 逐名对应
`sa_cx_st_bbuf_new/append/append_byte/data/len/clear/
free`。bytes_buffer 全族 7 名至此全登记。

红探针先行（基线 minim）：逐名单源 aligned334/
uncovered1/`untagged|sa_bytes_buffer_<名>||false|true`/
families13/declared245/named261/unnamed73/ref_edges1345，
C md5 new `3da301353a71f7064753f3606bb83ce4` 11246B、
append `875dec7b4dbe3e206e64d158a69efce6` 30701B、
append_byte `b4033b246b13e21442fae0270762d925` 30782B、
data `af4d2c740a1ce1e0ccab205f5ccc692c` 21488B、len
`e0abc51da6106cef70f031cb5ae5c4b2` 11150B、clear
`0bf4d26b2f6c309c81a851885930b5aa` 11201B、free
`847d5f71ea595b7fd5852749586c54e5` 11166B；7 名合源
aligned334/uncovered1（仅 new 一条 untagged：7 个 body
连续发射、细块记账只首个落 untagged 条，如实登记不按
7 冒称）/families13/declared245/named261/unnamed73/
ref_edges1345，C 40894B md5
`89e118f34637cd1eb385c68bd24f2080`。

补臂后：逐名 aligned335/uncovered0/families14/
declared246/named262/ref_edges1348（new）/1351
（append）/1350（append_byte）/1349（其余四名），
**C md5 逐名同基线**；合源 aligned341/uncovered0/
families20/declared252/named268/unnamed73/
ref_edges1375，**C md5 同基线**（完工 fresh 复核同）。
语义变化明示：7 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist166 7 检对基线 emit_c（a0c241d）A4
段跑 1074 过/5 红（bbuf7_family_covers、
bbuf7_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok；另 ssh server
openssh pubkey interop FAIL ssh_rc=255，与本段无关，
绿跑复核清），实现后 A4 1079/0/0 全绿。旧 pin 无一需
同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段165 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**1452 份 md5 对段165
  corpus-after diffs 0、dual 差 0**；fam_aligned 94606、
  uncovered 0、families 5922、declared 55099、
  ref_edges_source 457150、cp_candidates 10456=cp_fine、
  cp_coarse 0、cp_pooled 53、cp_replacements 267、
  straddle 363 全同。
- suite 分段（TMPDIR 落 `.tmp/stream166/tmpdir`，judge
  by failing names）：A 450+450+450+1079、B 426、
  tail 13，合计 **2868 passed / 0 failed / 0 skipped**
  （基线 2861 + pin166 新增 7，A4 含 7 名全 ok）。日志
  md5：a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、
  a4 `4b045fe5`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段165）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径 match348/
  timeout7，与段165 同。b035b476ae thr_sig interp 30s
  仍 timeout、C rc8（已知）。
- registry：change_log 204->205，末条
  stream166-bbuf7-arms ruling 108753 type 改
  entry_id -；entries/candidates/tombstones 23/0/18
  不变，layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream166-evidence-20261230.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `6de1e3ebe26d0546127c8f05bcd546c3a09751e33db807bf1e8ac4e68cd91eda`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 767 名（本段盘点
   774 - 本族 7；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续段可继续按族自取。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. bytes_buffer 全族 7 名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、
SAB）未碰；默认流式未切（仍 shadow）；未合并 ruili-c；
未推送、未发 relay、未改 processed.json/memory——完工后
watch 核推回读汇报 muse。staging 只落 `~/workspace` 内
（`.tmp/stream166/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

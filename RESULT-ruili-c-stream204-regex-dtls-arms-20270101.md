# RESULT 段204 regex/dtls 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段203已完工推回读
（头 f4d31a8、登记臂788、无臂残余429、suite3127分段全绿、
478 mismatch0、change_log242、RESULT 218行）。本轮只收
段204（自盘点定族承 sa_regex_match_list_free 之后
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `f4d31a8`
（段203 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `44971c2` | DESIGN：盘点（无臂 429 名）、选族、红探针、字节不变证明 |
| `8bf910e` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +41 行） |
| `d0d3d8c` | pin：blocklist204 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `63a09e7` | registry change_log 242->243 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream204-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 788 名
（简单臂771 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 429 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_regex_match_list_count 之后，跳过已登记特殊/
条件/三引用臂）：
sa_regex_match_list_free（545 行）、
sa_regex_replace（546 行）、
sa_regex_replace_all（547 行）、
sa_regex_split（551 行）、
sa_regex_split_count（552 行）、
sa_regex_split_free（555 行）、
sa_regex_split_len（554 行）、
sa_regex_split_ptr（553 行）、
sa_std_dtls_buffer_data（416 行）、
sa_std_dtls_buffer_free（424 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 regex/probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 419 名（完工 fresh 盘点：
登记臂 798 名 = 简单臂781 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 436 含特殊/
条件/三引用臂17，残余 419；其后首名
sa_std_dtls_buffer_len）。

## 登记臂

`core_batch_refs` sa_regex_match_list_count 臂后加
10 臂，guard 镜像 emit_core
（sa_regex_match_list_free 58471、
sa_regex_replace 58473、
sa_regex_replace_all 58478、
sa_regex_split 58489、
sa_regex_split_count 58494、
sa_regex_split_ptr 58496、
sa_regex_split_len 58501、
sa_regex_split_free 58506、
sa_std_dtls_buffer_data 58012、
sa_std_dtls_buffer_free 58092，均为基线行号）：
sa_regex_match_list_free `n>=1` 经
sa_cx_rx_free_list；
sa_regex_replace `n>=5` 经
sa_cx_rx_replace；
sa_regex_replace_all `n>=5` 经
sa_cx_rx_replace；
sa_regex_split `n>=4` 经
sa_cx_rx_do_split；
sa_regex_split_count `n>=1` 经
sa_cx_rx_split_count；
sa_regex_split_free `n>=1` 经
sa_cx_rx_free_split；
sa_regex_split_len `n>=2` 经
sa_cx_rx_split_len；
sa_regex_split_ptr `n>=2` 经
sa_cx_rx_split_ptr；
sa_std_dtls_buffer_data `n>=1` 经
sa_cx_probe_data；
sa_std_dtls_buffer_free `n>=1` 经
sa_cx_probe_free。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；regex 八名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699，dtls 二名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029。C md5
sa_regex_match_list_free
`25d53db17fb06a20952da89b62c3c7c4` 12863B、
sa_regex_replace
`95bf1e4112b59278e1c757ae9cc85034` 45249B、
sa_regex_replace_all
`b5f97756860972aa2aa27bb1e0bdfa03` 45261B、
sa_regex_split
`7d5e6bab6e2eb06223f5342a51e25412` 41954B、
sa_regex_split_count
`d2868535cc8cd5ff5b14716b0a5cdcd2` 12842B、
sa_regex_split_free
`d3b0d99c7e6def7cf7333dd8d2fddd0d` 12861B、
sa_regex_split_len
`4d2ec65697077bb5f5c9aa653495da3c` 13235B、
sa_regex_split_ptr
`aab9f6013dedde4b31c071d368ed9d4c` 23751B、
sa_std_dtls_buffer_data
`bbea349b2507c6d526683bd371473aa1` 21684B、
sa_std_dtls_buffer_free
`ce0ed8d7855f7c72fe4882da0f98e2b4` 18875B；
10 名合源 aligned382/uncovered1（仅
sa_regex_match_list_free 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared277/
named296/unnamed86/ref_edges1936，
C 64657B md5
`ca18dece006ba5c3b6c19766b18ad049`。

补臂后：逐名 uncovered0，regex 八名 aligned320/
families13/declared221/named239
（ref_edges match_list_free/split_count/
split_free 1703、split_len/split_ptr 1704、
split 1706、replace/replace_all 1707），
dtls 二名 aligned292/families14/declared203/
named220/unnamed72/ref_edges1033，
**C md5 逐名同基线**；合源
aligned392/uncovered0/families24/declared287/
named306/unnamed86/ref_edges1989，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist204 7 检单独跑范围 2367-2373
7/0 全绿；对基线 emit_c（f4d31a8）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段203 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段203
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段203 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream204/tmpdir`，judge
  by failing names）：A 450+450+450+1345、B 426、
  tail 13，合计 **3134 检**（基线 3127 + pin204 新增
  7 = 3134 检，A4 含 7 名全 ok），**3134 全绿**。
  偏差如实登记：A 首跑运行时重启中断于 a3 中途
  （test 变体未恢复，已恢复后 a3/a4 分跑补齐）；
  a2 首跑 emit_c core_http_client loopback 环境红
  449/1，重跑 450/0，flake。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `be197b42`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段203）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；29755ec96b 本轮
  全扫内已 match），有效口径
  match348/timeout7，与段203 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 242->243（合并段只进一位），
  末条 stream204-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream204-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `d89588c8e806b98ad5d98c9427a9ffb67df9be9ca4e65708f7934a2d82df4ed1`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 419 名（本段盘点
   429 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. regex/dtls 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream204/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

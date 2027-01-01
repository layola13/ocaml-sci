# RESULT 段216 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段215已完工推回读（头
3985d3d、登记臂908、无臂残余309、suite3211分段、
478 mismatch0、change_log254）。本轮只收段216
（自盘点定族承 sa_std_net_tcp_stream_set_nodelay 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `3985d3d`
（段215 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `0696302` | DESIGN：盘点（无臂 309 名）、选族、红探针、字节不变证明 |
| `724b493` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +55 行） |
| `069ea74` | pin：blocklist216 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `0c1d4af` | registry change_log 254->255 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream216-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 908 名
（简单臂891 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 309 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_tcp_stream_set_linger 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_tcp_stream_set_nodelay（1263 行）、
sa_std_net_tcp_stream_set_nonblocking（1264 行）、
sa_std_net_tcp_stream_set_quickack（1265 行）、
sa_std_net_tcp_stream_set_read_timeout（1266 行）、
sa_std_net_tcp_stream_set_recv_buffer_size（1267 行）、
sa_std_net_tcp_stream_set_send_buffer_size（1268 行）、
sa_std_net_tcp_stream_set_ttl（1269 行）、
sa_std_net_tcp_stream_set_write_timeout（1270 行）、
sa_std_net_tcp_stream_take_error（1271 行）、
sa_std_net_tcp_stream_try_clone（1272 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider 名单，9 名不在
override 名单逐名带引号出现恰 3 处（core_externs/
probe_externs/emit_core）；
sa_std_net_tcp_stream_set_nonblocking 在
stream145_override_externs 名单内带引号 5 处，
照既有 override 名先例登记 core helper 臂、
override 形状不动，如实注明。
本段后无臂残余 299 名（完工 fresh 盘点：
登记臂 918 名 = 简单臂901 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 316 含特殊/
条件/三引用臂17，残余 299；其后首名
sa_std_net_tcp_stream_ttl）。

## 登记臂

`core_batch_refs`
sa_std_net_tcp_stream_set_linger 臂后加
10 臂，guard 全 n>=2 镜像 emit_core（基线行号：
sa_std_net_tcp_stream_set_nodelay 61523、
sa_std_net_tcp_stream_set_nonblocking 61508、
sa_std_net_tcp_stream_set_quickack 61535、
sa_std_net_tcp_stream_set_read_timeout 61517、
sa_std_net_tcp_stream_set_recv_buffer_size 61529、
sa_std_net_tcp_stream_set_send_buffer_size 61532、
sa_std_net_tcp_stream_set_ttl 61526、
sa_std_net_tcp_stream_set_write_timeout 61520、
sa_std_net_tcp_stream_take_error 61616、
sa_std_net_tcp_stream_try_clone 61496）：
sa_std_net_tcp_stream_set_nodelay 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_nonblocking 经
sa_cx_net_set_nonblocking（override 名，登记 core
helper）；
sa_std_net_tcp_stream_set_quickack 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_read_timeout 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_recv_buffer_size 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_send_buffer_size 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_ttl 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_write_timeout 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_take_error 经
sa_cx_net_take_error；
sa_std_net_tcp_stream_try_clone 经
sa_cx_net_try_clone。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_tcp_stream_set_nodelay
`f5266f0686d12841ba575d31b0c0d62c` 28369B、
sa_std_net_tcp_stream_set_nonblocking
`c832f20412c7375088fe2cc03a1b2276` 27735B、
sa_std_net_tcp_stream_set_quickack
`da30726859297ca6d51b4ded9812f020` 28373B、
sa_std_net_tcp_stream_set_read_timeout
`02b39ff8b0a0c6a5b77f817b3d516b70` 28382B、
sa_std_net_tcp_stream_set_recv_buffer_size
`eb054dfaaa7f0b44f6f98d671db4f9ab` 28395B、
sa_std_net_tcp_stream_set_send_buffer_size
`0ee36dd5da1cad77493aac5f66beaf18` 28395B、
sa_std_net_tcp_stream_set_ttl
`1a9e48c491b88922e1f0e765be2a23fd` 28353B、
sa_std_net_tcp_stream_set_write_timeout
`7dcf27877c0c39d5198a48242be38b43` 28385B、
sa_std_net_tcp_stream_take_error
`438715c34ed8b29c18910e9f6a333f88` 55196B、
sa_std_net_tcp_stream_try_clone
`23a1b031077dc0d3a3c7812c850b78fe` 56193B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_set_nodelay 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 62435B md5
`90c04e4a4541cd28f7ad5ec98e6e7aab`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6948，
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges6993，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist216 7 检单独跑范围 2451-2457
7/0 全绿（首版即绿，decl 对照名取本批末名
sa_std_net_tcp_stream_try_clone）；对基线 emit_c
（3985d3d）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1429/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段215 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段215
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream216/tmpdir`，judge
  by failing names）：A 450+450+450+1429、B 426、
  tail 13，合计 **3218 检**（基线 3211 + pin216 新增
  7 = 3218 检，A4 含 7 名全 ok），**全绿 3218/0**，
  本轮 a2 core_http_client 450/0 未现 loopback 红，
  无环境红需登记。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `81f48542`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段215）。
- 478 全扫（interp vs C）：原始 match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa
  四例解决（interp/C rc0 stdout 同；cf492840ed
  本轮原始即 match），
  有效口径 match348/timeout7，与段215 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 254->255（合并段只进一位），
  末条 stream216-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream216-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `1f42fa82b2ec5e5ee41b2b595b0573a90abd9407f97900b1732e6f9fdbcdd64c`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 299 名（本段盘点
   309 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. net 本批10名登记已闭合（含 override 名
   set_nonblocking 照先例登记）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream216/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

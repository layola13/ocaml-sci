# RESULT 段215 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段214已完工推回读（头
fb5f07c、登记臂898、无臂残余319、suite3204分段、
478 mismatch0、change_log253）。本轮只收段215
（自盘点定族承 sa_std_net_tcp_stream_read 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `fb5f07c`
（段214 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `f155d80` | DESIGN：盘点（无臂 319 名）、选族、红探针、字节不变证明 |
| `d081c6f` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `81953df` | pin：blocklist215 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `ed408ed` | registry change_log 253->254 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream215-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 898 名
（简单臂881 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 319 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_tcp_stream_quickack 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_tcp_stream_read（1253 行）、
sa_std_net_tcp_stream_read_timeout（1254 行）、
sa_std_net_tcp_stream_read_vectored（1255 行）、
sa_std_net_tcp_stream_recv_buffer_size（1256 行）、
sa_std_net_tcp_stream_send_buffer_size（1257 行）、
sa_std_net_tcp_stream_send_file（1258 行）、
sa_std_net_tcp_stream_set_deferaccept（1259 行）、
sa_std_net_tcp_stream_set_keepalive（1260 行）、
sa_std_net_tcp_stream_set_keepalive_params（1261 行）、
sa_std_net_tcp_stream_set_linger（1262 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 309 名（完工 fresh 盘点：
登记臂 908 名 = 简单臂891 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 326 含特殊/
条件/三引用臂17，残余 309；其后首名
sa_std_net_tcp_stream_set_nodelay）。

## 登记臂

`core_batch_refs`
sa_std_net_tcp_stream_quickack 臂后加
10 臂，guard 镜像 emit_core（read/read_vectored/
set_keepalive_params n>=4、send_file n>=6、
set_linger n>=3、余 5 名 n>=2；基线行号：
sa_std_net_tcp_stream_read 61430、
sa_std_net_tcp_stream_read_timeout 61517、
sa_std_net_tcp_stream_read_vectored 61439、
sa_std_net_tcp_stream_recv_buffer_size 61535、
sa_std_net_tcp_stream_send_buffer_size 61538、
sa_std_net_tcp_stream_send_file 61571、
sa_std_net_tcp_stream_set_deferaccept 61487、
sa_std_net_tcp_stream_set_keepalive 61490、
sa_std_net_tcp_stream_set_keepalive_params 61562、
sa_std_net_tcp_stream_set_linger 61556）：
sa_std_net_tcp_stream_read 经
sa_cx_net_stream_read；
sa_std_net_tcp_stream_read_timeout 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_read_vectored 经
sa_cx_net_vectored；
sa_std_net_tcp_stream_recv_buffer_size 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_send_buffer_size 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_send_file 经
sa_cx_net_send_file；
sa_std_net_tcp_stream_set_deferaccept 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_keepalive 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_keepalive_params 经
sa_cx_net_opt_set_arm；
sa_std_net_tcp_stream_set_linger 经
sa_cx_net_opt_set_arm。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_tcp_stream_read
`9eac9611d64d5a74d5aa29dd25366bd4` 56749B、
sa_std_net_tcp_stream_read_timeout
`8cc5e9a9ed4e85a7007e1383ff876b63` 55207B、
sa_std_net_tcp_stream_read_vectored
`2204637a61e2ce20f5924e193df5efde` 59803B、
sa_std_net_tcp_stream_recv_buffer_size
`fdf8278feaa0d7b9d23923b8d5139e83` 55220B、
sa_std_net_tcp_stream_send_buffer_size
`518cc3c24afa65f7a250339322a09bce` 55220B、
sa_std_net_tcp_stream_send_file
`0463f4eb6dd2a9eb13e7d67f08380663` 56413B、
sa_std_net_tcp_stream_set_deferaccept
`631fd08c5b98f6ea4f692975047ae8f3` 28385B、
sa_std_net_tcp_stream_set_keepalive
`b05ff4795f8954ef15af1c8d99d95ab0` 28377B、
sa_std_net_tcp_stream_set_keepalive_params
`03575af0a9ae4969418a5ca67dfdb70e` 28706B、
sa_std_net_tcp_stream_set_linger
`7f7e08e99371211baf16029643da0c44` 28525B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_read 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 69235B md5
`c016d78d1426c43dc31f3fd5eee84a89`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6948（read/read_vectored/
set_keepalive_params 6950、send_file 6952、
set_linger 6949），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges7004，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist215 7 检单独跑范围 2444-2450
7/0 全绿（首版 decl 对照名误取旧段名
sa_std_net_tcp_stream_quickack 致 6/1 红，修正为
本批末名 sa_std_net_tcp_stream_set_linger 后 7/0，
如实登记）；对基线 emit_c（fb5f07c）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1422/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段214 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段214
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段214 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream215/tmpdir`，judge
  by failing names）：A 450+450+450+1422、B 426、
  tail 13，合计 **3211 检**（基线 3204 + pin215 新增
  7 = 3211 检，A4 含 7 名全 ok）。a2
  core_http_client loopback 红 449/1（两次同 md5，
  基线单跑范围 533 同红，证明环境性），其余全绿，
  有效 3210 过/1 环境红；suite a 整跑被 570s 上限
  截断（test 文件留变体态，已从 HEAD 恢复后分跑
  a3/a4，如实登记）。
  日志 md5：a1 `9d453a81`、
  a2 `c927b9bb`、a3 `234c347d`、a4 `a58ee99f`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段214）。
- 478 全扫（interp vs C）：原始 match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa
  四例解决（interp/C rc0 stdout 同；cf492840ed
  本轮原始即 match），
  有效口径 match348/timeout7，与段214 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 253->254（合并段只进一位），
  末条 stream215-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream215-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `53bbf133eea513c0c3bd2480ad314a7ee091347130a8895950c6de38c7e802d8`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 309 名（本段盘点
   319 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. net 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream215/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

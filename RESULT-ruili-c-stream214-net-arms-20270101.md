# RESULT 段214 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段213已完工推回读（头
658e73a、登记臂888、无臂残余329、suite3197分段、
478 mismatch0、change_log252）。本轮只收段214
（自盘点定族承 sa_std_net_tcp_listener_ttl 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `658e73a`
（段213 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `74f7263` | DESIGN：盘点（无臂 329 名）、选族、红探针、字节不变证明 |
| `ea944fc` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `6f72a60` | pin：blocklist214 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `e06a2e7` | registry change_log 252->253 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream214-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 888 名
（简单臂871 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 329 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_tcp_listener_try_clone 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_tcp_listener_ttl（1243 行）、
sa_std_net_tcp_stream_deferaccept（1244 行）、
sa_std_net_tcp_stream_from_raw_fd（1245 行）、
sa_std_net_tcp_stream_keepalive（1246 行）、
sa_std_net_tcp_stream_linger（1247 行）、
sa_std_net_tcp_stream_local_addr（1248 行）、
sa_std_net_tcp_stream_nodelay（1249 行）、
sa_std_net_tcp_stream_peek（1250 行）、
sa_std_net_tcp_stream_peer_addr（1251 行）、
sa_std_net_tcp_stream_quickack（1252 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 319 名（完工 fresh 盘点：
登记臂 898 名 = 简单臂881 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 336 含特殊/
条件/三引用臂17，残余 319；其后首名
sa_std_net_tcp_stream_read）。

## 登记臂

`core_batch_refs`
sa_std_net_tcp_listener_try_clone 臂后加
10 臂，guard 镜像 emit_core（linger n>=3、
peek n>=4、余 8 名 n>=2；基线行号：
sa_std_net_tcp_listener_ttl 61502、
sa_std_net_tcp_stream_deferaccept 61493、
sa_std_net_tcp_stream_from_raw_fd 61400、
sa_std_net_tcp_stream_keepalive 61496、
sa_std_net_tcp_stream_linger 61508、
sa_std_net_tcp_stream_local_addr 61361、
sa_std_net_tcp_stream_nodelay 61478、
sa_std_net_tcp_stream_peek 61382、
sa_std_net_tcp_stream_peer_addr 61364、
sa_std_net_tcp_stream_quickack 61490）：
sa_std_net_tcp_listener_ttl 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_deferaccept 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_from_raw_fd 经
sa_cx_net_from_raw_fd；
sa_std_net_tcp_stream_keepalive 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_linger 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_local_addr 经
sa_cx_net_local_addr；
sa_std_net_tcp_stream_nodelay 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_peek 经
sa_cx_net_stream_peek_std；
sa_std_net_tcp_stream_peer_addr 经
sa_cx_net_peer_addr；
sa_std_net_tcp_stream_quickack 经
sa_cx_net_opt_get_arm。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_tcp_listener_ttl
`9294e58490d2cfee31f024b69686247b` 55184B、
sa_std_net_tcp_stream_deferaccept
`52d33b3fd5b300e4f03c77e9fdc996c8` 55210B、
sa_std_net_tcp_stream_from_raw_fd
`fdcec1eff770c1daf9dcda2d4d2923c4` 55752B、
sa_std_net_tcp_stream_keepalive
`e2ecb06cc68e087b110f3daf73c4f0ab` 55202B、
sa_std_net_tcp_stream_linger
`c04279aea819dbb67e332a5314d51b73` 55346B、
sa_std_net_tcp_stream_local_addr
`fe00b7bf5e6c10b4257d9b0da1567143` 57430B、
sa_std_net_tcp_stream_nodelay
`b4612a8d90318b2272117b258b9f29a9` 55194B、
sa_std_net_tcp_stream_peek
`e80d76640001a05c2c8b0f24b1f8a699` 56352B、
sa_std_net_tcp_stream_peer_addr
`5947495095182ced6cafa36cd56bd778` 57530B、
sa_std_net_tcp_stream_quickack
`3bb15e3c7e305e0a358e7e3242519548` 55198B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_listener_ttl 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 66309B md5
`0ab71228d643f2ca771e8497f25adafc`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6948（linger 6949、peek 6950），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges6996，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist214 7 检单独跑范围 2437-2443
7/0 全绿（首版即绿，decl 对照名取本批末名
sa_std_net_tcp_stream_quickack，未误取旧段名）；
对基线 emit_c（658e73a）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1415/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段213 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段213
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段213 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream214/tmpdir`，judge
  by failing names）：A 450+450+450+1415、B 426、
  tail 13，合计 **3204 检**（基线 3197 + pin214 新增
  7 = 3204 检，A4 含 7 名全 ok）。全分段全绿，
  无 loopback 环境红；a1 首跑被服务重启打断
  （test 文件留变体态，已从 HEAD 恢复后单独重跑
  a1 恢复 450/0 全绿，如实登记）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `5e2d16c9`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段213）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同；29755ec96b/
  cf492840ed 本轮原始即 match），
  有效口径 match348/timeout7，与段213 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 252->253（合并段只进一位），
  末条 stream214-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream214-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `54d2c815af3e0a5c5a45581816f89b46ff403ede7a1c6b2bec0e250d2d133302`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 319 名（本段盘点
   329 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream214/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

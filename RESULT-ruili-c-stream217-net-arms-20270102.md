# RESULT 段217 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段216已完工推回读（头
405eb40、登记臂918、无臂残余299、suite3218分段全绿、
478 mismatch0 有效match348/timeout7、change_log255）。
本轮只收段217
（自盘点定族承 sa_std_net_tcp_stream_ttl 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `405eb40`
（段216 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `18364df` | DESIGN：盘点（无臂 299 名）、选族、红探针、字节不变证明 |
| `7b999c1` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +53 行） |
| `f14f53e` | pin：blocklist217 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `3108d3c` | registry change_log 255->256 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream217-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 918 名
（简单臂901 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 299 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_tcp_stream_try_clone 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_tcp_stream_ttl（1273 行）、
sa_std_net_tcp_stream_write_timeout（1275 行）、
sa_std_net_tcp_stream_write_vectored（1276 行）、
sa_std_net_to_socket_addr_list（1433 行）、
sa_std_net_udp_bind（1303 行）、
sa_std_net_udp_broadcast（1304 行）、
sa_std_net_udp_connect（1305 行）、
sa_std_net_udp_connect_addr（1306 行）、
sa_std_net_udp_from_raw_fd（1307 行）、
sa_std_net_udp_join_multicast_v4（1308 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/
probe_externs/emit_core）。
本段后无臂残余 289 名（完工 fresh 盘点：
登记臂 928 名 = 简单臂911 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 306 含特殊/
条件/三引用臂17，残余 289；其后首名
sa_std_net_udp_join_multicast_v6）。

## 登记臂

`core_batch_refs`
sa_std_net_tcp_stream_try_clone 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_net_tcp_stream_ttl 61638、
sa_std_net_tcp_stream_write_timeout 61626、
sa_std_net_tcp_stream_write_vectored 61548、
sa_std_net_to_socket_addr_list 62217、
sa_std_net_udp_bind 61749、
sa_std_net_udp_broadcast 61858、
sa_std_net_udp_connect 61770、
sa_std_net_udp_connect_addr 61773、
sa_std_net_udp_from_raw_fd 61788、
sa_std_net_udp_join_multicast_v4 61815）：
sa_std_net_tcp_stream_ttl n>=2 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_write_timeout n>=2 经
sa_cx_net_opt_get_arm；
sa_std_net_tcp_stream_write_vectored n>=4 经
sa_cx_net_vectored；
sa_std_net_to_socket_addr_list n>=4 经
sa_cx_net_to_addr_list；
sa_std_net_udp_bind n>=4 经
sa_cx_net_udp_bind；
sa_std_net_udp_broadcast n>=2 经
sa_cx_net_opt_get_arm；
sa_std_net_udp_connect n>=4 经
sa_cx_net_udp_connect；
sa_std_net_udp_connect_addr n>=2 经
sa_cx_net_udp_connect_addr；
sa_std_net_udp_from_raw_fd n>=2 经
sa_cx_net_from_raw_fd；
sa_std_net_udp_join_multicast_v4 n>=0 空引用
（emit_core 无 guard 恒 "0"，仿空引用先例）。
9 名单 helper value、1 名空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_tcp_stream_ttl
`50cdcdda078da04f0251245271b9ebc7` 55178B、
sa_std_net_tcp_stream_write_timeout
`6e4cb8e75f5690ef83f1b1898fe01e23` 55210B、
sa_std_net_tcp_stream_write_vectored
`c1bbdf2fe9480ae9871a4204b6c851fa` 59806B、
sa_std_net_to_socket_addr_list
`66966d534ac48590da7e59b122c59115` 62037B、
sa_std_net_udp_bind
`313198e950df3f753fc1afbb3211bbc8` 62854B、
sa_std_net_udp_broadcast
`21c21bc3bed40145d9375d9fc07ce342` 55177B、
sa_std_net_udp_connect
`add130c80b24fef836766d44aaff874a` 52818B、
sa_std_net_udp_connect_addr
`798bedd8143281a7fa2a50accf076d4e` 29054B、
sa_std_net_udp_from_raw_fd
`347b273d216faecfbc347546abca9b2e` 55731B、
sa_std_net_udp_join_multicast_v4
`b446aeeba0b4fbe3cd0bd6387ad04a0c` 26320B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_ttl 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 76621B md5
`dfa2cd851377d152088ec8e803062f13`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6945-6950（随 guard 参量），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges6998，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist217 7 检单独跑范围 2458-2464
7/0 全绿（首版即绿，decl 对照名取本批末名
sa_std_net_udp_join_multicast_v4）；对基线 emit_c
（405eb40）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1436/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段216 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段216
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream217/tmpdir`，judge
  by failing names）：A 450+450+450+1436、B 426、
  tail 13，合计 **3225 检**（基线 3218 + pin217 新增
  7 = 3225 检，A4 含 7 名全 ok），**全绿 3225/0**，
  本轮 a2 core_http_client 450/0 未现 loopback 红，
  无环境红需登记。偏差：首轮 A 段外层 timeout 540
  在 a3 中途截断（a1/a2 已绿落盘），a3/a4 以
  SEG_ONLY 分跑补齐，test 文件已恢复核对；
  每单次测试仍在 10 分钟上限内。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `f502503a`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段216）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同），
  有效口径 match348/timeout7，与段216 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 255->256（合并段只进一位），
  末条 stream217-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream217-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `1767d3cfa1a47b0a84db8f8a2f779ead4a8bea8f5767f4ff4e918b49ae4f014d`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 289 名（本段盘点
   299 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. net 本批10名登记已闭合（含空引用名
   join_multicast_v4 照先例登记）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream217/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

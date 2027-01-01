# RESULT 段224 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段223已完工推回读（头
2226662、登记臂988、无臂残余229、suite3267分段全绿、
478 mismatch0、change_log262）。
本轮只收段224
（自盘点定族承 sa_std_net_unix_datagram_peer_cred 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `2226662`
（段223 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `f3a101b` | DESIGN：盘点（无臂 229 名）、选族、红探针、字节不变证明 |
| `d0a6041` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `a751ffd` | pin：blocklist224 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `5e2e20c` | registry change_log 262->263 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream224-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 988 名
（简单臂971 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 229 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_unix_datagram_peer_addr 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_unix_datagram_peer_cred（1392 行）、
sa_std_net_unix_datagram_recv_from（1390 行）、
sa_std_net_unix_datagram_send_to（1388 行）、
sa_std_net_unix_datagram_send_to_addr（1389 行）、
sa_std_net_unix_datagram_set_mark（1386 行）、
sa_std_net_unix_datagram_set_passcred（1384 行）、
sa_std_net_unix_datagram_shutdown（1387 行）、
sa_std_net_unix_datagram_try_clone（1380 行）、
sa_std_net_unix_datagram_unbound（1374 行）、
sa_std_net_unix_listen_addr（1361 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/
probe_externs/emit_core）。
本段后无臂残余 219 名（完工 fresh 盘点：
登记臂 998 名 = 简单臂981 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 236 含特殊/
条件/三引用臂17，残余 219；其后首名
sa_std_net_unix_listener_from_raw_fd）。

## 登记臂

`core_batch_refs`
sa_std_net_unix_datagram_peer_addr 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_net_unix_datagram_peer_cred 62437、
sa_std_net_unix_datagram_recv_from 62431、
sa_std_net_unix_datagram_send_to 62425、
sa_std_net_unix_datagram_send_to_addr 62428、
sa_std_net_unix_datagram_set_mark 62419、
sa_std_net_unix_datagram_set_passcred 62413、
sa_std_net_unix_datagram_shutdown 62422、
sa_std_net_unix_datagram_try_clone 62401、
sa_std_net_unix_datagram_unbound 62383、
sa_std_net_unix_listen_addr 62344）：
unbound n>=1，
set_mark/set_passcred/shutdown/try_clone/
listen_addr n>=2，peer_cred n>=4，
recv_from/send_to_addr n>=5，send_to n>=6；
sa_std_net_unix_datagram_peer_cred 经
sa_cx_net_unix_peer_cred；
sa_std_net_unix_datagram_recv_from 经
sa_cx_net_unix_datagram_recv_from；
sa_std_net_unix_datagram_send_to 经
sa_cx_net_unix_datagram_send_to；
sa_std_net_unix_datagram_send_to_addr 经
sa_cx_net_unix_datagram_send_to_addr；
sa_std_net_unix_datagram_set_mark 经
sa_cx_net_opt_set_arm；
sa_std_net_unix_datagram_set_passcred 经
sa_cx_net_opt_set_arm；
sa_std_net_unix_datagram_shutdown 经
sa_cx_net_unix_datagram_shutdown；
sa_std_net_unix_datagram_try_clone 经
sa_cx_net_try_clone；
sa_std_net_unix_datagram_unbound 经
sa_cx_net_unix_datagram_unbound；
sa_std_net_unix_listen_addr 经
sa_cx_net_unix_listen_addr。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_unix_datagram_peer_cred
`b112d4eebb011f63b40d7ea18338de4e` 54978B、
sa_std_net_unix_datagram_recv_from
`bff9fb7ea2e8a989eac1aa0474eb9efb` 57518B、
sa_std_net_unix_datagram_send_to
`25f41835b7f7013947919a55d3ae3da9` 57195B、
sa_std_net_unix_datagram_send_to_addr
`d2ac748803a9965f55d220fa08e850e1` 57010B、
sa_std_net_unix_datagram_set_mark
`fb73254bd91e055929095cfc975c3c82` 28366B、
sa_std_net_unix_datagram_set_passcred
`534c21bff55bcae10170645a44747336` 28382B、
sa_std_net_unix_datagram_shutdown
`eaf1907aecd61eab5d0d8c08fb6d6a5f` 27577B、
sa_std_net_unix_datagram_try_clone
`77b6ba1b707baf2085332053b3b12ba1` 56202B、
sa_std_net_unix_datagram_unbound
`4b86498df36cbb2766c1b43e128a0221` 55452B、
sa_std_net_unix_listen_addr
`95d0601edc7c6fbda058c0308d74a967` 58129B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_unix_datagram_peer_cred 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 71757B md5
`7b327355bba65727328cb2f08d7a1080`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6947（unbound n>=1）/
6948（n>=2 五名）/6950（peer_cred n>=4）/
6951（n>=5 两名）/6952（send_to n>=6），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges7004，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist224 7 检单独跑范围 2507-2513
7/0 全绿（decl 对照名取本批末名
sa_std_net_unix_listen_addr，首版取对、无段223式偏差）；
对基线 emit_c
（2226662）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1485/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段223 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段223
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream224/tmpdir`，judge
  by failing names）：A 450+450+450+1485、B 426、
  tail 13，合计 **3274 检**（基线 3267 + pin224 新增
  7 = 3274 检，A4 含 7 名全 ok），**3274 过/0 红**
  全绿；a2 `emit_c core_http_client` 本轮 450/0
  未现 loopback 红，故无基线复现需求（如实登记，
  非漏跑）。A 段分 a1/a2 同跑、a3、a4 分跑
  （每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `503325ae`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段223 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/timeout7，与段223 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 262->263（合并段只进一位），
  末条 stream224-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream224-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `cf99bc4ebe68fda691eacc529c48b29e339c22caabf021c0ab021cfdc21702c3`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 219 名（本段盘点
   229 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream224/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

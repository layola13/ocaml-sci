# RESULT 段212 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段211已完工推回读（头
acb0d1c、登记臂868、无臂残余349、suite3183分段、
478 mismatch0、change_log250）。本轮只收段212
（自盘点定族承 sa_std_net_socket_getsockopt_int 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `acb0d1c`
（段211 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `842af92` | DESIGN：盘点（无臂 349 名）、选族、红探针、字节不变证明 |
| `30a5e8b` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +50 行） |
| `285a134` | pin：blocklist212 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `04478d1` | registry change_log 250->251 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream212-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 868 名
（简单臂851 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 349 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_socket_getsockopt 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_socket_getsockopt_int（1424 行）、
sa_std_net_socket_setsockopt（1421 行）、
sa_std_net_socket_setsockopt_int（1423 行）、
sa_std_net_tcp_accept（1226 行）、
sa_std_net_tcp_accept_addr（1227 行）、
sa_std_net_tcp_connect（1228 行）、
sa_std_net_tcp_connect_timeout（1229 行）、
sa_std_net_tcp_connect_timeout_addr（1230 行）、
sa_std_net_tcp_connect_timeout_all（1231 行）、
sa_std_net_tcp_listen（1232 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/probe_externs/
emit_core）。
本段后无臂残余 339 名（完工 fresh 盘点：
登记臂 878 名 = 简单臂861 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 356 含特殊/
条件/三引用臂17，残余 339；其后首名
sa_std_net_tcp_listener_from_raw_fd）。

## 登记臂

`core_batch_refs`
sa_std_net_socket_getsockopt 臂后加
10 臂，guard 镜像 emit_core
（sa_std_net_socket_getsockopt_int 61920、
sa_std_net_socket_setsockopt 61906、
sa_std_net_socket_setsockopt_int 61916、
sa_std_net_tcp_accept 61251、
sa_std_net_tcp_accept_addr 61254、
sa_std_net_tcp_connect 61266、
sa_std_net_tcp_connect_timeout 61269、
sa_std_net_tcp_connect_timeout_addr 61275、
sa_std_net_tcp_connect_timeout_all 61272、
sa_std_net_tcp_listen 61248，
均为基线行号）：
sa_std_net_socket_getsockopt_int `n>=4` 经
sa_cx_net_getsockopt_int；
sa_std_net_socket_setsockopt `n>=5` 经
sa_cx_net_setsockopt；
sa_std_net_socket_setsockopt_int `n>=4` 经
sa_cx_net_setsockopt_int；
sa_std_net_tcp_accept `n>=2` 经
sa_cx_net_accept；
sa_std_net_tcp_accept_addr `n>=3` 经
sa_cx_net_accept；
sa_std_net_tcp_connect `n>=4` 经
sa_cx_net_connect；
sa_std_net_tcp_connect_timeout `n>=5` 经
sa_cx_net_connect_timeout_arm；
sa_std_net_tcp_connect_timeout_addr `n>=3` 经
sa_cx_net_connect_timeout_addr_arm；
sa_std_net_tcp_connect_timeout_all `n>=5` 经
sa_cx_net_connect_timeout_arm；
sa_std_net_tcp_listen `n>=5` 经
sa_cx_net_listen。
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_socket_getsockopt_int
`b696cf26308f559e84c5e848972b9f68` 55298B、
sa_std_net_socket_setsockopt
`28ffa833a1e04c101fe0d8236fcd8bb0` 29578B、
sa_std_net_socket_setsockopt_int
`de60f6da91ba33786102f031c9548a51` 28383B、
sa_std_net_tcp_accept
`6af3187dee5558c2a67a71200abef079` 58295B、
sa_std_net_tcp_accept_addr
`9317103fc8aaafdaf01b4f6778f96f69` 58396B、
sa_std_net_tcp_connect
`6426fbc943bcb64e40ec7399a337bd4a` 63081B、
sa_std_net_tcp_connect_timeout
`8fb578c872bb2fb9dd46f9ae563e0704` 63861B、
sa_std_net_tcp_connect_timeout_addr
`26f6f02ecd5a85d049231c75872fbff7` 58706B、
sa_std_net_tcp_connect_timeout_all
`73874450cb6e0583fed02d6ac0b6c3be` 63873B、
sa_std_net_tcp_listen
`372ef40111f8493eb39b4997d9d0a0a5` 63692B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_socket_getsockopt_int 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 79936B md5
`cfc526878642ae8a0f0a184d5ce22b78`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321（ref_edges tcp_accept 6948、
tcp_accept_addr/tcp_connect_timeout_addr 6949、
socket_getsockopt_int/socket_setsockopt_int/
tcp_connect 6950、
socket_setsockopt/tcp_connect_timeout/
tcp_connect_timeout_all/tcp_listen 6951），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges7013，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist212 7 检单独跑范围 2423-2429
7/0 全绿；对基线 emit_c（acb0d1c）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 首跑 1401/0 全绿，
本批名未撞旧 pin 计数，如实登记。
（pin 生成首版对照名替换误伤首名成
getsockopt_int_int，单独跑 5/2 红定位后修正重生成，
未入提交。）

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段211 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段211
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段211 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream212/tmpdir`，judge
  by failing names）：A 450+450+450+1401、B 426、
  tail 13，合计 **3190 检**（基线 3183 + pin212 新增
  7 = 3190 检，A4 含 7 名全 ok）。a2 首跑 449/1，
  唯一红 emit_c core_http_client（已知 loopback
  环境红），单独重跑 a2 恢复 450/0 全绿；
  其余分段首跑全绿。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `b1c5eb0f`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段211）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同；29755ec96b/
  cf492840ed 本轮原始即 match），
  有效口径 match348/timeout7，与段211 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 250->251（合并段只进一位），
  末条 stream212-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream212-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `82a4df8eae8094208ad7c87363318e253be04eda6e8e7501fe5ec5d2bbf85284`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 339 名（本段盘点
   349 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream212/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

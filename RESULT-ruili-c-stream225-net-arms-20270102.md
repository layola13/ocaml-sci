# RESULT 段225 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段224已完工推回读（头
b4ccad6、登记臂998、无臂残余219、suite3274分段全绿、
478 mismatch0、change_log263）。
本轮只收段225
（自盘点定族承 sa_std_net_unix_listener_from_raw_fd 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `b4ccad6`
（段224 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `5fe20c7` | DESIGN：盘点（无臂 219 名）、选族、红探针、字节不变证明 |
| `cbab01d` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `17cf479` | pin：blocklist225 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `5d695f6` | registry change_log 263->264 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream225-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 998 名
（简单臂981 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 219 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_unix_listen_addr 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_unix_listener_from_raw_fd（1365 行）、
sa_std_net_unix_listener_local_addr（1363 行）、
sa_std_net_unix_listener_try_clone（1364 行）、
sa_std_net_unix_pair（1358 行）、
sa_std_net_unix_stream_from_raw_fd（1369 行）、
sa_std_net_unix_stream_local_addr（1366 行）、
sa_std_net_unix_stream_passcred（1371 行）、
sa_std_net_unix_stream_peer_addr（1367 行）、
sa_std_net_unix_stream_peer_cred（1373 行）、
sa_std_net_unix_stream_set_mark（1372 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/
probe_externs/emit_core）。
本段后无臂残余 209 名（完工 fresh 盘点：
登记臂 1008 名 = 简单臂991 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 226 含特殊/
条件/三引用臂17，残余 209；其后首名
sa_std_net_unix_stream_set_passcred）。

## 登记臂

`core_batch_refs`
sa_std_net_unix_listen_addr 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_net_unix_listener_from_raw_fd 62407、
sa_std_net_unix_listener_local_addr 62401、
sa_std_net_unix_listener_try_clone 62404、
sa_std_net_unix_pair 62386、
sa_std_net_unix_stream_from_raw_fd 62419、
sa_std_net_unix_stream_local_addr 62410、
sa_std_net_unix_stream_passcred 62425、
sa_std_net_unix_stream_peer_addr 62413、
sa_std_net_unix_stream_peer_cred 62431、
sa_std_net_unix_stream_set_mark 62428）：
peer_cred n>=4，其余 9 名 n>=2；
sa_std_net_unix_listener_from_raw_fd 经
sa_cx_net_from_raw_fd；
sa_std_net_unix_listener_local_addr 经
sa_cx_net_unix_local_addr；
sa_std_net_unix_listener_try_clone 经
sa_cx_net_try_clone；
sa_std_net_unix_pair 经
sa_cx_net_unix_pair；
sa_std_net_unix_stream_from_raw_fd 经
sa_cx_net_from_raw_fd；
sa_std_net_unix_stream_local_addr 经
sa_cx_net_unix_local_addr；
sa_std_net_unix_stream_passcred 经
sa_cx_net_opt_get_arm；
sa_std_net_unix_stream_peer_addr 经
sa_cx_net_unix_peer_addr；
sa_std_net_unix_stream_peer_cred 经
sa_cx_net_unix_peer_cred；
sa_std_net_unix_stream_set_mark 经
sa_cx_net_opt_set_arm；
10 名单 helper value、无空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5
sa_std_net_unix_listener_from_raw_fd
`3b366c85c495e521c16740c70db0437a` 55761B、
sa_std_net_unix_listener_local_addr
`482905d9c92c641257483f225af68b99` 57645B、
sa_std_net_unix_listener_try_clone
`3ed7dc5d7ffe19c0e0f89e34c2d60a25` 56202B、
sa_std_net_unix_pair
`2bbb29010c1972baeec737391b987e90` 55764B、
sa_std_net_unix_stream_from_raw_fd
`7d7d2152ff15df9675ed3a94a4042559` 55755B、
sa_std_net_unix_stream_local_addr
`d0abc97001e10361116ab9b0737c892c` 57639B、
sa_std_net_unix_stream_passcred
`cc08e727aaf83232d1770bd11bcb9526` 55201B、
sa_std_net_unix_stream_peer_addr
`49f96653b38cb26e22c16b2bd32b28eb` 57632B、
sa_std_net_unix_stream_peer_cred
`388a40f43c34de4f70e5225898b556ff` 54972B、
sa_std_net_unix_stream_set_mark
`7f714b7f99aee32fa87f8c9f653f9c8a` 28360B；
10 名合源 aligned777/uncovered1（仅
sa_std_net_unix_listener_from_raw_fd 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 66777B md5
`5673183614ae6315cb4f3a7b7f754931`。

补臂后：逐名 uncovered0，
aligned778/families16/declared438/named457/
unnamed321/ref_edges6948（n>=2 九名）/
6950（peer_cred n>=4），
**C md5 逐名同基线**；合源
aligned787/uncovered0/families25/declared447/
named466/unnamed321/ref_edges6995，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist225 7 检单独跑范围 2514-2520
7/0 全绿（decl 对照名取本批末名
sa_std_net_unix_stream_set_mark；family_covers
ws_prefix=2 在源序首名
sa_std_net_unix_listener_from_raw_fd，首版误置
peer_cred 致 6/1，修正后 7/0，如实登记）；
对基线 emit_c
（b4ccad6）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1492/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段224 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段224
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream225/tmpdir`，judge
  by failing names）：A 450+450+450+1492、B 426、
  tail 13，合计 **3281 检**（基线 3274 + pin225 新增
  7 = 3281 检，A4 含 7 名全 ok），**3280 过/1 红**：
  唯一红 a2 `emit_c core_http_client` loopback 环境红，
  基线 emit_c（b4ccad6）单跑范围 533 复现 0/1 同 FAIL，
  证明环境性。A 首跑 timeout570 在 a3 截断（test 文件
  已恢复），a3/a4 分跑补齐；a4 首跑被服务重启打断后
  重跑 1492/0（每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、
  a2 `c927b9bb`、a3 `234c347d`、a4 `66b1d682`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段224 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/timeout7，与段224 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 263->264（合并段只进一位），
  末条 stream225-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream225-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `82488f223fa1853bfe230e35675d794274dbf7e15ed7b5513d58c2cbac5c055e`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 209 名（本段盘点
   219 - 本批 10；含 process_ext 通用臂 16 名），语料外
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
（`.tmp/stream225/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

# RESULT 段232 tls/tui 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段231已完工推回读（头
8cb4d1a、登记臂1068、无臂残余149、suite3323分段
3323过/0红、478 mismatch0 有效 match348/timeout7、
change_log270）。本轮只收段232
（自盘点定族承
sa_std_tls_client_config_set_verify_self_signed 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `8cb4d1a`
（段231 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `3f63dfb` | DESIGN：盘点（无臂 149 名）、选族、红探针、字节不变证明 |
| `adbba36` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `f652e77` | pin：blocklist232 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `eba1128` | registry change_log 270->271 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream232-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1068 名
（简单臂1051 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 149 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承
sa_std_tls_client_config_set_server_name 之后，
跳过已登记特殊/条件/三引用臂）：
sa_std_tls_client_config_set_verify_self_signed
（437 行）、
sa_std_tls_client_peer_cert_json（457 行）、
sa_std_tls_client_supported（438 行）、
sa_std_tls_server_buffer_data（416 行）、
sa_std_tls_shaped_connect（462 行）、
sa_std_tui_clear（1589 行）、
sa_std_tui_create（1583 行）、
sa_std_tui_destroy（1584 行）、
sa_std_tui_enter（1585 行）、
sa_std_tui_feed（1595 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有
probe_externs/fs 名单承载；
10 名均不在 stream145 provider/override 名单，
10 名带引号出现恰 3 处（core_externs/
probe或fs名单/emit_core）。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（client_supported 与 server/shaped_supported 同臂，
只登记本批名），未跳名未扩围。
本段后无臂残余 139 名（完工 fresh 盘点：
登记臂 1078 名 = 简单臂1061 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 156 含特殊/
条件/三引用臂17，残余 139；其后首名
sa_std_tui_flush）。

## 登记臂

`core_batch_refs`
sa_std_tls_client_config_set_server_name 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_tls_client_config_set_verify_self_signed 59536、
sa_std_tls_client_peer_cert_json 59619、
sa_std_tls_client_supported 59542、
sa_std_tls_server_buffer_data 59399、
sa_std_tls_shaped_connect 59624、
sa_std_tui_clear 63514、
sa_std_tui_create 63496、
sa_std_tui_destroy 63499、
sa_std_tui_enter 63502、
sa_std_tui_feed 63532）：
set_verify_self_signed n>=2、
peer_cert_json n>=2、
client_supported n>=1、server_buffer_data n>=1、
shaped_connect n>=6、
tui_clear n>=1、tui_create n>=3、tui_destroy n>=1、
tui_enter n>=1、tui_feed n>=3；
sa_std_tls_client_config_set_verify_self_signed 经
sa_cx_oc1_set_flag；
sa_std_tls_client_peer_cert_json 经 sa_cx_oe1_peer；
sa_std_tls_client_supported 经 sa_cx_oc1_supported；
sa_std_tls_server_buffer_data 经 sa_cx_probe_data；
sa_std_tls_shaped_connect 经 sa_cx_of1_connect；
sa_std_tui_clear 经 sa_cx_tui_clear；
sa_std_tui_create 经 sa_cx_tui_create；
sa_std_tui_destroy 经 sa_cx_tui_destroy；
sa_std_tui_enter 经 sa_cx_tui_enter；
sa_std_tui_feed 经 sa_cx_tui_feed；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；tls 5 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029，tui 5 名同形
aligned912/families15/declared498/named517/
unnamed395/ref_edges8050。C md5
sa_std_tls_client_config_set_verify_self_signed
`1951c31c9aab4b7eff7d317cc3bd2a5c` 11567B、
sa_std_tls_client_peer_cert_json
`f3b8b727920b28614e841d7faa6912bf` 37809B、
sa_std_tls_client_supported
`9d537f346c1d826a42a9989d61d383d3` 37398B、
sa_std_tls_server_buffer_data
`4a7616efcea76789734f766e7363d123` 21702B、
sa_std_tls_shaped_connect
`904b78e2c268d2c204d7d9f419537406` 40114B、
sa_std_tui_clear
`9d02632d8d6d578e7f99c9bf1b252dc0` 31254B、
sa_std_tui_create
`3a336315724bd20793df1261af76748c` 58880B、
sa_std_tui_destroy
`7790f3fc9d3a0bef160b03bfb888f5ea` 31709B、
sa_std_tui_enter
`696c7d757e7281f41f0a53e82c3415bc` 32716B、
sa_std_tui_feed
`273a5d0f1c3f1f42976d9310dfe8e58a` 31854B；
10 名合源 aligned975/uncovered1（仅
sa_std_tls_client_config_set_verify_self_signed 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families17/
declared555/named575/unnamed400/ref_edges8287，
C 79249B md5
`1c9de831f1c7c2d8b4784b6edbca40e4`。

补臂后：逐名 uncovered0，
tls 5 名 aligned292/families14/declared203/
named220/unnamed72/ref_edges1034/1034/1033/
1033/1038（按上列名序），
tui 5 名 aligned913/families16/declared499/
named518/unnamed395/ref_edges8054/8056/8054/
8054/8056，
**C md5 逐名同基线**；合源
aligned985/uncovered0/families27/declared565/
named585/unnamed400/ref_edges8338，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist232 7 检单独跑范围 2563-2569
7/0 全绿（decl 对照名取本批末名
sa_std_tui_feed，
guard+3=6 参；
family_covers ws_prefix=2 在源序首名
sa_std_tls_client_config_set_verify_self_signed）；
首版 pin 即绿（对照名已按段231教训核对）。
对基线 emit_c
（8cb4d1a）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1541/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段231 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段231
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream232/tmpdir`，judge
  by failing names）：A 450+450+450+1541、B 426、
  tail 13，合计 **3330 检**（基线 3323 + pin232 新增
  7 = 3330 检，A4 含 7 名全 ok），**3330 过/0 红**：
  本轮 a2 `emit_c core_http_client` loopback 通过
  450/0，无红需基线复现。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `a69724ce`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段231 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/mismatch0/timeout7，与段231 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 270->271（合并段只进一位），
  末条 stream232-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream232-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `8c794aaef0585aba895077a4b0ccc9f61a67b310085cfebd7baf5eb499144838`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 139 名（本段盘点
   149 - 本批 10），
   语料外 minim uncovered=1 形仍在，后续按用户放行
   小族合并每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. tls/tui 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream232/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

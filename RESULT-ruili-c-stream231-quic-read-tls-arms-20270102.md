# RESULT 段231 quic/read/tls 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段230已完工推回读（头
1aa22a0、登记臂1058、无臂残余159、suite3316分段
3316过/0红、478 mismatch0 有效 match348/timeout7、
change_log269）。本轮只收段231
（自盘点定族承 sa_std_quic_buffer_len 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `1aa22a0`
（段230 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `a586eac` | DESIGN：盘点（无臂 159 名）、选族、红探针、字节不变证明 |
| `c5cfa7d` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `7e2db30` | pin：blocklist231 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `38781c5` | registry change_log 269->270 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream231-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1058 名
（简单臂1041 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 159 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承
sa_std_quic_buffer_free 之后，
跳过已登记特殊/条件/三引用臂）：
sa_std_quic_buffer_len（419 行）、
sa_std_quic_capabilities_json（407 行）、
sa_std_quic_constants_json（407 行）、
sa_std_read（1036 行）、
sa_std_tls_client_config_add_ca_file（434 行）、
sa_std_tls_client_config_add_ca_memory（435 行）、
sa_std_tls_client_config_free（432 行）、
sa_std_tls_client_config_new（431 行）、
sa_std_tls_client_config_set_insecure_no_verification
（436 行）、
sa_std_tls_client_config_set_server_name（433 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有
probe_externs/fs 名单承载；
10 名均不在 stream145 provider/override 名单，
10 名带引号出现恰 3 处（core_externs/
probe或fs名单/emit_core）。
特殊情形：无通用臂名，10 名全 emit_core 显式臂，
未跳名未扩围。
本段后无臂残余 149 名（完工 fresh 盘点：
登记臂 1068 名 = 简单臂1051 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 166 含特殊/
条件/三引用臂17，残余 149；其后首名
sa_std_tls_client_config_set_verify_self_signed）。

## 登记臂

`core_batch_refs`
sa_std_quic_buffer_free 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_quic_buffer_len 59378、
sa_std_quic_capabilities_json 59260、
sa_std_quic_constants_json 59266、
sa_std_read 61555、
sa_std_tls_client_config_add_ca_file 59469、
sa_std_tls_client_config_add_ca_memory 59474、
sa_std_tls_client_config_free 59461、
sa_std_tls_client_config_new 59458、
sa_std_tls_client_config_set_insecure_no_verification
59479、
sa_std_tls_client_config_set_server_name 59464）：
quic_buffer_len n>=1、
quic_capabilities_json n>=1、
quic_constants_json n>=1、read n>=4、
tls_client_config_add_ca_file n>=3、
tls_client_config_add_ca_memory n>=3、
tls_client_config_free n>=1、
tls_client_config_new n>=1、
tls_client_config_set_insecure_no_verification n>=2、
tls_client_config_set_server_name n>=3；
sa_std_quic_buffer_len 经 sa_cx_probe_len；
sa_std_quic_capabilities_json 经 sa_cx_probe_const；
sa_std_quic_constants_json 经 sa_cx_probe_const；
sa_std_read 经 sa_cx_fs_std_read；
sa_std_tls_client_config_add_ca_file 经
sa_cx_oc1_add_ca；
sa_std_tls_client_config_add_ca_memory 经
sa_cx_oc1_add_ca；
sa_std_tls_client_config_free 经 sa_cx_oc1_cfg_free；
sa_std_tls_client_config_new 经 sa_cx_oc1_cfg_new；
sa_std_tls_client_config_set_insecure_no_verification 经
sa_cx_oc1_set_flag；
sa_std_tls_client_config_set_server_name 经
sa_cx_oc1_set_name；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；probe 9 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029，read 一名
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5
sa_std_quic_buffer_len
`69ed23dc951f3ba48eaf6be27e7f764b` 11355B、
sa_std_quic_capabilities_json
`6454794e435db0acce8b49c068bade4e` 39155B、
sa_std_quic_constants_json
`21a25228e48372b76efe16ad9194eb47` 39213B、
sa_std_read
`635f8363c5599c9556e70166d740550e` 56293B、
sa_std_tls_client_config_add_ca_file
`18967e4d0760e448364e7990a282e09b` 15210B、
sa_std_tls_client_config_add_ca_memory
`09f9ce83805418e087d866146bac6059` 15216B、
sa_std_tls_client_config_free
`0161d8a152579d63100c7319b213f645` 11279B、
sa_std_tls_client_config_new
`4e00402428ebcdebf82756f9957aa1c6` 38539B、
sa_std_tls_client_config_set_insecure_no_verification
`13c4f79e1423838e32d7071c5992f4e7` 11585B、
sa_std_tls_client_config_set_server_name
`c9b4a5cf1a52c6b27bf3dddf53edfe4b` 11996B；
10 名合源 aligned832/uncovered1（仅
sa_std_quic_buffer_len 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families15/
declared491/named511/unnamed321/ref_edges7172，
C 70325B md5
`92c6be04681bd5d08dfc674ff0952a84`。

补臂后：逐名 uncovered0，
probe 9 名 aligned292/families14/declared203/
named220/unnamed72/ref_edges1033/1033/1033/
1035/1035/1033/1033/1034/1035（按上列名序），
read aligned770/families14/declared435/
named454/unnamed316/ref_edges6942，
**C md5 逐名同基线**；合源
aligned842/uncovered0/families25/declared501/
named521/unnamed321/ref_edges7222，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist231 7 检单独跑范围 2556-2562
7/0 全绿（decl 对照名取本批末名
sa_std_tls_client_config_set_server_name，
guard+3=6 参；
family_covers ws_prefix=2 在源序首名
sa_std_quic_buffer_len）；
首版 pin 生成时对照名误留旧名
sa_std_quic_buffer_free 致 decl_conditional 1 红，
修正生成后 7/0，如实登记不冒称首版即绿。
对基线 emit_c
（1aa22a0）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1534/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段230 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段230
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream231/tmpdir`，judge
  by failing names）：A 450+450+450+1534、B 426、
  tail 13，合计 **3323 检**（基线 3316 + pin231 新增
  7 = 3323 检，A4 含 7 名全 ok），**3323 过/0 红**：
  本轮 a2 `emit_c core_http_client` loopback 通过
  450/0，无红需基线复现。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内）。
  a1/a2 分跑中途 runtime 重启中断 a2 一次，
  test_sci.ml variant 残留已 git checkout 恢复后
  a2 重跑 450/0，如实登记。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `4a43b750`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段230 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/mismatch0/timeout7，与段230 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 269->270（合并段只进一位），
  末条 stream231-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream231-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `f0bded35a07af123618a4fd446e5a6ac3f735dbd7ceca3bf4752d9a26f168e99`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 149 名（本段盘点
   159 - 本批 10），
   语料外 minim uncovered=1 形仍在，后续按用户放行
   小族合并每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. quic/read/tls 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream231/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

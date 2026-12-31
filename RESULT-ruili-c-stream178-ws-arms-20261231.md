# RESULT 段178 sa_std_ws_* 8 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段178。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `56e6c3d`
（段177 RESULT，已推远端回读）。

## 提交链（本地，未推送，待主会话核推回读汇报）

| 提交 | 内容 |
|---|---|
| `a3a5d66` | DESIGN：盘点（无臂 683 名）、选族、红探针、字节不变证明 |
| `fcbb652` | 实现：`core_batch_refs` 加 8 臂（lib/emit_c.ml +34 行） |
| `bd0cac1` | pin：blocklist178 7 检，红验先行（基线 4 pin 红/实现后绿） |
| `e3236e9` | registry change_log 216->217 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream178-evidence-20261231.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 534 名，
**无登记臂 683 名**（含 `sa_std_process_*_command_ext*`
通用臂本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选完整小族 `sa_std_ws_*` 无臂全 8 名（accept_key/
frame_build/frame_build_unmasked/unmask/
client_status_json/client_buffer_data/client_buffer_len/
client_buffer_free，core_externs 358-360/412/417/421/
425 行、无一已登记），单 helper value、无 prelude、
无 status 臂，helper `sa_cx_ws_accept_key/frame_build`
（unmasked 共用）`/unmask` 与 `sa_cx_probe_const/data/
len/free` 闭包已由既有 ws/probe 族承载；8 名不在
stream145 provider override 名单。sa_std_ws_frame_parse
及 ws_client supported/connect/add_ca_file/recv/
send_text/send_binary/ping/close 已有臂，未混入。
本段后无臂残余 675 名（完工 fresh 盘点：登记臂 542 名、
core-简单臂 685 含 10 特殊臂，残余 675）。

## 登记臂

`core_batch_refs` sa_pty 臂后加 8 臂，guard 镜像
emit_core（56685-57103）：accept_key `n>=5`、
frame_build `n>=8`、frame_build_unmasked `n>=7`、
unmask `n>=3`、client_status_json/buffer_data/
buffer_len/buffer_free `n>=1`，各经对应 helper。
sa_std_ws 无臂 8 名至此全登记。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|sa_std_ws_<名>||false|true`；前四名同形
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059，后四名同形 aligned291/families13/
declared202/named219/unnamed72/ref_edges1029。C md5
accept_key `b65228cb8d0d7b93d9d7bdcc67feac75` 40641B、
frame_build `ba34ac98eda9af77b3fcebb635172195` 38993B、
frame_build_unmasked `22fb5ebad3dbf0c40093aa5c7664de3f`
38942B、unmask `4ee398ce1a344156d1071e00fff07efb`
28508B、client_status_json
`bddfec63231e7bf9a0c158862bfca2a6` 38982B、
client_buffer_data `e5a32cccd5660ac6087cc679fb95fd6a`
21699B、client_buffer_len
`484949b43dc809165a72319c4d4895c1` 11370B、
client_buffer_free `4618632b77b84163dc4f29228bde9510`
18890B；8 名合源 aligned352/uncovered1（仅 accept_key
一条 untagged：8 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 8 冒称）/families14/
declared254/named271/unnamed81/ref_edges1301，
C 59003B md5 `1b6265d962f7e067b9b002238ee0dc16`。

补臂后：逐名 uncovered0；前四 aligned288/families12/
declared196/named212/unnamed76/ref_edges1067/1070/
1069/1065，后四 aligned292/families14/declared203/
named220/unnamed72/ref_edges1033 全，
**C md5 逐名同基线**；合源 aligned360/uncovered0/
families22/declared262/named279/unnamed81/
ref_edges1352，**C md5 同基线**。
语义变化明示：8 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist178 7 检单独跑范围 2185-2191
7/0 全绿；对基线 emit_c（56e6c3d）同范围跑
3 过/4 红（ws8_family_covers、ws8_decl_conditional、
verdict_registration_only、report_fields_byte_eq
4 个 pin 检 FAIL；synthetic_shadow_uncut、
accounting_identities、escapes_independent 三个
不变式检 ok）。旧 pin 无一需同步（suite 全段实测）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段177 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段177
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等）；fam_aligned 94606、uncovered 0、
  families 5922、declared 55099、ref_edges_source
  457150、cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段177 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream178/tmpdir`，judge
  by failing names）：A 450+449+1红+450+1163、B 426、
  tail 13，合计 **2951 passed / 1 failed / 0 skipped**
  （基线 2945 + pin178 新增 7 = 2952 检，A4 含 7 名
  全 ok）。唯一红 `emit_c core_http_client` 在 a2，
  基线 emit_c 范围 533-533 复现同 FAIL，环境 loopback
  非回归（a2 日志 md5 `c927b9bb` 同段176 红 a2）。
  日志 md5：a1 `9d453a81`、a2 `c927b9bb`、a3 `234c347d`、
  a4 `812b2933`、b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段177）。分段后 test 文件已还原
  纯 pin 版，tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d 解决
  （interp/C rc0 stdout 同），有效口径
  match348/timeout7，与段177 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 216->217，末条
  stream178-ws8-arms ruling_relay 0（用户主会话
  放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream178-evidence-20261231.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `a40dd1812d029eb29cdd71f4755161bf733b53bf95132fb4099b6fced6555512`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 675 名（本段盘点
   683 - 本族 8；含 process_ext 通用臂），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. sa_std_ws 无臂 8 名登记已闭合（frame_parse 与
   ws_client 8 名此前已有臂，不在本段面）。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改 processed.json/memory——完工后主会话核推回读
汇报。staging 只落 `~/workspace` 内
（`.tmp/stream178/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

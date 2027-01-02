# RESULT 段233 tui 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段232已完工推回读（头
ac5af1f、登记臂1078、无臂残余139、suite3330分段
3330过/0红、478 mismatch0 有效 match348/timeout7、
change_log271）。本轮只收段233
（自盘点定族承 sa_std_tui_flush 起 residual 字母序
前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头
`ac5af1f`（段232 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `705ad30` | DESIGN：盘点（无臂 139 名）、选族、红探针、字节不变证明 |
| `502ab4e` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `a3e8389` | pin：blocklist233 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `207ea4d` | registry change_log 271->272 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream233-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1078 名
（简单臂1061 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 139 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承 sa_std_tui_feed 之后，
跳过已登记特殊/条件/三引用臂）：
sa_std_tui_flush（1594 行）、
sa_std_tui_invalidate（1590 行）、
sa_std_tui_leave（1586 行）、
sa_std_tui_poll_event（1596 行）、
sa_std_tui_render（1593 行）、
sa_std_tui_resize（1587 行）、
sa_std_tui_set_cell（1591 行）、
sa_std_tui_size（1588 行）、
sa_std_tui_supported（1582 行）、
sa_std_tui_write_text（1592 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有
probe_externs/fs 名单承载；
10 名均不在 stream145 provider/override 名单，
10 名带引号出现恰 3 处（core_externs/
probe或fs名单/emit_core）。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（render 经 sa_cx_tui_render_arm，只登记本批名），
未跳名未扩围。
本段后无臂残余 129 名（完工 fresh 盘点：
登记臂 1088 名 = 简单臂1071 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 146 含特殊/
条件/三引用臂17，残余 129；其后首名
sa_string_code_point_at）。

## 登记臂

`core_batch_refs` sa_std_tui_feed 臂后加 10 臂，
guard 镜像 emit_core（基线行号：
sa_std_tui_flush 63580、sa_std_tui_invalidate 63568、
sa_std_tui_leave 63556、sa_std_tui_poll_event 63586、
sa_std_tui_render 63577、sa_std_tui_resize 63559、
sa_std_tui_set_cell 63571、sa_std_tui_size 63562、
sa_std_tui_supported 63544、
sa_std_tui_write_text 63574）：
flush n>=1、invalidate n>=1、leave n>=1、
poll_event n>=3、render n>=4、resize n>=3、
set_cell n>=7、size n>=3、supported n>=1、
write_text n>=9；
sa_std_tui_flush 经 sa_cx_tui_flush；
sa_std_tui_invalidate 经 sa_cx_tui_invalidate；
sa_std_tui_leave 经 sa_cx_tui_leave；
sa_std_tui_poll_event 经 sa_cx_tui_poll_event；
sa_std_tui_render 经 sa_cx_tui_render_arm；
sa_std_tui_resize 经 sa_cx_tui_resize；
sa_std_tui_set_cell 经 sa_cx_tui_set_cell；
sa_std_tui_size 经 sa_cx_tui_size；
sa_std_tui_supported 经 sa_cx_tui_supported；
sa_std_tui_write_text 经 sa_cx_tui_write_text；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned912/families15/declared498/named517/
unnamed395/ref_edges8050。C md5
sa_std_tui_flush
`0c41ebf9cc87d43a59ffa9c4d0957687` 34354B、
sa_std_tui_invalidate
`22495d70b5af11a62e956433815ffb63` 31280B、
sa_std_tui_leave
`8e9cb0fbde9082eae95fa25269511d23` 31648B、
sa_std_tui_poll_event
`1f3b74ac9f2a3ff8daa211e89e116b97` 40465B、
sa_std_tui_render
`7eb4439b1e1e4e667ece0c32a11214d5` 61812B、
sa_std_tui_resize
`440a2dc54ee3ff853388066ad1da1727` 32222B、
sa_std_tui_set_cell
`c38bcc60ba1d48fa49c8416dda08e7a2` 32496B、
sa_std_tui_size
`ce94381ea397d28bab9b461463c0cc0a` 57958B、
sa_std_tui_supported
`124485d854769018365dd8a613fa9df0` 56680B、
sa_std_tui_write_text
`1946ed3a024fb1d228011858130da561` 61547B；
10 名合源 aligned912/uncovered1（仅
sa_std_tui_flush 一条 untagged：10 个 body 连续
发射、细块记账只首个落 untagged 条，如实登记不按
10 冒称）/families15/declared498/named517/
unnamed395/ref_edges8050，C 81915B md5
`fb2479108a0f80c403e9f30b5c62f8c0`。

补臂后：逐名 uncovered0，10 名
aligned913/families16/declared499/named518/
unnamed395/ref_edges8054/8054/8054/8056/8057/
8056/8060/8056/8054/8062（按上列名序），
**C md5 逐名同基线**；合源
aligned922/uncovered0/families25/declared508/
named527/unnamed395/ref_edges8113，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist233 7 检单独跑范围 2570-2576
7/0 全绿（decl 对照名取本批末名
sa_std_tui_write_text，guard+3=12 参；
family_covers ws_prefix=2 在源序首名
sa_std_tui_flush）；
首版 pin 即绿（对照名已按段232教训核对）。
对基线 emit_c（ac5af1f）同范围跑 3 过/4 红
（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1548/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段232 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段232
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream233/tmpdir`，judge
  by failing names）：A 450+450+450+1548、B 426、
  tail 13，合计 **3337 检**（基线 3330 + pin233 新增
  7 = 3337 检，A4 含 7 名全 ok），**3337 过/0 红**：
  本轮 a2 `emit_c core_http_client` loopback 通过
  450/0，无红需基线复现。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `c37bf128`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段232 绿版）。
- 478 全扫（interp vs C）：原始 match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa
  四例解决（interp/C rc0 stdout 同），
  有效口径 match348/mismatch0/timeout7，与段232 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 271->272（合并段只进一位），
  末条 stream233-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream233-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `81d4edbfed04714dc6ade846da3f1989537c043a222179ad7d2e34e95884ccc3`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 129 名（本段盘点
   139 - 本批 10），
   语料外 minim uncovered=1 形仍在，后续按用户放行
   小族合并每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. tui 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream233/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

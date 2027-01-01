# RESULT 段226 net/process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段225已完工推回读（头
79a6c18、登记臂1008、无臂残余209、suite3281分段
3280过/1红 core_http_client loopback 基线复现环境性、
478 mismatch0 有效 match348/timeout7、change_log264）。
本轮只收段226
（自盘点定族承 sa_std_net_unix_stream_set_passcred 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `79a6c18`
（段225 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `a546841` | DESIGN：盘点（无臂 209 名）、选族、红探针、字节不变证明 |
| `737dfe0` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +52 行） |
| `d6c70cf` | pin：blocklist226 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `6494a63` | registry change_log 264->265 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream226-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1008 名
（简单臂991 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 209 名**（process_ext 通用臂 15 名
本段不碰；本批 exec_command_ext 为 emit_core
显式臂、非通用臂）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_std_net_unix_stream_set_mark 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_net_unix_stream_set_passcred（1370 行）、
sa_std_net_unix_stream_try_clone（1368 行）、
sa_std_println（326 行）、
sa_std_process_abort（1149 行）、
sa_std_process_exec_capture（1152 行）、
sa_std_process_exec_capture_cwd（1153 行）、
sa_std_process_exec_command_ext（1154 行）、
sa_std_process_exit_status_code（1155 行）、
sa_std_process_exit_status_continued（1156 行）、
sa_std_process_exit_status_core_dumped（1157 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
9 名带引号出现恰 3 处（core_externs/
probe_externs/emit_core），sa_std_println 恰 2 处
（不在 probe_externs），如实登记。
本段后无臂残余 199 名（完工 fresh 盘点：
登记臂 1018 名 = 简单臂1001 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 216 含特殊/
条件/三引用臂17，残余 199；其后首名
sa_std_process_exit_status_signal）。

## 登记臂

`core_batch_refs`
sa_std_net_unix_stream_set_mark 臂后加
10 臂，guard 镜像 emit_core（基线行号：
sa_std_net_unix_stream_set_passcred 62473、
sa_std_net_unix_stream_try_clone 62467、
sa_std_println 58566、
sa_std_process_abort 61960、
sa_std_process_exec_capture 61930、
sa_std_process_exec_capture_cwd 61935、
sa_std_process_exec_command_ext 61940、
sa_std_process_exit_status_code 61893、
sa_std_process_exit_status_continued 61913、
sa_std_process_exit_status_core_dumped 61903）：
abort 无 guard 形 n>=0、exit_status 三名 n>=1、
set_passcred/try_clone/println n>=2、
exec_capture n>=5、exec_capture_cwd n>=7、
exec_command_ext n>=21；
sa_std_net_unix_stream_set_passcred 经
sa_cx_net_opt_set_arm；
sa_std_net_unix_stream_try_clone 经
sa_cx_net_try_clone；
sa_std_println 空引用 Some([],false)
（内联 fwrite/putchar/fflush，无 sa helper）；
sa_std_process_abort 经
sa_cx_proc_abort；
sa_std_process_exec_capture 经
sa_cx_proc_arm（proc_simple）；
sa_std_process_exec_capture_cwd 经
sa_cx_proc_arm（proc_simple）；
sa_std_process_exec_command_ext 经
sa_cx_proc_arm（proc_arm_call 显式臂）；
sa_std_process_exit_status_code 经
sa_cx_proc_status_field；
sa_std_process_exit_status_continued 经
sa_cx_proc_status_field；
sa_std_process_exit_status_core_dumped 经
sa_cx_proc_status_field；
9 名单 helper value + 1 名空引用、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；net 两名
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943，sa_std_println
aligned226/families10/declared143/named159/
unnamed67/ref_edges787，process 七名
aligned843/families14/declared458/named477/
unnamed366/ref_edges7120。C md5
sa_std_net_unix_stream_set_passcred
`4356cfa1c753c5c4f3ec46c47db4f781` 28376B、
sa_std_net_unix_stream_try_clone
`d69e48922b63b4736c703667b5b7820a` 56196B、
sa_std_println
`58c891e78182ec852166293da1b9570e` 8694B、
sa_std_process_abort
`2c16c393aa93c2a1cefa400a33ef27f0` 27915B、
sa_std_process_exec_capture
`0cf243ca0a18fc38a1516e7595e56bb6` 72718B、
sa_std_process_exec_capture_cwd
`70635940603f8548213efd261b9d94c4` 72895B、
sa_std_process_exec_command_ext
`954ddce680c384a1bdaa8ee394d281ed` 74202B、
sa_std_process_exit_status_code
`44b8594c5f231cd9729ea6723607d4ec` 28675B、
sa_std_process_exit_status_continued
`37cc89b06a7d7b6e490adb670ec8611f` 28690B、
sa_std_process_exit_status_core_dumped
`e56c4ee72c1e823b70a55645006e0c6a` 28696B；
10 名合源 aligned851/uncovered1（仅
sa_std_net_unix_stream_set_passcred 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families16/declared461/
named480/unnamed371/ref_edges7128，
C 83350B md5
`eba2a48cc6a96f316b93ae8abed110d8`。

补臂后：逐名 uncovered0，
net aligned778/families16/declared438/named457/
unnamed321/ref_edges6948，sa_std_println
aligned227/families11/declared144/named160/
unnamed67/ref_edges791，process
aligned844/families15/declared459/named478/
unnamed366/ref_edges7123（abort）/
7124（exit_status 三名）/7128（exec_capture）/
7130（exec_capture_cwd）/7144（exec_command_ext），
**C md5 逐名同基线**；合源
aligned861/uncovered0/families26/declared471/
named490/unnamed371/ref_edges7199，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist226 7 检单独跑范围 2521-2527
7/0 全绿首版即绿（decl 对照名取本批末名
sa_std_process_exit_status_core_dumped；family_covers
ws_prefix=2 在源序首名
sa_std_net_unix_stream_set_passcred）；
对基线 emit_c
（79a6c18）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1499/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段225 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段225
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream226/tmpdir`，judge
  by failing names）：A 450+450+450+1499、B 426、
  tail 13，合计 **3288 检**（基线 3281 + pin226 新增
  7 = 3288 检，A4 含 7 名全 ok），**3288 过/0 红
  全绿**：a2 `emit_c core_http_client` loopback
  环境红本轮未现（450/0），故无基线复现需求。
  A 分 a1/a2、a3、a4 分跑，B 与 tail 分跑
  （每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `f053883d`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段225 绿版，a2 同段224 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/timeout7，与段225 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 264->265（合并段只进一位），
  末条 stream226-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream226-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `3548ab1cf513be3bfe926ddf83111db48e6d6f8082fa375cb8b521457c6593bf`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 199 名（本段盘点
   209 - 本批 10；含 process_ext 通用臂 15 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. net/process 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream226/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

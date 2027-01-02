# RESULT 段230 process/quic 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段229已完工推回读（头
4167da6、登记臂1048、无臂残余169、suite3309分段
3308过/1红 core_http_client loopback基线复现环境性、
478 mismatch0 有效 match348/timeout7、
change_log268）。本轮只收段230
（自盘点定族承
sa_std_process_spawn_stream_command_ext_pidfd 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `4167da6`
（段229 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `55a08ce` | DESIGN：盘点（无臂 169 名）、选族、红探针、字节不变证明 |
| `25b72d1` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +52 行） |
| `7febc85` | pin：blocklist230 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `80bdbc5` | registry change_log 268->269 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream230-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1048 名
（简单臂1031 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 169 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承
sa_std_process_spawn_stream_command_ext_groups 之后，
跳过已登记特殊/条件/三引用臂）：
sa_std_process_spawn_stream_command_ext_pidfd（1191 行）、
sa_std_process_spawn_stream_command_ext_uid_gid（1192 行）、
sa_std_process_spawn_stream_cwd（1193 行）、
sa_std_process_try_wait（1194 行）、
sa_std_process_try_wait_raw（1195 行）、
sa_std_process_user_id（1196 行）、
sa_std_process_wait（1197 行）、
sa_std_process_wait_raw（1198 行）、
sa_std_quic_buffer_data（415 行）、
sa_std_quic_buffer_free（423 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有
proc_externs/probe_externs 族承载；
10 名均不在 stream145 provider/override 名单，
显式臂 8 名带引号出现恰 3 处（core_externs/
proc或probe_externs/emit_core），通用臂 2 名恰 2 处。
特殊情形明列：2 名
spawn_stream_command_ext_pidfd/_uid_gid 属
process_ext 通用臂 15 名（emit_core 无显式臂，
经 proc_ext_call 通用派生，58714 行起，guard 恒
n>=out_i+1，spawn_stream kind finish=2 outs 三个但
guard 公式不变）；本段只给其加 core_batch_refs 登记臂，
不改通用发射逻辑，guard 由 proc_ext_call 的
out_i+1 派生，不凭族形推断，未跳名未扩围；
此二名登记后 process_ext 通用臂 15 名全部登记闭合。
本段后无臂残余 159 名（完工 fresh 盘点：
登记臂 1058 名 = 简单臂1041 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 176 含特殊/
条件/三引用臂17，残余 159；其后首名
sa_std_quic_buffer_len）。

## 登记臂

`core_batch_refs`
sa_std_process_spawn_stream_command_ext_groups 臂后加
10 臂，guard 镜像 emit_core/proc_ext_call（基线行号：
sa_std_process_spawn_stream_command_ext_pidfd
proc_ext_call、
sa_std_process_spawn_stream_command_ext_uid_gid
proc_ext_call、
sa_std_process_spawn_stream_cwd 61996、
sa_std_process_try_wait 62026、
sa_std_process_try_wait_raw 62032、
sa_std_process_user_id 62171、
sa_std_process_wait 62016、
sa_std_process_wait_raw 62021、
sa_std_quic_buffer_data 59286、
sa_std_quic_buffer_free 59366）：
spawn_stream_command_ext_pidfd n>=13、
_uid_gid n>=16、spawn_stream_cwd n>=7、
try_wait/try_wait_raw n>=3、user_id n>=0、
wait/wait_raw n>=2、quic_buffer_data/free n>=1；
sa_std_process_spawn_stream_command_ext_pidfd 经
sa_cx_proc_arm；
sa_std_process_spawn_stream_command_ext_uid_gid 经
sa_cx_proc_arm；
sa_std_process_spawn_stream_cwd 经 sa_cx_proc_arm；
sa_std_process_try_wait 经 sa_cx_proc_try_wait_arm；
sa_std_process_try_wait_raw 经
sa_cx_proc_try_wait_arm；
sa_std_process_user_id 经 sa_cx_proc_id_field；
sa_std_process_wait 经 sa_cx_proc_wait；
sa_std_process_wait_raw 经 sa_cx_proc_wait；
sa_std_quic_buffer_data 经 sa_cx_probe_data；
sa_std_quic_buffer_free 经 sa_cx_probe_free；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；process 8 名同形
aligned843/families14/declared458/named477/
unnamed366/ref_edges7120，quic 2 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029。C md5
sa_std_process_spawn_stream_command_ext_pidfd
`6ea611bd3dbad8d66a45a2c0858def26` 73544B、
sa_std_process_spawn_stream_command_ext_uid_gid
`0f6b4d1a1c4c620017c846876dd72092` 73827B、
sa_std_process_spawn_stream_cwd
`8001b5cf15045fc47df0a7441077b3f4` 72895B、
sa_std_process_try_wait
`0bbe32ca8933dd539fcb042acde628c7` 57326B、
sa_std_process_try_wait_raw
`b43fc34058c12423144c0dce451ef1d6` 57338B、
sa_std_process_user_id
`1d86874fe8bb6a811e0e3fa3406b3651` 27854B、
sa_std_process_wait
`63535bb3abe72a5750bf4c2872d6be36` 57081B、
sa_std_process_wait_raw
`bb9d22f0118b737e4b983e5c6171d59d` 57093B、
sa_std_quic_buffer_data
`80a287e820ca50dd1053907e3fd03489` 21684B、
sa_std_quic_buffer_free
`7578c23970e915e7b275d6e410897714` 18875B；
10 名合源 aligned906/uncovered1（仅
sa_std_process_spawn_stream_command_ext_pidfd 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families16/
declared515/named535/unnamed371/ref_edges7357，
C 92673B md5
`9fd4b47d1def18be458dfbd5ed6db23e`。

补臂后：逐名 uncovered0，
process 8 名 aligned844/families15/declared459/
named478/unnamed366/ref_edges7136/7139/7130/
7126/7126/7123/7125/7125（按上列名序），
quic 2 名 aligned292/families14/declared203/
named220/unnamed72/ref_edges1033/1033，
**C md5 逐名同基线**；合源
aligned916/uncovered0/families26/declared525/
named545/unnamed371/ref_edges7435，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist230 7 检单独跑范围 2549-2555
7/0 全绿（decl 对照名取本批末名
sa_std_quic_buffer_free，guard+3=4 参；
family_covers ws_prefix=2 在源序首名
sa_std_process_spawn_stream_command_ext_pidfd）；
首版 pin 生成时名字替换误伤三名致 2 红，
修正生成后 7/0，如实登记不冒称首版即绿。
对基线 emit_c
（4167da6）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1527/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段229 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段229
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream230/tmpdir`，judge
  by failing names）：A 450+450+450+1527、B 426、
  tail 13，合计 **3316 检**（基线 3309 + pin230 新增
  7 = 3316 检，A4 含 7 名全 ok），**3316 过/0 红**：
  本轮 a2 `emit_c core_http_client` loopback 通过
  450/0，无红需基线复现。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `553d7756`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段229 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/mismatch0/timeout7，与段229 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 268->269（合并段只进一位），
  末条 stream230-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream230-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `fe2128399919221a9a0d7dc69ca5b644125bf274fabbe084024202fa0f6c4318`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 159 名（本段盘点
   169 - 本批 10；process_ext 通用臂 15 名已全部登记），
   语料外 minim uncovered=1 形仍在，后续按用户放行
   小族合并每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. process/quic 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream230/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

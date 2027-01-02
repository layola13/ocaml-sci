# RESULT 段229 process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段228已完工推回读（头
eb9685b、登记臂1038、无臂残余179、suite3302分段
3301过/1红 core_http_client loopback基线复现环境性、
478 mismatch0 有效 match348/timeout7、
change_log267）。本轮只收段229
（自盘点定族承 sa_std_process_spawn_command_ext 起
residual 字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `eb9685b`
（段228 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `a94e10f` | DESIGN：盘点（无臂 179 名）、选族、红探针、字节不变证明 |
| `58270d2` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +52 行） |
| `986cf41` | pin：blocklist229 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `73af99f` | registry change_log 267->268 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream229-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1038 名
（简单臂1021 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 179 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承
sa_std_process_spawn_bidi_cwd 之后，跳过
已登记特殊/条件/三引用臂）：
sa_std_process_spawn_command_ext（1181 行）、
sa_std_process_spawn_command_ext_chroot（1182 行）、
sa_std_process_spawn_command_ext_groups（1183 行）、
sa_std_process_spawn_command_ext_pidfd（1184 行）、
sa_std_process_spawn_command_ext_uid_gid（1185 行）、
sa_std_process_spawn_cwd（1186 行）、
sa_std_process_spawn_stream（1187 行）、
sa_std_process_spawn_stream_command_ext（1188 行）、
sa_std_process_spawn_stream_command_ext_chroot（1189 行）、
sa_std_process_spawn_stream_command_ext_groups（1190 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有 probe 族承载；
10 名均不在 stream145 provider/override 名单，
显式臂 2 名带引号出现恰 3 处（core_externs/
probe_externs/emit_core），通用臂 8 名恰 2 处。
特殊情形明列：8 名 spawn_command_ext* 与
spawn_stream_command_ext* 属 process_ext 通用臂
15 名（emit_core 无显式臂，经 proc_ext_call 通用派生，
58662 行起、63383 行兜底，guard 恒 n>=out_i+1，
spawn_stream kind finish=2 outs 三个但 guard 公式
不变）；本段只给其加 core_batch_refs 登记臂，
不改通用发射逻辑，guard 由 proc_ext_call 的
out_i+1 派生，不凭族形推断，未跳名未扩围。
本段后无臂残余 169 名（完工 fresh 盘点：
登记臂 1048 名 = 简单臂1031 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 186 含特殊/
条件/三引用臂17，残余 169；其后首名
sa_std_process_spawn_stream_command_ext_pidfd）。

## 登记臂

`core_batch_refs`
sa_std_process_spawn_bidi_cwd 臂后加
10 臂，guard 镜像 emit_core/proc_ext_call（基线行号：
sa_std_process_spawn_command_ext proc_ext_call、
sa_std_process_spawn_command_ext_chroot proc_ext_call、
sa_std_process_spawn_command_ext_groups proc_ext_call、
sa_std_process_spawn_command_ext_pidfd proc_ext_call、
sa_std_process_spawn_command_ext_uid_gid proc_ext_call、
sa_std_process_spawn_cwd 61934、
sa_std_process_spawn_stream 61939、
sa_std_process_spawn_stream_command_ext proc_ext_call、
sa_std_process_spawn_stream_command_ext_chroot
proc_ext_call、
sa_std_process_spawn_stream_command_ext_groups
proc_ext_call）：
spawn_command_ext n>=12、
_chroot/_groups n>=15、_pidfd n>=13、
_uid_gid n>=16、spawn_cwd n>=5、
spawn_stream n>=5、spawn_stream_command_ext n>=12、
spawn_stream_command_ext_chroot/_groups n>=15；
sa_std_process_spawn_command_ext 经 sa_cx_proc_arm；
sa_std_process_spawn_command_ext_chroot 经
sa_cx_proc_arm；
sa_std_process_spawn_command_ext_groups 经
sa_cx_proc_arm；
sa_std_process_spawn_command_ext_pidfd 经
sa_cx_proc_arm；
sa_std_process_spawn_command_ext_uid_gid 经
sa_cx_proc_arm；
sa_std_process_spawn_cwd 经 sa_cx_proc_arm；
sa_std_process_spawn_stream 经 sa_cx_proc_arm；
sa_std_process_spawn_stream_command_ext 经
sa_cx_proc_arm；
sa_std_process_spawn_stream_command_ext_chroot 经
sa_cx_proc_arm；
sa_std_process_spawn_stream_command_ext_groups 经
sa_cx_proc_arm；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned843/families14/declared458/named477/
unnamed366/ref_edges7120。C md5
sa_std_process_spawn_command_ext
`3533aaf54dfdc121afdffbf715e8eb71` 73376B、
sa_std_process_spawn_command_ext_chroot
`3dd560bb32af50509633182c6925700d` 73665B、
sa_std_process_spawn_command_ext_groups
`caf12c94c2183f2d0b1fc7229326117d` 73665B、
sa_std_process_spawn_command_ext_pidfd
`7d3e810569b40b0496aab14420433bcc` 73491B、
sa_std_process_spawn_command_ext_uid_gid
`f1e0460551885dbfa4d8ce13f3291f2c` 73774B、
sa_std_process_spawn_cwd
`e79a3958b4e50370377d14071d054203` 72718B、
sa_std_process_spawn_stream
`48dde59f7e4f4aff1e473b3ac7735aec` 72718B、
sa_std_process_spawn_stream_command_ext
`669f632e4b12310ccb8b65827420bb9c` 73429B、
sa_std_process_spawn_stream_command_ext_chroot
`975d4697b5bfd273940314d1ea7b946d` 73718B、
sa_std_process_spawn_stream_command_ext_groups
`a9e7f748ca192a645318384e8a51feb8` 73718B；
10 名合源 aligned843/uncovered1（仅
sa_std_process_spawn_command_ext 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared458/
named477/unnamed366/ref_edges7120，
C 87130B md5
`e7550e7f1bcce67f687a43802c034055`。

补臂后：逐名 uncovered0，
aligned844/families15/declared459/named478/
unnamed366/ref_edges7135/7138/7138/7136/
7139/7128/7128/7135/7138/7138（按上列名序），
**C md5 逐名同基线**；合源
aligned853/uncovered0/families24/declared468/
named487/unnamed366/ref_edges7273，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist229 7 检单独跑范围 2542-2548
7/0 全绿首版即绿（decl 对照名取本批末名
sa_std_process_spawn_stream_command_ext_groups，
guard+3=18 参；family_covers
ws_prefix=2 在源序首名
sa_std_process_spawn_command_ext）；
对基线 emit_c
（eb9685b）同范围跑 3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1520/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段228 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段228
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream229/tmpdir`，judge
  by failing names）：A 450+449+450+1520、B 426、
  tail 13，合计 **3309 检**（基线 3302 + pin229 新增
  7 = 3309 检，A4 含 7 名全 ok），**3308 过/1 红**：
  唯一红 a2 `emit_c core_http_client`，基线 emit_c
  a2 复现同 449/1 同名 FAIL 且日志 md5 同，
  判定环境 loopback 非回归。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内）。
  日志 md5：a1 `9d453a81`、
  a3 `234c347d`、a4 `1d2c2acd`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a3/b/tail 同段228 绿版；a2 基线复现
  日志 md5 `c927b9bb`）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同，
  29755ec96b 原始已 match），
  有效口径 match348/mismatch0/timeout7，与段228 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 267->268（合并段只进一位），
  末条 stream229-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream229-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `8bfa37fba624880eef2fe73cee0379e059c2b0d80add4d57eeb7ff491fe937c7`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 169 名（本段盘点
   179 - 本批 10；含 process_ext 通用臂余 2 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. process 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream229/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。

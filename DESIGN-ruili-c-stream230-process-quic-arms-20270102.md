# DESIGN ruili-c 段230 process/quic 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段229已完工推回读（头
4167da60c5ad9d9c1e4bf8d417b13ba62639ee8f、登记臂1048、
无臂残余169、suite3309分段3308过/1红
core_http_client loopback基线复现环境性、478 mismatch0
有效 match348/timeout7、change_log268），其后首名
sa_std_process_spawn_stream_command_ext_pidfd。本轮只收
段230，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `4167da60c5ad9d9c1e4bf8d417b13ba62639ee8f`
（段229 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream230/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-229：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1048 名（简单臂1031 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18274 行）；**core 名无登记臂
169 名**（1217-1048；脚本 core-简单臂 186 含特殊/
条件/三引用臂17），与段229 RESULT 残余读数一致，
首名 sa_std_process_spawn_stream_command_ext_pidfd 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_process_spawn_stream_command_ext_pidfd 起，跳过
已登记特殊/条件/三引用臂）——
sa_std_process_spawn_stream_command_ext_pidfd、
sa_std_process_spawn_stream_command_ext_uid_gid、
sa_std_process_spawn_stream_cwd、
sa_std_process_try_wait、sa_std_process_try_wait_raw、
sa_std_process_user_id、sa_std_process_wait、
sa_std_process_wait_raw、sa_std_quic_buffer_data、
sa_std_quic_buffer_free，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_quic_buffer_len。
特殊情形明列：其中 2 名
spawn_stream_command_ext_pidfd/_uid_gid 属
process_ext 通用臂 15 名（emit_core 无显式臂，经
proc_ext_call 通用派生，58714 行起；kinds
run/spawn/spawn_stream × suffix
""/_pidfd/_uid_gid/_groups/_chroot，guard 恒
n>=out_i+1，spawn_stream kind finish=2 outs 三个但
guard 公式不变，镜像不另推）；本段只给其加
core_batch_refs 登记臂，不改通用发射逻辑，guard 由
proc_ext_call 的 out_i+1 派生（_pidfd out_i12、
_uid_gid out_i15），不凭族形推断。此二名登记后
process_ext 通用臂 15 名全部登记闭合。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core/proc_ext_call
（spawn_stream_command_ext_pidfd n>=13、
_uid_gid n>=16、spawn_stream_cwd n>=7、
try_wait/try_wait_raw n>=3、user_id n>=0、
wait/wait_raw n>=2、quic_buffer_data/free n>=1）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）、无空引用。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；显式臂 8 名带引号
出现恰 3 处（core_externs/proc_externs 或
probe_externs/emit_core），通用臂 2 名恰 2 处
（core_externs/proc_externs，emit_core 经字符串拼接派生）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_process_spawn_stream_command_ext_pidfd
  （proc_ext_call 通用，kind spawn_stream suffix
  _pidfd，n>=13，sa_cx_proc_arm）；
  sa_std_process_spawn_stream_command_ext_uid_gid
  （proc_ext_call，suffix _uid_gid，n>=16，
  sa_cx_proc_arm）；
  sa_std_process_spawn_stream_cwd
  （61996，n>=7，proc_simple cwd(2,3) mode1
  finish2 outs[4;5;6]，sa_cx_proc_arm）；
  sa_std_process_try_wait
  （62026，n>=3，sa_cx_proc_try_wait_arm）；
  sa_std_process_try_wait_raw
  （62032，n>=3，sa_cx_proc_try_wait_arm）；
  sa_std_process_user_id
  （62171，无 guard 即 n>=0，sa_cx_proc_id_field）；
  sa_std_process_wait
  （62016，n>=2，sa_cx_proc_wait）；
  sa_std_process_wait_raw
  （62021，n>=2，sa_cx_proc_wait）；
  sa_std_quic_buffer_data
  （59286，n>=1，sa_cx_probe_data）；
  sa_std_quic_buffer_free
  （59366，n>=1，sa_cx_probe_free）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_probe_data/free 4027-4028 行、
  sa_cx_proc_id_field 4053 行、sa_cx_proc_wait/
  try_wait_arm 4056-4057 行、sa_cx_proc_arm 4063 行），
  helper closure 由既有 proc_externs/probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/proc或probe_externs/emit_core：
  1191/2467/-、1192/2468/-、1193/2469/61996、
  1194/2470/62026、1195/2471/62032、1196/2472/62171、
  1197/2473/62016、1198/2474/62021、
  415/1690/59286、423/1706/59366）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-229 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；process 8 名同形
aligned843/families14/declared458/
named477/unnamed366/ref_edges7120，quic 2 名同形
aligned291/families13/declared202/
named219/unnamed72/ref_edges1029。C md5：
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
`7578c23970e915e7b275d6e410897714` 18875B。
10 名合源 aligned906/uncovered1（仅
sa_std_process_spawn_stream_command_ext_pidfd 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families16/
declared515/named535/unnamed371/ref_edges7357，
C 92673B md5
`9fd4b47d1def18be458dfbd5ed6db23e`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-229 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_process_spawn_stream_command_ext_groups 臂后加
   10 臂（guard 镜像 emit_core/proc_ext_call，
   10 名单 helper value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist230 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （user_id guard0 以 0/1 参核），
   对照名取本批末名 sa_std_quic_buffer_free
   （生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log268->269（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1048->1058、
无臂残余169->159。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

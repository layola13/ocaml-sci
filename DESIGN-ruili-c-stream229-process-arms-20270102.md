# DESIGN ruili-c 段229 process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段228已完工推回读（头
eb9685ba40dccf74f8aa0b1f481daba43a447ffa、登记臂1038、
无臂残余179、suite3302分段3301过/1红
core_http_client loopback基线复现环境性、478 mismatch0
有效 match348/timeout7、change_log267），其后首名
sa_std_process_spawn_command_ext。本轮只收段229，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `eb9685ba40dccf74f8aa0b1f481daba43a447ffa`
（段228 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream229/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-228：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1038 名（简单臂1021 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18222 行）；**core 名无登记臂
179 名**（1217-1038），与段228 RESULT 残余读数一致，
首名 sa_std_process_spawn_command_ext 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_process_spawn_command_ext 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_process_spawn_command_ext、
sa_std_process_spawn_command_ext_chroot、
sa_std_process_spawn_command_ext_groups、
sa_std_process_spawn_command_ext_pidfd、
sa_std_process_spawn_command_ext_uid_gid、
sa_std_process_spawn_cwd、
sa_std_process_spawn_stream、
sa_std_process_spawn_stream_command_ext、
sa_std_process_spawn_stream_command_ext_chroot、
sa_std_process_spawn_stream_command_ext_groups，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_process_spawn_stream_command_ext_pidfd。
特殊情形明列：其中 8 名 spawn_command_ext* 与
spawn_stream_command_ext* 属 process_ext 通用臂
15 名（emit_core 无显式臂，经 proc_ext_call 通用派生，
58662 行起、63383 行兜底；kinds run/spawn/spawn_stream
× suffix ""/_pidfd/_uid_gid/_groups/_chroot，guard 恒
n>=out_i+1，spawn_stream kind finish=2 outs 三个但
guard 公式不变，镜像不另推）；本段只给其加
core_batch_refs 登记臂，不改通用发射逻辑，guard 由
proc_ext_call 的 out_i+1 派生（"" out_i11、_pidfd 12、
_groups/_chroot 14、_uid_gid 15），不凭族形推断。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core/proc_ext_call（spawn_command_ext
n>=12、_chroot/_groups n>=15、_pidfd n>=13、
_uid_gid n>=16、spawn_cwd n>=5、spawn_stream n>=5、
spawn_stream_command_ext n>=12、
spawn_stream_command_ext_chroot/_groups n>=15）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；显式臂 2 名带引号
出现恰 3 处（core_externs/probe_externs/emit_core），
通用臂 8 名恰 2 处（core_externs/probe_externs，
emit_core 经字符串拼接派生）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_process_spawn_command_ext
  （proc_ext_call 通用，kind spawn suffix ""，
  n>=12，sa_cx_proc_arm）；
  sa_std_process_spawn_command_ext_chroot
  （proc_ext_call，suffix _chroot，n>=15，
  sa_cx_proc_arm）；
  sa_std_process_spawn_command_ext_groups
  （proc_ext_call，suffix _groups，n>=15，
  sa_cx_proc_arm）；
  sa_std_process_spawn_command_ext_pidfd
  （proc_ext_call，suffix _pidfd，n>=13，
  sa_cx_proc_arm）；
  sa_std_process_spawn_command_ext_uid_gid
  （proc_ext_call，suffix _uid_gid，n>=16，
  sa_cx_proc_arm）；
  sa_std_process_spawn_cwd
  （61934，n>=5，proc_simple cwd(2,3) mode0
  finish0 outs[4]，sa_cx_proc_arm）；
  sa_std_process_spawn_stream
  （61939，n>=5，proc_simple mode1 finish2
  outs[2;3;4]，sa_cx_proc_arm）；
  sa_std_process_spawn_stream_command_ext
  （proc_ext_call，kind spawn_stream suffix ""，
  n>=12，sa_cx_proc_arm）；
  sa_std_process_spawn_stream_command_ext_chroot
  （proc_ext_call，suffix _chroot，n>=15，
  sa_cx_proc_arm）；
  sa_std_process_spawn_stream_command_ext_groups
  （proc_ext_call，suffix _groups，n>=15，
  sa_cx_proc_arm）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_proc_arm 4063 行；helper 声明 6133 行、refs
  6159 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe_externs/emit_core：
  1181/2457/-、1182/2458/-、1183/2459/-、
  1184/2460/-、1185/2461/-、1186/2462/61934、
  1187/2463/61939、1188/2464/-、1189/2465/-、
  1190/2466/-）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-228 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned843/families14/declared458/
named477/unnamed366/ref_edges7120。C md5：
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
`a9e7f748ca192a645318384e8a51feb8` 73718B。
10 名合源 aligned843/uncovered1（仅
sa_std_process_spawn_command_ext 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared458/
named477/unnamed366/ref_edges7120，C 87130B md5
`e7550e7f1bcce67f687a43802c034055`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-228 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_process_spawn_bidi_cwd 臂后加
   10 臂（guard 镜像 emit_core/proc_ext_call，
   10 名单 helper value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist229 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_process_spawn_stream_command_ext_groups
   （生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log267->268（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1038->1048、
无臂残余179->169。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

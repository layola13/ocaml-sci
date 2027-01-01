# DESIGN ruili-c 段227 process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段226已完工推回读（头
2e286f513c44bd7c2300b818051d87df0525b4e4、登记臂1018、
无臂残余199、suite3288分段全绿、
478 mismatch0 有效 match348/timeout7、
change_log265），其后首名
sa_std_process_exit_status_signal。本轮只收段227，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `2e286f513c44bd7c2300b818051d87df0525b4e4`
（段226 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂
（run/spawn/spawn_stream command_ext 15 名）不碰，
本批无一通用臂名；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream227/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-226：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1018 名（简单臂1001 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18119 行）；**core 名无登记臂
199 名**（1217-1018），与段226 RESULT 残余读数一致，
首名 sa_std_process_exit_status_signal 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_process_exit_status_signal 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_process_exit_status_signal、
sa_std_process_exit_status_stopped_signal、
sa_std_process_group_id、
sa_std_process_into_pidfd、
sa_std_process_kill、
sa_std_process_kill_process_group、
sa_std_process_parent_id、
sa_std_process_pidfd、
sa_std_process_read_stderr、
sa_std_process_read_stdout，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_process_run。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（group_id/parent_id 无 guard
形 n>=0、exit_status 两名/kill 两名 n>=1、
into_pidfd/pidfd n>=2、read_stderr/read_stdout n>=4）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；10 名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_process_exit_status_signal
  （61950，n>=1，sa_cx_proc_status_field(int_p 0, 1)）；
  sa_std_process_exit_status_stopped_signal
  （61960，n>=1，sa_cx_proc_status_field(int_p 0, 3)）；
  sa_std_process_group_id
  （62018，无 guard，sa_cx_proc_id_field(3)）；
  sa_std_process_into_pidfd
  （61908，n>=2，sa_cx_proc_pidfd(int_p 0, ptr_p 1, 1)）；
  sa_std_process_kill
  （61883，n>=1，sa_cx_proc_signal(int_p 0, 9, 0)）；
  sa_std_process_kill_process_group
  （61898，n>=1，sa_cx_proc_signal(int_p 0, 9, 3)）；
  sa_std_process_parent_id
  （62014，无 guard，sa_cx_proc_id_field(1)）；
  sa_std_process_pidfd
  （61903，n>=2，sa_cx_proc_pidfd(int_p 0, ptr_p 1, 0)）；
  sa_std_process_read_stderr
  （61976，n>=4，sa_cx_proc_read_pipe(int_p 0, ptr_p 1,
  int_p 2, ptr_p 3, 1)）；
  sa_std_process_read_stdout
  （61970，n>=4，sa_cx_proc_read_pipe(int_p 0, ptr_p 1,
  int_p 2, ptr_p 3, 0)）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_proc_status_field 4052、
  sa_cx_proc_id_field 4053、
  sa_cx_proc_signal/sa_cx_proc_pidfd 4058、
  sa_cx_proc_read_pipe 4059 行；helper 声明
  6126/6130 行、refs 6138/6139/6149/6150/6151 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe_externs/emit_core：
  1158/2434/61950、1159/2435/61960、1160/2436/62018、
  1162/2438/61908、1163/2439/61883、1164/2440/61898、
  1165/2441/62014、1166/2442/61903、1167/2443/61976、
  1168/2444/61970）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-226 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned843/families14/declared458/
named477/unnamed366/ref_edges7120。C md5：
sa_std_process_exit_status_signal
`88ce377c09f32025a07516dd770b926a` 28681B、
sa_std_process_exit_status_stopped_signal
`ccb57d231f2d2b7f2bf61f495fe5f403` 28705B、
sa_std_process_group_id
`eba5530d6332fa5e746496ad17b47fb0` 27857B、
sa_std_process_into_pidfd
`b64aba9eefb68b01e938682880660de5` 57205B、
sa_std_process_kill
`325588825672f502aa348d21cadfa393` 30828B、
sa_std_process_kill_process_group
`ab09bf82b494e220414f42e6a77be9aa` 30870B、
sa_std_process_parent_id
`124ae84bc3ff13508f78526bd442eada` 27860B、
sa_std_process_pidfd
`226abe4dbbb9956cc5d63c7883fbb4b0` 57190B、
sa_std_process_read_stderr
`8e4e33c7fa57220f426c3db3ef5f96ea` 57893B、
sa_std_process_read_stdout
`a9d29ed9af775dbdee2c283e1d9e7f7b` 57893B。
10 名合源 aligned843/uncovered1（仅
sa_std_process_exit_status_signal 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared458/
named477/unnamed366/ref_edges7120，
C 66938B md5
`6faa8bf075dadadfe0ff821c30e57519`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-226 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_process_exit_status_core_dumped 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist227 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （group_id/parent_id guard0 只核 0/1 参均登记），
   对照名取本批末名
   sa_std_process_read_stdout（生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log265->266（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1018->1028、
无臂残余199->189。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

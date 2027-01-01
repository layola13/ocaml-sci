# DESIGN ruili-c 段226 net/process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段225已完工推回读（头
79a6c1887cd7b69a1b95d1672aff82975e40660f、登记臂1008、
无臂残余209、suite3281分段3280过/1红
core_http_client loopback 基线复现环境性、
478 mismatch0 有效 match348/timeout7、
change_log264），其后首名
sa_std_net_unix_stream_set_passcred。本轮只收段226，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `79a6c1887cd7b69a1b95d1672aff82975e40660f`
（段225 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂
（run/spawn/spawn_stream command_ext 15 名）不碰，
本批 exec_command_ext 为 emit_core 显式臂、非通用臂；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream226/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-225：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1008 名（简单臂991 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18067 行）；**core 名无登记臂
209 名**（1217-1008），与段225 RESULT 残余读数一致，
首名 sa_std_net_unix_stream_set_passcred 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_unix_stream_set_passcred 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_unix_stream_set_passcred、
sa_std_net_unix_stream_try_clone、
sa_std_println、
sa_std_process_abort、
sa_std_process_exec_capture、
sa_std_process_exec_capture_cwd、
sa_std_process_exec_command_ext、
sa_std_process_exit_status_code、
sa_std_process_exit_status_continued、
sa_std_process_exit_status_core_dumped，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_process_exit_status_signal。
形状：9 名单 helper Some([helper],false)，
sa_std_println 空引用 Some([],false)（内联
fwrite/putchar/fflush，无 sa helper）；
guard 镜像 emit_core（abort 无 guard 形 n>=0、
exit_status 三名 n>=1、set_passcred/try_clone/
println n>=2、exec_capture n>=5、
exec_capture_cwd n>=7、exec_command_ext n>=21）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；9 名带引号出现
恰 3 处（core_externs/probe_externs/emit_core），
sa_std_println 恰 2 处（core_externs/emit_core，
不在 probe_externs），如实登记。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_unix_stream_set_passcred
  （62473，n>=2，sa_cx_net_opt_set_arm(int_p 0, "passcred", int_p 1, 0)）；
  sa_std_net_unix_stream_try_clone
  （62467，n>=2，sa_cx_net_try_clone(int_p 0, 2, ptr_p 1)）；
  sa_std_println
  （58566，n>=2，prelude fwrite(p 0, 1, …, stdout);
  putchar('\n'); fflush(stdout); 值 "0"，无 helper）；
  sa_std_process_abort
  （61960，无 guard，sa_cx_proc_abort()）；
  sa_std_process_exec_capture
  （61930，n>=5，proc_simple ~cwd:None ~mode:1
  ~finish:4 ~outs:[2;3;4]，即 sa_cx_proc_arm）；
  sa_std_process_exec_capture_cwd
  （61935，n>=7，proc_simple ~cwd:(Some (2,3,"1"))
  ~mode:1 ~finish:4 ~outs:[4;5;6]，即 sa_cx_proc_arm）；
  sa_std_process_exec_command_ext
  （61940，n>=21，proc_arm_call ~plain:0 全 option
  尾 ~mode:0 ~finish:5 ~outs:[]，即 sa_cx_proc_arm；
  显式臂，非 proc_ext_call 通用臂）；
  sa_std_process_exit_status_code
  （61893，n>=1，sa_cx_proc_status_field(int_p 0, 0)）；
  sa_std_process_exit_status_continued
  （61913，n>=1，sa_cx_proc_status_field(int_p 0, 4)）；
  sa_std_process_exit_status_core_dumped
  （61903，n>=1，sa_cx_proc_status_field(int_p 0, 2)）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_try_clone 4170、sa_cx_net_opt_set_arm 4172、
  sa_cx_proc_status_field 4052、
  sa_cx_proc_arm/sa_cx_proc_abort 4063 行；
  helper 声明 5185-5187/6126/6133 行、refs
  5324/5327/6138/6159/6160 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe_externs/emit_core：
  1370/2642/62473、1368/2640/62467、
  sa_std_println 326/-/58566、1149/2425/61960、
  1152/2428/61930、1153/2429/61935、1154/2430/61940、
  1155/2431/61893、1156/2432/61913、1157/2433/61903）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-225 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；形状分三形：
net 两名 aligned777/families15/declared437/
named456/unnamed321/ref_edges6943，
sa_std_println aligned226/families10/declared143/
named159/unnamed67/ref_edges787，
process 七名 aligned843/families14/declared458/
named477/unnamed366/ref_edges7120。C md5：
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
`e56c4ee72c1e823b70a55645006e0c6a` 28696B。
10 名合源 aligned851/uncovered1（仅
sa_std_net_unix_stream_set_passcred 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families16/declared461/
named480/unnamed371/ref_edges7128，
C 83350B md5
`eba2a48cc6a96f316b93ae8abed110d8`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-225 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_unix_stream_set_mark 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper +
   println 空引用 value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist226 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （abort guard0 只核 0/1 参均登记），
   对照名取本批末名
   sa_std_process_exit_status_core_dumped（生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log264->265（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1008->1018、
无臂残余209->199。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

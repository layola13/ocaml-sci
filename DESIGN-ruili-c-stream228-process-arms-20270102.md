# DESIGN ruili-c 段228 process 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段227已完工推回读（头
0f3b2e1c82ee69f500de6c99ecd28921d5df01bd、登记臂1028、
无臂残余189、suite3295分段全绿0红、
478 mismatch0 有效 match348/timeout7、
change_log266），其后首名 sa_std_process_run。
本轮只收段228，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `0f3b2e1c82ee69f500de6c99ecd28921d5df01bd`
（段227 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream228/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-227：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1028 名（简单臂1011 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18170 行）；**core 名无登记臂
189 名**（1217-1028），与段227 RESULT 残余读数一致，
首名 sa_std_process_run 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_process_run 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_process_run、
sa_std_process_run_command_ext、
sa_std_process_run_command_ext_chroot、
sa_std_process_run_command_ext_groups、
sa_std_process_run_command_ext_pidfd、
sa_std_process_run_command_ext_uid_gid、
sa_std_process_run_cwd、
sa_std_process_send_process_group_signal、
sa_std_process_spawn_bidi、
sa_std_process_spawn_bidi_cwd，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_process_spawn_command_ext。
特殊情形明列：其中 5 名 run_command_ext* 属
process_ext 通用臂 15 名（emit_core 无显式臂，
经 proc_ext_call 通用派生，58610 行起、63331 行
兜底）；本段只给其加 core_batch_refs 登记臂，
不改通用发射逻辑，guard 由 proc_ext_call 的
out_i+1 派生（kind=run："" out_i11、_pidfd 12、
_groups/_chroot 14、_uid_gid 15），不凭族形推断。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core/proc_ext_call（run n>=3、
run_command_ext n>=12、_chroot/_groups n>=15、
_pidfd n>=13、_uid_gid n>=16、run_cwd n>=5、
send_process_group_signal n>=2、spawn_bidi n>=6、
spawn_bidi_cwd n>=8）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；显式臂 5 名带引号
出现恰 3 处（core_externs/probe_externs/emit_core），
通用臂 5 名恰 2 处（core_externs/probe_externs，
emit_core 经字符串拼接派生）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_process_run
  （61869，n>=3，proc_simple mode1 finish1 outs[2]，
  经 proc_arm_call -> sa_cx_proc_arm）；
  sa_std_process_run_command_ext
  （proc_ext_call 通用，kind run suffix ""，
  n>=12，sa_cx_proc_arm）；
  sa_std_process_run_command_ext_chroot
  （proc_ext_call，suffix _chroot，n>=15，
  sa_cx_proc_arm）；
  sa_std_process_run_command_ext_groups
  （proc_ext_call，suffix _groups，n>=15，
  sa_cx_proc_arm）；
  sa_std_process_run_command_ext_pidfd
  （proc_ext_call，suffix _pidfd，n>=13，
  sa_cx_proc_arm）；
  sa_std_process_run_command_ext_uid_gid
  （proc_ext_call，suffix _uid_gid，n>=16，
  sa_cx_proc_arm）；
  sa_std_process_run_cwd
  （61877，n>=5，proc_simple cwd(2,3) mode1
  finish1 outs[4]，sa_cx_proc_arm）；
  sa_std_process_send_process_group_signal
  （61944，n>=2，sa_cx_proc_signal(int_p 0,
  int_p 1, 2)）；
  sa_std_process_spawn_bidi
  （61897，n>=6，proc_simple mode2 finish3
  outs[2;3;4;5]，sa_cx_proc_arm）；
  sa_std_process_spawn_bidi_cwd
  （61902，n>=8，proc_simple cwd(2,3) mode2
  finish3 outs[4;5;6;7]，sa_cx_proc_arm）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_proc_arm 4063 行、sa_cx_proc_signal
  4058 行；helper 声明 6133 行、refs
  6159/6149 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe_externs/emit_core：
  1169/2445/61869、1170/2446/-、1171/2447/-、
  1172/2448/-、1173/2449/-、1174/2450/-、
  1175/2451/61877、1176/2452/61944、
  1179/2455/61897、1180/2456/61902）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-227 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned843/families14/declared458/
named477/unnamed366/ref_edges7120。C md5：
sa_std_process_run
`0c006449ab24f3e62d0ae2aeb5585a0d` 72535B、
sa_std_process_run_command_ext
`e150d8b0e720f2f8c86e973c69d1e3ff` 73370B、
sa_std_process_run_command_ext_chroot
`ee8d5dac8015f2b554f51b36d84bcf75` 73659B、
sa_std_process_run_command_ext_groups
`4a3a6759d93daf34843479b12714b024` 73659B、
sa_std_process_run_command_ext_pidfd
`3eaeac3dfed11128f98a5dde2e292b92` 73485B、
sa_std_process_run_command_ext_uid_gid
`e5a62c18a66d8d976a60fe5e0c6ff032` 73768B、
sa_std_process_run_cwd
`17ad11e6544dfa69041f309788396cf6` 72712B、
sa_std_process_send_process_group_signal
`ba8783cfd44f1bfcecf7d742658f5d06` 30978B、
sa_std_process_spawn_bidi
`7651ee91aa46b06252383be15a05e71a` 72790B、
sa_std_process_spawn_bidi_cwd
`13f1b7202f47bb68bbb0c4ef91cd3af3` 72967B。
10 名合源 aligned843/uncovered1（仅
sa_std_process_run 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared458/
named477/unnamed366/ref_edges7120，
C 85848B md5
`8e0d2e4e2a7278f7ad5130efef5e0176`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-227 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_process_read_stdout 臂后加
   10 臂（guard 镜像 emit_core/proc_ext_call，
   10 名单 helper value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist228 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_process_spawn_bidi_cwd（生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log266->267（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1028->1038、
无臂残余189->179。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

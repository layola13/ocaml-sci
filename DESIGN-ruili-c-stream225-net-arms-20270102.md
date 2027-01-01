# DESIGN ruili-c 段225 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段224已完工推回读（头
b4ccad6d73816253210d393c95e3dd2a78e2771d、登记臂998、
无臂残余219、suite3274分段全绿、478 mismatch0、
change_log263），其后首名
sa_std_net_unix_listener_from_raw_fd。本轮只收段225，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `b4ccad6d73816253210d393c95e3dd2a78e2771d`
（段224 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream225/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-224：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
998 名（简单臂981 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18016 行）；**core 名无登记臂
219 名**（1217-998），与段224 RESULT 残余读数一致，
首名 sa_std_net_unix_listener_from_raw_fd 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_unix_listener_from_raw_fd 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_unix_listener_from_raw_fd、
sa_std_net_unix_listener_local_addr、
sa_std_net_unix_listener_try_clone、
sa_std_net_unix_pair、
sa_std_net_unix_stream_from_raw_fd、
sa_std_net_unix_stream_local_addr、
sa_std_net_unix_stream_passcred、
sa_std_net_unix_stream_peer_addr、
sa_std_net_unix_stream_peer_cred、
sa_std_net_unix_stream_set_mark，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_unix_stream_set_passcred。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（peer_cred n>=4，其余 9 名 n>=2）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_unix_listener_from_raw_fd
  （62407，n>=2，sa_cx_net_from_raw_fd(int_p 0, 1, ptr_p 1)）；
  sa_std_net_unix_listener_local_addr
  （62401，n>=2，sa_cx_net_unix_local_addr(int_p 0, 1, ptr_p 1)）；
  sa_std_net_unix_listener_try_clone
  （62404，n>=2，sa_cx_net_try_clone(int_p 0, 1, ptr_p 1)）；
  sa_std_net_unix_pair
  （62386，n>=2，sa_cx_net_unix_pair(ptr_p 0, ptr_p 1, 0)）；
  sa_std_net_unix_stream_from_raw_fd
  （62419，n>=2，sa_cx_net_from_raw_fd(int_p 0, 2, ptr_p 1)）；
  sa_std_net_unix_stream_local_addr
  （62410，n>=2，sa_cx_net_unix_local_addr(int_p 0, 2, ptr_p 1)）；
  sa_std_net_unix_stream_passcred
  （62425，n>=2，sa_cx_net_opt_get_arm(int_p 0, "passcred", ptr_p 1)）；
  sa_std_net_unix_stream_peer_addr
  （62413，n>=2，sa_cx_net_unix_peer_addr(int_p 0, 2, ptr_p 1)）；
  sa_std_net_unix_stream_peer_cred
  （62431，n>=4，sa_cx_net_unix_peer_cred(ptr_p 1, ptr_p 2, ptr_p 3)）；
  sa_std_net_unix_stream_set_mark
  （62428，n>=2，sa_cx_net_opt_set_arm(int_p 0, "mark", int_p 1, 0)）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_try_clone 4170、sa_cx_net_from_raw_fd 4171、
  sa_cx_net_opt_set_arm/sa_cx_net_opt_get_arm 4172、
  sa_cx_net_unix_pair 4199、
  sa_cx_net_unix_local_addr/sa_cx_net_unix_peer_addr 4200、
  sa_cx_net_unix_peer_cred 4201 行；
  helper 声明 5185-5187/5203-5204 行、refs
  5324-5328/5377-5380 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1365/2637/62407、1363/2635/62401、1364/2636/62404、1358/2630/62386、1369/2641/62419、1366/2638/62410、1371/2643/62425、1367/2639/62413、1373/2645/62431、1372/2644/62428）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-224 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_unix_listener_from_raw_fd
`3b366c85c495e521c16740c70db0437a` 55761B、
sa_std_net_unix_listener_local_addr
`482905d9c92c641257483f225af68b99` 57645B、
sa_std_net_unix_listener_try_clone
`3ed7dc5d7ffe19c0e0f89e34c2d60a25` 56202B、
sa_std_net_unix_pair
`2bbb29010c1972baeec737391b987e90` 55764B、
sa_std_net_unix_stream_from_raw_fd
`7d7d2152ff15df9675ed3a94a4042559` 55755B、
sa_std_net_unix_stream_local_addr
`d0abc97001e10361116ab9b0737c892c` 57639B、
sa_std_net_unix_stream_passcred
`cc08e727aaf83232d1770bd11bcb9526` 55201B、
sa_std_net_unix_stream_peer_addr
`49f96653b38cb26e22c16b2bd32b28eb` 57632B、
sa_std_net_unix_stream_peer_cred
`388a40f43c34de4f70e5225898b556ff` 54972B、
sa_std_net_unix_stream_set_mark
`7f714b7f99aee32fa87f8c9f653f9c8a` 28360B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_unix_listener_from_raw_fd 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 66777B md5
`5673183614ae6315cb4f3a7b7f754931`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-224 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_unix_listen_addr 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist225 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_unix_stream_set_mark（生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log263->264（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂998->1008、
无臂残余219->209。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

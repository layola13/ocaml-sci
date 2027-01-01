# DESIGN ruili-c 段213 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段212已完工推回读（头
2a9314d、登记臂878、无臂残余339、suite3190分段、
478 mismatch0、change_log251），其后首名
sa_std_net_tcp_listener_from_raw_fd。本轮只收段213，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `2a9314d`（段212 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream213/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-212：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
878 名（简单臂861 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17395 行）；**core 名无登记臂
339 名**（1217-878），与段212 RESULT 残余读数一致，
首名 sa_std_net_tcp_listener_from_raw_fd 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_tcp_listener_from_raw_fd 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_tcp_listener_from_raw_fd、
sa_std_net_tcp_listener_local_addr、
sa_std_net_tcp_listener_only_v6、
sa_std_net_tcp_listener_set_nonblocking、
sa_std_net_tcp_listener_set_only_v6、
sa_std_net_tcp_listener_set_reuseaddr、
sa_std_net_tcp_listener_set_reuseport、
sa_std_net_tcp_listener_set_ttl、
sa_std_net_tcp_listener_take_error、
sa_std_net_tcp_listener_try_clone
（core_externs 1233-1242 行），无一已登记；其后首名
sa_std_net_tcp_listener_ttl。
形状：10 名全单 helper Some([helper],false)、
guard 全 n>=2
（from_raw_fd 经 sa_cx_net_from_raw_fd、
local_addr 经 sa_cx_net_local_addr、
only_v6 经 sa_cx_net_opt_get_arm、
set_nonblocking 经 sa_cx_net_set_nonblocking、
set_only_v6/set_reuseaddr/set_reuseport/set_ttl
经 sa_cx_net_opt_set_arm、
take_error 经 sa_cx_net_take_error、
try_clone 经 sa_cx_net_try_clone）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号，guard 全 n>=2）：
  sa_std_net_tcp_listener_from_raw_fd
  （61352，sa_cx_net_from_raw_fd(int_p 0, 1, ptr_p 1)）；
  sa_std_net_tcp_listener_local_addr
  （61307，sa_cx_net_local_addr(int_p 0, 1, ptr_p 1)）；
  sa_std_net_tcp_listener_only_v6
  （61448，sa_cx_net_opt_get_arm(int_p 0, "onlyv6",
  ptr_p 1)）；
  sa_std_net_tcp_listener_set_nonblocking
  （61358，sa_cx_net_set_nonblocking(int_p 0, 1,
  int_p 1)）；
  sa_std_net_tcp_listener_set_only_v6
  （61397，sa_cx_net_opt_set_arm(int_p 0, "onlyv6",
  int_p 1, 0)）；
  sa_std_net_tcp_listener_set_reuseaddr
  （61391，sa_cx_net_opt_set_arm(int_p 0, "reuseaddr",
  int_p 1, 0)）；
  sa_std_net_tcp_listener_set_reuseport
  （61394，sa_cx_net_opt_set_arm(int_p 0, "reuseport",
  int_p 1, 0)）；
  sa_std_net_tcp_listener_set_ttl
  （61400，sa_cx_net_opt_set_arm(int_p 0, "ttl",
  int_p 1, 0)）；
  sa_std_net_tcp_listener_take_error
  （61466，sa_cx_net_take_error(int_p 0, 1, ptr_p 1)）；
  sa_std_net_tcp_listener_try_clone
  （61346，sa_cx_net_try_clone(int_p 0, 1, ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_try_clone 4170、
  sa_cx_net_from_raw_fd/sa_cx_net_set_nonblocking 4171、
  sa_cx_net_opt_get_arm/sa_cx_net_opt_set_arm 4172、
  sa_cx_net_take_error 4173、sa_cx_net_local_addr 4164 行；
  helper 声明/refs 5181-5187/5311-5335 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1233/2510/61352、1234/2511/61307、1235/2512/61448、
  1236/2513/61358、1237/2514/61397、1238/2515/61391、
  1239/2516/61394、1240/2517/61400、1241/2518/61466、
  1242/2519/61346）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-212 同形）。
- 旧 pin 撞名预查：10 名在 test/test_sci.ml 既有出现
  全为运行时 net 测试源（100614 行起等），非 blocklist
  pin 计数源；如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_tcp_listener_from_raw_fd
`7e12d95411278616225fd95b94a12fc6` 55758B、
sa_std_net_tcp_listener_local_addr
`4481565c43fd9277261ae603ce721d75` 57436B、
sa_std_net_tcp_listener_only_v6
`2584990b1a4a05d2943b6a61d155f3d5` 55199B、
sa_std_net_tcp_listener_set_nonblocking
`9f5a32195fb4c4471f9588883f80f6ea` 27741B、
sa_std_net_tcp_listener_set_only_v6
`3b0668fabc3c02a3314f01dc31872a65` 28374B、
sa_std_net_tcp_listener_set_reuseaddr
`2c01742b084ad2c84615060df81f4626` 28383B、
sa_std_net_tcp_listener_set_reuseport
`c39b91fef09aa568b94e22c7ad346911` 28383B、
sa_std_net_tcp_listener_set_ttl
`17c614d9695fb483e28da5fc8811ca60` 28359B、
sa_std_net_tcp_listener_take_error
`49a1758ca7da54591625cc8dcbd80107` 55202B、
sa_std_net_tcp_listener_try_clone
`2e07adfddf24fffea639cf29f72bea16` 56199B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_listener_from_raw_fd 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 65475B md5
`a189bd1886eaafa86c9d1c61f714b69c`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-212 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_tcp_listen 臂后加
   10 臂（guard 镜像 emit_core 全 n>=2，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist213 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard 全 2），对照名取本批首名
   sa_std_net_tcp_listener_from_raw_fd（生成时勿误伤
   本批名，段209/212 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log251->252（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂878->888、
无臂残余339->329。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

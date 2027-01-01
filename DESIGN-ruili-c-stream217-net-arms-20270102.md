# DESIGN ruili-c 段217 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段216已完工推回读（头
405eb40、登记臂918、无臂残余299、suite3218分段全绿、
478 mismatch0 有效match348/timeout7、change_log255），
其后首名 sa_std_net_tcp_stream_ttl。本轮只收段217，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `405eb40`（段216 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream217/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-216：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
918 名（简单臂901 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17603 行）；**core 名无登记臂
299 名**（1217-918），与段216 RESULT 残余读数一致，
首名 sa_std_net_tcp_stream_ttl 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_tcp_stream_ttl 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_tcp_stream_ttl、
sa_std_net_tcp_stream_write_timeout、
sa_std_net_tcp_stream_write_vectored、
sa_std_net_to_socket_addr_list、
sa_std_net_udp_bind、
sa_std_net_udp_broadcast、
sa_std_net_udp_connect、
sa_std_net_udp_connect_addr、
sa_std_net_udp_from_raw_fd、
sa_std_net_udp_join_multicast_v4，
无一已登记；其后首名
sa_std_net_udp_join_multicast_v6。
形状：9 名单 helper Some([helper],false)、
1 名空引用 Some([],false)（join_multicast_v4，
emit_core 无 guard 恒 "0"，登记 guard n>=0，
仿 sa_coop_finish 等空引用先例）；
guard 镜像 emit_core（ttl/write_timeout/
udp_broadcast 经 sa_cx_net_opt_get_arm n>=2、
write_vectored 经 sa_cx_net_vectored n>=4、
to_socket_addr_list 经 sa_cx_net_to_addr_list n>=4、
udp_bind 经 sa_cx_net_udp_bind n>=4、
udp_connect 经 sa_cx_net_udp_connect n>=4、
udp_connect_addr 经 sa_cx_net_udp_connect_addr n>=2、
udp_from_raw_fd 经 sa_cx_net_from_raw_fd n>=2）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_tcp_stream_ttl
  （61638，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "ttl", ptr_p 1)）；
  sa_std_net_tcp_stream_write_timeout
  （61626，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "wtime", ptr_p 1)）；
  sa_std_net_tcp_stream_write_vectored
  （61548，n>=4，sa_cx_net_vectored(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, 0)）；
  sa_std_net_to_socket_addr_list
  （62217，n>=4，sa_cx_net_to_addr_list(ptr_p 0,
  int_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_udp_bind
  （61749，n>=4，sa_cx_net_udp_bind(ptr_p 0,
  int_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_udp_broadcast
  （61858，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "bcast", ptr_p 1)）；
  sa_std_net_udp_connect
  （61770，n>=4，sa_cx_net_udp_connect(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_udp_connect_addr
  （61773，n>=2，sa_cx_net_udp_connect_addr(int_p 0,
  int_p 1)）；
  sa_std_net_udp_from_raw_fd
  （61788，n>=2，sa_cx_net_from_raw_fd(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_udp_join_multicast_v4
  （61815，无 guard，恒 "0"，空引用）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_vectored 4170、
  sa_cx_net_from_raw_fd 4171、
  sa_cx_net_opt_get_arm 4172、
  sa_cx_net_udp_bind 4180、
  sa_cx_net_udp_connect 4181、
  sa_cx_net_udp_connect_addr 4182、
  sa_cx_net_to_addr_list 4276 行；
  helper 声明/refs 5185-5193/5245/5323-5346/5502 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1273/2550/61638、1275/2552/61626、1276/2553/61548、
  1433/2702/62217、1303/2575/61749、1304/2576/61858、
  1305/2577/61770、1306/2578/61773、1307/2579/61788、
  1308/2580/61815）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-216 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_tcp_stream_ttl
`50cdcdda078da04f0251245271b9ebc7` 55178B、
sa_std_net_tcp_stream_write_timeout
`6e4cb8e75f5690ef83f1b1898fe01e23` 55210B、
sa_std_net_tcp_stream_write_vectored
`c1bbdf2fe9480ae9871a4204b6c851fa` 59806B、
sa_std_net_to_socket_addr_list
`66966d534ac48590da7e59b122c59115` 62037B、
sa_std_net_udp_bind
`313198e950df3f753fc1afbb3211bbc8` 62854B、
sa_std_net_udp_broadcast
`21c21bc3bed40145d9375d9fc07ce342` 55177B、
sa_std_net_udp_connect
`add130c80b24fef836766d44aaff874a` 52818B、
sa_std_net_udp_connect_addr
`798bedd8143281a7fa2a50accf076d4e` 29054B、
sa_std_net_udp_from_raw_fd
`347b273d216faecfbc347546abca9b2e` 55731B、
sa_std_net_udp_join_multicast_v4
`b446aeeba0b4fbe3cd0bd6387ad04a0c` 26320B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_ttl 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 76621B md5
`dfa2cd851377d152088ec8e803062f13`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-216 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_tcp_stream_try_clone 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper
   value、1 名空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist217 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （join_multicast_v4 guard0 以 0/1 参均登记核），
   对照名取本批末名
   sa_std_net_udp_join_multicast_v4（生成时勿误取旧段名，
   段212/213/215 教训；216 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log255->256（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂918->928、
无臂残余299->289。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

# DESIGN ruili-c 段221 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段220已完工推回读（头
2fc6758、登记臂958、无臂残余259、suite3246分段全绿、
478 mismatch0、change_log259），
其后首名 sa_std_net_udp_set_multicast_if_v6。本轮只收
段221，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `2fc67583354de02aad4bd7b2327ac86b4134d57c`
（段220 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 82G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream221/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-220：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
958 名（简单臂941 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17812 行）；**core 名无登记臂
259 名**（1217-958），与段220 RESULT 残余读数一致，
首名 sa_std_net_udp_set_multicast_if_v6 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_udp_set_multicast_if_v6 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_udp_set_multicast_if_v6、
sa_std_net_udp_set_multicast_loop_v4、
sa_std_net_udp_set_multicast_loop_v6、
sa_std_net_udp_set_multicast_ttl_v4、
sa_std_net_udp_set_nonblocking、
sa_std_net_udp_set_only_v6、
sa_std_net_udp_set_read_timeout、
sa_std_net_udp_set_recv_buffer_size、
sa_std_net_udp_set_send_buffer_size、
sa_std_net_udp_set_ttl，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_udp_set_write_timeout。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（全 n>=2：
set_multicast_if_v6/set_multicast_loop_v4/
set_multicast_loop_v6/set_multicast_ttl_v4/
set_only_v6/set_read_timeout/set_recv_buffer_size/
set_send_buffer_size/set_ttl 经
sa_cx_net_opt_set_arm，set_nonblocking 经
sa_cx_net_set_nonblocking）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_udp_set_multicast_if_v6
  （62046，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mif6", int_p 1, 0)）；
  sa_std_net_udp_set_multicast_loop_v4
  （62088，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mloop4", int_p 1, 0)）；
  sa_std_net_udp_set_multicast_loop_v6
  （62100，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mloop6", int_p 1, 0)）；
  sa_std_net_udp_set_multicast_ttl_v4
  （62094，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mttl4", int_p 1, 0)）；
  sa_std_net_udp_set_nonblocking
  （62000，n>=2，sa_cx_net_set_nonblocking(int_p 0,
  3, int_p 1)）；
  sa_std_net_udp_set_only_v6
  （62112，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "onlyv6", int_p 1, 0)）；
  sa_std_net_udp_set_read_timeout
  （62052，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "rtime", int_p 1, 0)）；
  sa_std_net_udp_set_recv_buffer_size
  （62076，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "rcvbuf", int_p 1, 0)）；
  sa_std_net_udp_set_send_buffer_size
  （62082，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "sndbuf", int_p 1, 0)）；
  sa_std_net_udp_set_ttl
  （62070，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "ttl", int_p 1, 0)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_set_nonblocking 4171、
  sa_cx_net_opt_set_arm 4172 行；helper 声明 5186 行、
  refs 5326-5327 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1339/2611/62046、1340/2612/62088、1341/2613/62100、
  1342/2614/62094、1343/2615/62000、1344/2616/62112、
  1345/2617/62052、1346/2618/62076、1347/2619/62082、
  1348/2620/62070）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-220 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_udp_set_multicast_if_v6
`3b1e06a098cb9044daf01fa674229a3c` 28369B、
sa_std_net_udp_set_multicast_loop_v4
`942d964d55e111cf1b6ccce1e7614bf7` 28377B、
sa_std_net_udp_set_multicast_loop_v6
`73eb811ff199d3d526f2cc77ff9a19d8` 28377B、
sa_std_net_udp_set_multicast_ttl_v4
`50e98841f20a2c3bd607ee0f6b32805d` 28373B、
sa_std_net_udp_set_nonblocking
`ea123720d28f940bd8aac39cacb5e2da` 27714B、
sa_std_net_udp_set_only_v6
`1d416f430afac2b8a450bd09bd6c191a` 28347B、
sa_std_net_udp_set_read_timeout
`d47ba0df86e605c0fd0446f096958970` 28361B、
sa_std_net_udp_set_recv_buffer_size
`086bb74b530f86450f743b92c1ca26ac` 28374B、
sa_std_net_udp_set_send_buffer_size
`7eaf5a89a9f24b5d54d405011a315814` 28374B、
sa_std_net_udp_set_ttl
`4e400a461f62022b709f0395f52bc745` 28332B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_udp_set_multicast_if_v6 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 33097B md5
`de3c6ca5100d988a9af6926794397aae`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-220 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_udp_set_multicast_if_v4 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist221 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_udp_set_ttl（生成时勿误取旧段名，
   段212/213/215 教训；216-220 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log259->260（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂958->968、
无臂残余259->249。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

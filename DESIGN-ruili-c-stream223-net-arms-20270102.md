# DESIGN ruili-c 段223 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段222已完工推回读（头
425fb8a95504ef6a0ffbfb1b3094e035437fd9e9、登记臂978、
无臂残余239、suite3260分段全绿、478 mismatch0、
change_log261），其后首名
sa_std_net_unix_datagram_bind。本轮只收段223，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `425fb8a95504ef6a0ffbfb1b3094e035437fd9e9`
（段222 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream223/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-222：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
978 名（简单臂961 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17914 行）；**core 名无登记臂
239 名**（1217-978），与段222 RESULT 残余读数一致，
首名 sa_std_net_unix_datagram_bind 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_unix_datagram_bind 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_unix_datagram_bind、
sa_std_net_unix_datagram_bind_addr、
sa_std_net_unix_datagram_connect、
sa_std_net_unix_datagram_connect_addr、
sa_std_net_unix_datagram_from_raw_fd、
sa_std_net_unix_datagram_local_addr、
sa_std_net_unix_datagram_pair、
sa_std_net_unix_datagram_passcred、
sa_std_net_unix_datagram_peek_from、
sa_std_net_unix_datagram_peer_addr，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_unix_datagram_peer_cred。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（bind/connect n>=3，
bind_addr/connect_addr/from_raw_fd/local_addr/
pair/passcred/peer_addr n>=2，peek_from n>=5）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_unix_datagram_bind
  （62335，n>=3，sa_cx_net_unix_datagram_bind_path
  (ptr_p 0, int_p 1, ptr_p 2)）；
  sa_std_net_unix_datagram_bind_addr
  （62338，n>=2，sa_cx_net_unix_datagram_bind_addr
  (int_p 0, ptr_p 1)）；
  sa_std_net_unix_datagram_connect
  （62344，n>=3，sa_cx_net_unix_datagram_connect
  (int_p 0, ptr_p 1, int_p 2)）；
  sa_std_net_unix_datagram_connect_addr
  （62347，n>=2，sa_cx_net_unix_datagram_connect_addr
  (int_p 0, int_p 1)）；
  sa_std_net_unix_datagram_from_raw_fd
  （62353，n>=2，sa_cx_net_from_raw_fd(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_unix_datagram_local_addr
  （62356，n>=2，sa_cx_net_unix_local_addr(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_unix_datagram_pair
  （62341，n>=2，sa_cx_net_unix_pair(ptr_p 0,
  ptr_p 1, 1)）；
  sa_std_net_unix_datagram_passcred
  （62365，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "passcred", ptr_p 1)）；
  sa_std_net_unix_datagram_peek_from
  （62383，n>=5，sa_cx_net_unix_datagram_recv_from
  (int_p 0, ptr_p 1, int_p 2, ptr_p 3, int_p 4, 1)）；
  sa_std_net_unix_datagram_peer_addr
  （62359，n>=2，sa_cx_net_unix_peer_addr(int_p 0, 3,
  ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_unix_datagram_bind_path 4203、
  sa_cx_net_unix_datagram_bind_addr 4204、
  sa_cx_net_unix_datagram_connect 4205、
  sa_cx_net_unix_datagram_connect_addr 4207、
  sa_cx_net_from_raw_fd 4171、
  sa_cx_net_unix_local_addr/sa_cx_net_unix_peer_addr
  4200、sa_cx_net_unix_pair 4199、
  sa_cx_net_opt_get_arm 4172、
  sa_cx_net_unix_datagram_recv_from 4212 行；
  helper 声明 5186/5187/5203-5206/5208 行、refs
  5325/5328/5377-5379/5383-5385/5387/5392 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1375/2647/62335、1376/2648/62338、
  1378/2650/62344、1379/2651/62347、
  1381/2653/62353、1382/2654/62356、
  1377/2649/62341、1385/2657/62365、
  1391/2663/62383、1383/2655/62359）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-222 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_unix_datagram_bind
`a6c5661e84bf6e60079b9fb11501a7f3` 58367B、
sa_std_net_unix_datagram_bind_addr
`82436022044c3d387a7c4beb37b23691` 58107B、
sa_std_net_unix_datagram_connect
`9c629e8d167ac26e47edd169846ea850` 48764B、
sa_std_net_unix_datagram_connect_addr
`2e2febf0d2dd2e5edf084a7cf24ba7ed` 29805B、
sa_std_net_unix_datagram_from_raw_fd
`321436d37595b70dcf67d53abd88764e` 55761B、
sa_std_net_unix_datagram_local_addr
`97d4c6429d6bcbf053c5edbacac07834` 57645B、
sa_std_net_unix_datagram_pair
`38385413fb5b9bfe30142625aa2ae463` 55791B、
sa_std_net_unix_datagram_passcred
`3b43299fda6c86c6ecfe585d9ef358d6` 55207B、
sa_std_net_unix_datagram_peek_from
`1c5bfb59992465b8f67bfa2f82f02b64` 57518B、
sa_std_net_unix_datagram_peer_addr
`1d7c2b0aa7ffb171790aca073bcb1247` 57638B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_unix_datagram_bind 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 71087B md5
`323599ddcdfaae5958da3a4073bdf7b9`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-222 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_unix_connect_addr 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist223 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_unix_datagram_peer_addr（生成时勿误取旧段名，
   段212/213/215 教训；216-222 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log261->262（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂978->988、
无臂残余239->229。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

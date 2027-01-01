# DESIGN ruili-c 段220 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段219已完工推回读（头
de827f1、登记臂948、无臂残余269、suite3239分段全绿、
478 mismatch0、change_log258），
其后首名 sa_std_net_udp_recv_multi。本轮只收
段220，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `de827f15093f95b0e4bf544a476f352f22df56d6`
（段219 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 82G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream220/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-219：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
948 名（简单臂931 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17761 行）；**core 名无登记臂
269 名**（1217-948），与段219 RESULT 残余读数一致，
首名 sa_std_net_udp_recv_multi 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_udp_recv_multi 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_udp_recv_multi、
sa_std_net_udp_send、
sa_std_net_udp_send_buffer_size、
sa_std_net_udp_send_to、
sa_std_net_udp_send_to_addr、
sa_std_net_udp_send_to_vectored、
sa_std_net_udp_send_vectored、
sa_std_net_udp_set_broadcast、
sa_std_net_udp_set_multicast_hops_v6、
sa_std_net_udp_set_multicast_if_v4，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_udp_set_multicast_if_v6。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（recv_multi 经
sa_cx_net_udp_recv_multi n>=8、
send 经 sa_cx_net_udp_send n>=4、
send_buffer_size 经 sa_cx_net_opt_get_arm n>=2、
send_to 经 sa_cx_net_udp_send_to n>=7、
send_to_addr 经 sa_cx_net_udp_send_to_addr n>=5、
send_to_vectored/send_vectored 经
sa_cx_net_udp_vectored n>=7/n>=4、
set_broadcast/set_multicast_hops_v6 经
sa_cx_net_opt_set_arm n>=2、
set_multicast_if_v4 经 sa_cx_net_udp_set_mif4 n>=2）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_udp_recv_multi
  （61970，n>=8，sa_cx_net_udp_recv_multi(int_p 0,
  ptr_p 1, int_p 2, int_p 3, int_p 4, ptr_p 5,
  ptr_p 6, ptr_p 7)）；
  sa_std_net_udp_send
  （61934，n>=4，sa_cx_net_udp_send(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, 1)）；
  sa_std_net_udp_send_buffer_size
  （62034，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "sndbuf", ptr_p 1)）；
  sa_std_net_udp_send_to
  （61910，n>=7，sa_cx_net_udp_send_to(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, int_p 4, int_p 5,
  int_p 6, 1)）；
  sa_std_net_udp_send_to_addr
  （61913，n>=5，sa_cx_net_udp_send_to_addr(int_p 0,
  ptr_p 1, int_p 2, int_p 3, int_p 4, 1)）；
  sa_std_net_udp_send_to_vectored
  （61961，n>=7，sa_cx_net_udp_vectored(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, int_p 4, int_p 5,
  int_p 6, 0, 1)）；
  sa_std_net_udp_send_vectored
  （61958，n>=4，sa_cx_net_udp_vectored(int_p 0,
  ptr_p 1, int_p 2, 0, 0, 0, ptr_p 3, 0, 0)）；
  sa_std_net_udp_set_broadcast
  （62013，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "bcast", int_p 1, 0)）；
  sa_std_net_udp_set_multicast_hops_v6
  （62055，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mhops6", int_p 1, 0)）；
  sa_std_net_udp_set_multicast_if_v4
  （61989，n>=2，sa_cx_net_udp_set_mif4(int_p 0,
  ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_opt_get_arm/sa_cx_net_opt_set_arm 4172、
  sa_cx_net_udp_send/send_to/send_to_addr 4182-4184、
  sa_cx_net_udp_vectored 4187、
  sa_cx_net_udp_recv_multi/sa_cx_net_udp_set_mif4
  4188 行；helper 声明/refs 5186-5187/5193-5194/
  5196-5197/5327-5328/5347-5350/5356/5358-5359 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1329/2601/61970、1330/2602/61934、1331/2603/62034、
  1332/2604/61910、1333/2605/61913、1334/2606/61961、
  1335/2607/61958、1336/2608/62013、1337/2609/62055、
  1338/2610/61989）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-219 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_udp_recv_multi
`4112b6a2f6bf276defec446e50bb85d1` 59059B、
sa_std_net_udp_send
`8f0b627728a15d688f5a9e071dfc8470` 54945B、
sa_std_net_udp_send_buffer_size
`cacff30c4adee0958cd8e5a6f5fb8b15` 55199B、
sa_std_net_udp_send_to
`ac8592506a2ade36dee0506b62ce0710` 61686B、
sa_std_net_udp_send_to_addr
`44b03075fda06302b59976929d409552` 56746B、
sa_std_net_udp_send_to_vectored
`ce40a1dde0e5b10a5d96ce7816558cfd` 68832B、
sa_std_net_udp_send_vectored
`a6de8a0dee72a1691f9c20e1f026f549` 68563B、
sa_std_net_udp_set_broadcast
`fac58af717dd681b8cec5dddd078442b` 28352B、
sa_std_net_udp_set_multicast_hops_v6
`1614ececfa515ee2daf2a0fcea1055f5` 28377B、
sa_std_net_udp_set_multicast_if_v4
`bfb92f7eb43155c346948ed9775c205c` 27820B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_udp_recv_multi 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 81118B md5
`9dde3721159c0ee43374112e87f55b27`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-219 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_udp_recv_msg 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist220 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_udp_set_multicast_if_v4（生成时勿误取旧段名，
   段212/213/215 教训；216-219 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log258->259（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂948->958、
无臂残余269->259。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

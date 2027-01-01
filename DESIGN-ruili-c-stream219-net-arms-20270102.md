# DESIGN ruili-c 段219 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段218已完工推回读（头
0f3d110、登记臂938、无臂残余279、suite3232分段
3231过/1红 core_http_client loopback 基线复现环境性、
478 mismatch0、change_log257），
其后首名 sa_std_net_udp_only_v6。本轮只收
段219，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `0f3d110`（段218 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净，磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单，
sa_std_net_udp_recv_from 与 held recvfrom 非同名）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream219/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-218：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
938 名（简单臂921 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17710 行）；**core 名无登记臂
279 名**（1217-938），与段218 RESULT 残余读数一致，
首名 sa_std_net_udp_only_v6 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_udp_only_v6 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_udp_only_v6、
sa_std_net_udp_peek、
sa_std_net_udp_peek_from、
sa_std_net_udp_peer_addr、
sa_std_net_udp_read_timeout、
sa_std_net_udp_recv、
sa_std_net_udp_recv_buffer_size、
sa_std_net_udp_recv_from、
sa_std_net_udp_recv_from_vectored、
sa_std_net_udp_recv_msg，
无一已登记；其后首名
sa_std_net_udp_recv_multi。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（only_v6/read_timeout/
recv_buffer_size 经 sa_cx_net_opt_get_arm n>=2、
peek/recv 经 sa_cx_net_udp_recv n>=4、
peek_from/recv_from 经 sa_cx_net_udp_recv_from n>=5、
peer_addr 经 sa_cx_net_peer_addr n>=2、
recv_from_vectored 经 sa_cx_net_udp_vectored n>=5、
recv_msg 经 sa_cx_net_udp_recv_msg n>=9）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_udp_only_v6
  （62013，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "onlyv6", ptr_p 1)）；
  sa_std_net_udp_peek
  （61871，n>=4，sa_cx_net_udp_recv(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, 1, 1)）；
  sa_std_net_udp_peek_from
  （61868，n>=5，sa_cx_net_udp_recv_from(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, ptr_p 4, 1, 1)）；
  sa_std_net_udp_peer_addr
  （61889，n>=2，sa_cx_net_peer_addr(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_udp_read_timeout
  （61953，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "rtime", ptr_p 1)）；
  sa_std_net_udp_recv
  （61874，n>=4，sa_cx_net_udp_recv(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, 0, 1)）；
  sa_std_net_udp_recv_buffer_size
  （61977，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "rcvbuf", ptr_p 1)）；
  sa_std_net_udp_recv_from
  （61865，n>=5，sa_cx_net_udp_recv_from(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, ptr_p 4, 0, 1)）；
  sa_std_net_udp_recv_from_vectored
  （61913，n>=5，sa_cx_net_udp_vectored(int_p 0,
  ptr_p 1, int_p 2, 0, 0, 0, ptr_p 3, ptr_p 4, 2)）；
  sa_std_net_udp_recv_msg
  （61916，n>=9，sa_cx_net_udp_recv_msg(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3, ptr_p 4, ptr_p 5,
  ptr_p 6, ptr_p 7, ptr_p 8)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_peer_addr 4164、
  sa_cx_net_opt_get_arm 4172、
  sa_cx_net_udp_recv 4184、
  sa_cx_net_udp_recv_from 4185、
  sa_cx_net_udp_vectored 4187、
  sa_cx_net_udp_recv_msg 4187 行；
  helper 声明/refs 5181/5187/5194-5196/
  5312/5328/5351-5352/5356-5357 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1319/2591/62013、1320/2592/61871、1321/2593/61868、
  1322/2594/61889、1323/2595/61953、1324/2596/61874、
  1325/2597/61977、1326/2598/61865、1327/2599/61913、
  1328/2600/61916）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-218 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_udp_only_v6
`c5f020c98a122d63f823d1bb9b21b0d9` 55172B、
sa_std_net_udp_peek
`36e9114e0e20c907f49f76a1912fb286` 56151B、
sa_std_net_udp_peek_from
`edcd53c18ffd06127a607051ccc80864` 58263B、
sa_std_net_udp_peer_addr
`c66d83c7d173dbfc6a865b7df3f314c4` 57509B、
sa_std_net_udp_read_timeout
`d3b7829dd53ca072961ee2297cb164bd` 55186B、
sa_std_net_udp_recv
`ecded3fcda7a81a092be93cb4a307306` 56151B、
sa_std_net_udp_recv_buffer_size
`55fcb5a46e3619dd79e32f46cf903746` 55199B、
sa_std_net_udp_recv_from
`37c8f4c8b9adfce552d2b234869346bb` 58263B、
sa_std_net_udp_recv_from_vectored
`2d1cee5ece23d2e6e4b462ebc2f5f877` 68664B、
sa_std_net_udp_recv_msg
`27d56de4d593288908ab0a99d721b1f6` 59348B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_udp_only_v6 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 80278B md5
`5980fbf033fdf2256493d4a92b1bfddb`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-218 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_udp_multicast_ttl_v4 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist219 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_udp_recv_msg（生成时勿误取旧段名，
   段212/213/215 教训；216-218 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log257->258（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂938->948、
无臂残余279->269。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

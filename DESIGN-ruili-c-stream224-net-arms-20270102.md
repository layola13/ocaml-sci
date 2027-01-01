# DESIGN ruili-c 段224 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段223已完工推回读（头
2226662e731d7bf9dd4c2af1c4050ef2a4b407aa、登记臂988、
无臂残余229、suite3267分段全绿、478 mismatch0、
change_log262），其后首名
sa_std_net_unix_datagram_peer_cred。本轮只收段224，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `2226662e731d7bf9dd4c2af1c4050ef2a4b407aa`
（段223 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream224/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-223：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
988 名（简单臂971 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17965 行）；**core 名无登记臂
229 名**（1217-988），与段223 RESULT 残余读数一致，
首名 sa_std_net_unix_datagram_peer_cred 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_unix_datagram_peer_cred 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_unix_datagram_peer_cred、
sa_std_net_unix_datagram_recv_from、
sa_std_net_unix_datagram_send_to、
sa_std_net_unix_datagram_send_to_addr、
sa_std_net_unix_datagram_set_mark、
sa_std_net_unix_datagram_set_passcred、
sa_std_net_unix_datagram_shutdown、
sa_std_net_unix_datagram_try_clone、
sa_std_net_unix_datagram_unbound、
sa_std_net_unix_listen_addr，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_unix_listener_from_raw_fd。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（peer_cred n>=4，
recv_from/send_to_addr n>=5，send_to n>=6，
set_mark/set_passcred/shutdown/try_clone/
listen_addr n>=2，unbound n>=1）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_unix_datagram_peer_cred
  （62437，n>=4，sa_cx_net_unix_peer_cred
  (ptr_p 1, ptr_p 2, ptr_p 3)）；
  sa_std_net_unix_datagram_recv_from
  （62431，n>=5，sa_cx_net_unix_datagram_recv_from
  (int_p 0, ptr_p 1, int_p 2, ptr_p 3, int_p 4, 0)）；
  sa_std_net_unix_datagram_send_to
  （62425，n>=6，sa_cx_net_unix_datagram_send_to
  (int_p 0, ptr_p 1, int_p 2, ptr_p 3, int_p 4,
  int_p 5)）；
  sa_std_net_unix_datagram_send_to_addr
  （62428，n>=5，sa_cx_net_unix_datagram_send_to_addr
  (int_p 0, ptr_p 1, int_p 2, int_p 3, int_p 4)）；
  sa_std_net_unix_datagram_set_mark
  （62419，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "mark", int_p 1, 0)）；
  sa_std_net_unix_datagram_set_passcred
  （62413，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "passcred", int_p 1, 0)）；
  sa_std_net_unix_datagram_shutdown
  （62422，n>=2，sa_cx_net_unix_datagram_shutdown
  (int_p 0, int_p 1)）；
  sa_std_net_unix_datagram_try_clone
  （62401，n>=2，sa_cx_net_try_clone(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_unix_datagram_unbound
  （62383，n>=1，sa_cx_net_unix_datagram_unbound
  (ptr_p 0)）；
  sa_std_net_unix_listen_addr
  （62344，n>=2，sa_cx_net_unix_listen_addr
  (int_p 0, ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_unix_peer_cred 4201、
  sa_cx_net_unix_datagram_recv_from 4212、
  sa_cx_net_unix_datagram_send_to 4210、
  sa_cx_net_unix_datagram_send_to_addr 4211、
  sa_cx_net_opt_set_arm 4172、
  sa_cx_net_unix_datagram_shutdown 4208、
  sa_cx_net_try_clone 4170、
  sa_cx_net_unix_datagram_unbound 4201、
  sa_cx_net_unix_listen_addr 4198 行；
  helper 声明 5185/5186/5202/5204/5207/5208 行、refs
  5324/5327/5374/5380/5381/5388/5390-5392 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1392/2664/62437、1390/2662/62431、
  1388/2660/62425、1389/2661/62428、
  1386/2658/62419、1384/2656/62413、
  1387/2659/62422、1380/2652/62401、
  1374/2646/62383、1361/2633/62344）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-223 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_unix_datagram_peer_cred
`b112d4eebb011f63b40d7ea18338de4e` 54978B、
sa_std_net_unix_datagram_recv_from
`bff9fb7ea2e8a989eac1aa0474eb9efb` 57518B、
sa_std_net_unix_datagram_send_to
`25f41835b7f7013947919a55d3ae3da9` 57195B、
sa_std_net_unix_datagram_send_to_addr
`d2ac748803a9965f55d220fa08e850e1` 57010B、
sa_std_net_unix_datagram_set_mark
`fb73254bd91e055929095cfc975c3c82` 28366B、
sa_std_net_unix_datagram_set_passcred
`534c21bff55bcae10170645a44747336` 28382B、
sa_std_net_unix_datagram_shutdown
`eaf1907aecd61eab5d0d8c08fb6d6a5f` 27577B、
sa_std_net_unix_datagram_try_clone
`77b6ba1b707baf2085332053b3b12ba1` 56202B、
sa_std_net_unix_datagram_unbound
`4b86498df36cbb2766c1b43e128a0221` 55452B、
sa_std_net_unix_listen_addr
`95d0601edc7c6fbda058c0308d74a967` 58129B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_unix_datagram_peer_cred 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 71757B md5
`7b327355bba65727328cb2f08d7a1080`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-223 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_unix_datagram_peer_addr 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist224 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_unix_listen_addr（生成时勿误取旧段名，
   段212/213/215/223 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log262->263（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂988->998、
无臂残余229->219。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

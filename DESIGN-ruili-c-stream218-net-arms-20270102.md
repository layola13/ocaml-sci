# DESIGN ruili-c 段218 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段217已完工推回读（头
ea6d54c、登记臂928、无臂残余289、suite3225分段全绿、
478 mismatch0 有效match348/timeout7、change_log256），
其后首名 sa_std_net_udp_join_multicast_v6。本轮只收
段218，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `ea6d54c`（段217 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净，磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream218/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-217：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
928 名（简单臂911 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17656 行）；**core 名无登记臂
289 名**（1217-928），与段217 RESULT 残余读数一致，
首名 sa_std_net_udp_join_multicast_v6 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_udp_join_multicast_v6 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_udp_join_multicast_v6、
sa_std_net_udp_leave_multicast_v4、
sa_std_net_udp_leave_multicast_v6、
sa_std_net_udp_local_addr、
sa_std_net_udp_multicast_hops_v6、
sa_std_net_udp_multicast_if_v4、
sa_std_net_udp_multicast_if_v6、
sa_std_net_udp_multicast_loop_v4、
sa_std_net_udp_multicast_loop_v6、
sa_std_net_udp_multicast_ttl_v4，
无一已登记；其后首名
sa_std_net_udp_only_v6。
形状：7 名单 helper Some([helper],false)、
3 名空引用 Some([],false)（join_multicast_v6/
leave_multicast_v4/leave_multicast_v6，emit_core
无 guard 恒 "0"，登记 guard n>=0，仿
join_multicast_v4 等空引用先例）；
guard 镜像 emit_core（local_addr 经
sa_cx_net_local_addr n>=2、multicast_hops_v6/
multicast_loop_v4/multicast_loop_v6/
multicast_ttl_v4 经 sa_cx_net_opt_get_arm n>=2、
multicast_if_v4 经 sa_cx_net_udp_get_mif4 n>=2、
multicast_if_v6 经 sa_cx_net_opt_get_u32_arm n>=2）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_udp_join_multicast_v6
  （61876，无 guard，恒 "0"，空引用）；
  sa_std_net_udp_leave_multicast_v4
  （61872，无 guard，恒 "0"，空引用）；
  sa_std_net_udp_leave_multicast_v6
  （61880，无 guard，恒 "0"，空引用）；
  sa_std_net_udp_local_addr
  （61832，n>=2，sa_cx_net_local_addr(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_udp_multicast_hops_v6
  （61953，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "mhops6", ptr_p 1)）；
  sa_std_net_udp_multicast_if_v4
  （61887，n>=2，sa_cx_net_udp_get_mif4(int_p 0,
  ptr_p 1)）；
  sa_std_net_udp_multicast_if_v6
  （61893，n>=2，sa_cx_net_opt_get_u32_arm(int_p 0,
  "mif6", ptr_p 1)）；
  sa_std_net_udp_multicast_loop_v4
  （61935，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "mloop4", ptr_p 1)）；
  sa_std_net_udp_multicast_loop_v6
  （61947，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "mloop6", ptr_p 1)）；
  sa_std_net_udp_multicast_ttl_v4
  （61941，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "mttl4", ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_local_addr 4164、
  sa_cx_net_opt_get_arm 4172、
  sa_cx_net_udp_get_mif4 4189、
  sa_cx_net_opt_get_u32_arm 4189 行；
  helper 声明/refs 5181/5187/5197-5198/
  5311/5328/5360-5361 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1309/2581/61876、1310/2582/61872、1311/2583/61880、
  1312/2584/61832、1313/2585/61953、1314/2586/61887、
  1315/2587/61893、1316/2588/61935、1317/2589/61947、
  1318/2590/61941）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-217 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_udp_join_multicast_v6
`1af40a2a4b88239989571f6287205587` 26320B、
sa_std_net_udp_leave_multicast_v4
`a65dca0881b168eef678b123386c55f9` 26323B、
sa_std_net_udp_leave_multicast_v6
`72bdefa3145dc1484c60720179b50a23` 26323B、
sa_std_net_udp_local_addr
`4b23345d1073af183618df2c45e96720` 57409B、
sa_std_net_udp_multicast_hops_v6
`919002b43a0310beb1f94bf0adab7e42` 55202B、
sa_std_net_udp_multicast_if_v4
`fedeff69714b90154a6a4b4acaeb325f` 27441B、
sa_std_net_udp_multicast_if_v6
`4dbaf3cd6dc2c2f76b065f7d48f4f9b0` 55015B、
sa_std_net_udp_multicast_loop_v4
`805cd4f8f9ffee3904100d24354fe70e` 55202B、
sa_std_net_udp_multicast_loop_v6
`558b41a60a97695130da3bb9c8b9b8fc` 55202B、
sa_std_net_udp_multicast_ttl_v4
`2437236034c0fc9a47eb99005465857f` 55198B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_udp_join_multicast_v6 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 62505B md5
`bbaff7ee1019cc2c01ec0755b18718b9`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-217 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_udp_join_multicast_v4 臂后加
   10 臂（guard 镜像 emit_core，7 名单 helper
   value、3 名空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist218 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （3 名空引用 guard0 以 0/1 参均登记核），
   对照名取本批末名
   sa_std_net_udp_multicast_ttl_v4（生成时勿误取旧段名，
   段212/213/215 教训；216/217 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log256->257（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂928->938、
无臂残余289->279。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

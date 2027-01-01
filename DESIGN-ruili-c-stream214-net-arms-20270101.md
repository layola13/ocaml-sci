# DESIGN ruili-c 段214 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段213已完工推回读（头
658e73a、登记臂888、无臂残余329、suite3197分段、
478 mismatch0、change_log252），其后首名
sa_std_net_tcp_listener_ttl。本轮只收段214，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `658e73a`（段213 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream214/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-213：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
888 名（简单臂871 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17446 行）；**core 名无登记臂
329 名**（1217-888），与段213 RESULT 残余读数一致，
首名 sa_std_net_tcp_listener_ttl 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_tcp_listener_ttl 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_tcp_listener_ttl、
sa_std_net_tcp_stream_deferaccept、
sa_std_net_tcp_stream_from_raw_fd、
sa_std_net_tcp_stream_keepalive、
sa_std_net_tcp_stream_linger、
sa_std_net_tcp_stream_local_addr、
sa_std_net_tcp_stream_nodelay、
sa_std_net_tcp_stream_peek、
sa_std_net_tcp_stream_peer_addr、
sa_std_net_tcp_stream_quickack
（core_externs 1243-1252 行），无一已登记；其后首名
sa_std_net_tcp_stream_read。
形状：10 名全单 helper Some([helper],false)、
guard 镜像 emit_core（linger n>=3、peek n>=4、
余 8 名 n>=2；ttl/deferaccept/keepalive/linger/
nodelay/quickack 经 sa_cx_net_opt_get_arm、
stream_from_raw_fd 经 sa_cx_net_from_raw_fd、
stream_local_addr 经 sa_cx_net_local_addr、
peek 经 sa_cx_net_stream_peek_std、
peer_addr 经 sa_cx_net_peer_addr）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_tcp_listener_ttl
  （61502，n>=2，sa_cx_net_opt_get_arm(int_p 0, "ttl",
  ptr_p 1)）；
  sa_std_net_tcp_stream_deferaccept
  （61493，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "deferaccept", ptr_p 1)）；
  sa_std_net_tcp_stream_from_raw_fd
  （61400，n>=2，sa_cx_net_from_raw_fd(int_p 0, 2,
  ptr_p 1)）；
  sa_std_net_tcp_stream_keepalive
  （61496，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "keepalive", ptr_p 1)）；
  sa_std_net_tcp_stream_linger
  （61508，n>=3，sa_cx_net_opt_get_arm(int_p 0,
  "linger_on", ptr_p 1) + sa_cx_net_opt_get_arm(int_p 0,
  "linger_ns", ptr_p 2)）；
  sa_std_net_tcp_stream_local_addr
  （61361，n>=2，sa_cx_net_local_addr(int_p 0, 2,
  ptr_p 1)）；
  sa_std_net_tcp_stream_nodelay
  （61478，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "nodelay", ptr_p 1)）；
  sa_std_net_tcp_stream_peek
  （61382，n>=4，sa_cx_net_stream_peek_std(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_tcp_stream_peer_addr
  （61364，n>=2，sa_cx_net_peer_addr(int_p 0, 2,
  ptr_p 1)）；
  sa_std_net_tcp_stream_quickack
  （61490，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "quickack", ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_local_addr/sa_cx_net_peer_addr 4164、
  sa_cx_net_stream_peek_std 4169、
  sa_cx_net_from_raw_fd 4171、
  sa_cx_net_opt_get_arm 4172 行；
  helper 声明/refs 5181-5187/5311-5335 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1243/2520/61502、1244/2521/61493、1245/2522/61400、
  1246/2523/61496、1247/2524/61508、1248/2525/61361、
  1249/2526/61478、1250/2527/61382、1251/2528/61364、
  1252/2529/61490）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-213 同形）。
- 旧 pin 撞名预查：10 名在 test/test_sci.ml 既有出现
  全为运行时 net 测试源（76238、100614 行起等），非
  blocklist pin 计数源；如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_tcp_listener_ttl
`9294e58490d2cfee31f024b69686247b` 55184B、
sa_std_net_tcp_stream_deferaccept
`52d33b3fd5b300e4f03c77e9fdc996c8` 55210B、
sa_std_net_tcp_stream_from_raw_fd
`fdcec1eff770c1daf9dcda2d4d2923c4` 55752B、
sa_std_net_tcp_stream_keepalive
`e2ecb06cc68e087b110f3daf73c4f0ab` 55202B、
sa_std_net_tcp_stream_linger
`c04279aea819dbb67e332a5314d51b73` 55346B、
sa_std_net_tcp_stream_local_addr
`fe00b7bf5e6c10b4257d9b0da1567143` 57430B、
sa_std_net_tcp_stream_nodelay
`b4612a8d90318b2272117b258b9f29a9` 55194B、
sa_std_net_tcp_stream_peek
`e80d76640001a05c2c8b0f24b1f8a699` 56352B、
sa_std_net_tcp_stream_peer_addr
`5947495095182ced6cafa36cd56bd778` 57530B、
sa_std_net_tcp_stream_quickack
`3bb15e3c7e305e0a358e7e3242519548` 55198B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_listener_ttl 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 66309B md5
`0ab71228d643f2ca771e8497f25adafc`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-213 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_tcp_listener_try_clone 臂后加
   10 臂（guard 镜像 emit_core：linger n>=3、
   peek n>=4、余 n>=2，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist214 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_tcp_stream_quickack（生成时勿误取旧段名，
   段212/213 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log252->253（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂888->898、
无臂残余329->319。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

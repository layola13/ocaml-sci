# DESIGN ruili-c 段216 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段215已完工推回读（头
3985d3d、登记臂908、无臂残余309、suite3211分段、
478 mismatch0、change_log254），其后首名
sa_std_net_tcp_stream_set_nodelay。本轮只收段216，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `3985d3d`（段215 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream216/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-215：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
908 名（简单臂891 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17548 行）；**core 名无登记臂
309 名**（1217-908），与段215 RESULT 残余读数一致，
首名 sa_std_net_tcp_stream_set_nodelay 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_tcp_stream_set_nodelay 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_tcp_stream_set_nodelay、
sa_std_net_tcp_stream_set_nonblocking、
sa_std_net_tcp_stream_set_quickack、
sa_std_net_tcp_stream_set_read_timeout、
sa_std_net_tcp_stream_set_recv_buffer_size、
sa_std_net_tcp_stream_set_send_buffer_size、
sa_std_net_tcp_stream_set_ttl、
sa_std_net_tcp_stream_set_write_timeout、
sa_std_net_tcp_stream_take_error、
sa_std_net_tcp_stream_try_clone
（core_externs 1263-1272 行），无一已登记；其后首名
sa_std_net_tcp_stream_ttl。
形状：10 名全单 helper Some([helper],false)、
guard 全 n>=2 镜像 emit_core（
set_nodelay/set_quickack/set_read_timeout/
set_recv_buffer_size/set_send_buffer_size/set_ttl/
set_write_timeout 经 sa_cx_net_opt_set_arm、
set_nonblocking 经 sa_cx_net_set_nonblocking、
take_error 经 sa_cx_net_take_error、
try_clone 经 sa_cx_net_try_clone）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
sa_std_net_tcp_stream_set_nonblocking 在
stream145_override_externs 名单内（17886 行，
override 臂 17933 行经 sa_cx_prov_set_nonblocking）：
照既有 override 名先例（如
sa_std_fs_open_options、sa_net_tcp_stream_shutdown）
登记 core helper 臂，provider override 形状不动。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_tcp_stream_set_nodelay
  （61523，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "nodelay", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_nonblocking
  （61508，n>=2，sa_cx_net_set_nonblocking(int_p 0,
  2, int_p 1)）；
  sa_std_net_tcp_stream_set_quickack
  （61535，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "quickack", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_read_timeout
  （61517，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "rtime", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_recv_buffer_size
  （61529，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "rcvbuf", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_send_buffer_size
  （61532，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "sndbuf", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_ttl
  （61526，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "ttl", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_write_timeout
  （61520，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "wtime", int_p 1, 0)）；
  sa_std_net_tcp_stream_take_error
  （61616，n>=2，sa_cx_net_take_error(int_p 0, 0,
  ptr_p 1)）；
  sa_std_net_tcp_stream_try_clone
  （61496，n>=2，sa_cx_net_try_clone(int_p 0, 2,
  ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_try_clone 4170、
  sa_cx_net_set_nonblocking 4171、
  sa_cx_net_opt_set_arm 4172、
  sa_cx_net_take_error 4173 行；
  helper 声明/refs 5185-5187/5324/5326/5327/5329 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs；
  9 名不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1263/2540/61523、1265/2542/61535、1266/2543/61517、
  1267/2544/61529、1268/2545/61532、1269/2546/61526、
  1270/2547/61520、1271/2548/61616、1272/2549/61496）；
  sa_std_net_tcp_stream_set_nonblocking 带引号 5 处
  （1264/2541/17886 override 名单/17933 override 臂/
  61508），照先例登记并注明。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-215 同形）。
- 旧 pin 撞名预查：10 名在 test/test_sci.ml 既有出现
  全为运行时 net 测试源，非 blocklist pin 计数源；
  如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_tcp_stream_set_nodelay
`f5266f0686d12841ba575d31b0c0d62c` 28369B、
sa_std_net_tcp_stream_set_nonblocking
`c832f20412c7375088fe2cc03a1b2276` 27735B、
sa_std_net_tcp_stream_set_quickack
`da30726859297ca6d51b4ded9812f020` 28373B、
sa_std_net_tcp_stream_set_read_timeout
`02b39ff8b0a0c6a5b77f817b3d516b70` 28382B、
sa_std_net_tcp_stream_set_recv_buffer_size
`eb054dfaaa7f0b44f6f98d671db4f9ab` 28395B、
sa_std_net_tcp_stream_set_send_buffer_size
`0ee36dd5da1cad77493aac5f66beaf18` 28395B、
sa_std_net_tcp_stream_set_ttl
`1a9e48c491b88922e1f0e765be2a23fd` 28353B、
sa_std_net_tcp_stream_set_write_timeout
`7dcf27877c0c39d5198a48242be38b43` 28385B、
sa_std_net_tcp_stream_take_error
`438715c34ed8b29c18910e9f6a333f88` 55196B、
sa_std_net_tcp_stream_try_clone
`23a1b031077dc0d3a3c7812c850b78fe` 56193B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_set_nodelay 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 62435B md5
`90c04e4a4541cd28f7ad5ec98e6e7aab`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-215 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_tcp_stream_set_linger 臂后加
   10 臂（guard 全 n>=2 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist216 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_tcp_stream_try_clone（生成时勿误取旧段名，
   段212/213/215 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log254->255（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂908->918、
无臂残余309->299。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

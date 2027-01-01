# DESIGN ruili-c 段215 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段214已完工推回读（头
fb5f07c、登记臂898、无臂残余319、suite3204分段、
478 mismatch0、change_log253），其后首名
sa_std_net_tcp_stream_read。本轮只收段215，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `fb5f07c`（段214 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 82G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream215/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-214：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
898 名（简单臂881 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17497 行）；**core 名无登记臂
319 名**（1217-898），与段214 RESULT 残余读数一致，
首名 sa_std_net_tcp_stream_read 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_tcp_stream_read 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_tcp_stream_read、
sa_std_net_tcp_stream_read_timeout、
sa_std_net_tcp_stream_read_vectored、
sa_std_net_tcp_stream_recv_buffer_size、
sa_std_net_tcp_stream_send_buffer_size、
sa_std_net_tcp_stream_send_file、
sa_std_net_tcp_stream_set_deferaccept、
sa_std_net_tcp_stream_set_keepalive、
sa_std_net_tcp_stream_set_keepalive_params、
sa_std_net_tcp_stream_set_linger
（core_externs 1253-1262 行），无一已登记；其后首名
sa_std_net_tcp_stream_set_nodelay。
形状：10 名全单 helper Some([helper],false)、
guard 镜像 emit_core（read n>=4、read_timeout n>=2、
read_vectored n>=4、recv_buffer_size n>=2、
send_buffer_size n>=2、send_file n>=6、
set_deferaccept n>=2、set_keepalive n>=2、
set_keepalive_params n>=4、set_linger n>=3；
read 经 sa_cx_net_stream_read、
read_timeout/recv_buffer_size/send_buffer_size 经
sa_cx_net_opt_get_arm、read_vectored 经
sa_cx_net_vectored、send_file 经 sa_cx_net_send_file、
set_deferaccept/set_keepalive/set_keepalive_params/
set_linger 经 sa_cx_net_opt_set_arm）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_tcp_stream_read
  （61430，n>=4，sa_cx_net_stream_read(int_p 0,
  ptr_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_tcp_stream_read_timeout
  （61517，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "rtime", ptr_p 1)）；
  sa_std_net_tcp_stream_read_vectored
  （61439，n>=4，sa_cx_net_vectored(int_p 0, ptr_p 1,
  int_p 2, ptr_p 3, 1)）；
  sa_std_net_tcp_stream_recv_buffer_size
  （61535，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "rcvbuf", ptr_p 1)）；
  sa_std_net_tcp_stream_send_buffer_size
  （61538，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "sndbuf", ptr_p 1)）；
  sa_std_net_tcp_stream_send_file
  （61571，n>=6，sa_cx_net_send_file(int_p 0, int_p 1,
  int_p 2, int_p 3, ptr_p 4, ptr_p 5)）；
  sa_std_net_tcp_stream_set_deferaccept
  （61487，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "deferaccept", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_keepalive
  （61490，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "keepalive", int_p 1, 0)）；
  sa_std_net_tcp_stream_set_keepalive_params
  （61562，n>=4，sa_cx_net_opt_set_arm(int_p 0,
  "ka_idle", int_p 1, 0) + sa_cx_net_opt_set_arm(int_p 0,
  "ka_intvl", int_p 2, 0) + sa_cx_net_opt_set_arm(int_p 0,
  "ka_cnt", int_p 3, 0)）；
  sa_std_net_tcp_stream_set_linger
  （61556，n>=3，sa_cx_net_opt_set_arm(int_p 0,
  "linger_on", int_p 1, 0) + sa_cx_net_opt_set_arm(int_p 0,
  "linger_ns", int_p 2, 0)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_stream_read 4167、sa_cx_net_vectored 4170、
  sa_cx_net_opt_set_arm/sa_cx_net_opt_get_arm 4172、
  sa_cx_net_send_file 4173 行；
  helper 声明/refs 5183-5187/5318-5330 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1253/2530/61430、1254/2531/61517、1255/2532/61439、
  1256/2533/61535、1257/2534/61538、1258/2535/61571、
  1259/2536/61487、1260/2537/61490、1261/2538/61562、
  1262/2539/61556）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-214 同形）。
- 旧 pin 撞名预查：10 名在 test/test_sci.ml 既有出现
  全为运行时 net 测试源，非 blocklist pin 计数源；
  如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_tcp_stream_read
`9eac9611d64d5a74d5aa29dd25366bd4` 56749B、
sa_std_net_tcp_stream_read_timeout
`8cc5e9a9ed4e85a7007e1383ff876b63` 55207B、
sa_std_net_tcp_stream_read_vectored
`2204637a61e2ce20f5924e193df5efde` 59803B、
sa_std_net_tcp_stream_recv_buffer_size
`fdf8278feaa0d7b9d23923b8d5139e83` 55220B、
sa_std_net_tcp_stream_send_buffer_size
`518cc3c24afa65f7a250339322a09bce` 55220B、
sa_std_net_tcp_stream_send_file
`0463f4eb6dd2a9eb13e7d67f08380663` 56413B、
sa_std_net_tcp_stream_set_deferaccept
`631fd08c5b98f6ea4f692975047ae8f3` 28385B、
sa_std_net_tcp_stream_set_keepalive
`b05ff4795f8954ef15af1c8d99d95ab0` 28377B、
sa_std_net_tcp_stream_set_keepalive_params
`03575af0a9ae4969418a5ca67dfdb70e` 28706B、
sa_std_net_tcp_stream_set_linger
`7f7e08e99371211baf16029643da0c44` 28525B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_tcp_stream_read 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 69235B md5
`c016d78d1426c43dc31f3fd5eee84a89`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-214 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_tcp_stream_quickack 臂后加
   10 臂（guard 镜像 emit_core：read/read_vectored/
   set_keepalive_params n>=4、send_file n>=6、
   set_linger n>=3、余 n>=2，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist215 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_tcp_stream_set_linger（生成时勿误取旧段名，
   段212/213 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log253->254（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂898->908、
无臂残余319->309。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

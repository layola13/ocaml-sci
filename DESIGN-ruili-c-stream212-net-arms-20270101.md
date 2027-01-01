# DESIGN ruili-c 段212 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段211已完工推回读（头
acb0d1c、登记臂868、无臂残余349、suite3183分段、
478 mismatch0、change_log250），其后首名
sa_std_net_socket_getsockopt_int。本轮只收段212，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `acb0d1c`（段211 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream212/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-211：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
868 名（简单臂851 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17345 行）；**core 名无登记臂
349 名**（1217-868），与段211 RESULT 残余读数一致，
首名 sa_std_net_socket_getsockopt_int 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_socket_getsockopt_int 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_socket_getsockopt_int、
sa_std_net_socket_setsockopt、
sa_std_net_socket_setsockopt_int、
sa_std_net_tcp_accept、
sa_std_net_tcp_accept_addr、
sa_std_net_tcp_connect、
sa_std_net_tcp_connect_timeout、
sa_std_net_tcp_connect_timeout_addr、
sa_std_net_tcp_connect_timeout_all、
sa_std_net_tcp_listen
（core_externs 1424/1421/1423/1226/1227/1228/1229/
1230/1231/1232 行），无一已登记；其后首名
sa_std_net_tcp_listener_from_raw_fd。
形状：10 名全单 helper Some([helper],false)
（socket_getsockopt_int 经 sa_cx_net_getsockopt_int、
socket_setsockopt 经 sa_cx_net_setsockopt、
socket_setsockopt_int 经 sa_cx_net_setsockopt_int、
tcp_accept 经 sa_cx_net_accept、
tcp_accept_addr 经 sa_cx_net_accept、
tcp_connect 经 sa_cx_net_connect、
tcp_connect_timeout 经 sa_cx_net_connect_timeout_arm、
tcp_connect_timeout_addr 经
sa_cx_net_connect_timeout_addr_arm、
tcp_connect_timeout_all 经 sa_cx_net_connect_timeout_arm、
tcp_listen 经 sa_cx_net_listen）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_net_socket_getsockopt_int
  （61920，n>=4，sa_cx_net_getsockopt_int(int_p 0,
  int_p 1, int_p 2, ptr_p 3)）；
  sa_std_net_socket_setsockopt（61906，n>=5，
  sa_cx_net_setsockopt(int_p 0, int_p 1, int_p 2,
  ptr_p 3, int_p 4)）；
  sa_std_net_socket_setsockopt_int（61916，n>=4，
  sa_cx_net_setsockopt_int(int_p 0, int_p 1, int_p 2,
  int_p 3)）；
  sa_std_net_tcp_accept（61251，n>=2，
  sa_cx_net_accept(int_p 0, ptr_p 1, 0, 0)）；
  sa_std_net_tcp_accept_addr（61254，n>=3，
  sa_cx_net_accept(int_p 0, ptr_p 1, ptr_p 2, 1)）；
  sa_std_net_tcp_connect（61266，n>=4，
  sa_cx_net_connect(ptr_p 0, int_p 1, int_p 2,
  ptr_p 3)）；
  sa_std_net_tcp_connect_timeout（61269，n>=5，
  sa_cx_net_connect_timeout_arm(ptr_p 0, int_p 1,
  int_p 2, int_p 3, ptr_p 4)）；
  sa_std_net_tcp_connect_timeout_addr（61275，n>=3，
  sa_cx_net_connect_timeout_addr_arm(int_p 0, int_p 1,
  ptr_p 2)）；
  sa_std_net_tcp_connect_timeout_all（61272，n>=5，
  sa_cx_net_connect_timeout_arm(ptr_p 0, int_p 1,
  int_p 2, int_p 3, ptr_p 4)）；
  sa_std_net_tcp_listen（61248，n>=5，
  sa_cx_net_listen(ptr_p 0, int_p 1, int_p 2, ptr_p 3,
  ptr_p 4, 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_getsockopt_int 4284、
  sa_cx_net_setsockopt 4282、
  sa_cx_net_setsockopt_int 4283、
  sa_cx_net_accept 4163、sa_cx_net_connect 4165、
  sa_cx_net_connect_timeout_arm 4166、
  sa_cx_net_connect_timeout_addr_arm 4167、
  sa_cx_net_listen 4163 行；
  helper 声明/refs 5180-5183/5249-5250/
  5309-5317/5515-5518 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1424/2693/61920、1421/2690/61906、
  1423/2692/61916、1226/2503/61251、
  1227/2504/61254、1228/2505/61266、
  1229/2506/61269、1230/2507/61275、
  1231/2508/61272、1232/2509/61248）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-211 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_socket_getsockopt_int
`b696cf26308f559e84c5e848972b9f68` 55298B、
sa_std_net_socket_setsockopt
`28ffa833a1e04c101fe0d8236fcd8bb0` 29578B、
sa_std_net_socket_setsockopt_int
`de60f6da91ba33786102f031c9548a51` 28383B、
sa_std_net_tcp_accept
`6af3187dee5558c2a67a71200abef079` 58295B、
sa_std_net_tcp_accept_addr
`9317103fc8aaafdaf01b4f6778f96f69` 58396B、
sa_std_net_tcp_connect
`6426fbc943bcb64e40ec7399a337bd4a` 63081B、
sa_std_net_tcp_connect_timeout
`8fb578c872bb2fb9dd46f9ae563e0704` 63861B、
sa_std_net_tcp_connect_timeout_addr
`26f6f02ecd5a85d049231c75872fbff7` 58706B、
sa_std_net_tcp_connect_timeout_all
`73874450cb6e0583fed02d6ac0b6c3be` 63873B、
sa_std_net_tcp_listen
`372ef40111f8493eb39b4997d9d0a0a5` 63692B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_socket_getsockopt_int 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 79936B md5
`cfc526878642ae8a0f0a184d5ce22b78`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-211 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_socket_getsockopt 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist212 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/5/4/2/3/4/5/3/5/5），对照名为本批
   sa_std_net_socket_getsockopt_int。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log250->251（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂868->878、
无臂残余349->339。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

# DESIGN ruili-c 段222 net 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段221已完工推回读（头
6947bd670b4265ca4e274605e5e55ec42c196ffb、登记臂968、
无臂残余249、suite3253分段全绿、478 mismatch0、
change_log260），其后首名
sa_std_net_udp_set_write_timeout。本轮只收段222，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `6947bd670b4265ca4e274605e5e55ec42c196ffb`
（段221 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 81G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；process_ext 通用臂 16 名不碰；
默认流式不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream222/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-221：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
968 名（简单臂951 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17863 行）；**core 名无登记臂
249 名**（1217-968），与段221 RESULT 残余读数一致，
首名 sa_std_net_udp_set_write_timeout 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_udp_set_write_timeout 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_udp_set_write_timeout、
sa_std_net_udp_take_error、
sa_std_net_udp_try_clone、
sa_std_net_udp_ttl、
sa_std_net_udp_write_timeout、
sa_std_net_unix_accept、
sa_std_net_unix_accept_addr、
sa_std_net_unix_addr_from_abstract_name、
sa_std_net_unix_addr_from_pathname、
sa_std_net_unix_connect_addr，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_net_unix_datagram_bind。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（set_write_timeout/take_error/
try_clone/ttl/write_timeout/unix_accept/connect_addr
n>=2，accept_addr/addr_from_abstract_name/
addr_from_pathname n>=3）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单，逐名带引号出现
恰 3 处（core_externs/probe_externs/emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_net_udp_set_write_timeout
  （62109，n>=2，sa_cx_net_opt_set_arm(int_p 0,
  "wtime", int_p 1, 0)）；
  sa_std_net_udp_take_error
  （62057，n>=2，sa_cx_net_take_error(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_udp_try_clone
  （62045，n>=2，sa_cx_net_try_clone(int_p 0, 3,
  ptr_p 1)）；
  sa_std_net_udp_ttl
  （62124，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "ttl", ptr_p 1)）；
  sa_std_net_udp_write_timeout
  （62112，n>=2，sa_cx_net_opt_get_arm(int_p 0,
  "wtime", ptr_p 1)）；
  sa_std_net_unix_accept
  （62224，n>=2，sa_cx_net_unix_accept(int_p 0,
  ptr_p 1, 0, 0)）；
  sa_std_net_unix_accept_addr
  （62227，n>=3，sa_cx_net_unix_accept(int_p 0,
  ptr_p 1, ptr_p 2, 1)）；
  sa_std_net_unix_addr_from_abstract_name
  （62236，n>=3，sa_cx_net_unix_addr_from(ptr_p 0,
  int_p 1, ptr_p 2, 1)）；
  sa_std_net_unix_addr_from_pathname
  （62239，n>=3，sa_cx_net_unix_addr_from(ptr_p 0,
  int_p 1, ptr_p 2, 0)）；
  sa_std_net_unix_connect_addr
  （62245，n>=2，sa_cx_net_unix_connect_addr(int_p 0,
  ptr_p 1)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_try_clone 4170、sa_cx_net_opt_set_arm/
  sa_cx_net_opt_get_arm 4172、sa_cx_net_take_error
  4173、sa_cx_net_unix_addr_from 4194、
  sa_cx_net_unix_connect_addr 4198、
  sa_cx_net_unix_accept 4199 行；helper 声明
  5185-5187/5200/5202/5203 行、refs
  5324/5327-5329/5367/5375/5376 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，逐名带引号恰 3 处
  （core_externs/probe_externs/emit_core：
  1349/2621/62109、1350/2622/62057、1351/2623/62045、
  1352/2624/62124、1353/2625/62112、1355/2627/62224、
  1356/2628/62227、1359/2631/62236、1360/2632/62239、
  1362/2634/62245）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-221 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_udp_set_write_timeout
`d5bdd4ca898f52df48d6450668b34ada` 28364B、
sa_std_net_udp_take_error
`fd06c1fdc620a349780d51481ec34ff2` 55175B、
sa_std_net_udp_try_clone
`86b8f9e86044d2dec2eebff87cfc4df3` 56172B、
sa_std_net_udp_ttl
`1f9530f0853b64bb14230639935827d8` 55157B、
sa_std_net_udp_write_timeout
`a16c1bc83dc7651dcd518b635eb23fc0` 55189B、
sa_std_net_unix_accept
`f2276620265b6a99d208a7dce1594a23` 58597B、
sa_std_net_unix_accept_addr
`f7eba75867f6518b4fae34effbb011e2` 58698B、
sa_std_net_unix_addr_from_abstract_name
`81cdcb8227dcb96d2ae680ae7dad1f9c` 56661B、
sa_std_net_unix_addr_from_pathname
`52f367e68573440d8c8b20f8aa118556` 56646B、
sa_std_net_unix_connect_addr
`f90decb3c2e30b27ca8b3eeb356afead` 58112B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_udp_set_write_timeout 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 68731B md5
`63f3ab68144f667cf46a657dee91d273`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-221 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_udp_set_ttl 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist222 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_net_unix_connect_addr（生成时勿误取旧段名，
   段212/213/215 教训；216-221 已首版取对）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log260->261（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂968->978、
无臂残余249->239。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

# DESIGN ruili-c 段232 tls/tui 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段231已完工推回读（头
8cb4d1a3994e18393b39dd292f4f203c7d01a491、登记臂1068、
无臂残余149、suite3323分段3323过/0红、478 mismatch0
有效 match348/timeout7、change_log270），其后首名
sa_std_tls_client_config_set_verify_self_signed。本轮只收
段232，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `8cb4d1a3994e18393b39dd292f4f203c7d01a491`
（段231 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream232/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-231：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1068 名（简单臂1051 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18377 行）；**core 名无登记臂
149 名**（1217-1068；脚本 core-简单臂 166 含特殊/
条件/三引用臂17），与段231 RESULT 残余读数一致，
首名 sa_std_tls_client_config_set_verify_self_signed
一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_tls_client_config_set_verify_self_signed 起，
跳过已登记特殊/条件/三引用臂）——
sa_std_tls_client_config_set_verify_self_signed、
sa_std_tls_client_peer_cert_json、
sa_std_tls_client_supported、
sa_std_tls_server_buffer_data、
sa_std_tls_shaped_connect、
sa_std_tui_clear、
sa_std_tui_create、
sa_std_tui_destroy、
sa_std_tui_enter、
sa_std_tui_feed，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_tui_flush。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（client_supported 与 server/shaped_supported 同臂，
只登记本批名）。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core
（set_verify_self_signed n>=2、peer_cert_json n>=2、
client_supported n>=1、server_buffer_data n>=1、
shaped_connect n>=6、tui_clear n>=1、tui_create n>=3、
tui_destroy n>=1、tui_enter n>=1、tui_feed n>=3）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）、无空引用。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；10 名带引号
出现恰 3 处（core_externs/probe_externs 或 fs 名单/
emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_tls_client_config_set_verify_self_signed
  （59536，n>=2，sa_cx_oc1_set_flag）；
  sa_std_tls_client_peer_cert_json
  （59619，n>=2，sa_cx_oe1_peer）；
  sa_std_tls_client_supported
  （59542，n>=1，sa_cx_oc1_supported）；
  sa_std_tls_server_buffer_data
  （59399，n>=1，sa_cx_probe_data）；
  sa_std_tls_shaped_connect
  （59624，n>=6，sa_cx_of1_connect）；
  sa_std_tui_clear（63514，n>=1，sa_cx_tui_clear）；
  sa_std_tui_create（63496，n>=3，sa_cx_tui_create）；
  sa_std_tui_destroy（63499，n>=1，sa_cx_tui_destroy）；
  sa_std_tui_enter（63502，n>=1，sa_cx_tui_enter）；
  sa_std_tui_feed（63532，n>=3，sa_cx_tui_feed）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_oc1_set_flag/sa_cx_oc1_supported 4033 行、
  sa_cx_oe1_peer 4035 行、sa_cx_of1_connect 4036 行、
  sa_cx_probe_data 4027 行、sa_cx_tui_create 4458 行、
  sa_cx_tui_destroy 4459 行、sa_cx_tui_enter 4460 行、
  sa_cx_tui_clear 4462 行、sa_cx_tui_feed 4468 行），
  helper closure 由既有 probe_externs/fs 名单承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe或fs名单/emit_core：
  437/1720/59536、457/1738/59619、438/1721/59542、
  416/1692/59399、462/1741/59624、1589/2870/63514、
  1583/2864/63496、1584/2865/63499、1585/2866/63502、
  1595/2876/63532）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-231 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；tls 5 名同形
aligned291/families13/declared202/
named219/unnamed72/ref_edges1029，tui 5 名同形
aligned912/families15/declared498/
named517/unnamed395/ref_edges8050。C md5：
sa_std_tls_client_config_set_verify_self_signed
`1951c31c9aab4b7eff7d317cc3bd2a5c` 11567B、
sa_std_tls_client_peer_cert_json
`f3b8b727920b28614e841d7faa6912bf` 37809B、
sa_std_tls_client_supported
`9d537f346c1d826a42a9989d61d383d3` 37398B、
sa_std_tls_server_buffer_data
`4a7616efcea76789734f766e7363d123` 21702B、
sa_std_tls_shaped_connect
`904b78e2c268d2c204d7d9f419537406` 40114B、
sa_std_tui_clear
`9d02632d8d6d578e7f99c9bf1b252dc0` 31254B、
sa_std_tui_create
`3a336315724bd20793df1261af76748c` 58880B、
sa_std_tui_destroy
`7790f3fc9d3a0bef160b03bfb888f5ea` 31709B、
sa_std_tui_enter
`696c7d757e7281f41f0a53e82c3415bc` 32716B、
sa_std_tui_feed
`273a5d0f1c3f1f42976d9310dfe8e58a` 31854B。
10 名合源 aligned975/uncovered1（仅
sa_std_tls_client_config_set_verify_self_signed 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families17/
declared555/named575/unnamed400/ref_edges8287，
C 79249B md5
`1c9de831f1c7c2d8b4784b6edbca40e4`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-231 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_tls_client_config_set_server_name 臂后加
   10 臂（guard 镜像 emit_core，
   10 名单 helper value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist232 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名 sa_std_tui_feed
   （生成时勿误取旧段名，
   段212/213/215/223/230/231 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log270->271（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1068->1078、
无臂残余149->139。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

# DESIGN ruili-c 段211 net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段210已完工推回读（头
b08acdfd26d740bbc4b378d3072ea6b2c0d85f69、登记臂858、
无臂残余359、suite3176分段、478 mismatch0、
change_log249），其后首名
sa_std_net_error_code_from_wsa_error。本轮只收段211，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `b08acdf`（段210 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream211/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-210：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
858 名（简单臂841 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17301 行）；**core 名无登记臂
359 名**（1217-858），与段210 RESULT 残余读数一致，
首名 sa_std_net_error_code_from_wsa_error 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_net_error_code_from_wsa_error 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_net_error_code_from_wsa_error、
sa_std_net_error_code_name、
sa_std_net_error_platform、
sa_std_net_hostname、
sa_std_net_ja3_hash、
sa_std_net_ja4_hash12、
sa_std_net_poll_wait、
sa_std_net_raw_socket、
sa_std_net_sha256_hex、
sa_std_net_socket_getsockopt
（core_externs 1417/1420/1419/1425/1428/1429/1430/
1431/1427/1422 行），无一已登记；其后首名
sa_std_net_socket_getsockopt_int。
形状：9 名单 helper Some([helper],false)
（error_code_from_wsa_error 经 sa_cx_net_err_from_wsa、
error_code_name 经 sa_cx_net_err_name、
hostname 经 sa_cx_net_hostname、
ja3_hash 经 sa_cx_net_digest_hex、
ja4_hash12 经 sa_cx_net_digest_hex、
poll_wait 经 sa_cx_net_poll_wait、
raw_socket 经 sa_cx_net_raw_socket、
sha256_hex 经 sa_cx_net_digest_hex、
socket_getsockopt 经 sa_cx_net_getsockopt）；
sa_std_net_error_platform 空引用 Some([],false)
（emit_core 返回常量 "1"、无 helper）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_net_error_code_from_wsa_error
  （61850，n>=1，sa_cx_net_err_from_wsa(int_p 0)）；
  sa_std_net_error_code_name（61858，n>=4，
  sa_cx_net_err_name(int_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；
  sa_std_net_error_platform（61856，n>=0，
  常量 "1"，无 helper）；
  sa_std_net_hostname（61880，n>=3，
  sa_cx_net_hostname(ptr_p 0, int_p 1, ptr_p 2)）；
  sa_std_net_ja3_hash（61892，n>=5，
  sa_cx_net_digest_hex(ptr_p 0, int_p 1, ptr_p 2,
  int_p 3, ptr_p 4, 1)）；
  sa_std_net_ja4_hash12（61897，n>=5，
  sa_cx_net_digest_hex(ptr_p 0, int_p 1, ptr_p 2,
  int_p 3, ptr_p 4, 2)）；
  sa_std_net_poll_wait（61902，n>=6，
  sa_cx_net_poll_wait(ptr_p 0, ptr_p 1, int_p 2,
  ptr_p 3, ptr_p 4, ptr_p 5)）；
  sa_std_net_raw_socket（61907，n>=4，
  sa_cx_net_raw_socket(int_p 0, int_p 1, int_p 2,
  ptr_p 3)）；
  sa_std_net_sha256_hex（61887，n>=5，
  sa_cx_net_digest_hex(ptr_p 0, int_p 1, ptr_p 2,
  int_p 3, ptr_p 4, 0)）；
  sa_std_net_socket_getsockopt（61867，n>=6，
  sa_cx_net_getsockopt(int_p 0, int_p 1, int_p 2,
  ptr_p 3, int_p 4, int_p 5)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_net_err_from_wsa 4279、sa_cx_net_err_name 4280、
  sa_cx_net_getsockopt 4283、sa_cx_net_hostname 4284、
  sa_cx_net_digest_hex 4287、sa_cx_net_poll_wait 4288、
  sa_cx_net_raw_socket 4289 行；
  helper 声明/refs 5247-5253/5509-5528 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1417/2686/61850、1420/2689/61858、
  1419/2688/61856、1425/2694/61880、
  1428/2697/61892、1429/2698/61897、
  1430/2699/61902、1431/2700/61907、
  1427/2696/61887、1422/2691/61867）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-210 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
10 名同 net 形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_net_error_code_from_wsa_error
`fdd86f59ac8d0c2c6eed1f913e845b5e` 27456B、
sa_std_net_error_code_name
`4dc10a50d788cc850d8b425f423a77d3` 55313B、
sa_std_net_error_platform
`46c9108b92245198aecec7f8b2a5eadb` 26299B、
sa_std_net_hostname
`9aecab9823805f0bf44c1f84a0160542` 55109B、
sa_std_net_ja3_hash
`5740fae15aa8ff7e0e5990fa5092949a` 61480B、
sa_std_net_ja4_hash12
`729ddd12b95c52c938459f8ee2418d27` 61486B、
sa_std_net_poll_wait
`25291730351b4f3aedab1221dbfa84a6` 57123B、
sa_std_net_raw_socket
`2948fe80f46b446b27577a95c22c46e5` 56511B、
sa_std_net_sha256_hex
`038f1feabd2b23d9ea6903c478a7c4c3` 61486B、
sa_std_net_socket_getsockopt
`ec52c308ed25eeabaf97e703eab8ac16` 55841B。
10 名合源 aligned777/uncovered1（仅
sa_std_net_error_code_from_wsa_error 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared437/
named456/unnamed321/ref_edges6943，
C 77175B md5
`6dc8193de2f6e6305bbf91515b544fa5`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-210 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_net_error_code_from_status 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper
   value、error_platform 空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist211 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/4/0/3/5/5/6/4/5/6；guard0 名以
   0 参/1 参均登记核），对照名为本批
   sa_std_net_error_code_from_wsa_error。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log249->250（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂858->868、
无臂残余359->349。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

# DESIGN ruili-c 段210 multipart/net 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；muse relay112688 派段210
（残余字母序承 sa_std_multipart_part_name 起10名，
同规程完工推回读报号）；段209已完工推回读（头
5a72b1c8f72c37f8ee0d14fbb9ebda1c9d9d0685、登记臂848、
无臂残余369、suite3169分段、478 mismatch0、
change_log248），其后首名
sa_std_multipart_part_name。本轮只收段210，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `5a72b1c`（段209 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream210/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-209：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
848 名（简单臂831 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17258 行）；**core 名无登记臂
369 名**（1217-848），与段209 RESULT 残余读数一致，
首名 sa_std_multipart_part_name 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_multipart_part_name 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_multipart_part_name、
sa_std_net_addr_format、
sa_std_net_addr_list_free、
sa_std_net_addr_list_next、
sa_std_net_addr_list_remaining、
sa_std_net_addr_list_reset、
sa_std_net_addr_reverse_lookup、
sa_std_net_error_code_from_native_error、
sa_std_net_error_code_from_posix_errno、
sa_std_net_error_code_from_status
（core_externs 514/1403/1407/1404/1405/1406/1408/
1418/1416/1415 行），无一已登记；其后首名
sa_std_net_error_code_from_wsa_error。
形状：10 名全单 helper Some([helper],false)
（part_name 经 sa_cx_mp_part_field、
addr_format 经 sa_cx_net_addr_format、
addr_list_free 经 sa_cx_net_alist_free、
addr_list_next 经 sa_cx_net_alist_next、
addr_list_remaining 经 sa_cx_net_alist_remaining、
addr_list_reset 经 sa_cx_net_alist_reset、
addr_reverse_lookup 经 sa_cx_net_addr_reverse、
error_code_from_native_error 经
sa_cx_net_err_from_posix、
error_code_from_posix_errno 经
sa_cx_net_err_from_posix、
error_code_from_status 经
sa_cx_net_err_from_status）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_multipart_part_name
  （58622，n>=5，sa_cx_mp_part_field(0, u64_p 0,
  u64_p 1, ptr_p 2, u64_p 3, ptr_p 4)）；
  sa_std_net_addr_format（61757，n>=4，
  sa_cx_net_addr_format(int_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；
  sa_std_net_addr_list_free（61772，n>=1，
  sa_cx_net_alist_free(int_p 0)）；
  sa_std_net_addr_list_next（61761，n>=3，
  sa_cx_net_alist_next(int_p 0, ptr_p 1, ptr_p 2)）；
  sa_std_net_addr_list_remaining（61765，n>=2，
  sa_cx_net_alist_remaining(int_p 0, ptr_p 1)）；
  sa_std_net_addr_list_reset（61769，n>=1，
  sa_cx_net_alist_reset(int_p 0)）；
  sa_std_net_addr_reverse_lookup（61775，n>=4，
  sa_cx_net_addr_reverse(int_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；
  sa_std_net_error_code_from_native_error
  （61810，n>=1，sa_cx_net_err_from_posix(int_p 0)）；
  sa_std_net_error_code_from_posix_errno
  （61804，n>=1，sa_cx_net_err_from_posix(int_p 0)）；
  sa_std_net_error_code_from_status
  （61801，n>=1，sa_cx_net_err_from_status(int_p 0)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_mp_part_field 3926、sa_cx_net_addr_format/
  sa_cx_net_addr_reverse 4273、sa_cx_net_alist_next
  4276、sa_cx_net_alist_remaining/
  sa_cx_net_alist_reset 4277、sa_cx_net_alist_free/
  sa_cx_net_err_from_status 4278、
  sa_cx_net_err_from_posix 4279 行；
  helper 声明/refs 5243-5247/5496-5508 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  514/1791/58622、1403/2672/61757、
  1407/2676/61772、1404/2673/61761、
  1405/2674/61765、1406/2675/61769、
  1408/2677/61775、1418/2687/61810、
  1416/2685/61804、1415/2684/61801）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-209 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；
sa_std_multipart_part_name 同 multipart 形
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052，其余 net 九名同形
aligned777/families15/declared437/named456/
unnamed321/ref_edges6943。C md5：
sa_std_multipart_part_name
`bcff7261d3b2d828e59d047406f6d3a1` 39965B、
sa_std_net_addr_format
`4ac0b1c98c7b80796bbc9523ef5b57a4` 55974B、
sa_std_net_addr_list_free
`593542f9e93e78d2c138bee1b38e0df4` 27336B、
sa_std_net_addr_list_next
`223ef75ae2bb7f960ad7fc48d2fd3256` 56739B、
sa_std_net_addr_list_remaining
`d0065ed9f67eef49ed76bb972e806d34` 55084B、
sa_std_net_addr_list_reset
`285afe67f0f2f1dd7a506d71956638ff` 27165B、
sa_std_net_addr_reverse_lookup
`80888600a77cbdeb4e7f4615276ead5f` 55265B、
sa_std_net_error_code_from_native_error
`a14051ed2fc39aaa6208696383de78e4` 27393B、
sa_std_net_error_code_from_posix_errno
`f1ed20312517223eb7ae99b4d5fe14bd` 27390B、
sa_std_net_error_code_from_status
`abc479a02b0def59d34dc97781aee799` 27050B。
10 名合源 aligned833/uncovered1（仅
sa_std_multipart_part_name 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families17/declared477/
named496/unnamed337/ref_edges7208，
C 70406B md5
`84abec698cc0f1f380398b1e484ea3c4`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-209 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_multipart_part_header 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist210 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard5/4/1/3/2/1/4/1/1/1），对照名为本批
   sa_std_multipart_part_name。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log248->249（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂848->858、
无臂残余369->359。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

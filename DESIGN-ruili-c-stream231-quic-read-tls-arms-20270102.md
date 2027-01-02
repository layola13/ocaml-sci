# DESIGN ruili-c 段231 quic/read/tls 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段230已完工推回读（头
1aa22a013b9fd18ccc771e04873e1998d5af5c54、登记臂1058、
无臂残余159、suite3316分段3316过/0红、478 mismatch0
有效 match348/timeout7、change_log269），其后首名
sa_std_quic_buffer_len。本轮只收段231，不开下一段，
不发 relay（watch 负责汇报），不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `1aa22a013b9fd18ccc771e04873e1998d5af5c54`
（段230 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰 held
（inventory166 opendir/169 recvfrom、residual11/21/24/25、
resweep99、SAB；本批 10 名逐名核不在 held 名单）；
47 类型差不碰待 BEAR；默认流式不切（仍 shadow）；
冻结面 bin/main.ml + lib/compile.ml diff 须为 0；
不合并 ruili-c。
staging 只落树内 `.tmp/stream231/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-230：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
1058 名（简单臂1041 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18326 行）；**core 名无登记臂
159 名**（1217-1058；脚本 core-简单臂 176 含特殊/
条件/三引用臂17），与段230 RESULT 残余读数一致，
首名 sa_std_quic_buffer_len 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_quic_buffer_len 起，跳过已登记特殊/条件/
三引用臂）——
sa_std_quic_buffer_len、sa_std_quic_capabilities_json、
sa_std_quic_constants_json、sa_std_read、
sa_std_tls_client_config_add_ca_file、
sa_std_tls_client_config_add_ca_memory、
sa_std_tls_client_config_free、
sa_std_tls_client_config_new、
sa_std_tls_client_config_set_insecure_no_verification、
sa_std_tls_client_config_set_server_name，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_std_tls_client_config_set_verify_self_signed。
特殊情形：无通用臂名，10 名全 emit_core 显式臂。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core
（quic_buffer_len n>=1、quic_capabilities_json n>=1、
quic_constants_json n>=1、read n>=4、
tls_client_config_add_ca_file n>=3、
tls_client_config_add_ca_memory n>=3、
tls_client_config_free n>=1、tls_client_config_new n>=1、
tls_client_config_set_insecure_no_verification n>=2、
tls_client_config_set_server_name n>=3）；
无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）、无空引用。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；10 名带引号
出现恰 3 处（core_externs/probe_externs 或 fs 名单/
emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_quic_buffer_len（59378，n>=1，sa_cx_probe_len）；
  sa_std_quic_capabilities_json
  （59260，n>=1，sa_cx_probe_const）；
  sa_std_quic_constants_json
  （59266，n>=1，sa_cx_probe_const）；
  sa_std_read（61555，n>=4，sa_cx_fs_std_read）；
  sa_std_tls_client_config_add_ca_file
  （59469，n>=3，sa_cx_oc1_add_ca）；
  sa_std_tls_client_config_add_ca_memory
  （59474，n>=3，sa_cx_oc1_add_ca）；
  sa_std_tls_client_config_free
  （59461，n>=1，sa_cx_oc1_cfg_free）；
  sa_std_tls_client_config_new
  （59458，n>=1，sa_cx_oc1_cfg_new）；
  sa_std_tls_client_config_set_insecure_no_verification
  （59479，n>=2，sa_cx_oc1_set_flag）；
  sa_std_tls_client_config_set_server_name
  （59464，n>=3，sa_cx_oc1_set_name）；
- helper 面：引用名全已登记（Bk 标签
  sa_cx_probe_const 4026 行、sa_cx_probe_len 4027 行、
  sa_cx_oc1_cfg_new/free 4030 行、
  sa_cx_oc1_set_name 4031 行、sa_cx_oc1_add_ca 4032 行、
  sa_cx_oc1_set_flag 4033 行、sa_cx_fs_std_read 4223 行），
  helper closure 由既有 probe_externs/fs 名单承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe或fs名单/emit_core：
  419/1698/59378、407/1676/59260、407/1677/59266、
  1036/2311/61555、434/1717/59469、435/1718/59474、
  432/1715/59461、431/1714/59458、436/1719/59479、
  433/1716/59464）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-230 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；probe 9 名同形
aligned291/families13/declared202/
named219/unnamed72/ref_edges1029，read 一名
aligned769/families13/declared434/
named453/unnamed316/ref_edges6935。C md5：
sa_std_quic_buffer_len
`69ed23dc951f3ba48eaf6be27e7f764b` 11355B、
sa_std_quic_capabilities_json
`6454794e435db0acce8b49c068bade4e` 39155B、
sa_std_quic_constants_json
`21a25228e48372b76efe16ad9194eb47` 39213B、
sa_std_read
`635f8363c5599c9556e70166d740550e` 56293B、
sa_std_tls_client_config_add_ca_file
`18967e4d0760e448364e7990a282e09b` 15210B、
sa_std_tls_client_config_add_ca_memory
`09f9ce83805418e087d866146bac6059` 15216B、
sa_std_tls_client_config_free
`0161d8a152579d63100c7319b213f645` 11279B、
sa_std_tls_client_config_new
`4e00402428ebcdebf82756f9957aa1c6` 38539B、
sa_std_tls_client_config_set_insecure_no_verification
`13c4f79e1423838e32d7071c5992f4e7` 11585B、
sa_std_tls_client_config_set_server_name
`c9b4a5cf1a52c6b27bf3dddf53edfe4b` 11996B。
10 名合源 aligned832/uncovered1（仅
sa_std_quic_buffer_len 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families15/
declared491/named511/unnamed321/ref_edges7172，
C 70325B md5
`92c6be04681bd5d08dfc674ff0952a84`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-230 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_quic_buffer_free 臂后加
   10 臂（guard 镜像 emit_core，
   10 名单 helper value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist231 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界，
   对照名取本批末名
   sa_std_tls_client_config_set_server_name
   （生成时勿误取旧段名，
   段212/213/215/223/230 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log269->270（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1058->1068、
无臂残余159->149。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

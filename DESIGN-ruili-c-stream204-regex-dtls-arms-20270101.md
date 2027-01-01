# DESIGN ruili-c 段204 regex/dtls 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段203已完工推回读
（头 f4d31a8bc8a564256008d36f8c86bfa458e7d14b、登记臂788、
无臂残余429、suite3127分段全绿0红、478 mismatch0
有效match348/timeout7、change_log242、生成C
byte-identical、冻结面 bin/main.ml+lib/compile.ml
diff0），其后首名 sa_regex_match_list_free。本轮只收
段204，不开下一段，不发 relay（watch 负责汇报）。
基线头 `f4d31a8`（段203 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream204/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-203：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
788 名（简单臂771 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-16995 行）；**core 名无登记臂
429 名**（1217-788），与段203 RESULT 残余读数一致，
首名 sa_regex_match_list_free 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_regex_match_list_free 起，跳过已登记特殊/条件/
三引用臂）——
sa_regex_match_list_free、sa_regex_replace、
sa_regex_replace_all、sa_regex_split、
sa_regex_split_count、sa_regex_split_free、
sa_regex_split_len、sa_regex_split_ptr、
sa_std_dtls_buffer_data、sa_std_dtls_buffer_free
（core_externs 545/546/547/551/552/555/554/553/
416/424 行），无一已登记；其后首名
sa_std_dtls_buffer_len。
形状：10 名全单 helper Some([helper],false)
（match_list_free 经 sa_cx_rx_free_list、
replace/replace_all 经 sa_cx_rx_replace、
split 经 sa_cx_rx_do_split、
split_count 经 sa_cx_rx_split_count、
split_free 经 sa_cx_rx_free_split、
split_len 经 sa_cx_rx_split_len、
split_ptr 经 sa_cx_rx_split_ptr、
dtls_buffer_data 经 sa_cx_probe_data、
dtls_buffer_free 经 sa_cx_probe_free）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_regex_match_list_free（58471，n>=1，
  sa_cx_rx_free_list(u64_p 0)）；
  sa_regex_replace（58473，n>=5，
  sa_cx_rx_replace(u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3, int_p 4, 0)）；
  sa_regex_replace_all（58478，n>=5，
  sa_cx_rx_replace(..., 1)）；
  sa_regex_split（58489，n>=4，
  sa_cx_rx_do_split(u64_p 0, ptr_p 1, int_p 2,
  int_p 3)）；
  sa_regex_split_count（58494，n>=1，
  sa_cx_rx_split_count(u64_p 0)）；
  sa_regex_split_ptr（58496，n>=2，
  sa_cx_rx_split_ptr(u64_p 0, int_p 1)）；
  sa_regex_split_len（58501，n>=2，
  sa_cx_rx_split_len(u64_p 0, int_p 1)）；
  sa_regex_split_free（58506，n>=1，
  sa_cx_rx_free_split(u64_p 0)）；
  sa_std_dtls_buffer_data（58012，n>=1，
  sa_cx_probe_data(1, u64_p 0)）；
  sa_std_dtls_buffer_free（58092，n>=1，
  sa_cx_probe_free(1, u64_p 0)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_probe_data/sa_cx_probe_free 4027-4028、
  sa_cx_rx_free_list 4097、sa_cx_rx_replace 4098、
  sa_cx_rx_do_split/sa_cx_rx_split_count 4100、
  sa_cx_rx_split_ptr/sa_cx_rx_split_len 4101、
  sa_cx_rx_free_split 4102 行；probe fam 声明
  4935 行、refs 4957/4959 行，regex fam 声明
  6862-6865 行、refs 6934-6943 行），helper closure
  由既有 probe_externs（1675 行起）/
  regex_externs（1809 行起）承载，无需新 helper、
  无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17324 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-203 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；regex 八名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699，dtls 二名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029。C md5：
sa_regex_match_list_free
`25d53db17fb06a20952da89b62c3c7c4` 12863B、
sa_regex_replace
`95bf1e4112b59278e1c757ae9cc85034` 45249B、
sa_regex_replace_all
`b5f97756860972aa2aa27bb1e0bdfa03` 45261B、
sa_regex_split
`7d5e6bab6e2eb06223f5342a51e25412` 41954B、
sa_regex_split_count
`d2868535cc8cd5ff5b14716b0a5cdcd2` 12842B、
sa_regex_split_free
`d3b0d99c7e6def7cf7333dd8d2fddd0d` 12861B、
sa_regex_split_len
`4d2ec65697077bb5f5c9aa653495da3c` 13235B、
sa_regex_split_ptr
`aab9f6013dedde4b31c071d368ed9d4c` 23751B、
sa_std_dtls_buffer_data
`bbea349b2507c6d526683bd371473aa1` 21684B、
sa_std_dtls_buffer_free
`ce0ed8d7855f7c72fe4882da0f98e2b4` 18875B。
10 名合源 aligned382/uncovered1（仅
sa_regex_match_list_free 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared277/
named296/unnamed86/ref_edges1936，
C 64657B md5
`ca18dece006ba5c3b6c19766b18ad049`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-203 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_regex_match_list_count
   臂后加 10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist204 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/5/5/4/1/1/2/2/1/1）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log242->243（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂788->798、
无臂残余429->419。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

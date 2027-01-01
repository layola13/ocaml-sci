# DESIGN ruili-c 段209 multipart 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；muse relay112606 派段209
（残余字母序承 sa_std_multipart_builder_finish 起10名）；
段208已完工推回读（头
501e047de3630b13faa90176f164c0ba9213d7af、登记臂838、
无臂残余379、suite3162分段、478 mismatch0、
change_log247），其后首名
sa_std_multipart_builder_finish。本轮只收段209，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
基线头 `501e047`（段208 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream209/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-208：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
838 名（简单臂821 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17216 行）；**core 名无登记臂
379 名**（1217-838），与段208 RESULT 残余读数一致，
首名 sa_std_multipart_builder_finish 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_multipart_builder_finish 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_multipart_builder_finish、
sa_std_multipart_builder_free、
sa_std_multipart_builder_new、
sa_std_multipart_count、
sa_std_multipart_free、
sa_std_multipart_parse、
sa_std_multipart_part_body、
sa_std_multipart_part_content_type、
sa_std_multipart_part_filename、
sa_std_multipart_part_header
（core_externs 525/520/519/513/512/511/518/516/515/
517 行），无一已登记；其后首名
sa_std_multipart_part_name。
形状：10 名全单 helper Some([helper],false)
（builder_finish 经 sa_cx_mp_builder_finish、
builder_free 经 sa_cx_mp_builder_free、
builder_new 经 sa_cx_mp_builder_new、
count 经 sa_cx_mp_count、
free 经 sa_cx_mp_free_doc、
parse 经 sa_cx_mp_parse、
part_body 经 sa_cx_mp_part_body、
part_content_type/part_filename 经 sa_cx_mp_part_field、
part_header 经 sa_cx_mp_part_header）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_multipart_builder_finish
  （58635，n>=2，sa_cx_mp_builder_finish(u64_p 0,
  ptr_p 1)）；
  sa_std_multipart_builder_free（58609，n>=1，
  sa_cx_mp_builder_free(u64_p 0)）；
  sa_std_multipart_builder_new（58607，n>=1，
  sa_cx_mp_builder_new(ptr_p 0)）；
  sa_std_multipart_count（58578，n>=1，
  sa_cx_mp_count(u64_p 0)）；
  sa_std_multipart_free（58576，n>=1，
  sa_cx_mp_free_doc(u64_p 0)）；
  sa_std_multipart_parse（58571，n>=5，
  sa_cx_mp_parse(ptr_p 0, u64_p 1, ptr_p 2, u64_p 3,
  ptr_p 4)）；
  sa_std_multipart_part_body（58602，n>=4，
  sa_cx_mp_part_body(u64_p 0, u64_p 1, ptr_p 2,
  u64_p 3)）；
  sa_std_multipart_part_content_type（58590，n>=5，
  sa_cx_mp_part_field(2, u64_p 0, u64_p 1, ptr_p 2,
  u64_p 3, u64_p 4)）；
  sa_std_multipart_part_filename（58585，n>=5，
  sa_cx_mp_part_field(1, u64_p 0, u64_p 1, ptr_p 2,
  u64_p 3, u64_p 4)）；
  sa_std_multipart_part_header（58595，n>=7，
  sa_cx_mp_part_header(u64_p 0, u64_p 1, ptr_p 2,
  u64_p 3, ptr_p 4, u64_p 5, u64_p 6)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_mp_parse 3924、sa_cx_mp_count/
  sa_cx_mp_free_doc 3925、sa_cx_mp_part_field/
  sa_cx_mp_part_header 3926、sa_cx_mp_builder_new/
  sa_cx_mp_part_body 3927、sa_cx_mp_builder_free
  3928、sa_cx_mp_builder_finish 3931 行；
  helper 声明 6788-6793 行、refs 6818-6832 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  525/1802/58635、520/1797/58609、519/1796/58607、
  513/1790/58578、512/1789/58576、511/1788/58571、
  518/1795/58602、516/1793/58590、515/1792/58585、
  517/1794/58595）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-208 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052。C md5：
sa_std_multipart_builder_finish
`233f92b22f439347fd17fc008376ca0c` 39513B、
sa_std_multipart_builder_free
`0bc3dcb436302c0b9a87072649ea9d0b` 11133B、
sa_std_multipart_builder_new
`0eed25c3335b83afc40f3f3fb8877461` 38963B、
sa_std_multipart_count
`96edd697f976753de32741d1c909f745` 11030B、
sa_std_multipart_free
`74bcdedae459d4cdd84905f5e9989ccc` 11057B、
sa_std_multipart_parse
`a39d67af2157b0f501893f3e94a808e4` 47847B、
sa_std_multipart_part_body
`6bdf3dd2d902eae3a0c7b0528919a472` 45408B、
sa_std_multipart_part_content_type
`e50c1df9debe451e476bd45499e32083` 39989B、
sa_std_multipart_part_filename
`a95f5d973aef37a28f818157fc5ab6bc` 39977B、
sa_std_multipart_part_header
`a9bb36ff1fb92141c6b835ccf1afceb5` 42443B。
10 名合源 aligned282/uncovered1（仅
sa_std_multipart_builder_finish 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families12/declared183/
named199/unnamed83/ref_edges1052，
C 65190B md5
`72f224f8d8ca41202f8a9f1ca85d5fd0`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-208 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_multipart_builder_content_type 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist209 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/1/1/1/1/5/4/5/5/7），对照名为本批
   sa_std_multipart_builder_finish。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log247->248（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂838->848、
无臂残余379->369。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

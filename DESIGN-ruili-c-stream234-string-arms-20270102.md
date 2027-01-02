# DESIGN ruili-c 段234 string 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段233已完工推回读（头
aff9ab4df7f5f37d01e6e810d9aafb2ae7a4c522、登记臂1088、
无臂残余129、suite3337分段3337过/0红、478 mismatch0
有效 match348/timeout7、change_log272），其后首名
sa_string_code_point_at。本轮只收段234，不开下一段，
不发 relay（watch 负责汇报），不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `aff9ab4df7f5f37d01e6e810d9aafb2ae7a4c522`
（段233 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰
held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB；本批 10 名逐名
核不在 held 名单）；47 类型差不碰待 BEAR；默认流式
不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream234/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-233：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs
1217 名（唯一 1217，326-1604 行）；core_batch_refs
登记臂 1088 名（简单臂1071 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18479 行）；**core 名无登记臂
129 名**（1217-1088；脚本 core-简单臂 146 含特殊/
条件/三引用臂17），与段233 RESULT 残余读数一致，
首名 sa_string_code_point_at 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_string_code_point_at 起，跳过已登记特殊/条件/
三引用臂）——
sa_string_code_point_at、sa_string_concat、
sa_string_ends_with、sa_string_from_bytes、
sa_string_from_char_code、sa_string_from_code_point、
sa_string_index_byte、sa_string_index_of、
sa_string_index_of_fold、sa_string_index_rel，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_string_index_stat。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（index_of/index_of_fold 共用 helper
sa_cx_st_index_of，只登记本批名）。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（code_point_at n>=3、
concat n>=4、ends_with n>=4、from_bytes n>=2、
from_char_code n>=1、from_code_point n>=1、
index_byte n>=4、index_of n>=5、
index_of_fold n>=5、index_rel n>=6）；
无条件引用（无 float_p/f64 标记）、无 status=true
（无 sa_fr 真状态）、无空引用。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；10 名带引号
出现恰 3 处（core_externs/probe_externs 或 fs 名单/
emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_string_code_point_at（61010，n>=3，
  sa_cx_st_code_point_at）；
  sa_string_concat（60976，n>=4，sa_cx_st_concat）；
  sa_string_ends_with（60996，n>=4，
  sa_cx_st_ends_with）；
  sa_string_from_bytes（61014，n>=2，
  sa_cx_st_from_bytes）；
  sa_string_from_char_code（60978，n>=1，
  sa_cx_st_from_char_code）；
  sa_string_from_code_point（61012，n>=1，
  sa_cx_st_from_code_point）；
  sa_string_index_byte（60992，n>=4，
  sa_cx_st_index_byte）；
  sa_string_index_of（60982，n>=5，
  sa_cx_st_index_of）；
  sa_string_index_of_fold（60984，n>=5，
  sa_cx_st_index_of）；
  sa_string_index_rel（60986，n>=6，
  sa_cx_st_index_rel）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_st_code_point_at 4318 行、sa_cx_st_concat
  4312 行、sa_cx_st_ends_with 4316 行、
  sa_cx_st_from_bytes 4319 行、
  sa_cx_st_from_char_code 4312 行、
  sa_cx_st_from_code_point 4319 行、
  sa_cx_st_index_byte 4315 行、sa_cx_st_index_of
  4313 行、sa_cx_st_index_rel 4314 行），
  helper closure 由既有 probe_externs/fs 名单承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe或fs名单/emit_core：
  786/2054/61010、769/2037/60976、779/2047/60996、
  788/2056/61014、770/2038/60978、787/2055/61012、
  777/2045/60992、772/2040/60982、773/2041/60984、
  774/2042/60986）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-233 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned334/families13/declared245/named261/
unnamed73/ref_edges1345。C md5：
sa_string_code_point_at
`aedbce73ec92b3028a6cdca4f963693a` 30130B、
sa_string_concat
`c043a23b611f670161884541da060e8e` 31214B、
sa_string_ends_with
`6bd9b24953d54df32d52f7be899c821c` 30323B、
sa_string_from_bytes
`f045ab1d7738ae7de768f4a103378604` 30832B、
sa_string_from_char_code
`7ee971271750c5f4eca9f9bdab227c7f` 30139B、
sa_string_from_code_point
`740c80a26939bc3c3e0c6f6ab8067759` 30978B、
sa_string_index_byte
`7786ca4e5dbc61cb99d6d5b83a0d843a` 30357B、
sa_string_index_of
`9f4df1048c30e90f38f9db2e00f49783` 31245B、
sa_string_index_of_fold
`2877bc8e671ecc3d256033061908bb61` 31260B、
sa_string_index_rel
`8ed0ab94b1d4711b4e9e6b65cf1b297e` 31441B。
10 名合源 aligned334/uncovered1（仅
sa_string_code_point_at 一条 untagged：10 个 body
连续发射、细块记账只首个落 untagged 条，如实登记
不按 10 冒称）/families13/declared245/named261/
unnamed73/ref_edges1345，C 40316B md5
`486e4ce876979342ddc0720f2c8c7842`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-233 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_tui_write_text 臂后
   加 10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist234 7 检（merged10_family_covers/
   merged10_decl_conditional/
   verdict_registration_only/report_fields_byte_eq
   红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent
   3 不变式），先单独跑 pin 核输出再跑全套分段。
   decl_conditional 逐名以 guard-1 参未登记、
   guard 参登记核下界，对照名取本批末名
   sa_string_index_rel（生成时勿误取旧段名，
   段212/213/215/223/230/231/232/233 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log272->273（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1088->1098、
无臂残余129->119。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

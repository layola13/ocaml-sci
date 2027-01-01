# DESIGN ruili-c 段198 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段197已完工推回读
（头 d92653c、登记臂728、无臂残余489、suite3085分段
全绿、478 mismatch0 有效 match348/timeout7、
change_log236、RESULT 208行 md5 5b1e75e2），其后首名
sa_json_object_get_i64。本轮只收段198，不开下一段，
不发 relay（watch 负责汇报）。基线头 `d92653c`
（段197 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净（既有 untracked scratch 不动、
不纳入提交），磁盘 85G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单，残余名单中亦无
opendir/recvfrom/readv/recvmsg 形名）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream198/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-197：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
728 名（简单臂716 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64 条件臂2，无重名，臂区
14625-16705 行）；**core 名无登记臂 489 名**
（1217-728），与段197 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_json_object_get_i64 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64）——
sa_json_object_get_i64、sa_json_object_get_string、
sa_json_object_key_at、sa_json_object_remove、
sa_json_object_set_bool、sa_json_object_set_f64、
sa_json_object_set_i64、sa_json_object_set_node、
sa_json_object_set_null、sa_json_object_set_string
（core_externs 568/569/569/570/570/571/571/572/572/
573 行），无一已登记；其后首名 sa_json_parse。
形状：9 名单 helper Some([helper],false)
（get_i64 经 sa_cx_json_get_i64、get_string 经
sa_cx_json_object_get_string、key_at 经
sa_cx_json_object_key_at、remove 经
sa_cx_json_object_remove、set_bool/set_i64/
set_node/set_null/set_string 经
sa_cx_json_object_set）；sa_json_object_set_f64
体为 float_p 3，条件引用：参数 3 非 F64/F32 时
另引 sa_f64（段185 ee_emit/段196 push_f64 形，
实测：u64 参生成 C 体含 `sa_f64((uint64_t)sa_p3)`、
f64 参体为 `(double)sa_p3` 无 sa_f64 调用）；
无空引用、无 status=true（无 sa_fr 真状态）、
无双 helper。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_object_get_i64（58262，n>=4，
  sa_cx_json_get_i64(1, u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；sa_json_object_get_string（58247，
  n>=5，sa_cx_json_object_get_string(u64_p 0,
  ptr_p 1, int_p 2, ptr_p 3, ptr_p 4)）；
  sa_json_object_key_at（58242，n>=4，
  sa_cx_json_object_key_at(u64_p 0, int_p 1,
  ptr_p 2, ptr_p 3)）；sa_json_object_remove
  （58312，n>=3，sa_cx_json_object_remove(u64_p 0,
  ptr_p 1, int_p 2)）；sa_json_object_set_bool
  （58297，n>=4，sa_cx_json_object_set(1, ...,
  int_p 3, 0, 0)）；sa_json_object_set_f64（58292，
  n>=4，sa_cx_json_object_set(3, ..., float_p 3,
  0)）；sa_json_object_set_i64（58287，n>=4，
  sa_cx_json_object_set(2, ..., int_p 3, 0, 0)）；
  sa_json_object_set_node（58307，n>=4，
  sa_cx_json_object_set(7, ..., u64_p 3)）；
  sa_json_object_set_null（58302，n>=3，
  sa_cx_json_object_set(0, ...)）；
  sa_json_object_set_string（58282，n>=5，
  sa_cx_json_object_set(5, ..., ptr_p 3, int_p 4,
  0, 0, 0)）。
- helper 面：5 个 helper 全已登记（Bk 标签
  sa_cx_json_object_key_at 3876、
  sa_cx_json_object_get_string 3877、
  sa_cx_json_get_i64 3878、sa_cx_json_object_set
  3880、sa_cx_json_object_remove 3881 行；fam 声明
  6959-6962 行、refs 7009-7019 行），helper closure
  由既有 json_externs（1835 行起，json 十名
  1844-1849 行）承载，sa_f64 亦已登记（3724 行
  head_core_always），无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17034 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-197 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_json_object_get_i64
`f35ed0162c7a10dbdfde6f93ab83cc17` 44690B、
sa_json_object_get_string
`39ba68eec617c763838955b9f5a1beae` 48757B、
sa_json_object_key_at
`97fa037e62216b4cee5233dd88ae0e24` 46271B、
sa_json_object_remove
`addaf77def64a8af395d9087e5ddb69a` 32729B、
sa_json_object_set_bool
`2c944b814de4c67a23f657b1b5844e20` 35520B、
sa_json_object_set_f64
`4885783b421492a5b3889473f1e40245` 35601B、
sa_json_object_set_i64
`0bac8459411676b28d43a53f2051600b` 35517B、
sa_json_object_set_node
`79b30417cc1eb16de621983f6955d40d` 35521B、
sa_json_object_set_null
`aa0b9a15f02ba3aecc0faafbe50358a9` 35433B、
sa_json_object_set_string
`47588ae366ba8313955fd0f9a3d2a1bd` 35612B。
10 名合源 aligned331/uncovered1（仅
sa_json_object_get_i64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 62207B md5
`7bbef6332037494713af4f27420ae825`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-197 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_object_get_f64 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper
   value、set_f64 条件 sa_f64、无空引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist198 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/5/4/3/4/4/4/4/3/5）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log236->237（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂728->738、
无臂残余489->479。单次测试上限 10 分钟，分段跑
（A 段拆 a3/a4 分跑）。

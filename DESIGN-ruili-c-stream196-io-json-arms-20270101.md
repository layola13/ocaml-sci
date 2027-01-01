# DESIGN ruili-c 段196 io/json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段195 已完工）。本轮只收段196，
不开下一段。自盘点定族：按 residual 字母序承段195
sa_io_write_all 之后取接下来 10 名。基线头
`6cd2243`（段195 RESULT，登记臂708、无臂残余509、
suite3071 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log234、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 85G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB；本批 10 名逐名核
不在 held 名单，残余名单中亦无 opendir/recvfrom/
readv/recvmsg 形名）；47 类型差不碰待 BEAR；
process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream196/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-195：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
708 名（简单臂697 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16625 行）；**core 名无登记臂
509 名**（1217-708），与段195 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_io_writev_all 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）——
sa_io_writev_all、sa_io_writev_pairs、
sa_json_array_get、sa_json_array_push_bool、
sa_json_array_push_f64、sa_json_array_push_i64、
sa_json_array_push_node、sa_json_array_push_null、
sa_json_array_push_string、sa_json_as_bool
（core_externs 889/890/561/561/562/562/563/563/
564/564 行），无一已登记；其后首名
sa_json_as_f64。形状：9 名单 helper
Some([helper],false)（writev 两名经
sa_cx_io_writev_all/sa_cx_io_writev_pairs、
array_get 经 sa_cx_json_array_get、push 五名
bool/i64/node/null/string 经 sa_cx_json_array_push、
as_bool 经 sa_cx_json_get_bool）；1 名条件引用臂
sa_json_array_push_f64：emit_core 体 float_p 1，
故臂须在参数1 非 F64/F32 时另引 sa_f64 再加
sa_cx_json_array_push（仿段185 ee_emit/段181
hypot 条件形；若省 sa_f64 则 u64 参形生成 C
调用未定义 sa_f64 而损坏，故明示条件引用）；
无空引用、无 status=true（无 sa_fr 真状态）、
无双 helper（条件臂外）。

## 消费者盘点（10 名）

- emit_core 臂：sa_io_writev_all（59377，n>=4，
  sa_cx_io_writev_all(int_p 0, ptr_p 1, int_p 2,
  int_p 3)）；sa_io_writev_pairs（59382，n>=5，
  sa_cx_io_writev_pairs 同形五参）；
  sa_json_array_get（58157，n>=3，
  sa_cx_json_array_get(u64_p 0, int_p 1, ptr_p 2)）；
  sa_json_array_push_bool（58252，n>=2，
  sa_cx_json_array_push(1, u64_p 0, 0, 0, int_p 1,
  0, 0)）；sa_json_array_push_f64（58247，n>=2，
  sa_cx_json_array_push(3, u64_p 0, 0, 0, 0,
  float_p 1, 0)）；sa_json_array_push_i64
  （58242，n>=2，push(2,...,int_p 1,0,0)）；
  sa_json_array_push_node（58262，n>=2，
  push(7,...,0,0,u64_p 1)）；
  sa_json_array_push_null（58257，n>=1，
  push(0,u64_p 0,0,0,0,0,0)）；
  sa_json_array_push_string（58237，n>=3，
  push(5,u64_p 0,ptr_p 1,int_p 2,0,0,0)）；
  sa_json_as_bool（58177，n>=2，
  sa_cx_json_get_bool(0, u64_p 0, 0, 0, ptr_p 1)）。
- helper 面：5 个 helper 全已登记（Bk 标签
  sa_cx_io_writev_all 3844、sa_cx_io_writev_pairs
  3845、sa_cx_json_array_get 3875、
  sa_cx_json_get_bool 3877、sa_cx_json_array_push
  3881 行；fam 声明 io 5982/json 6958-6962 行、
  refs io 5997-5998/json 7008/7012/7020 行），
  helper closure 由既有 io_time_externs
  （2141 行起，writev 两名 2155-2156 行）与
  json_externs（1835 行起，json 八名
  1837-1840 行）承载，无需新 helper、无新表面。
  sa_f64 已登记 head_core_always（3724 行）。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（16954 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-195 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。io 两名同形
aligned300/families11/declared160/named176/
unnamed124/ref_edges926；json 八名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_io_writev_all
`d6388868b9bbdc24ca30f5e96dbc6176` 32378B、
sa_io_writev_pairs
`248ec7364db12325e4c422d0c5f722dc` 32640B、
sa_json_array_get
`4cdbcab51d51b3fa76b3b11b17198abd` 40124B、
sa_json_array_push_bool
`0ecede5c6b3b2e011ad7853720da52c6` 34313B、
sa_json_array_push_f64
`7115f2daf59749126780260963ebbc91` 34394B、
sa_json_array_push_i64
`223cf6ca9aaea5ced408f4f88404d46f` 34310B、
sa_json_array_push_node
`6ba8da944f583ae2f950f6f4cf3e5092` 34314B、
sa_json_array_push_null
`194b6dcb9011b6736eb574a02cd428f3` 34226B、
sa_json_array_push_string
`28245f9134bf8c97f6948ba863bcfd14` 34405B、
sa_json_as_bool
`3f6faedbc2402e549e7785793208c6b0` 41637B。
10 名合源 aligned405/uncovered1（仅
sa_io_writev_all 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared256/
named273/unnamed132/ref_edges1492，
C 56338B md5
`01a8804815bd9f06413a73b1f887ec71`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-195 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_io_write_all 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper
   value、push_f64 条件 sa_f64 引用、无空引用、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist196 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/5/3/2/2/2/2/1/3/2）。family_covers
   refs 含 push_f64 的 sa_f64（u64 参形）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log234->235（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂708->718、
无臂残余509->499。单次测试上限 10 分钟，分段跑。

# DESIGN ruili-c 段188 cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段188，
不开下一段。自盘点定族：按 residual 字母序承段187
sa_cookie_jar_load 之后取接下来 10 名。基线头
`244fda3`（段187 RESULT，登记臂628、无臂残余589、
suite3015 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log226、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 87G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB；本批 10 名逐名核
不在 held 名单，残余名单中亦无 opendir/recvfrom/
readv/recvmsg 形名）；47 类型差不碰待 BEAR；
process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream188/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-187：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
628 名（简单臂617 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16324 行）；**core 名无登记臂
589 名**（1217-628），与段187 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_cookie_jar_load 之后）——
sa_cookie_jar_new、sa_cookie_jar_policy、
sa_cookie_jar_request_header、sa_cookie_jar_save、
sa_cookie_jar_set_policy、sa_cookie_jar_store、
sa_cookie_jar_store_response、sa_cookie_last_error、
sa_cookie_max_age、sa_cookie_name
（core_externs 706/709/718/716/708/710/719/677/
688/681 行），无一已登记；其后首名
sa_cookie_new。形状：单值 Some([helper],false)、
无 status 臂，10 名全单 helper 引用臂，无空引用、
无条件引用（逐名现读 emit_core 镜像：参数形只有
u64_p/ptr_p/int_p 纯铸型，无 float_p，故无
sa_f64 条件引用形；sa_cookie_jar_new emit_core
无 guard 即 n>=0，段186 hash_new 同形先例；
段181 hypot/log2、段185 ee_emit 教训下仍逐名以
minim byte-identical 实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：sa_cookie_jar_new（58637，无 guard，
  sa_cx_cookie_jar_new()）；sa_cookie_jar_policy
  （58649，n>=2，
  sa_cx_cookie_jar_policy(u64_p 0, ptr_p 1)）；
  sa_cookie_jar_request_header（58694，n>=5，
  sa_cx_cookie_jar_request_header(u64_p 0, ptr_p 1,
  int_p 2, ptr_p 3, ptr_p 4)）；
  sa_cookie_jar_save（58684，n>=3，
  sa_cx_cookie_jar_save(u64_p 0, ptr_p 1,
  int_p 2)）；sa_cookie_jar_set_policy（58644，
  n>=2，sa_cx_cookie_jar_set_policy(u64_p 0,
  u64_p 1)）；sa_cookie_jar_store（58654，n>=7，
  sa_cx_jar_store_at(u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3, int_p 4, int_p 5, ptr_p 6)）；
  sa_cookie_jar_store_response（58699，n>=5，
  sa_cx_cookie_jar_store_response(u64_p 0, ptr_p 1,
  int_p 2, ptr_p 3, ptr_p 4)）；
  sa_cookie_last_error（58492，n>=2，
  sa_cx_cookie_last_error(ptr_p 0, ptr_p 1)）；
  sa_cookie_max_age（58547，n>=2，
  sa_cx_cookie_read_expiry(u64_p 0, ptr_p 1, 1)）；
  sa_cookie_name（58512，n>=3，
  sa_cx_cookie_read_string(u64_p 0, ptr_p 1,
  ptr_p 2, 0)）。
- helper 面：10 个 helper 全已登记（Bk 标签
  cookie 3510-3526 行；fam 声明/refs cookie
  7394-7405/7471-7502 行），helper closure
  由既有 cookie 族承载（10 名同在
  cookie_externs 1948 行起 1949-1991 行），
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198 行起），亦不在 stream145_override_externs
  （16653 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-187 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5：
sa_cookie_jar_new
`c24ffc3d658920b7773a9af70b87d5ad` 11267B、
sa_cookie_jar_policy
`8af308b5df5ffb40b3279b3c12554127` 37435B、
sa_cookie_jar_request_header
`a600760a8a20db1b2ccd0e0c2bdaf149` 59029B、
sa_cookie_jar_save
`756906531ca69d5b6533569ce7285899` 13802B、
sa_cookie_jar_set_policy
`88a5002aacac86a226c4dcd82f8421c9` 11099B、
sa_cookie_jar_store
`35261a241a861aafa7d7c50fe9ca86ba` 60090B、
sa_cookie_jar_store_response
`b18bf9536ce09b8a85ba003057ebf7ce` 60459B、
sa_cookie_last_error
`c940aa53cef149da8a572a0c592e3818` 45210B、
sa_cookie_max_age
`c8081e16109532cc7602af7a9dbad6f3` 37967B、
sa_cookie_name
`68a06b1e5bf7e39df3a18f623505f583` 50234B。
10 名合源 aligned330/uncovered1（仅
sa_cookie_jar_new 一条 untagged：10 个
body 同 cookie 族连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families12/
declared239/named255/unnamed75/ref_edges1297，
C 87077B md5
`4b24fcc6f3cea5affd44e8421a09bb4d`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-187 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_cookie_jar_load
   臂后加 10 臂（guard 镜像 emit_core，10 名单
   helper value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist188 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard0/2/5/3/2/7/5/2/2/3，jar_new n>=0
   以 0 参/1 参均登记核）。
4. registry：change_log226->227（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂628->638、
无臂残余589->579。单次测试上限 10 分钟，分段跑。

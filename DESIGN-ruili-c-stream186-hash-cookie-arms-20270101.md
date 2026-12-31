# DESIGN ruili-c 段186 hash/cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段186，
不开下一段。SPEC207-216 已在段185 用尽，本段无现成规格，
自盘点定族：按既往 residual 名单顺序（字母序）承
fd_read 之后（SPEC216 记 fd_read 其后为 hash_digest）
取接下来 10 名。基线头 `15ff0a6`（段185 RESULT，登记臂
608、无臂残余609、suite3001 分段全绿、478 mismatch0
有效 match348/timeout7、change_log224、hello md5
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
staging 只落树内 `.tmp/stream186/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-185：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
608 名（简单臂597 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16253 行）；**core 名无登记臂
609 名**（1217-608），与段185 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名——
hash_digest、hash_new、hash_update、
sa_cookie_clear_expiry、sa_cookie_domain、
sa_cookie_domain_match、sa_cookie_expires、
sa_cookie_flags、sa_cookie_free、
sa_cookie_header_pair_at
（core_externs hash 三名 748-750 行、cookie 七名
680/683/687/689/696/702/705 行），无一已登记。
形状：单值 Some([helper],false)、无 status 臂，
10 名全单 helper 引用臂，无空引用、无条件引用
（逐名现读 emit_core 镜像：参数形只有
u64_p/ptr_p/int_p 纯铸型，无 float_p，故无
sa_f64 条件引用形；段181 hypot/log2、段185
ee_emit 教训下仍逐名以 minim byte-identical
实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：hash_digest（58724，n>=1，
  sa_cx_cr_hash_digest(u64_p 0)）；hash_new
  （58719，n>=0，sa_cx_cr_hash_new()）；
  hash_update（58721，n>=3，
  sa_cx_cr_hash_update(u64_p 0, ptr_p 1, int_p 2)）；
  sa_cookie_clear_expiry（58516，n>=1，
  sa_cx_cookie_set_expiry(u64_p 0, 0, 2)）；
  sa_cookie_domain（58451，n>=3，
  sa_cx_cookie_read_string(u64_p 0, ptr_p 1,
  ptr_p 2, 2)）；sa_cookie_domain_match（58546，
  n>=5，sa_cx_cookie_match(ptr_p 0, int_p 1,
  ptr_p 2, int_p 3, ptr_p 4, 0)）；
  sa_cookie_expires（58471，n>=2，
  sa_cx_cookie_read_expiry(u64_p 0, ptr_p 1, 0)）；
  sa_cookie_flags（58481，n>=4，
  sa_cx_cookie_flags(u64_p 0, ptr_p 1, ptr_p 2,
  ptr_p 3)）；sa_cookie_free（58436，n>=1，
  sa_cx_cookie_free(u64_p 0)）；
  sa_cookie_header_pair_at（58561，n>=3，
  sa_cx_cookie_header_pair_at(ptr_p 0, int_p 1,
  int_p 2)）。
- helper 面：10 个 helper 全已登记（Bk 标签
  cookie 3512-3518、crypto 3592-3593 行；fam
  声明/refs cookie 7395-7400/7474-7487、
  crypto 6215-6216/6279-6281 行），helper closure
  由既有 cookie/crypto 族承载（cookie 七名同在
  cookie_externs 1948 行起、hash 三名同在
  crypto_externs 1996 行起 2017-2019 行），
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198-211 行），亦不在 stream145_override_externs
  （16582 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-185 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。hash 三名同形
aligned343/families14/declared256/named272/
unnamed71/ref_edges1313；cookie 七名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5：hash_digest
`ab442e4a58e74e01cdcfeccee39bb18e` 10921B、
hash_new `23a2c60f51a8fc9db2e96443f174c363`
10758B、hash_update
`42dc654f6ccd12aa9ff0ad97fdfe668e` 13598B、
sa_cookie_clear_expiry
`3e31446db5d8616b91aaeb0f6a92086c` 11230B、
sa_cookie_domain
`dd4d5c6af74fbc526df611e42d1c32e9` 50240B、
sa_cookie_domain_match
`e7df4b10e37621ef73d4b5ec90539d47` 40439B、
sa_cookie_expires
`7d5f3f8aa3887233c7a999fbebb24e32` 37967B、
sa_cookie_flags
`1280f54d73c1b100bb2ea00396e61877` 37919B、
sa_cookie_free
`e277e00fe3bee078cd7f1dc51cd7f54e` 10859B、
sa_cookie_header_pair_at
`3fb999423a09ab2895bba698f4e78f53` 34811B。
10 名合源 aligned445/uncovered1（仅
hash_digest 一条 untagged：10 个 body 连续
发射、细块记账只首个落 untagged 条，如实登记
不按 10 冒称）/families15/declared350/
named366/unnamed79/ref_edges1818，C 66207B md5
`418b2cadcd5a83ddf25eb00c697ce50d`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-185 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs fd_read 臂后加 10 臂
   （guard 镜像 emit_core，10 名单 helper value、
   无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist186 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/0/3/1/3/5/2/4/1/3；guard0 一名以
   0 参/1 参均登记核）。
4. registry：change_log224->225（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂608->618、
无臂残余609->599。单次测试上限 10 分钟，分段跑。

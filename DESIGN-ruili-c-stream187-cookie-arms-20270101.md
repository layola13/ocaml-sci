# DESIGN ruili-c 段187 cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段187，
不开下一段。自盘点定族：按 residual 字母序承段186
sa_cookie_header_pair_at 之后取接下来 10 名。基线头
`da78a7f`（段186 RESULT，登记臂618、无臂残余599、
suite3008 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log225、hello md5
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
staging 只落树内 `.tmp/stream187/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-186：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
618 名（简单臂607 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16288 行）；**core 名无登记臂
599 名**（1217-618），与段186 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_cookie_header_pair_at 之后）——
sa_cookie_header_pair_count、sa_cookie_is_expired、
sa_cookie_is_host_only、sa_cookie_jar_at、
sa_cookie_jar_clear、sa_cookie_jar_count、
sa_cookie_jar_evict_expired、sa_cookie_jar_free、
sa_cookie_jar_header、sa_cookie_jar_load
（core_externs 704/701/691/713/714/712/715/707/
711/717 行），无一已登记；其后首名
sa_cookie_jar_new。形状：单值 Some([helper],false)、
无 status 臂，10 名全单 helper 引用臂，无空引用、
无条件引用（逐名现读 emit_core 镜像：参数形只有
u64_p/ptr_p/int_p 纯铸型，无 float_p，故无
sa_f64 条件引用形；段181 hypot/log2、段185
ee_emit 教训下仍逐名以 minim byte-identical
实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：sa_cookie_header_pair_count
  （58591，n>=3，
  sa_cx_cookie_header_pair_count(ptr_p 0, int_p 1,
  ptr_p 2)）；sa_cookie_is_expired（58576，n>=3，
  sa_cx_cookie_is_expired(u64_p 0, int_p 1,
  ptr_p 2)）；sa_cookie_is_host_only（58526，n>=2，
  sa_cx_cookie_read_flag(u64_p 0, ptr_p 1, 1)）；
  sa_cookie_jar_at（58633，n>=2，
  sa_cx_cookie_jar_at(u64_p 0, int_p 1)）；
  sa_cookie_jar_clear（58638，n>=1，
  sa_cx_cookie_jar_clear(u64_p 0)）；
  sa_cookie_jar_count（58628，n>=2，
  sa_cx_cookie_jar_count(u64_p 0, ptr_p 1)）；
  sa_cookie_jar_evict_expired（58643，n>=3，
  sa_cx_cookie_jar_evict_expired(u64_p 0, int_p 1,
  ptr_p 2)）；sa_cookie_jar_free（58603，n>=1，
  sa_cx_cookie_jar_free(u64_p 0)）；
  sa_cookie_jar_header（58623，n>=6，
  sa_cx_jar_header_at(u64_p 0, ptr_p 1, int_p 2,
  int_p 3, ptr_p 4, ptr_p 5)）；
  sa_cookie_jar_load（58653，n>=4，
  sa_cx_cookie_jar_load(u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）。
- helper 面：10 个 helper 全已登记（Bk 标签
  cookie 3514-3525 行；fam 声明/refs cookie
  7397-7404/7478-7501 行），helper closure
  由既有 cookie 族承载（10 名同在
  cookie_externs 1948 行起 1963-1989 行），
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198 行起），亦不在 stream145_override_externs
  （16617 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-186 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5：
sa_cookie_header_pair_count
`451132bb2a00f606ec5bc6145135e3a8` 41534B、
sa_cookie_is_expired
`5eb440ba8c0f78f99e9d969ac34b25c4` 37663B、
sa_cookie_is_host_only
`521bf57d2870a989f639092c1623e4e7` 37644B、
sa_cookie_jar_at
`f2001df669a2a0efa3dd780184c7ff0b` 13271B、
sa_cookie_jar_clear
`29db344906e7ba52f2e0e03d4aed6619` 10851B、
sa_cookie_jar_count
`2f49376b7ca957409d25daf3cd2319e4` 37720B、
sa_cookie_jar_evict_expired
`e24bf9f161f117b7a656715fa3dde0a2` 38345B、
sa_cookie_jar_free
`454e845cd07baa8114518b8d4a4feaf7` 10842B、
sa_cookie_jar_header
`a33dc354672903044042d5098fb1d677` 58604B、
sa_cookie_jar_load
`173a3df632030be02e08903d2dbe0dce` 49935B。
10 名合源 aligned330/uncovered1（仅
sa_cookie_header_pair_count 一条 untagged：10 个
body 同 cookie 族连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families12/
declared239/named255/unnamed75/ref_edges1297，
C 80331B md5
`ae8983e0c25ff389147bd4ec32625b66`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-186 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_cookie_header_pair_at
   臂后加 10 臂（guard 镜像 emit_core，10 名单
   helper value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist187 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard3/3/2/2/1/2/3/1/6/4）。
4. registry：change_log225->226（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂618->628、
无臂残余599->589。单次测试上限 10 分钟，分段跑。

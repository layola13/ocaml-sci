# DESIGN ruili-c 段189 cookie 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段189，
不开下一段。自盘点定族：按 residual 字母序承段188
sa_cookie_name 之后取接下来 10 名。基线头
`5ff77f6`（段188 RESULT，登记臂638、无臂残余579、
suite3022 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log227、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 86G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB；本批 10 名逐名核
不在 held 名单，残余名单中亦无 opendir/recvfrom/
readv/recvmsg 形名）；47 类型差不碰待 BEAR；
process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream189/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-188：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
638 名（简单臂627 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16364 行）；**core 名无登记臂
579 名**（1217-638），与段188 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_cookie_name 之后）——
sa_cookie_new、sa_cookie_parse_set_cookie、
sa_cookie_path、sa_cookie_path_match、
sa_cookie_same_site、sa_cookie_serialize、
sa_cookie_serialize_pair、sa_cookie_set_domain、
sa_cookie_set_expires、sa_cookie_set_http_only
（core_externs 679/678/684/703/690/685/686/692/
694/698 行），无一已登记；其后首名
sa_cookie_set_max_age。形状：单值 Some([helper],false)、
无 status 臂，10 名全单 helper 引用臂，无空引用、
无条件引用（逐名现读 emit_core 镜像：参数形只有
u64_p/ptr_p/int_p 纯铸型，无 float_p，故无
sa_f64 条件引用形；段181 hypot/log2、段185 ee_emit
教训下仍逐名以 minim byte-identical 实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：sa_cookie_new（58542，n>=4，
  sa_cx_cookie_new(ptr_p 0, int_p 1, ptr_p 2,
  int_p 3)）；sa_cookie_parse_set_cookie（58537，
  n>=2，sa_cx_cookie_parse_set_cookie(ptr_p 0,
  int_p 1)）；sa_cookie_path（58567，n>=3，
  sa_cx_cookie_read_string(u64_p 0, ptr_p 1,
  ptr_p 2, 3)）；sa_cookie_path_match（58662，
  n>=5，sa_cx_cookie_match(ptr_p 0, int_p 1,
  ptr_p 2, int_p 3, ptr_p 4, 1)）；
  sa_cookie_same_site（58597，n>=2，
  sa_cx_cookie_read_flag(u64_p 0, ptr_p 1, 0)）；
  sa_cookie_serialize（58572，n>=3，
  sa_cx_cookie_read_string(u64_p 0, ptr_p 1,
  ptr_p 2, 4)）；sa_cookie_serialize_pair（58577，
  n>=3，sa_cx_cookie_read_string(u64_p 0,
  ptr_p 1, ptr_p 2, 5)）；sa_cookie_set_domain
  （58607，n>=3，sa_cx_cookie_set_domain(u64_p 0,
  ptr_p 1, int_p 2)）；sa_cookie_set_expires
  （58617，n>=2，sa_cx_cookie_set_expiry(u64_p 0,
  int_p 1, 0)）；sa_cookie_set_http_only（58637，
  n>=2，sa_cx_cookie_set_flag(u64_p 0, int_p 1, 1)）。
- helper 面：8 个 helper 全已登记（Bk 标签
  cookie 3511-3517 行；fam 声明/refs cookie
  7395-7399/7472-7485 行），helper closure
  由既有 cookie 族承载（10 名同在
  cookie_externs 1948 行起 1950-1976 行），
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198 行起），亦不在 stream145_override_externs
  （16693 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-188 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297。C md5：
sa_cookie_new
`a0e828a72bf71266c13dee5982388fa7` 33657B、
sa_cookie_parse_set_cookie
`69032d43fbc9fe041d97d70d7c1b0358` 43765B、
sa_cookie_path
`42478c16271be8da550476fece0ecf66` 50234B、
sa_cookie_path_match
`b7da5218152c6659dd0b3439b0627ef6` 40433B、
sa_cookie_same_site
`1585b3bd0b78274a1c523bfc3d09b39a` 37635B、
sa_cookie_serialize
`0035b4a6a0ecdcce8c338300845dad9e` 50249B、
sa_cookie_serialize_pair
`6b6ef9d588b967c06065822a0abc9cc5` 50264B、
sa_cookie_set_domain
`7b30aa8d16eddea285bf65be96da0f6b` 32145B、
sa_cookie_set_expires
`5713888a28827df90f41b6f9834ddda7` 11314B、
sa_cookie_set_http_only
`c5f0861d860cd91163beffcb02c3a799` 11231B。
10 名合源 aligned330/uncovered1（仅
sa_cookie_new 一条 untagged：10 个
body 同 cookie 族连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families12/
declared239/named255/unnamed75/ref_edges1297，
C 73552B md5
`d80cad9ee766e4296d344b35a9968b0f`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-188 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_cookie_name
   臂后加 10 臂（guard 镜像 emit_core，10 名单
   helper value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist189 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/2/3/5/2/3/3/3/2/2）。
4. registry：change_log227->228（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂638->648、
无臂残余579->569。单次测试上限 10 分钟，分段跑。

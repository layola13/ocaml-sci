# DESIGN ruili-c 段190 cookie/fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段190，
不开下一段。自盘点定族：按 residual 字母序承段189
sa_cookie_set_http_only 之后取接下来 10 名。基线头
`2ffdb5f`（段189 RESULT，登记臂648、无臂残余569、
suite3029 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log228、hello md5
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
staging 只落树内 `.tmp/stream190/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-189：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
648 名（简单臂637 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16402 行）；**core 名无登记臂
569 名**（1217-648），与段189 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_cookie_set_http_only 之后）——
sa_cookie_set_max_age、sa_cookie_set_partitioned、
sa_cookie_set_path、sa_cookie_set_same_site、
sa_cookie_set_secure、sa_cookie_value、sa_fs_chown、
sa_fs_dir_buffer_data、sa_fs_dir_buffer_free、
sa_fs_dir_buffer_len
（core_externs 695/699/693/700/697/682/1115/1082/
1084/1083 行），无一已登记；其后首名
sa_fs_dir_entries_bulk。形状：单值 Some([helper],false)
8 名 + 双 helper 2 名（sa_fs_dir_buffer_free/len
body 为 sa_fmt_free/sa_fmt_len((uint64_t)
sa_cx_fs_i63(...))，臂须同列 sa_cx_fs_i63 与
sa_fmt_free/sa_fmt_len，仿段117
sa_fs_read_buffer_len/free 既有臂形——与段189
全单 helper 的偏差，逐名现读发现、如实登记）、
无 status 臂，无空引用、无条件引用（逐名现读
emit_core 镜像：参数形只有 u64_p/ptr_p/int_p
纯铸型，无 float_p，故无 sa_f64 条件引用形；
段181 hypot/log2、段185 ee_emit 教训下仍逐名以
minim byte-identical 实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：sa_cookie_set_max_age（58660，
  n>=2，sa_cx_cookie_set_expiry(u64_p 0, int_p 1, 1)）；
  sa_cookie_set_partitioned（58680，n>=2，
  sa_cx_cookie_set_flag(u64_p 0, int_p 1, 2)）；
  sa_cookie_set_path（58650，n>=3，
  sa_cx_cookie_set_path(u64_p 0, ptr_p 1, int_p 2)）；
  sa_cookie_set_same_site（58685，n>=2，
  sa_cx_cookie_set_same_site(u64_p 0, u64_p 1)）；
  sa_cookie_set_secure（58670，n>=2，
  sa_cx_cookie_set_flag(u64_p 0, int_p 1, 0)）；
  sa_cookie_value（58595，n>=3，
  sa_cx_cookie_read_string(u64_p 0, ptr_p 1,
  ptr_p 2, 1)）；sa_fs_chown（60021，n>=6，
  sa_cx_fs_chown(ptr_p 0, int_p 1, int_p 2, int_p 3,
  int_p 4, int_p 5)，与 sa_fs_lchown 同臂）；
  sa_fs_dir_buffer_data（59866，n>=1，
  sa_cx_fs_buffer_data(int_p 0)）；
  sa_fs_dir_buffer_free（59874，n>=1，
  sa_fmt_free((uint64_t)sa_cx_fs_i63(int_p 0)))；
  sa_fs_dir_buffer_len（59869，n>=1，
  sa_fmt_len((uint64_t)sa_cx_fs_i63(int_p 0)))。
- helper 面：9 个 helper 全已登记（cookie helper
  Bk 标签 3512-3517 行、fam 声明/refs cookie
  7396-7399/7475-7483 行；fs helper Bk 标签
  sa_cx_fs_i63 4132、sa_cx_fs_buffer_data 4235、
  sa_cx_fs_chown 4262 行，sa_fmt_len/sa_fmt_free
  Bk 标签 3558 行），helper closure 由既有
  cookie/fs 族承载（cookie 6 名同在
  cookie_externs 1948 行起，fs 4 名同在
  fs_externs 2272 行起），无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198 行起），亦不在 stream145_override_externs
  （16731 行起）——逐名全文件带引号出现恰 3 处
  （core_externs/族名单/emit_core），登记臂只作用于
  默认模式记账，provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-189 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。cookie 6 名同形
aligned330/families12/declared239/named255/
unnamed75/ref_edges1297；fs 4 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_cookie_set_max_age
`99486c2d6ef63b6375476711d2799cf1` 11314B、
sa_cookie_set_partitioned
`ee37e83f48d5228aeb5c5690a32abaa6` 11237B、
sa_cookie_set_path
`c70abc09cef4945ce71ee3b548f8bbc2` 31225B、
sa_cookie_set_same_site
`4e2527946c1a129e7623bd22483c560e` 11076B、
sa_cookie_set_secure
`2047561b012294671cc4d1c600289a96` 11222B、
sa_cookie_value
`2ec5a8af7ff216de17a8d40f0a8a556f` 50237B、
sa_fs_chown
`f1be2ee5bdfd55c866a1ff7b64adae9e` 47099B、
sa_fs_dir_buffer_data
`ff631bbd58cfd818c20ddc05c47d185b` 38763B、
sa_fs_dir_buffer_free
`52a27068e115b65cebadc3830659366d` 34433B、
sa_fs_dir_buffer_len
`264f8db9e681aa2719f2a4f8aab2532b` 28172B。
10 名合源 aligned873/uncovered1（仅
sa_cookie_set_max_age 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared530/
named549/unnamed324/ref_edges7445，
C 79528B md5
`200ead41905001ad3c7f027afc9bd760`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-189 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_cookie_set_http_only
   臂后加 10 臂（guard 镜像 emit_core，8 名单
   helper value + 2 名双 helper、无空引用、
   无条件引用、无 status），lib/emit_c.ml 一文件。
3. pin：blocklist190 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/2/3/2/2/3/6/1/1/1）。
4. registry：change_log228->229（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂648->658、
无臂残余569->559。单次测试上限 10 分钟，分段跑。

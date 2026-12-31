# DESIGN ruili-c 段191 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段191，
不开下一段。自盘点定族：按 residual 字母序承段190
sa_fs_dir_buffer_len 之后取接下来 10 名。基线头
`810e430`（段190 RESULT，登记臂658、无臂残余559、
suite3036 分段3035过1红 core_http_client loopback
基线复现判环境性、478 mismatch0 有效 match348/
timeout7、change_log229、hello md5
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
staging 只落树内 `.tmp/stream191/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-190：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
658 名（简单臂647 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16441 行）；**core 名无登记臂
559 名**（1217-658），与段190 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_fs_dir_buffer_len 之后）——
sa_fs_dir_entries_bulk、sa_fs_dir_entries_entry、
sa_fs_dir_entries_free、sa_fs_dir_entries_len、
sa_fs_dir_entry_file_name_len、
sa_fs_dir_entry_file_name_ptr、sa_fs_dir_entry_free、
sa_fs_dir_entry_ino、sa_fs_dir_entry_kind、
sa_fs_dir_entry_name_len
（core_externs 1089/1087/1088/1086/1093/1091/1096/
1095/1094/1092 行），无一已登记；其后首名
sa_fs_dir_entry_name_ptr。形状：单值
Some([helper],false) 10 名（6 个 helper：
sa_cx_fs_dir_bulk、sa_cx_fs_dir_entries_entry、
sa_cx_fs_dir_free 两名共用、sa_cx_fs_dir_entries_len、
sa_cx_fs_dir_entry_field 四名共用、
sa_cx_fs_dir_entry_name_ptr）、无双 helper、
无 status 臂，无空引用、无条件引用（逐名现读
emit_core 镜像：参数形只有 int_p/ptr_p 纯铸型，
无 float_p，故无 sa_f64 条件引用形；段181
hypot/log2、段185 ee_emit 教训下仍逐名以
minim byte-identical 实测为准）。

## 消费者盘点（10 名）

- emit_core 臂：sa_fs_dir_entries_bulk（59933，
  n>=3，sa_cx_fs_dir_bulk(int_p 0, ptr_p 1,
  int_p 2)）；sa_fs_dir_entries_entry（59923，
  n>=5，sa_cx_fs_dir_entries_entry(int_p 0,
  int_p 1, ptr_p 2, ptr_p 3, ptr_p 4)）；
  sa_fs_dir_entries_free（59929，n>=1，
  sa_cx_fs_dir_free(int_p 0)，与
  sa_fs_dir_entry_free 同臂）；
  sa_fs_dir_entries_len（59918，n>=1，
  sa_cx_fs_dir_entries_len(int_p 0)）；
  sa_fs_dir_entry_file_name_len（59945，n>=1，
  sa_cx_fs_dir_entry_field(int_p 0, 0)，与
  sa_fs_dir_entry_name_len 同臂）；
  sa_fs_dir_entry_file_name_ptr（59939，n>=1，
  sa_cx_fs_dir_entry_name_ptr(int_p 0)，与
  sa_fs_dir_entry_name_ptr 同臂）；
  sa_fs_dir_entry_free（59929，n>=1，
  sa_cx_fs_dir_free(int_p 0))；
  sa_fs_dir_entry_ino（59955，n>=1，
  sa_cx_fs_dir_entry_field(int_p 0, 2)）；
  sa_fs_dir_entry_kind（59950，n>=1，
  sa_cx_fs_dir_entry_field(int_p 0, 1)）；
  sa_fs_dir_entry_name_len（59944，n>=1，
  sa_cx_fs_dir_entry_field(int_p 0, 0))。
- helper 面：6 个 helper 全已登记（Bk 标签
  sa_cx_fs_dir_free 4247、sa_cx_fs_dir_entries_len
  4251、sa_cx_fs_dir_entries_entry/
  sa_cx_fs_dir_entry_name_ptr 4252、
  sa_cx_fs_dir_entry_field/sa_cx_fs_dir_bulk
  4253 行；fam 声明 5230-5234 行、refs
  5458-5470 行），helper closure 由既有 fs 族
  承载（10 名同在 fs_externs 2272 行起，
  2361-2371 行），无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198 行起），亦不在 stream145_override_externs
  （16770 行起）——逐名全文件带引号出现恰 3 处
  （core_externs/族名单/emit_core），登记臂只作用于
  默认模式记账，provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-190 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_fs_dir_entries_bulk
`faad2b6c5c0ecea43f818e10e818dea8` 39265B、
sa_fs_dir_entries_entry
`adddc9fb6e24070d44441f79d89fe706` 62860B、
sa_fs_dir_entries_free
`4f6d4d0c4797ea13583a7b942bb7fc8e` 27183B、
sa_fs_dir_entries_len
`db6b1feeffd1c931db1fd0f4fde03867` 26969B、
sa_fs_dir_entry_file_name_len
`ec95d4d075a3f4419c8d9397576120c2` 27242B、
sa_fs_dir_entry_file_name_ptr
`78e811b03cedce1781688b9b74d1e1b5` 38204B、
sa_fs_dir_entry_free
`f51979071458475c829dcaf9c35504ac` 27177B、
sa_fs_dir_entry_ino
`52c30c74ebc362a6171f6008033ea656` 27212B、
sa_fs_dir_entry_kind
`811eb3408c7eb5b4520744764dd22519` 27215B、
sa_fs_dir_entry_name_len
`7e869e2386ab00c44cd41462389c09d8` 27227B。
10 名合源 aligned769/uncovered1（仅
sa_fs_dir_entries_bulk 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 68338B md5
`0c13daa798858920c02bf100441e5adc`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-190 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_fs_dir_buffer_len
   臂后加 10 臂（guard 镜像 emit_core，10 名单
   helper value、无空引用、无条件引用、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist191 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard3/5/1/1/1/1/1/1/1/1）。
4. registry：change_log229->230（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂658->668、
无臂残余559->549。单次测试上限 10 分钟，分段跑。

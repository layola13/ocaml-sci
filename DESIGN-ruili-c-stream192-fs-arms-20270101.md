# DESIGN ruili-c 段192 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段192，
不开下一段。自盘点定族：按 residual 字母序承段191
sa_fs_dir_entry_name_len 之后取接下来 10 名。基线头
`fce97e5`（段191 RESULT，登记臂668、无臂残余549、
suite3043 分段3042过1红 core_http_client_sse loopback
基线复现判环境性、478 mismatch0 有效 match348/
timeout7、change_log230、hello md5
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
staging 只落树内 `.tmp/stream192/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-191：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
668 名（简单臂657 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16480 行）；**core 名无登记臂
549 名**（1217-668），与段191 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_fs_dir_entry_name_len 之后）——
sa_fs_dir_entry_name_ptr、sa_fs_fchown、
sa_fs_file_close、sa_fs_file_create、sa_fs_file_flush、
sa_fs_file_open、sa_fs_file_read、sa_fs_file_read_exact、
sa_fs_file_seek、sa_fs_file_sync
（core_externs 1090/1117/1001/1000/1006/999/1002/
1003/1010/1007 行），无一已登记；其后首名
sa_fs_file_sync_data。形状：9 名单 helper
Some([helper],false)（9 个 helper 各一名：
sa_cx_fs_dir_entry_name_ptr、sa_cx_fs_fchown、
sa_cx_fs_file_close、sa_cx_fs_file_create、
sa_cx_fs_file_open、sa_cx_fs_file_read、
sa_cx_fs_file_read_exact、sa_cx_fs_file_seek、
sa_cx_fs_file_sync）、1 名空引用 Some([],false)
（sa_fs_file_flush 常量 "0" 体、无 helper 调用，
先例段181 sa_coop_finish/段185 空臂；段181
hypot/log2 教训下以 minim byte-identical 实测为准，
空臂若丢定义致 C 损坏则改 Some([helper],false)
并明示）、无双 helper、无 status 臂、无条件引用
（逐名现读 emit_core 镜像：参数形只有 int_p/ptr_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）。

## 消费者盘点（10 名）

- emit_core 臂：sa_fs_dir_entry_name_ptr（59977，
  n>=1，sa_cx_fs_dir_entry_name_ptr(int_p 0)，与
  sa_fs_dir_entry_file_name_ptr 同臂）；
  sa_fs_fchown（60106，n>=5，
  sa_cx_fs_fchown(int_p 0..4)）；
  sa_fs_file_close（59539，n>=1，
  sa_cx_fs_file_close(int_p 0))；
  sa_fs_file_create（59534，n>=2，
  sa_cx_fs_file_create(ptr_p 0, int_p 1))；
  sa_fs_file_flush（59556，n>=1，常量 "0")；
  sa_fs_file_open（59529，n>=3，
  sa_cx_fs_file_open(ptr_p 0, int_p 1, int_p 2))；
  sa_fs_file_read（59541，n>=3，
  sa_cx_fs_file_read(int_p 0, ptr_p 1, int_p 2))；
  sa_fs_file_read_exact（59546，n>=3，
  sa_cx_fs_file_read_exact(int_p 0, ptr_p 1,
  int_p 2))；sa_fs_file_seek（59564，n>=3，
  sa_cx_fs_file_seek(int_p 0, int_p 1, int_p 2))；
  sa_fs_file_sync（59557，n>=1，
  sa_cx_fs_file_sync(int_p 0)，与
  sa_fs_file_sync_data 同臂）。
- helper 面：9 个 helper 全已登记（Bk 标签
  sa_cx_fs_file_open/create/close 4220-4221、
  read/read_exact/sync 4222-4224、seek 4226、
  dir_entry_name_ptr 4252、fchown 4263 行；fam
  声明 5213-5217/5233/5236 行、refs
  5408-5419/5468/5477 行），helper closure 由既有
  fs 族承载（10 名同在 fs_externs 2272 行起，
  2274-2285/2365/2392 行），无需新 helper、
  无新表面。
- provider 面：9 名不在 stream145_provider_externs
  （198 行起）亦不在 stream145_override_externs
  （16808 行起）——逐名全文件带引号出现恰 3 处
  （core_externs/族名单/emit_core）；sa_fs_file_sync
  在 override 名单（16811 行、emit_provider_override
  16836 行 sa_cx_prov_file_sync），带引号出现 5 处：
  登记臂只作用于默认模式记账，provider 字节不变
  （478 语料 diffs0 + minim byte-identical 核）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-191 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_fs_dir_entry_name_ptr
`f28086db0eaafd2fae729f386f607e32` 38189B、
sa_fs_fchown
`36820dd34642287bc80f8afec2358e8c` 27945B、
sa_fs_file_close
`3dac6e9ee907bb7593fa41498a0ff0dd` 28131B、
sa_fs_file_create
`939c1b5e53388e863393efd3bf7ab6bc` 46401B、
sa_fs_file_flush
`acdfa3e002c873dc0a8970408d83b282` 26185B、
sa_fs_file_open
`e231a9939e67c5a11eaa4c880fde08fe` 48866B、
sa_fs_file_read
`f08977d9f9f6c8a0d9884b264a5d37f7` 43558B、
sa_fs_file_read_exact
`696b2f79156e4c610558324cae50f642` 43098B、
sa_fs_file_seek
`c231c5db5e526915fe13a06ffea4ce3d` 27800B、
sa_fs_file_sync
`51ae7288f3c7d1eafc586366dca58afb` 26933B。
10 名合源 aligned769/uncovered1（仅
sa_fs_dir_entry_name_ptr 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 67062B md5
`4638ccd95e7de137c3186be4bb5697e2`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-191 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_fs_dir_entry_name_len
   臂后加 10 臂（guard 镜像 emit_core，9 名单
   helper value、1 名空引用、无条件引用、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist192 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/5/1/2/1/3/3/3/3/1）。
4. registry：change_log230->231（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂668->678、
无臂残余549->539。单次测试上限 10 分钟，分段跑。

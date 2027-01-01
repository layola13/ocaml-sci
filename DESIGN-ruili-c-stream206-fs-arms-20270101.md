# DESIGN ruili-c 段206 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay112425
派段206（残余字母序承 sa_std_fs_file_write_all_at 起
10名）；段205已完工推回读（头
b17542e9df27b09c4bb74ca5f97a233bf84f3353、登记臂808、
无臂残余409、suite3141分段全绿、478 mismatch0
有效match348/timeout7、change_log244、生成C
byte-identical），其后首名
sa_std_fs_file_write_all_at。本轮只收段206，不开
下一段，不发 relay（watch 负责汇报），不改
processed.json/memory。
基线头 `b17542e`（段205 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream206/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-205：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
808 名（简单臂791 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17082 行）；**core 名无登记臂
409 名**（1217-808），与段205 RESULT 残余读数一致，
首名 sa_std_fs_file_write_all_at 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_fs_file_write_all_at 起，跳过已登记特殊/条件/
三引用臂）——
sa_std_fs_file_write_all_at、sa_std_fs_file_write_at、
sa_std_fs_len、sa_std_fs_metadata、
sa_std_fs_metadata_free、sa_std_fs_metadata_json、
sa_std_fs_open_create_excl、sa_std_fs_open_options、
sa_std_fs_open_read、sa_std_fs_open_write
（core_externs 1030/1029/1032/1078/1080/1079/1023/
1022/1020/1021 行），无一已登记；其后首名
sa_std_fs_read_dir_entries。
形状：10 名全单 helper Some([helper],false)
（file_write_all_at 经 sa_cx_fs_std_file_write_all_at、
file_write_at 经 sa_cx_fs_std_file_write_at、
fs_len 经 sa_cx_fs_std_len、
fs_metadata 经 sa_cx_fs_std_metadata、
fs_metadata_free 经 sa_cx_fs_meta_free、
fs_metadata_json 经 sa_cx_fs_std_metadata、
fs_open_create_excl 经 sa_cx_fs_open_create_excl、
fs_open_options 经 sa_cx_fs_open_options、
fs_open_read 经 sa_cx_fs_open_read、
fs_open_write 经 sa_cx_fs_open_write）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_fs_file_write_all_at（60276，
  n>=4，sa_cx_fs_std_file_write_all_at(int_p 0,
  ptr_p 1, int_p 2, int_p 3)）；
  sa_std_fs_file_write_at（60269，n>=4，
  sa_cx_fs_std_file_write_at(int_p 0, ptr_p 1,
  int_p 2, int_p 3, out)，out=n>=5?ptr_p 4:(void *)1）；
  sa_std_fs_len（60288，n>=3，
  sa_cx_fs_std_len(ptr_p 0, int_p 1, int_p 2)）；
  sa_std_fs_metadata（60536，n>=3，
  sa_cx_fs_std_metadata(ptr_p 0, int_p 1, 0, ptr_p 2)）；
  sa_std_fs_metadata_free（60532，n>=1，与
  sa_fs_metadata_free 共臂，
  sa_cx_fs_meta_free(int_p 0)）；
  sa_std_fs_metadata_json（60541，n>=3，
  sa_cx_fs_std_metadata(ptr_p 0, int_p 1, 1, ptr_p 2)）；
  sa_std_fs_open_create_excl（60234，n>=3，
  sa_cx_fs_open_create_excl(ptr_p 0, int_p 1,
  ptr_p 2)）；
  sa_std_fs_open_options（60227，n>=6，
  sa_cx_fs_open_options(ptr_p 0, int_p 1, int_p 2,
  int_p 3, int_p 4, ptr_p 5)）；
  sa_std_fs_open_read（60217，n>=3，
  sa_cx_fs_open_read(ptr_p 0, int_p 1, ptr_p 2)）；
  sa_std_fs_open_write（60222，n>=4，
  sa_cx_fs_open_write(ptr_p 0, int_p 1, int_p 2,
  ptr_p 3)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_fs_open_read/write/options/create_excl
  4226-4228、sa_cx_fs_std_file_write_at/
  write_all_at 4231、sa_cx_fs_std_len 4232、
  sa_cx_fs_meta_free 4240、sa_cx_fs_std_metadata
  4249 行；fs helper 声明 5217-5218/5220-5221/
  5225/5232 行、refs 5420-5423/5429-5430/5432/
  5444/5463 行），helper closure 由既有
  probe_externs 承载，无需新 helper、无新表面。
- provider 面：9 名不在 stream145_provider_externs
  亦不在 stream145_override_externs（17411 行起），
  逐名带引号出现恰 3 处（core_externs/probe_externs/
  emit_core）；sa_std_fs_open_options 在 override
  名单（17412 行，emit_provider_override 17430 行
  sa_cx_prov_open_options），带引号 5 处。override
  仅 provider 模式生效（stream145_provider_active
  门），默认/single 路径走 core mirror；已有先例
  12 名 override 名带 core_batch_refs 登记臂
  （段205 file_seek 后计），本名同形登记，
  默认字节不变由 minim/478 实测。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-205 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_std_fs_file_write_all_at
`391016931f62fb407ef7b7d5cd527dbd` 47248B、
sa_std_fs_file_write_at
`00a2188056f9930d0042eba215dc42d4` 54851B、
sa_std_fs_len
`1c3903014367d71143a9f382e19c8733` 54567B、
sa_std_fs_metadata
`1bea4f2a89a79e9f1dd4aef280c88918` 60718B、
sa_std_fs_metadata_free
`ef561ae94eb384bf347b546940d809d6` 27121B、
sa_std_fs_metadata_json
`aa0920649aa60b78080d8a1df04c97cd` 60733B、
sa_std_fs_open_create_excl
`7e397b2bd8865997c9012dcdfe45a059` 57895B、
sa_std_fs_open_options
`4ccf46534257ba05930396170cdf9526` 58337B、
sa_std_fs_open_read
`309382adeba29ddb8511d456689fc3a7` 56484B、
sa_std_fs_open_write
`5da8c27527329d9311e933637166184b` 56688B。
10 名合源 aligned769/uncovered1（仅
sa_std_fs_file_write_all_at 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 74504B md5
`891051fefe41602c9feb100b1632293f`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-205 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_fs_file_write 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist206 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/4/3/3/1/3/3/6/3/4）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log244->245（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂808->818、
无臂残余409->399。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

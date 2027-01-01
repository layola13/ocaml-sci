# DESIGN ruili-c 段194 watch/write/io 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段193 已完工）。本轮只收段194，
不开下一段。自盘点定族：按 residual 字母序承段193
sa_fs_set_times_ms 之后取接下来 10 名。基线头
`fde508d`（段193 RESULT，登记臂688、无臂残余529、
suite3057 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log232、hello md5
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
staging 只落树内 `.tmp/stream194/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-193：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
688 名（简单臂677 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16557 行）；**core 名无登记臂
529 名**（1217-688），与段193 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_fs_watch_add 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）——
sa_fs_watch_add、sa_fs_watch_close、
sa_fs_watch_create、sa_fs_watch_next、
sa_fs_watch_poll、sa_fs_watch_remove、
sa_fs_write_file、sa_fs_write_file_base64、
sa_io_buffer_data、sa_io_buffer_free
（core_externs 1121/1125/1120/1124/1123/1122/
1018/1019/884/886 行），无一已登记；其后首名
sa_io_buffer_len。形状：5 名单 helper
Some([helper],false)（sa_fs_watch_create 经
sa_cx_fs_watch_create、sa_fs_write_file 经
sa_cx_fs_write_file、sa_fs_write_file_base64 经
sa_cx_fs_write_file_b64、sa_io_buffer_data 经
sa_fmt_data、sa_io_buffer_free 经 sa_fmt_free）；
5 名 watch 空引用 Some([],false)
（sa_fs_watch_add/close/next/poll/remove：
emit_core 同臂常量体 `"8"`、无 guard、无 helper
引用，guard 镜像为 n>=0，仿 sa_coop_finish
空臂先例）；无 status=true（无 sa_fr 真状态）、
无双 helper、无条件引用（参数形只有 int_p/ptr_p
纯铸型与 p 0 铸型，无 float_p，故无 sa_f64
条件引用形）。空臂若致生成 C 损坏则改 Some
引用并明示（仿段185/192 先例），以实测
byte-identical 为准。

## 消费者盘点（10 名）

- emit_core 臂：sa_fs_watch_create（60190，
  n>=1，sa_cx_fs_watch_create(ptr_p 0)）；
  sa_fs_watch_add / sa_fs_watch_remove（60195）、
  sa_fs_watch_poll / sa_fs_watch_next（60196）、
  sa_fs_watch_close（60197）同臂无 guard
  `Some ([], "8")`；sa_fs_write_file（59682，
  n>=4，sa_cx_fs_write_file(ptr_p 0, int_p 1,
  ptr_p 2, int_p 3)）；sa_fs_write_file_base64
  （59687，n>=4，sa_cx_fs_write_file_b64 同形）；
  sa_io_buffer_data（59293，n>=1，与
  sa_time_buffer_data 同臂
  sa_fmt_data((uint64_t)p 0)）；sa_io_buffer_free
  （59297，n>=1，sa_fmt_free((uint64_t)p 0)）。
- helper 面：5 个 helper 全已登记（Bk 标签
  sa_cx_fs_write_file/write_file_b64 4236、
  sa_cx_fs_watch_create 4265、sa_fmt_data 3557、
  sa_fmt_free 3558 行；fam 声明 4892/4894/
  5223-5224/5238 行、refs 4910/4914/5438-5439/
  5481 行），helper closure 由既有 fs/io 族承载
  （watch/write 8 名同在 fs_externs 2272 行起，
  2293-2294/2395-2400 行；io 两名在 io 族名单
  2150/2152 行），无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（16886 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-193 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。watch/write
8 名同形 aligned769/families13/declared434/
named453/unnamed316/ref_edges6935；io 两名同形
aligned300/families11/declared160/named176/
unnamed124/ref_edges926。C md5：
sa_fs_watch_add
`a173314363cffd7cd943c67f74da0e1f` 26133B、
sa_fs_watch_close
`92d81d44034884a9852ef8899228b5cb` 26139B、
sa_fs_watch_create
`5f7773836f68bc37d577e126b2c8ca68` 53052B、
sa_fs_watch_next
`0d0f7bec7c0ac7bf33db95447093ccaf` 26136B、
sa_fs_watch_poll
`f33bdcc6a8b03ea4d1e2e39add78ee6b` 26136B、
sa_fs_watch_remove
`cc59eeb150bddef97412fb9680d4a11d` 26142B、
sa_fs_write_file
`78a176d700d208cff096eab27cf70405` 48074B、
sa_fs_write_file_base64
`2b386f715f1443e507c29a240957db17` 49725B、
sa_io_buffer_data
`e20473673de608c2a352d1307274d2c7` 22755B、
sa_io_buffer_free
`47202c28f7bd7c505ddbbfbe397f23e3` 19763B。
10 名合源 aligned841/uncovered1（仅
sa_fs_watch_add 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared449/
named468/unnamed373/ref_edges7069，
C 72771B md5
`eeb0ea1d7d0b2872c3d117d2e22b4af4`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-193 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_fs_set_times_ms 臂后加
   10 臂（guard 镜像 emit_core，5 名单 helper
   value、5 名 watch 空引用 n>=0、无 status、
   无条件引用），lib/emit_c.ml 一文件。
3. pin：blocklist194 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard0/0/1/0/0/0/4/4/1/1，n>=0 五名以
   0 参/1 参均登记核）。如有旧 pin 源含
   本批名致计数漂移，明示并同步（仿段192
   blocklist111）。
4. registry：change_log232->233（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂688->698、
无臂残余529->519。单次测试上限 10 分钟，分段跑。

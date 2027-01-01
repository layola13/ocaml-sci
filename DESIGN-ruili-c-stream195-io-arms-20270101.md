# DESIGN ruili-c 段195 io 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段194 已完工）。本轮只收段195，
不开下一段。自盘点定族：按 residual 字母序承段194
sa_io_buffer_free 之后取接下来 10 名。基线头
`3224a8e`（段194 RESULT，登记臂698、无臂残余519、
suite3064 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log233、hello md5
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
staging 只落树内 `.tmp/stream195/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-194：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
698 名（简单臂687 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16591 行）；**core 名无登记臂
519 名**（1217-698），与段194 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_io_buffer_len 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）——
sa_io_buffer_len、sa_io_close、sa_io_flush、
sa_io_read_exact、sa_io_read_line、sa_io_stderr、
sa_io_stdin、sa_io_stdout、sa_io_write、
sa_io_write_all
（core_externs 885/887/888/882/883/878/876/877/
879/880 行），无一已登记；其后首名
sa_io_writev_all。形状：6 名单 helper
Some([helper],false)（sa_io_buffer_len 经
sa_fmt_len、sa_io_close 经 sa_cx_io_i63、
sa_io_read_exact 经 sa_cx_io_read_exact、
sa_io_read_line 经 sa_cx_io_read_line、
sa_io_write/sa_io_write_all 经 sa_cx_io_write）；
4 名空引用 Some([],false)
（sa_io_flush/sa_io_stderr/sa_io_stdin/
sa_io_stdout：emit_core 同臂常量体
`"0"`/`"3"`/`"1"`/`"2"`、guard n>=0、
无 helper 引用，仿 sa_coop_finish 空臂先例）；
无 status=true（无 sa_fr 真状态）、
无双 helper、无条件引用（参数形只有 int_p/ptr_p
纯铸型与 p 0 铸型，无 float_p，故无 sa_f64
条件引用形）。空臂若致生成 C 损坏则改 Some
引用并明示（仿段185/192 先例），以实测
byte-identical 为准。

## 消费者盘点（10 名）

- emit_core 臂：sa_io_buffer_len（59329，
  n>=1，与 sa_time_buffer_len 同臂
  sa_fmt_len((uint64_t)p 0)）；sa_io_close
  （59336，n>=1，sa_cx_io_i63(int_p 0) 两次
  比较形）；sa_io_flush（59342，n>=0
  `Some ([], "0")`）；sa_io_read_exact（59317，
  n>=3，sa_cx_io_read_exact(int_p 0, ptr_p 1,
  int_p 2)）；sa_io_read_line（59322，n>=3，
  sa_cx_io_read_line 同形）；sa_io_stderr
  （59301，n>=0 `Some ([], "3")`）；sa_io_stdin
  （59299，n>=0 `Some ([], "1")`）；sa_io_stdout
  （59300，n>=0 `Some ([], "2")`）；sa_io_write
  （59302，n>=4，sa_cx_io_write(int_p 0, ptr_p 1,
  int_p 2, ptr_p 3, 0)）；sa_io_write_all
  （59307，n>=3，sa_cx_io_write(int_p 0, ptr_p 1,
  int_p 2, (void *)0, 1)）。
- helper 面：5 个 helper 全已登记（Bk 标签
  sa_fmt_len 3558、sa_cx_io_i63 3841、
  sa_cx_io_write 3842、sa_cx_io_read_exact 3843、
  sa_cx_io_read_line 3844 行；fam 声明 4893/
  5980-5982 行、refs 4912/5991/5993/5995-5996
  行），helper closure 由既有 io 族承载
  （10 名同在 io_time_externs 2142 行起，
  2142-2154 行），无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（16920 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-194 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。10 名同形
aligned300/families11/declared160/named176/
unnamed124/ref_edges926。C md5：
sa_io_buffer_len
`dd96941d0c5006e6324f7a7c7e0d0c39` 13502B、
sa_io_close
`900285ed239b8d5a885c53b496381e90` 12086B、
sa_io_flush
`d665f0c1dc507a36cc8586682bc3c2f2` 11714B、
sa_io_read_exact
`8074bbe2ac9cda874c5c0f8d63731c31` 27747B、
sa_io_read_line
`b0a787e1ab9886fa77640c006518c8a7` 40684B、
sa_io_stderr
`bc3537c3ff4927675f3f8ff14c550e14` 11717B、
sa_io_stdin
`d65be4ebeb284c53f685043726be2540` 11714B、
sa_io_stdout
`4c468cdec6751e3f0d515bb7cb3e68e9` 11717B、
sa_io_write
`bb668596220f8b59b35c0cf579df865e` 40582B、
sa_io_write_all
`37fa97c16674fcccef398839f167e26d` 40516B。
10 名合源 aligned300/uncovered1（仅
sa_io_buffer_len 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families11/declared160/
named176/unnamed124/ref_edges926，
C 46936B md5
`2052b9932beb22c8f7e9d2772e0f78ea`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-194 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_io_buffer_free 臂后加
   10 臂（guard 镜像 emit_core，6 名单 helper
   value、4 名空引用 n>=0、无 status、
   无条件引用），lib/emit_c.ml 一文件。
3. pin：blocklist195 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/1/0/3/3/0/0/0/4/3，n>=0 四名以
   0 参/1 参均登记核）。如有旧 pin 源含
   本批名致计数漂移，明示并同步（仿段192
   blocklist111）。
4. registry：change_log233->234（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂698->708、
无臂残余519->509。单次测试上限 10 分钟，分段跑。

# DESIGN ruili-c 段181 sa_coop/deno/js/math 12 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段181
（合并 SPEC181-184 四小族共12名），不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg181/SPEC181.md`
至 `seg184/SPEC184.md`（规格基线 96728b8/臂488/残余729，
行号现读复核，数字按段180后口径）。基线头 `a1d3b1a`
（段180 RESULT，登记臂555、无臂残余662名、
suite2966/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log219、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待 watch 核推回读汇报。
staging 只落树内 `.tmp/stream181/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-180：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
555 名（简单臂545 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16075 行）；**core 名无登记臂 662 名**
（1217-555），与段180 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：合并四小族全12名——sa_coop_* 全3名
finish/run_main/take_result（core_externs 967-969 行）、
sa_deno_* 全3名 atob/btoa/random_uuid（909-911 行）、
sa_js_* 全3名 make_callback/callback_poll/value_release
（917-919 行）、sa_math_* 全3名 hypot/log2/random
（365、912 行），无一已登记、不留半族。注：coop_finish
共臂同族外3名（sa_task_deadlock_guard_arm/sa_task_yield/
sa_thread_yield_now）同在残余，本段只登记
sa_coop_finish 一名，不混入其余。形状：单值
Some([],...)、无 status 臂，与段165-180 同形；
finish 为空引用臂 Some([],false)（常量 "0"，先例
sa_net_tcp_stream_flush 空臂）；hypot/log2 为
Some(["sa_f64"],false)（libm sqrt/log 经 float_p/sa_f64，
规格原拟空臂实测删 sa_f64 定义 -86B 且生成 C 仍调用
sa_f64 而损坏，故登记 sa_f64 引用保字节不变），
其余9名单 helper value。

## 消费者盘点（12 名）

- emit_core 臂：coop_finish（58923-58925，guard n>=0，
  常量 "0"，与 task/thread 3名共臂）、take_result
  （59046，n>=1，sa_cx_tk_coop_take_result(ptr_p 0)）、
  run_main（59051，n>=2，sa_cx_tk_run_entry(u64_p 0,
  u64_p 1)）；deno btoa（58860，n>=2，
  sa_cx_js_btoa(ptr_p 0, int_p 1)）、atob（58864，n>=2，
  sa_cx_js_atob(ptr_p 0, int_p 1)）、random_uuid
  （58868，n>=0，sa_cx_js_uuid()）；js make_callback
  （58886，n>=1，sa_cx_js_make_callback(u64_p 0)）、
  callback_poll（58889，n>=3，
  sa_cx_js_callback_poll(ptr_p 0, ptr_p 1, ptr_p 2)）、
  value_release（58894，n>=1，
  sa_cx_js_value_release(u64_p 0)）；math hypot
  （56841，n>=2，prelude 两行 sa_x/sa_y double 声明，
  体 sqrt(sa_x*sa_x+sa_y*sa_y)，解释器算法非 libm
  hypot）、log2（56847，n>=1，log(float_p 0)/log(2.0)）、
  random（58870，n>=0，sa_cx_js_random()）；与
  SPEC181-184 guard/helper/参数形现读一致（规格行号
  96728b8 口径，当前基线如上）。
- helper 面：9 个 helper 全已登记（js 族 Bk_func
  3849-3857 行、tk 族 4398 行；fam_refs js 7670-7699
  与 tk 6031-6032/6105-6106 行），helper closure 由
  既有 js/tk 族承载（deno/js/math_random 同在
  js_externs 2174-2184 行、coop 同在 tk 名单
  2231-2233 行），无需新 helper、无新表面。
- provider 面：12 名不在 stream145_provider_externs
  （198-210 行），亦不在 stream145_override_externs
  （16404-16414 行），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 12 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-180 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。coop 3名同形
aligned413/families12/declared226/named270/unnamed143/
ref_edges2440；deno/js/math_random 7名同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921；math hypot/log2 同形
aligned227/families10/declared143/named159/unnamed68/
ref_edges787。C md5：coop_finish
`83cff053805b9b84421cc86613ceacda` 16456B、take_result
`e7650199d68d7e243d1f3fd8cb1f7172` 42020B、run_main
`c1f54cc73c39819d03fbfe73187befd2` 16791B、deno_btoa
`d01a94c17db0735132f961c90cd08eca` 30774B、deno_atob
`450d54bbea7c8d34fb420b1f092b7936` 31016B、
deno_random_uuid `b7bf8df8337bedb8dd5bf5d17bb440d5`
29195B、js_make_callback
`cf9e7398c675b94930dec0b9d429f859` 9979B、
js_callback_poll `7cca4668bd76dded2cd6ad5254a3caac`
36639B、js_value_release
`8ccb9f4507dbcae7de8bdc2ba767a4ff` 9890B、math_hypot
`8d4e5851c2a092a598d69bf2ec12df33` 8933B、math_log2
`f79fc95c309dae6c896f47021232baf0` 8793B、math_random
`f3da5891ef8eec6d5ea54162d6034546` 9778B。12 名合源
aligned442/uncovered1（仅 coop_finish 一条 untagged：
12 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 12 冒称）/families13/declared249/
named293/unnamed149/ref_edges2569，C 54689B md5
`c1a84285f45d4d025f7c4eaf2db481fd`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-180 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_pidfd 臂后加 12 臂
   （guard 镜像 emit_core，finish 空引用臂、hypot/log2
   sa_f64 引用臂、其余单 helper value、无 status），
   lib/emit_c.ml
   一文件。
3. pin：blocklist181 7 检（merged12_family_covers/
   merged12_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard0 的 finish/random_uuid/random 以 0 参登记、
   1 参仍登记核；其余 guard1/2/3 同段180 形）。
4. registry：change_log219->220（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂555->567、无臂残余662->650。
单次测试上限 10 分钟，分段跑。

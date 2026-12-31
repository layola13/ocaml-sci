# DESIGN ruili-c 段185 url/os/pthread/ee/fd 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段185
（合并 SPEC207-216 十小族共10名），不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg207/SPEC207.md`
至 `seg216/SPEC216.md`（规格基线 96728b8/臂488/残余729，
行号现读复核，数字按段184后口径）。基线头 `2941231`
（段184 RESULT，登记臂598、无臂残余619名、
suite2994 分段全绿、478 mismatch0 有效
match348/timeout7、change_log223、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 87G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c。
staging 只落树内 `.tmp/stream185/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-184：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
598 名（简单臂588 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16209 行）；**core 名无登记臂 619 名**
（1217-598），与段184 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：合并十小族全10名——
sa_std_url_parse（core_externs 358 行）、
os_user_info（844 行）、pthread_spawn_detached
（978 行）、ee_emit（916 行）、ee_max_listeners
（914 行）、ee_new（913 行）、ee_on（915 行）、
fd_close（1604 行）、fd_open（1604 行）、
fd_read（1604 行），
无一已登记、不留半族（ee 全4名、fd 全3名收官）。
形状：单值 Some([],...)、
无 status 臂，与段165-184 同形；6 名单 helper
引用臂，4 名空引用臂（ee_max_listeners 常数
"10" 体、fd 三名解释器常数 0/3/3 体，均无
helper 调用，段183 host_is_bun/test_fallible
空引用先例；段181 hypot/log2 教训下仍逐名核
C md5，空臂若丢定义致 C 损坏则改
Some([helper],false) 并明示，偏差如实登记
不 silently 改）。规格偏差一处（实施实测登记）：
SPEC210 ee_emit 臂形记 Some([sa_cx_js_ee_emit],
false)，但 emit_core 体为 float_p 3，非 F64/F32
参时体调用 sa_f64，规格臂漏该引用——照规格臂
实测 ee_emit minim C -86B（13612->13526，
sa_f64 定义被丢而体仍调用，C 损坏，段181
hypot/log2 同形），故臂改条件引用
（参3 非 F64/F32 时加 sa_f64，仿 sa_fmt 臂
15192 形）Some([...; sa_cx_js_ee_emit],false)
并明示。其余九名 guard/helper/参数形与规格
全合，仅行号随段173-184 登记臂增行而移。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_url_parse（56931，n>=12，
  sa_cx_url_parse(ptr_p 0, int_p 1, ptr_p 2,
  u64_p 3, ptr_p 4, ptr_p 5, u64_p 6, ptr_p 7,
  ptr_p 8, u64_p 9, ptr_p 10, ptr_p 11)）；
  os_user_info（58907，n>=0，sa_cx_os_user_info()）；
  pthread_spawn_detached（59190，n>=2，
  sa_cx_tk_pthread_detached(u64_p 0, u64_p 1)）；
  ee_emit（59015，n>=4，sa_cx_js_ee_emit(u64_p 0,
  ptr_p 1, int_p 2, float_p 3)）；ee_max_listeners
  （59008，n>=0，常数 "10"，无 helper）；ee_new
  （59006，n>=0，sa_cx_js_ee_new()）；ee_on
  （59010，n>=4，sa_cx_js_ee_on(u64_p 0, ptr_p 1,
  int_p 2, u64_p 3)）；fd_open/fd_read 合臂
  （56887，n>=0，prelude 逐参 (void)p_i、体 "3"）；
  fd_close（56891，n>=0，prelude 同、体 "0"）；
  与 SPEC207-216 guard/helper/参数形现读一致。
- helper 面：6 个 helper 全已登记（Bk 标签
  core2 3547、env 3661、task 4403、js 3855-3856
  行；fam 声明/refs core2 6623-6624/6671、
  env 6302/6351、task 6034/6114、js 7674-7675/
  7694-7696 行），helper closure 由既有
  core2/env/task/js 族承载（url_parse 同在
  core2_externs 2906 行、os_user_info 同在
  env_externs 2111 行、pthread_spawn_detached
  同在 task_externs 2242 行、ee 四名同在
  js_externs 2178-2181 行；fd 三名无 helper、
  无第二名单），无需新 helper、无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198-211 行），亦不在 stream145_override_externs
  （16538 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-184 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。url_parse
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059；os_user_info
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093；pthread_spawn_detached
aligned413/families12/declared226/named270/unnamed143/
ref_edges2440；ee_emit/ee_max_listeners/ee_new/ee_on
4名同形 aligned256/families12/declared168/named184/
unnamed72/ref_edges921；fd_close/fd_open/fd_read
3名同形 aligned226/families10/declared143/named159/
unnamed67/ref_edges787。C md5：url_parse
`8a3d2227e23d6e42a8e73b4ee00c8851` 42187B、
os_user_info `fe01bceefe1cbfad5340f3f62560e0ca`
12607B、pthread_spawn_detached
`601c551da76eafb4d751f3734193f1be` 18243B、
ee_emit `1560062da05942b9b85bed75ca26bb74`
13612B、ee_max_listeners
`b86034ec8a6947cfce29670c985624a1` 9061B、
ee_new `546b69347f7460d2adcfa4560ee55988`
10037B、ee_on `121e7a6db7a3f95235955debbcedc969`
13098B、fd_close `199ba55d4219aeaf193dea94d9056683`
8465B、fd_open `124ff957fa4a869bd2c817bbb44d319d`
8462B、fd_read `a676f98bcac408f25ef29d98f90886ca`
8462B。10 名合源 aligned566/uncovered1（仅
sa_std_url_parse 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared347/
named391/unnamed175/ref_edges3142，C 61244B md5
`4a82d8c422f2f15d15301032cab9f586`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-184 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs ui_username 臂后加 10 臂
   （guard 镜像 emit_core，5 名单 helper value、
   ee_emit helper+条件 sa_f64 引用、4 名空引用、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist185 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard12/0/2/4/0/0/4/0/0/0；guard0 六名以
   0 参/1 参均登记核）。
4. registry：change_log223->224（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback / core_pty
flake 基线复现不算回归）、登记臂598->608、
无臂残余619->609。单次测试上限 10 分钟，分段跑。

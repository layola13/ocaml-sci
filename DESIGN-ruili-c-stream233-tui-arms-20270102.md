# DESIGN ruili-c 段233 tui 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段232已完工推回读（头
ac5af1f067ca07e3a0474d0908ed38373106db28、登记臂1078、
无臂残余139、suite3330分段3330过/0红、478 mismatch0
有效 match348/timeout7、change_log271），其后首名
sa_std_tui_flush。本轮只收段233，不开下一段，不发
relay（watch 负责汇报），不改 processed.json/memory。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
基线头 `ac5af1f067ca07e3a0474d0908ed38373106db28`
（段232 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 勿动），磁盘 80G。不碰
held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB；本批 10 名逐名
核不在 held 名单）；47 类型差不碰待 BEAR；默认流式
不切（仍 shadow）；冻结面 bin/main.ml +
lib/compile.ml diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream233/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-232：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs
1217 名（唯一 1217，326-1604 行）；core_batch_refs
登记臂 1078 名（简单臂1061 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-18428 行）；**core 名无登记臂
139 名**（1217-1078；脚本 core-简单臂 156 含特殊/
条件/三引用臂17），与段232 RESULT 残余读数一致，
首名 sa_std_tui_flush 一致。
478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承 sa_std_tui_flush
起，跳过已登记特殊/条件/三引用臂）——
sa_std_tui_flush、sa_std_tui_invalidate、
sa_std_tui_leave、sa_std_tui_poll_event、
sa_std_tui_render、sa_std_tui_resize、
sa_std_tui_set_cell、sa_std_tui_size、
sa_std_tui_supported、sa_std_tui_write_text，
无一已登记、无一 held、无一 override/provider；
其后首名 sa_string_code_point_at。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（render 经 sa_cx_tui_render_arm，只登记本批名）。
形状：10 名全单 helper Some([helper],false)；
guard 镜像 emit_core（flush n>=1、invalidate n>=1、
leave n>=1、poll_event n>=3、render n>=4、
resize n>=3、set_cell n>=7、size n>=3、
supported n>=1、write_text n>=9）；
无条件引用（无 float_p）、无 status=true
（无 sa_fr 真状态）、无空引用。
10 名均不在 stream145_provider_externs /
stream145_override_externs 名单；10 名带引号
出现恰 3 处（core_externs/probe_externs 或 fs 名单/
emit_core）。

## 消费者盘点（10 名）

- emit_core 臂（基线行号）：
  sa_std_tui_flush（63580，n>=1，sa_cx_tui_flush）；
  sa_std_tui_invalidate（63568，n>=1，
  sa_cx_tui_invalidate）；
  sa_std_tui_leave（63556，n>=1，sa_cx_tui_leave）；
  sa_std_tui_poll_event（63586，n>=3，
  sa_cx_tui_poll_event）；
  sa_std_tui_render（63577，n>=4，
  sa_cx_tui_render_arm）；
  sa_std_tui_resize（63559，n>=3，sa_cx_tui_resize）；
  sa_std_tui_set_cell（63571，n>=7，
  sa_cx_tui_set_cell）；
  sa_std_tui_size（63562，n>=3，sa_cx_tui_size）；
  sa_std_tui_supported（63544，n>=1，
  sa_cx_tui_supported）；
  sa_std_tui_write_text（63574，n>=9，
  sa_cx_tui_write_text）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_tui_flush 4467 行、sa_cx_tui_invalidate
  4462 行、sa_cx_tui_leave 4460 行、
  sa_cx_tui_poll_event 4470 行、
  sa_cx_tui_render_arm 4466 行、sa_cx_tui_resize
  4461 行、sa_cx_tui_set_cell 4463 行、
  sa_cx_tui_size 4461 行、sa_cx_tui_supported
  4457 行、sa_cx_tui_write_text 4464 行），
  helper closure 由既有 probe_externs/fs 名单承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  与 stream145_override_externs，带引号出现
  （core_externs/probe或fs名单/emit_core：
  1594/2875/63580、1590/2871/63568、
  1586/2867/63556、1596/2877/63586、
  1593/2874/63577、1587/2868/63559、
  1591/2872/63571、1588/2869/63562、
  1582/2863/63544、1592/2873/63574）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-232 同形）。
- 旧 pin 撞名预查：如 A4 出现计数漂移，明示并同步。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned912/families15/declared498/named517/
unnamed395/ref_edges8050。C md5：
sa_std_tui_flush
`0c41ebf9cc87d43a59ffa9c4d0957687` 34354B、
sa_std_tui_invalidate
`22495d70b5af11a62e956433815ffb63` 31280B、
sa_std_tui_leave
`8e9cb0fbde9082eae95fa25269511d23` 31648B、
sa_std_tui_poll_event
`1f3b74ac9f2a3ff8daa211e89e116b97` 40465B、
sa_std_tui_render
`7eb4439b1e1e4e667ece0c32a11214d5` 61812B、
sa_std_tui_resize
`440a2dc54ee3ff853388066ad1da1727` 32222B、
sa_std_tui_set_cell
`c38bcc60ba1d48fa49c8416dda08e7a2` 32496B、
sa_std_tui_size
`ce94381ea397d28bab9b461463c0cc0a` 57958B、
sa_std_tui_supported
`124485d854769018365dd8a613fa9df0` 56680B、
sa_std_tui_write_text
`1946ed3a024fb1d228011858130da561` 61547B。
10 名合源 aligned912/uncovered1（仅
sa_std_tui_flush 一条 untagged：10 个 body 连续
发射、细块记账只首个落 untagged 条，如实登记不按
10 冒称）/families15/declared498/named517/
unnamed395/ref_edges8050，C 81915B md5
`fb2479108a0f80c403e9f30b5c62f8c0`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-232 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_tui_feed 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist233 7 检（merged10_family_covers/
   merged10_decl_conditional/
   verdict_registration_only/report_fields_byte_eq
   红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent
   3 不变式），先单独跑 pin 核输出再跑全套分段。
   decl_conditional 逐名以 guard-1 参未登记、
   guard 参登记核下界，对照名取本批末名
   sa_std_tui_write_text（生成时勿误取旧段名，
   段212/213/215/223/230/231/232 教训）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log271->272（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂1078->1088、
无臂残余139->129。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。

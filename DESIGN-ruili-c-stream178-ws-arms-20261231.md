# DESIGN ruili-c 段178 sa_std_ws_* 8 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段178，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg178/SPEC178.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段177后口径）。基线头 `56e6c3d`
（段177 RESULT，登记臂534、无臂残余683名、
suite2945/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log216、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream178/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-177：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
534 名（单 helper/空 helper 形 524 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15987 行）；**core 名无登记臂 683 名**
（1217-534），与段177 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_std_ws_*` 无臂全 8 名——accept_key/
frame_build/frame_build_unmasked/unmask/
client_status_json/client_buffer_data/client_buffer_len/
client_buffer_free（core_externs 358-360、412、417、
421、425 行，无一已登记、不留半族）。注：
sa_std_ws_frame_parse 及 ws_client supported/connect/
add_ca_file/recv/send_text/send_binary/ping/close
已有臂（15490-15507 行），不在无臂残余内，本段不混入。
形状：单 helper value、无 prelude、无 status 臂，
与段165-177 同形（emit_core 侧 Some([],...) 单值形）。

## 消费者盘点（8 名）

- emit_core 臂：unmask（56685，guard n>=3，helper
  sa_cx_ws_unmask）、accept_key（56690，n>=5，
  sa_cx_ws_accept_key）、frame_build（56695，n>=8，
  sa_cx_ws_frame_build）、frame_build_unmasked
  （56702，n>=7，共用 sa_cx_ws_frame_build 常量形）、
  client_status_json（56981，n>=1，
  sa_cx_probe_const(4,...)）、client_buffer_data
  （57019，n>=1，sa_cx_probe_data(4,...)）、
  client_buffer_len（57059，n>=1，
  sa_cx_probe_len(4,...)）、client_buffer_free
  （57099，n>=1，sa_cx_probe_free(4,...)）；
  与 SPEC178 guard 3/5/8/7/1/1/1/1 现读一致
  （规格行号 96728b8 口径，当前基线如上）。
- helper 面：7 个 helper 全已登记（Bk_func
  3541/3545 行 ws 三 helper、4026-4028 行 probe
  四 helper；fam_refs 闭包 4934-4935/4955-4959 与
  6620-6623/6660-6668 行），helper closure 由既有
  ws/probe 族承载，无需新 helper、无新表面。
- provider 面：8 名不在 stream145_override_externs
  （16316-16326 行）亦不在 stream145_provider_externs
  （198-210 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 8 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-177 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_std_ws_<名>||false|true` 逐名。前四名
同形 aligned287/families11/declared195/named211/
unnamed76/ref_edges1059；后四名同形 aligned291/
families13/declared202/named219/unnamed72/
ref_edges1029。C md5：accept_key
`b65228cb8d0d7b93d9d7bdcc67feac75` 40641B、frame_build
`ba34ac98eda9af77b3fcebb635172195` 38993B、
frame_build_unmasked `22fb5ebad3dbf0c40093aa5c7664de3f`
38942B、unmask `4ee398ce1a344156d1071e00fff07efb`
28508B、client_status_json
`bddfec63231e7bf9a0c158862bfca2a6` 38982B、
client_buffer_data `e5a32cccd5660ac6087cc679fb95fd6a`
21699B、client_buffer_len
`484949b43dc809165a72319c4d4895c1` 11370B、
client_buffer_free `4618632b77b84163dc4f29228bde9510`
18890B。8 名合源 aligned352/uncovered1（仅
accept_key 一条 untagged：8 个 body 连续发射、
细块记账只首个落 untagged 条，如实登记不按 8 冒称）/
families14/declared254/named271/unnamed81/
ref_edges1301，C 59003B md5
`1b6265d962f7e067b9b002238ee0dc16`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-177 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_pty 臂后加 8 臂
   （guard 镜像 emit_core，单 helper value、
   无 prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist178 7 检（ws8_family_covers/
   ws8_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （client_* guard1：0 参未登记、1 参登记）。
4. registry：change_log216->217 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂534->542、无臂残余683->675。
单次测试上限 10 分钟，分段跑。

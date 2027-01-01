# DESIGN ruili-c 段197 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111790
段196收到、继续段197。本轮只收段197，不开下一段。
自盘点定族：按 residual 字母序承段196 sa_json_as_bool
之后取接下来 10 名。基线头 `7eeb761`（段196 RESULT，
登记臂718、无臂残余499、suite3078 分段全绿、478
mismatch0 有效 match348/timeout7、change_log235、
hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B），
分支 `ruili-c-panic-residual-design` 亲核一致，tracked
干净（既有 untracked scratch 不动、不纳入提交），
磁盘 85G。不碰 held（inventory166 opendir/169
recvfrom、residual11/21/24/25、resweep99、SAB；本批
10 名逐名核不在 held 名单，残余名单中亦无
opendir/recvfrom/readv/recvmsg 形名）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream197/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-196：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
718 名（简单臂706 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64 条件臂2，无重名，臂区
14625-16669 行）；**core 名无登记臂 499 名**
（1217-718），与段196 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承 sa_json_as_f64 起，
跳过已登记特殊臂 sa_global_*/sa_fmt_f64*/ee_emit/
push_f64）——sa_json_as_f64、sa_json_as_i64、
sa_json_buffer_data、sa_json_buffer_free、
sa_json_buffer_len、sa_json_free、sa_json_kind、
sa_json_object_get、sa_json_object_get_bool、
sa_json_object_get_f64（core_externs 564/565/565/565/
566/566/566/567/567/568 行），无一已登记；其后首名
sa_json_object_get_i64。形状：10 名全单 helper
Some([helper],false)（as_f64/object_get_f64 经
sa_cx_json_get_f64、as_i64 经 sa_cx_json_get_i64、
buffer_data/free/len 经同名 sa_cx_json_buffer_*、
free 经 sa_cx_json_free_node、kind 经
sa_cx_json_kind、object_get 经
sa_cx_json_object_get、object_get_bool 经
sa_cx_json_get_bool）；无条件引用（无 float_p 体，
as_f64 体为 ptr_p 1 写出）、无空引用、无
status=true（无 sa_fr 真状态）、无双 helper。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_as_f64（58241，n>=2，
  sa_cx_json_get_f64(0, u64_p 0, 0, 0, ptr_p 1)）；
  sa_json_as_i64（58231，n>=2，
  sa_cx_json_get_i64(0, u64_p 0, 0, 0, ptr_p 1)）；
  sa_json_buffer_data（58336，n>=1，
  sa_cx_json_buffer_data(u64_p 0)）；
  sa_json_buffer_free（58346，n>=1，
  sa_cx_json_buffer_free(u64_p 0)）；
  sa_json_buffer_len（58341，n>=1，
  sa_cx_json_buffer_len(u64_p 0)）；
  sa_json_free（58326，n>=1，
  sa_cx_json_free_node(u64_p 0)）；
  sa_json_kind（58191，n>=1，
  sa_cx_json_kind(u64_p 0)）；
  sa_json_object_get（58196，n>=4，
  sa_cx_json_object_get(u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；sa_json_object_get_bool（58216，n>=4，
  sa_cx_json_get_bool(1, u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）；sa_json_object_get_f64（58236，n>=4，
  sa_cx_json_get_f64(1, u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3)）。
- helper 面：9 个 helper 全已登记（Bk 标签
  sa_cx_json_kind 3874、sa_cx_json_object_get 3875、
  sa_cx_json_get_bool 3877、sa_cx_json_get_i64 3878、
  sa_cx_json_get_f64 3879、sa_cx_json_free_node 3883、
  sa_cx_json_buffer_data 3884、
  sa_cx_json_buffer_len/free 3885 行；fam 声明
  6958-6965 行、refs 7006-7028 行），helper closure
  由既有 json_externs（1835 行起，json 十名
  1840-1844 行）承载，无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（16998 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-196 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_json_as_f64
`62f76ab7b301678f79ad1af602b9d9a6` 42359B、
sa_json_as_i64
`f30611ce968539388ac59f7daf8e8f7e` 44493B、
sa_json_buffer_data
`dc14e6665ef4885c2ebd122565133716` 22017B、
sa_json_buffer_free
`d5b2ccc5b245f914f0c99e65398bda97` 11723B、
sa_json_buffer_len
`6a7d1b4f7984216e240990c65711c5ef` 11696B、
sa_json_free
`e8caddafdfd0136f2fde4e0d4fd17947` 11560B、
sa_json_kind
`8e0a10edbf1e6702ac7c6af44c8b72fe` 11679B、
sa_json_object_get
`ca27493d0681d2c34512a65b2e83a913` 41489B、
sa_json_object_get_bool
`911781bb2aceba0224993e8033117690` 41834B、
sa_json_object_get_f64
`fc8bb166848b5d183aa0547e6053c9d4` 42556B。
10 名合源 aligned331/uncovered1（仅
sa_json_as_f64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 59483B md5
`aeaeef7c692907f11482e57d6428783f`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-196 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_as_bool 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无条件引用、无空引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist197 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/2/1/1/1/1/1/4/4/4）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log235->236（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂718->728、
无臂残余499->489。单次测试上限 10 分钟，分段跑。

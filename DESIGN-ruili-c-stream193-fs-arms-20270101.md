# DESIGN ruili-c 段193 fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
段192收到、立即段193同口径续做。本轮只收段193，
不开下一段。自盘点定族：按 residual 字母序承段192
sa_fs_file_sync 之后取接下来 10 名。基线头
`3c70a49`（段192 RESULT，登记臂678、无臂残余539、
suite3050 分段全绿、478 mismatch0 有效 match348/
timeout7、change_log231、hello md5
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
staging 只落树内 `.tmp/stream193/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-192：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
678 名（简单臂667 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit 条件臂1，
无重名，臂区 14625-16517 行）；**core 名无登记臂
539 名**（1217-678），与段192 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_fs_file_sync 之后）——
sa_fs_file_sync_data、sa_fs_file_truncate、
sa_fs_file_write、sa_fs_file_write_all、sa_fs_lchown、
sa_fs_read_file、sa_fs_read_file_base64、
sa_fs_read_file_view、sa_fs_read_to_string、
sa_fs_set_times_ms
（core_externs 1008/1009/1004/1005/1116/1011/1013/
1014/1012/1112 行），无一已登记；其后首名
sa_fs_watch_add。形状：10 名单 helper
Some([helper],status)（7 个 helper：write/write_all
共 sa_cx_fs_file_write、read_file/read_file_base64/
read_to_string 共 sa_cx_fs_read_fallible，其余
sa_cx_fs_file_sync、sa_cx_fs_file_truncate、
sa_cx_fs_chown、sa_cx_fs_read_view、
sa_cx_fs_set_times 各一名）、其中 read 三名
status=true（sa_fr.status 真状态，先例段117
sa_fs_metadata 四名 status 臂形）、其余 7 名
status=false、无双 helper、无空引用、无条件引用
（逐名现读 emit_core 镜像：参数形只有 int_p/ptr_p
纯铸型，无 float_p，故无 sa_f64 条件引用形）。

## 消费者盘点（10 名）

- emit_core 臂：sa_fs_file_sync_data（59594，
  n>=1，sa_cx_fs_file_sync(int_p 0)，与
  sa_fs_file_sync 同臂）；sa_fs_file_truncate
  （59596，n>=2，sa_cx_fs_file_truncate
  (int_p 0, int_p 1)）；sa_fs_file_write /
  sa_fs_file_write_all（59588，n>=3，
  sa_cx_fs_file_write(int_p 0, ptr_p 1,
  int_p 2)）；sa_fs_lchown（60136，n>=6，
  sa_cx_fs_chown(ptr_p 0, int_p 1..5)，与
  sa_fs_chown 同臂）；sa_fs_read_file（59606，
  n>=3，prelude sa_fr = sa_cx_fs_read_fallible
  (ptr_p 0, int_p 1, int_p 2, 0)、值 sa_fr.value，
  status 段 61697 sa_fr.status）；
  sa_fs_read_file_base64（59618，n>=3，同形
  模式 2）；sa_fs_read_file_view（59624，n>=5，
  sa_cx_fs_read_view(ptr_p 0, int_p 1, int_p 2,
  ptr_p 3, ptr_p 4)）；sa_fs_read_to_string
  （59612，n>=3，同 read_file 形模式 1）；
  sa_fs_set_times_ms（60131，n>=4，
  sa_cx_fs_set_times(ptr_p 0, int_p 1, int_p 2,
  int_p 3)）。
- helper 面：7 个 helper 全已登记（Bk 标签
  sa_cx_fs_file_write/sync 4224、truncate 4225、
  read_fallible 4233、read_view 4234、
  set_times/chown 4262 行；fam 声明
  5216/5222/5236 行、refs 5415-5417/5433/5435/
  5475-5476 行），helper closure 由既有 fs 族承载
  （10 名同在 fs_externs 2272 行起，
  2279-2289/2387/2391 行），无需新 helper、
  无新表面。
- provider 面：9 名不在 stream145_provider_externs
  （198 行起）亦不在 stream145_override_externs
  （16846 行起）——read 三名带引号出现 4 处
  （core_externs/族名单/emit_core/status 段），
  其余 6 名恰 3 处（core_externs/族名单/
  emit_core）；sa_fs_file_truncate 在 override
  名单（16849 行、emit_provider_override
  16875 行 sa_cx_prov_file_truncate），带引号
  出现 5 处：登记臂只作用于默认模式记账，
  provider 字节不变（478 语料 diffs0 + minim
  byte-identical 核）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-192 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。10 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_fs_file_sync_data
`3369318ddcd85c5ad0aa1e8d1f3b9e3a` 26948B、
sa_fs_file_truncate
`5d23e163a1fe0badee5a2d1b758ec063` 27803B、
sa_fs_file_write
`9b154b042c1827201a13a210a15b0407` 46685B、
sa_fs_file_write_all
`b60a1950726d22947cd2f64441cf1532` 46697B、
sa_fs_lchown
`aad74bca4a2087a14a2e21294797f9f8` 47102B、
sa_fs_read_file
`95ae2959affc1d98e2df8707b84ed367` 51024B、
sa_fs_read_file_base64
`59b3392b79863e7835be7e35476a749a` 51045B、
sa_fs_read_file_view
`68000bc11f93cd2114557ea0d15e8f14` 64036B、
sa_fs_read_to_string
`acaec0e0b9692d143193a01adead904c` 51039B、
sa_fs_set_times_ms
`1dbe1a8874fdb9d1cdc90017294d791b` 47454B。
10 名合源 aligned769/uncovered1（仅
sa_fs_file_sync_data 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，
C 77582B md5
`6adc9572c0d2fc468cf404c2f9792689`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-192 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_fs_file_sync 臂后加 10 臂
   （guard 镜像 emit_core，10 名单 helper value、
   read 三名 status=true、无条件引用），
   lib/emit_c.ml 一文件。
3. pin：blocklist193 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/2/3/3/6/3/3/5/3/4）。如有旧 pin 源含
   本批名致计数漂移，明示并同步（仿段192
   blocklist111）。
4. registry：change_log231->232（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂678->688、
无臂残余539->529。单次测试上限 10 分钟，分段跑。

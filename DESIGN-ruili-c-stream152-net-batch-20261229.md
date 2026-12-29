# DESIGN ruili-c 段152 net 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段151完工汇报 relay 106069 自选下一段：
剩余最大族 net 5 真实现带测试，不切默认。
基线 a75031fcae220d5d343c49d19b4934ebb45ec778
（段151 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
组内汇报。

## 目标族（FAM146 清单行 net）

uncovered 23 中最大族 net 5 条/3 例/5 名，
各 ×1（段151 final uncovered_list 逐名
复核）：
- sa_std_net_interface_addresses_json
  （c683e395ce netif_src）
- sa_std_net_to_socket_addr_first
  （939a9e28f5）
- sa_std_net_unix_listen（281fbab89b
  accept_src）
- sa_std_net_unix_connect（同例）
- sa_std_net_tcp_stream_write（同例）
语料 decl arity：interface1、to_addr4、
unix_listen3、unix_connect3、tcp_write4。
期望 uncovered 23→18、fam_aligned
94583→94588/94606（实测为准）。

## 机制（照段146-151 extern core-link 批次形状）

extern core-link 第十六批：core_batch_refs
逐臂著录 5 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
58281 tcp_write、58700 unix_listen、
58709 unix_connect、58925 interface、
58952 to_addr）：
- sa_std_net_tcp_stream_write n>=4
  → sa_cx_net_stream_write_std
- sa_std_net_unix_listen n>=3
  → sa_cx_net_unix_listen_path
- sa_std_net_unix_connect n>=3
  → sa_cx_net_unix_connect_path
- sa_std_net_interface_addresses_json n>=1
  → sa_cx_net_ifaddrs_json
- sa_std_net_to_socket_addr_first n>=4
  → sa_cx_net_to_addr_first
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_net_cut，shadow 先行
（cut=false）dual 全零差后切。
注：五名另在 core_externs 名单（1274/1354/
1357/1426/1432 等），本批只登记 body 族；
shadow dual 若出 closure/ref 差，如实登记
conditional/escapes 不冒充，必要时停在
shadow 汇报。真 net 语义由既有 sa_cx_net_*
helper 承载，本段不新增语义。
bin/main.ml、lib/compile.ml 预期 diff0，
需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 net 五名（arity 合语料 decl：
interface1/to_addr4/unix_listen3/
unix_connect3/tcp_write4）：红（基线）期望
fam_uncovered=5、uncovered_list 五名全
func|sa_std_net_*|...|false|true；shadow 与
切后绿：uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream152/minim/。

## 验证口径

pin blocklist152 7 名同段151 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 5 名全量合成 +
arity-fallback + 条件声明）；suite 分段跑
（单次上限 10 分钟，基线 2763+7，judge by
failing names）；478 四模式 1452 份 md5 对
段151 final diffs0、dual 逐例、mismatch0
复核（有效 match348/timeout7 口径）；
uncovered/fam_aligned 前后逐名核其余族
不变；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log191 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/106069。

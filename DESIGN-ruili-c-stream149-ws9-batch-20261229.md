# DESIGN ruili-c 段149 ws9 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段148完工汇报 relay 105866 自选下一段：
剩余最大族 ws9 真实现带测试，不切默认。
基线 bdaf760b6f9d36dcfffb2ba1a3dbd63ffe610023
（段148，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25、
opendir/recvfrom 等）、SAB、47 类型差不碰；
流式仍 shadow/env 门控不切默认；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族（FAM146 清单行 ws）

uncovered 44 中最大族 ws 9 条/2 例/9 名，
每名×1：sa_std_ws_frame_parse、
sa_std_ws_client_{supported,connect,
add_ca_file,recv,send_text,send_binary,
ping,close}。期望 uncovered 44→35、
fam_aligned 94562→94571/94606（实测为准）。

## 机制（照段148 process 批形状，不发明新语义）

extern core-link 第十三批：core_batch_refs
逐臂著录 9 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
54918 frame_parse、55546-55578 client 八名；
语料 decl arity 合守卫：frame_parse9、
supported1、connect3、add_ca_file2、recv3、
send_text3、send_binary3、ping3、close4）：
- frame_parse n>=9 → sa_cx_ws_frame_parse
- supported n>=1 → sa_cx_oi1_supported
- connect n>=3 → sa_cx_oi1_connect
- add_ca_file n>=2 → sa_cx_oi1_add_ca
- recv n>=3 → sa_cx_oi1_recv
- send_text/send_binary/ping/close n>=1
  → sa_cx_oi1_bad
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_ws_cut，shadow 先行
（cut=false）dual 全零差后切。
注：frame_parse 另在 core_externs 名单
（lib/emit_c.ml:358），client 八名另在
core_externs（498-506）与 probe_externs
（1775-1783，oi1 helper 块承载），本批只
登记 body 族；shadow dual 若出 closure/ref
差，如实登记 conditional/escapes 不冒充，
必要时停在 shadow 汇报。真 ws 语义由既有
sa_cx_ws_*/sa_cx_oi1_* guard mirror 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml 预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 ws 九名（arity 合守卫）：红
（基线）期望 fam_uncovered=9、
uncovered_list 九名全
func|sa_std_ws_*|...|false|true；
shadow 与切后绿：uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered 切后 0；
C md5 红/shadow/切三同（字节不变）。
红绿证据落 .tmp/stream149/minim/。

## 验证口径

pin blocklist149 7 名同段148 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 9 名全量合成 +
arity-fallback + 条件声明）；
suite 分段跑（单次上限 10 分钟，基线
2742+7，judge by failing names）；478
四模式 1452 份 md5 对段148 final diffs0、
dual 逐例、mismatch0 复核（有效 match348/
timeout7 口径）；uncovered/fam_aligned
前后；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log188 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/105866。

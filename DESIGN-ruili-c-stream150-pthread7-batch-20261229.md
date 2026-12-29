# DESIGN ruili-c 段150 pthread7 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段149完工汇报 relay 105937 自选下一段：
剩余最大族 pthread7 真实现带测试，不切默认。
基线 1d476a84d3dbc6840b72623e700ba8187ccc78ee
（段149 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
组内汇报。

## 目标族（FAM146 清单行 pthread）

uncovered 35 中最大族 pthread 7 条/3 例/3 名：
pthread_spawn×3、sa_pthread_join×3、
pthread_drop×1（段149 final uncovered_list
逐名复核：55f9be7413 三名全、0c5c771cc3 与
20ad9d03d4 spawn+join）。语料 decl arity：
spawn2、join2、drop1。期望 uncovered
35→28、fam_aligned 94571→94578/94606
（实测为准）。

## 机制（照段149 ws 批形状，不发明新语义）

extern core-link 第十四批：core_batch_refs
逐臂著录 3 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
57274 spawn、57279 drop、57284 join）：
- pthread_spawn n>=2 → sa_cx_tk_pthread_spawn
- pthread_drop n>=1 → sa_cx_tk_pthread_drop
- sa_pthread_join n>=1 → sa_cx_tk_pthread_join
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_pthread_cut，shadow 先行
（cut=false）dual 全零差后切。
注：三名另在 core_externs（977-980）与
task_externs（2241-2244，既有 tk helper 块
承载），本批只登记 body 族；shadow dual
若出 closure/ref 差，如实登记
conditional/escapes 不冒充，必要时停在
shadow 汇报。真 pthread 语义由既有
sa_cx_tk_pthread_* guard mirror 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml 预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 pthread 三名（arity 合语料
decl：spawn2/join2/drop1）：红（基线）期望
fam_uncovered=3、uncovered_list 三名全
func|*pthread*|...|false|true；shadow 与
切后绿：uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream150/minim/。

## 验证口径

pin blocklist150 7 名同段149 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 3 名全量合成 +
arity-fallback + 条件声明）；suite 分段跑
（单次上限 10 分钟，基线 2749+7，judge by
failing names）；478 四模式 1452 份 md5 对
段149 final diffs0、dual 逐例、mismatch0
复核（有效 match348/timeout7 口径）；
uncovered/fam_aligned 前后逐名核其余族
不变；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log189 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/105937。

# DESIGN ruili-c 段148 process11 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报,成员自己小组消化、自己抓主意推进」+
段147完工汇报 relay 105770 自选下一段：
剩余最大族 process11 真实现带测试，不切默认。
基线 770e4ce900697d620b707bda08decce21361b1db
（段147，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
组内汇报。

## 目标族（FAM146 清单行 process）

uncovered 55 中最大族 process 11 条/4 例/
5 名，全 sa_std_process_*：child_id×3、
close×3、spawn×3、id×1、send_signal×1。
期望 uncovered 55→44、fam_aligned
94551→94562/94606（实测为准）。

## 机制（照段147 tls 批形状，不发明新语义）

extern core-link 第十二批：core_batch_refs
逐臂著录 5 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
57899-58091，语料 decl arity 合守卫：
spawn3/child_id2/send_signal2/close1/id0）：
- spawn n>=3 → sa_cx_proc_arm
  （proc_simple/proc_arm_call 单 helper）
- child_id n>=2 → sa_cx_proc_child_id
- send_signal n>=2 → sa_cx_proc_signal
- close n>=1 → sa_cx_proc_close
- id 无守卫（n>=0）→ sa_cx_proc_id_field
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_process_cut，shadow 先行
（cut=false）dual 全零差后切。
注：5 名另在 core_externs 与 proc_externs
名单（proc helper 块条件面由既有名单承载，
lib/emit_c.ml:2417/21416），本批只登记
body 族；shadow dual 若出 closure/ref 差，
如实登记 conditional/escapes 不冒充，
必要时停在 shadow 汇报。真 process 语义由
既有 sa_cx_proc_* guard mirror 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml 预期 diff0，若动说明理由。

## probe 计划（minim 先败后过）

minim 程序取 process 五名（spawn/child_id/
send_signal/close/id，arity 合守卫）：红
（基线）期望 fam_uncovered=5、
uncovered_list 五名全
func|sa_std_process_*|...|false|true；
shadow 与切后绿：uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered 切后 0；
C md5 红/shadow/切三同（字节不变）。
红绿证据落 .tmp/stream148/minim/。

## 验证口径

pin blocklist148 7 名同段147 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 5 名全量合成 +
arity-fallback spawn 二参 + 条件声明）；
suite 分段跑（单次上限 10 分钟，基线
2735+7，judge by failing names）；478
四模式 1452 份 md5 对段147 final diffs0、
dual 逐例、mismatch0 复核（有效 match348/
timeout7 口径）；uncovered/fam_aligned
前后；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log187 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/105770。

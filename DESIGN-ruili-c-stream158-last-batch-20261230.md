# DESIGN ruili-c 段158 last 族真实现（2026-12-30）

依据 muse relay 107007「uncovered 最大族真实现
带测试，shadow 后 cut、仍不切默认，推后报号，
不等放行」+ 段157 完工汇报 relay 107644 自选
段158=last 族。基线
c62883aec1a1e9e70e004fadc5748876b478e0a6
（段157 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
汇报。

## 目标族（FAM146 清单行 last）

uncovered 6 中最大族 last 2 条/2 例/1 名
（基线现读复核合段157 final：fam_aligned
94600/94606、uncovered 6、四模式总量默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693、1452 份 md5
diffs0、dual 差 0、dual_consistent 全真；
族计数 last2、unicode1、fs1、close1、
sha256 1）：
- sa_last_errno ×2（thr_gaps_src
  6bf3e9b1be、146bb75a67）
语料 decl：arity 0 () -> i64。
期望 uncovered 6→4、fam_aligned
94600→94602/94606（实测为准）。

## 机制（照段146-157 extern core-link 批次形状）

extern core-link 第二十二批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55046）：
- sa_last_errno n>=0 → sa_cx_last_errno
单 helper value、无 prelude、无 status 臂；
守卫 n>=0 恒真（同段154 signal 形状），
任意参声明均登记（pin 条件声明以空/
sha256-only 不登记 + 本名与多参声明仍登记
著录）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_last_cut，shadow 先行
（cut=false）dual 全零差后切。
注：该名另在 core_externs 名单与 thr/fd/
errno/signal helper 名单（既有
sa_cx_last_errno helper 块承载），本批只
登记 body 族；shadow dual 若出 closure/ref
差，如实登记 conditional/escapes 不冒充，
必要时停在 shadow 汇报。真 errno 语义由
既有 sa_cx_last_errno helper 承载，本段不
新增语义。bin/main.ml、lib/compile.ml
预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_last_errno（arity 0 合语料
decl）：红（基线，已跑）fam_aligned 282、
fam_uncovered 1、uncovered_list
[func|sa_last_errno|sa_last_errno|false|true]、
C md5 8cc1ee39c171e05f9876b40c24f6a335
11066B；shadow 与切后绿期望 uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered
切后 0；C md5 红/shadow/切三同（字节
不变）。红绿证据落 .tmp/stream158/minim/。

## 验证口径

pin blocklist158 7 名同段157 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
条件声明，残差取 sha256）；suite 分段跑
（单次上限 10 分钟，基线 2805+7，judge by
failing names，TMPDIR 落 .tmp/stream158/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版；pty flake 如出现复跑定版并如实
记录）；478 四模式 1452 份 md5 对基线
diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 sa_last_errno×2、unc_added
空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log197 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 107007/107644。

# DESIGN ruili-c 段157 io 族真实现（2026-12-30）

依据 muse relay 106723「若 seg155 已完工报号
并自选下一段开工，不等放行」+ 段156 完工
汇报 relay 106961 自选段157：剩余并列最大族
io 2 真实现带测试，不切默认流式。
基线 c0105f5667a55803acd878d666387c6625970fdf
（段156 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
汇报。

## 目标族（FAM146 清单行 io）

uncovered 8 中并列最大族 io 2 条/2 例/1 名
（基线现读复核：fam_aligned 94598/94606、
uncovered 8、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、dual_consistent 全真）：
- sa_io_read ×2（scanf_mix_src 726af4dbef、
  getchar_mix_src 17dc9f1ff3）
语料 decl：arity 4（h: u64, buf: ptr,
cap: u64, out_len: ptr) -> i32。
期望 uncovered 8→6、fam_aligned
94598→94600/94606（实测为准）。

## 机制（照段146-156 extern core-link 批次形状）

extern core-link 第二十一批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
57210）：
- sa_io_read n>=4 → sa_cx_io_read
单 helper value、无 prelude、无 status 臂；
n 小于守卫无登记（arity-fallback 路径，
pin 条件声明以空/sha256-only/短参不登记 +
多参仍登记著录）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_io_cut，shadow 先行
（cut=false）dual 全零差后切。
注：该名另在 core_externs 名单与 io/time
helper 名单（既有 sa_cx_io_read helper 块
承载），本批只登记 body 族；shadow dual
若出 closure/ref 差，如实登记
conditional/escapes 不冒充，必要时停在
shadow 汇报。真 io 语义由既有
sa_cx_io_read helper 承载，本段不新增
语义。bin/main.ml、lib/compile.ml 预期
diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_io_read（arity 4 合语料
decl）：红（基线，已跑）fam_aligned 300、
fam_uncovered 1、uncovered_list
[func|sa_io_read|sa_io_read|false|true]、
C md5 508ef0d7d825df99700dbec925ffea2f
40364B；shadow 与切后绿期望 uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered
切后 0；C md5 红/shadow/切三同（字节
不变）。红绿证据落 .tmp/stream157/minim/。

## 验证口径

pin blocklist157 7 名同段156 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
条件声明，残差取 sha256）；suite 分段跑
（单次上限 10 分钟，基线 2798+7，judge by
failing names，TMPDIR 落 .tmp/stream157/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版；pty flake 如出现复跑定版并如实
记录）；478 四模式 1452 份 md5 对基线
diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 sa_io_read×2、unc_added
空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log196 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 106723/106961。

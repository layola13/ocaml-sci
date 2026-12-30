# DESIGN ruili-c 段161 close 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族真实现
带测试，shadow 后 cut、仍不切默认，推后报号，
不等放行」+ 段160 完工汇报 relay 108237 自选
段161=close 族。基线
956d44e3e9e379f6c818b24fe3e72e8e8ecd71ae
（段160 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
汇报。

## 目标族（FAM146 清单行 close）

uncovered 2 两族并列各 1 条/1 例/1 名：
close（sa_std_close，281fbab89b）、
sha256（sa_sha256，2f82dfa9f3）。段160
完工汇报 relay 108237 自选段161=close 族，
亦合分类清单顺序 close/sha256 取首个。
基线现读复核合段160 final：fam_aligned
94604/94606、uncovered 2、四模式总量默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693、dual_consistent
全真，1452 份 md5 对段160 final diffs0、
dual 差 0，族计数 close1、sha256 1。
语料 decl：arity 1 (h: u64) -> i32。
期望 uncovered 2→1、fam_aligned
94604→94605/94606（实测为准）。

## 机制（照段146-160 extern core-link 批次形状）

extern core-link 第二十五批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
57822）：
- sa_std_close n>=1 →
  sa_cx_fs_std_close
单 helper value、无 prelude、无 status 臂；
守卫 n>=1，不足 1 参声明不登记（pin 条件
声明以空/sha256-only/0 参不登记 + 本名 1 参
与多参声明仍登记著录）。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_close_cut，shadow 先行
（cut=false）dual 全零差后切。
注：该名另在 core_externs 名单与 fs helper
名单（既有 sa_cx_fs_* helper 块承载），
本批只登记 body 族；shadow dual 若出
closure/ref 差，如实登记 conditional/escapes
不冒充，必要时停在 shadow 汇报。真
close 语义由既有
sa_cx_fs_std_close helper 承载，
本段不新增语义。bin/main.ml、lib/compile.ml
预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_std_close（arity 1
合语料 decl）：红（基线，已跑）fam_aligned
769、fam_uncovered 1、uncovered_list
[func|sa_std_close|
sa_std_close|false|true]、C md5
ea8d3d2896155133db64d96d750262bc 28083B；
shadow 与切后绿期望 uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered
切后 0；C md5 红/shadow/切三同（字节
不变）。红绿证据落 .tmp/stream161/minim/。

## 验证口径

pin blocklist161 7 名同段160 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
条件声明，残差取 sha256）；suite 分段跑
（单次上限 10 分钟，基线 2826+7，judge by
failing names，TMPDIR 落 .tmp/stream161/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版；pty flake 如出现复跑定版并如实
记录）；478 四模式 1452 份 md5 对基线
diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 sa_std_close×1、
unc_added 空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log200 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 107679/108237。

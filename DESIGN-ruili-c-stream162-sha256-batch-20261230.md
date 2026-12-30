# DESIGN ruili-c 段162 sha256 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族真实现
带测试，shadow 后 cut、仍不切默认，推后报号，
不等放行」+ 段161 完工汇报 relay 108293 自选
段162=sha256 族清零 + watch relay 108296
已声明开工。用户 2026-12-28 终局令「分批清零
后紧随刀五」：本段是清零段，刀五留下一轮，
本轮不开。基线
16e0b94efed02c3ea3719bb19773dd59e0ce6f48
（段161 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认、不改 cap；不合并 ruili-c；
不推送不发 relay 不改水位/memory，待 watch
核推回读汇报。

## 目标族（FAM146 清单行 sha256，末族）

uncovered 剩 1：sha256（sa_sha256，
2f82dfa9f3 core_c，1 条/1 例/1 名）。
基线现读复核合段161 final：fam_aligned
94605/94606、uncovered 1、四模式总量默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693、dual_consistent
全真，1452 份 md5 对段161 final diffs0、
dual 差 0，族计数 sha256 1。
语料 decl：arity 3
(&data: ptr, data_len: u64, &out: ptr) -> i32。
期望 uncovered 1→0 清零、fam_aligned
94605→94606/94606（实测为准）。

## 机制（照段146-161 extern core-link 批次形状）

extern core-link 第二十六批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
57004）：
- sa_sha256 n>=3 →
  sa_cx_cr_hash
单 helper value、无 prelude、无 status 臂；
守卫 n>=3，不足 3 参声明不登记（pin 条件
声明以空/0/2 参不登记 + 本名 3 参
与多参声明仍登记著录；无残差见证名，
uncovered_list 期望 []）。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_sha256_cut，shadow 先行
（cut=false）dual 全零差后切。
注：该名另在 core_externs 名单与
crypto_externs 名单（既有 sa_cx_cr_* helper
块承载），本批只登记 body 族；shadow dual
若出 closure/ref 差，如实登记
conditional/escapes 不冒充，必要时停在
shadow 汇报。真 sha256 语义由既有
sa_cx_cr_hash(2,...) helper 承载，
本段不新增语义。bin/main.ml、lib/compile.ml
预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_sha256（arity 3
合语料 decl）：红（基线，已跑）fam_aligned
343、fam_uncovered 1、uncovered_list
[func|sa_sha256|
sa_sha256|false|true]、C md5
cd4df9388568ab3c97877909dc8e20dc 49979B；
shadow 与切后绿期望 uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered
切后 0；C md5 红/shadow/切三同（字节
不变）。红绿证据落 .tmp/stream162/minim/。

## 验证口径

pin blocklist162 7 名同段161 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
条件声明，无残差、uncovered 0）；suite 分段跑
（单次上限 10 分钟，基线 2833+7，judge by
failing names，TMPDIR 落 .tmp/stream162/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版；pty flake 如出现复跑定版并如实
记录）；478 四模式 1452 份 md5 对基线
diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 sa_sha256×1、
unc_added 空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log201 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 107679/108293。

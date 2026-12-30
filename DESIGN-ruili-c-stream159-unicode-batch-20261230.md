# DESIGN ruili-c 段159 unicode 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族真实现
带测试，shadow 后 cut、仍不切默认，推后报号，
不等放行」+ 段158 完工汇报 relay 108171 自选
段159。基线
09fa53ce42e831fac5e2f198fa6f0a36a889e1e1
（段158 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
汇报。

## 目标族（FAM146 清单行 unicode）

uncovered 4 四族并列各 1 条/1 例/1 名：
unicode（sa_unicode_normalize，unicode_src
e273d37f66）、fs（sa_std_fs_canonicalize，
016f2b8414）、close（sa_std_close，
281fbab89b）、sha256（sa_sha256，
2f82dfa9f3）。选择依据：四族并列最大，
按既有分类清单顺序取首个——段158 final
与本段基线现读的 FAM 分类行序均为
unicode/fs/close/sha256（fam146 分类脚本
按条数降序稳定排序、清单序即语料首现序），
故段159=unicode 族。
基线现读复核合段158 final：fam_aligned
94602/94606、uncovered 4、四模式总量默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693、dual_consistent
全真，族计数 unicode1、fs1、close1、
sha256 1。
语料 decl：arity 5 (&text: ptr, text_len: u64,
form: i32, &out: ptr, out_cap: u64) -> i64。
期望 uncovered 4→3、fam_aligned
94602→94603/94606（实测为准）。

## 机制（照段146-158 extern core-link 批次形状）

extern core-link 第二十三批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55445）：
- sa_unicode_normalize n>=5 →
  sa_cx_unicode_normalize
单 helper value、无 prelude、无 status 臂；
守卫 n>=5（同段156 bcrypt_verify 形状），
不足 5 参声明不登记（pin 条件声明以空/
sha256-only/4 参不登记 + 本名 5 参与多参
声明仍登记著录）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_unicode_cut，shadow 先行
（cut=false）dual 全零差后切。
注：该名另在 core_externs 名单与
unicode_externs/unicode_present helper 名单
（既有 sa_cx_uni_* helper 块承载），本批只
登记 body 族；shadow dual 若出 closure/ref
差，如实登记 conditional/escapes 不冒充，
必要时停在 shadow 汇报。真 normalize 语义
由既有 sa_cx_unicode_normalize helper 承载，
本段不新增语义。bin/main.ml、lib/compile.ml
预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_unicode_normalize（arity 5
合语料 decl）：红（基线，已跑）fam_aligned
241、fam_uncovered 1、uncovered_list
[func|sa_unicode_normalize|
sa_unicode_normalize|false|true]、
C md5 7a7efc1ac7e27180f66a62e5b9b1f130
270399B；shadow 与切后绿期望 uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered
切后 0；C md5 红/shadow/切三同（字节
不变）。红绿证据落 .tmp/stream159/minim/。

## 验证口径

pin blocklist159 7 名同段158 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
条件声明，残差取 sha256）；suite 分段跑
（单次上限 10 分钟，基线 2812+7，judge by
failing names，TMPDIR 落 .tmp/stream159/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版；pty flake 如出现复跑定版并如实
记录）；478 四模式 1452 份 md5 对基线
diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 sa_unicode_normalize×1、
unc_added 空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log198 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 107679/108171。

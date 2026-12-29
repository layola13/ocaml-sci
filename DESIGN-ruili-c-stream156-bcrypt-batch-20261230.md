# DESIGN ruili-c 段156 bcrypt 族真实现（2026-12-30）

依据 muse relay 106723「若 seg155 已完工报号
并自选下一段开工，不等放行」+ 段155 完工
汇报 relay 106906 自选段156：剩余并列最大族
bcrypt 2 真实现带测试，不切默认流式。
基线 808f54e4882bb4b6a126eceadba4afa5a70efa9c
（段155 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
汇报。

## 目标族（FAM146 清单行 bcrypt）

uncovered 10 中并列最大族 bcrypt 2 条/1 例/
2 名（段155 final uncovered_list 逐名复核）：
- sa_bcrypt_hash ×1（bcrypt_src 35777ba082）
- sa_bcrypt_verify ×1（bcrypt_src 35777ba082）
语料 decl：hash arity 6（&pw: ptr, pw_len:
u64, cost: u32, &out: ptr, cap: u64,
&out_len: ptr) -> i32；verify arity 5
（&pw: ptr, pw_len: u64, &hash: ptr,
hash_len: u64, &out_match: ptr) -> i32。
期望 uncovered 10→8、fam_aligned
94596→94598/94606（实测为准）。

## 机制（照段146-155 extern core-link 批次形状）

extern core-link 第二十批：core_batch_refs
逐臂著录 2 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55355/55362）：
- sa_bcrypt_hash n>=6 → sa_cx_bcrypt_hash
- sa_bcrypt_verify n>=5 → sa_cx_bcrypt_verify
双臂各单 helper value、无 prelude、无 status
臂；n 小于守卫无登记（arity-fallback 路径，
pin 条件声明以空/sha256-only/短参不登记 +
多参仍登记著录）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_bcrypt_cut，shadow 先行
（cut=false）dual 全零差后切。
注：两名另在 core_externs 名单与
bcrypt_externs/bcrypt_present 族（既有
sa_cx_bcrypt_* helper 块承载），本批只登记
body 族；shadow dual 若出 closure/ref 差，
如实登记 conditional/escapes 不冒充，必要时
停在 shadow 汇报。真 bcrypt 语义由既有
sa_cx_bcrypt_hash/verify helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml 预期 diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 bcrypt 两名（arity 6/5 合语料
decl）：红（基线）期望 fam_uncovered=2、
uncovered_list 含两条 func|sa_bcrypt_*|
sa_bcrypt_*|false|true；shadow 与切后绿：
uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream156/minim/。

## 验证口径

pin blocklist156 7 名同段155 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 2 名全量合成 +
条件声明，残差取 sha256）；suite 分段跑
（单次上限 10 分钟，基线 2791+7，judge by
failing names，TMPDIR 落 .tmp/stream156/
tmpdir，test/test_sci.ml 分段 variant 还原
纯 pin 版）；478 四模式 1452 份 md5 对段155
final diffs0、dual 逐例、mismatch0 复核
（有效 match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 bcrypt 两名、unc_added
空）；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变；registry change_log195 + evidence；
RESULT 落盘（行数/md5 自报）。
每提交带 relay 106723/106906。

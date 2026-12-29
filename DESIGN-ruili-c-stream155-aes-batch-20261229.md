# DESIGN ruili-c 段155 aes 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段154完工汇报 relay 106393 自选段155：
剩余并列最大族 aes 2 真实现带测试，不切默认。
基线 c64b57e8be3ea5c829882cfed2eb589125dbd4e9
（段154 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25、
ococ hello）、SAB、47 类型差不碰；流式仍
shadow/env 门控不切默认；不合并 ruili-c；
不推送不发 relay 不改水位/memory，待 watch
核推回读组内汇报。

## 目标族（FAM146 清单行 aes）

uncovered 12 中并列最大族 aes 2 条/1 例/2 名
（段154 final uncovered_list 逐名复核）：
- sa_aes_gcm_encrypt ×1（aesgcm_src
  8b38274649）
- sa_aes_gcm_decrypt ×1（aesgcm_src
  8b38274649）
语料 decl arity 10：(&key: ptr, key_len: u64,
&nonce: ptr, &aad: ptr, aad_len: u64,
&pt/&ct: ptr, pt_len/ct_len: u64, &out: ptr,
cap: u64, &out_len: ptr) -> i32。期望
uncovered 12→10、fam_aligned
94594→94596/94606（实测为准）。

## 机制（照段146-154 extern core-link 批次形状）

extern core-link 第十九批：core_batch_refs
逐臂著录 2 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55260/55267）：
- sa_aes_gcm_encrypt n>=10 → sa_cx_aes_gcm
- sa_aes_gcm_decrypt n>=10 → sa_cx_aes_gcm
双臂同 helper、单 helper value、无 prelude、
无 status 臂；n<10 无登记（arity-fallback
路径，pin 条件声明以空/bcrypt-only/短参
不登记 + 多参仍登记著录）。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_aes_cut，shadow 先行
（cut=false）dual 全零差后切。
注：两名另在 core_externs 名单（374 行）与
aes_externs/aes_present 族（1626/6612 行，
sa_cx_aes_* helper 块 25114 起），本批只登记
body 族；shadow dual 若出 closure/ref 差，
如实登记 conditional/escapes 不冒充，必要时
停在 shadow 汇报。真 AES-GCM 语义由既有
sa_cx_aes_gcm helper 承载，本段不新增语义。
bin/main.ml、lib/compile.ml 预期 diff0，
需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 aes 两名（arity 10 合语料
decl）：红（基线）期望 fam_uncovered=2、
uncovered_list 含两条 func|sa_aes_gcm_*|
sa_aes_gcm_*|false|true；shadow 与切后绿：
uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream155/minim/。

## 验证口径

pin blocklist155 7 名同段154 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 2 名全量合成 +
条件声明，残差取 bcrypt）；suite 分段跑
（单次上限 10 分钟，基线 2784+7，judge by
failing names，TMPDIR 落 .tmp/stream155/
tmpdir 防 stream141 pin Sys_error）；478
四模式 1452 份 md5 对段154 final diffs0、
dual 逐例、mismatch0 复核（有效
match348/timeout7 口径）；uncovered/
fam_aligned 前后逐名核其余族不变
（unc_removed 仅 aes 两名、unc_added 空）；
hello 默认 md5 c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log194 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/106393。

# DESIGN ruili-c 段153 fd 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段152完工汇报 relay 106099 自选下一段：
剩余最大族 fd 3 真实现带测试，不切默认。
基线 f5742a526642b85c50e6a89b8744ce70602d4048
（段152 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
组内汇报。

## 目标族（FAM146 清单行 fd）

uncovered 18 中并列最大族 fd 3 条/3 例/1 名
（段152 final uncovered_list 逐名复核；
「fd 3」为条数非名数，单名三例）：
- sa_fd_write ×3（thr_gaps_src 6bf3e9b1be、
  thr_gaps_src 146bb75a67、thr_sig_src
  b035b476ae）
语料 decl arity 3：(fd: i32, &buf: ptr,
len: i64) -> i64。fd_read/fd_close 基线
minim 探针已 aligned（fd 三名程序
aligned 284/uncovered 1 仅 fd_write），
不重复登记。期望 uncovered 18→15、
fam_aligned 94588→94591/94606（实测为准）。

## 机制（照段146-152 extern core-link 批次形状）

extern core-link 第十七批：core_batch_refs
逐臂著录 1 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
54916）：
- sa_fd_write n>=3 → sa_cx_fd_write
单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_fd_cut，shadow 先行
（cut=false）dual 全零差后切。
注：sa_fd_write 另在 core_externs 名单
（334 行等，sa_cx_fd_write helper 块
15240），本批只登记 body 族；shadow dual
若出 closure/ref 差，如实登记
conditional/escapes 不冒充，必要时停在
shadow 汇报。真 fd 语义由既有
sa_cx_fd_write helper 承载，本段不新增
语义。bin/main.ml、lib/compile.ml 预期
diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 sa_fd_write 一名（arity 3 合
语料 decl）：红（基线）期望 fam_uncovered=1、
uncovered_list 含
func|sa_fd_write|sa_fd_write|false|true
（语料三例共 3 条）；shadow 与切后绿：
uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream153/minim/。

## 验证口径

pin blocklist153 7 名同段152 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 1 名全量合成 +
arity-fallback + 条件声明）；suite 分段跑
（单次上限 10 分钟，基线 2770+7，judge by
failing names）；478 四模式 1452 份 md5 对
段152 final diffs0、dual 逐例、mismatch0
复核（有效 match348/timeout7 口径）；
uncovered/fam_aligned 前后逐名核其余族
不变；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log192 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/106099。

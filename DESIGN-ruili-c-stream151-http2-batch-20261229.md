# DESIGN ruili-c 段151 http2 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段150完工汇报 relay 106002 自选下一段：
剩余最大族 http2 5 真实现带测试，不切默认。
基线 47c782d626e238dc70d86afe733a591f096d0596
（段150 RESULT，已推远端回读），分支
ruili-c-panic-residual-design，亲核 HEAD 合、
tracked 干净（仅既有 untracked scratch，
不提交不删）。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差不碰；流式仍 shadow/env
门控不切默认；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读
组内汇报。

## 目标族（FAM146 清单行 http2）

uncovered 28 中最大族 http2 5 条/1 例/5 名
（与 net5 并列最大，段150 汇报自选 http2）：
sa_std_http2_get_packed_settings、
sa_std_http2_get_unpacked_settings_json、
sa_std_http2_buffer_data、
sa_std_http2_buffer_len、
sa_std_http2_buffer_free，各 ×1（段150 final
uncovered_list 逐名复核：全在例 9457cd26d3
http2settings_src）。语料 decl arity：
packed3、unpacked3、data1、len1、free1。
期望 uncovered 28→23、fam_aligned
94578→94583/94606（实测为准）。

## 机制（照段146-150 extern core-link 批次形状）

extern core-link 第十五批：core_batch_refs
逐臂著录 5 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55301 packed、55306 unpacked、55326 data、
55366 len、55406 free）：
- sa_std_http2_get_packed_settings n>=3
  → sa_cx_probe_packed
- sa_std_http2_get_unpacked_settings_json n>=3
  → sa_cx_probe_unpacked
- sa_std_http2_buffer_data n>=1
  → sa_cx_probe_data
- sa_std_http2_buffer_len n>=1
  → sa_cx_probe_len
- sa_std_http2_buffer_free n>=1
  → sa_cx_probe_free
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_http2_cut，shadow 先行
（cut=false）dual 全零差后切。
注：五名另在 core_externs（414-425）与
probe helper 名单（1688-1709，既有
sa_cx_probe_* helper 块承载），本批只登记
body 族；shadow dual 若出 closure/ref 差，
如实登记 conditional/escapes 不冒充，
必要时停在 shadow 汇报。真 http2 语义由
既有 sa_cx_probe_* helper 承载，本段不新增
语义。bin/main.ml、lib/compile.ml 预期
diff0，需动先停汇报。

## probe 计划（minim 先败后过）

minim 程序取 http2 五名（arity 合语料
decl：packed3/unpacked3/data1/len1/free1）：
红（基线）期望 fam_uncovered=5、
uncovered_list 五名全
func|sa_std_http2_*|...|false|true；shadow 与
切后绿：uncovered 0、uncovered_list []、
verdict/ref/span_from_family = aligned、
span_piece_covered 切后 0；C md5
红/shadow/切三同（字节不变）。红绿证据落
.tmp/stream151/minim/。

## 验证口径

pin blocklist151 7 名同段150 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 5 名全量合成 +
arity-fallback + 条件声明）；suite 分段跑
（单次上限 10 分钟，基线 2756+7，judge by
failing names）；478 四模式 1452 份 md5 对
段150 final diffs0、dual 逐例、mismatch0
复核（有效 match348/timeout7 口径）；
uncovered/fam_aligned 前后逐名核其余族
不变；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log190 +
evidence；RESULT 落盘（行数/md5 自报）。
每提交带 relay 105690/106002。

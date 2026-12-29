# DESIGN ruili-c 段147 tls23 族真实现（2026-12-29）

依据 muse relay 105658：「段146入账uncovered218到78。
段147:tls23族真实现带测试,不切默认。」
基线 d8594669f0e58bc9eef58175aaaf78b8385880e0
（段146，已推远端回读），分支
ruili-c-panic-residual-design，tracked 干净
（仅既有 untracked scratch，不提交不删）。
held（resweep99、inventory166/169、
residual11/21/24/25）、SAB、47 类型差不碰；
流式仍 shadow/env 门控不切默认；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族（FAM146 清单行 tls）

uncovered 78 中最大族 tls 23 条/3 例/17 名，
全 sa_std_tls_server_*：ctx_create×3、
ctx_create_memory×2、ctx_free×2、
ctx_set_alpn×2、ctx_set_version_bounds×2、
accept/buffer_free/buffer_len/close/
ctx_require_client_cert/negotiated_json/
peer_cert_chain_json/read/session_verify_result/
status_json/supported/write 各×1。
期望 uncovered 78→55、fam_aligned
94528→94551/94606（实测为准）。

## 机制（照段146 ssh 批形状，不发明新语义）

extern core-link 第十一批：core_batch_refs
逐臂著录 17 名，arity 守卫与 helper 镜像
emit_core 臂原文（亲核 lib/emit_c.ml
55100-55385）：
- status_json n>=1 → sa_cx_probe_const
- buffer_len n>=1 → sa_cx_probe_len
- buffer_free n>=1 → sa_cx_probe_free
- supported n>=1 → sa_cx_oc1_supported
- ctx_create n>=5 → sa_cx_od1_create_files
- ctx_create_memory n>=5 → sa_cx_od1_create_memory
- ctx_free n>=1 → sa_cx_od1_ctx_free
- ctx_require_client_cert n>=3 → sa_cx_od1_require
- ctx_set_alpn n>=3 → sa_cx_od1_set_alpn
- ctx_set_version_bounds n>=3 →
  sa_cx_od1_version_bounds
- accept n>=3 → sa_cx_od1_accept
- negotiated_json n>=2 → sa_cx_od1_session_json
- peer_cert_chain_json n>=2 →
  sa_cx_od1_session_json
- session_verify_result n>=2 → sa_cx_od1_verify
- read n>=4 → sa_cx_oe1_rw
- write n>=4 → sa_cx_oe1_rw
- close n>=1 → sa_cx_oe1_close
全单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_tls_server_cut，shadow 先行
（cut=false）dual 全零差后切。
注：ctx 十名另在 der/ed/ecdsa/probe externs
条件 helper 块名单（od1 guard mirror 需
DER/Ed/ECDSA 块），该条件面由既有名单承载，
本批只登记 body 族；shadow dual 若出
closure/ref 差，如实登记不冒充，必要时
停在 shadow 汇报。buffer_data 臂存在但
语料无条目（不在 17 名内），本段不登记，
登记为残留注记。真 TLS 语义由既有
od1/oe1/oc1/probe guard mirror 承载
（段 od1/oe1 已落地），本段不新增语义、
不引真 TLS 库。bin/main.ml、lib/compile.ml
预期 diff0。

## probe 计划（minim 先败后过）

minim 程序取 tls_server 六名（supported/
ctx_create/accept/read/buffer_len/status_json，
arity 合守卫）：红（基线）期望
fam_uncovered=6、uncovered_list 六名全
func|sa_std_tls_server_*|...|false|true；
shadow 与切后绿：uncovered 0、
uncovered_list []、verdict/ref/span_from_
family = aligned、span_piece_covered 切后 0；
C md5 红/shadow/切三同（字节不变）。
红绿证据落 .tmp/stream147/minim/。

## 验证口径

pin blocklist147 7 名同段146 形状
（family_covers/decl_conditional/
synthetic_shadow_uncut/verdict_eq_text/
accounting/escapes_independent/
report_fields_byte_eq，含 17 名全量合成 +
arity-fallback + 条件声明）；suite 分段跑
（单次上限 10 分钟，基线 2728+7，
judge by failing names）；478 四模式
1452 份 md5 对段146 final diffs0、dual
逐例、mismatch0 复核（match344 口径）；
uncovered/fam_aligned 前后；hello 默认
md5 c522e7de0392ba0f47aab8e55550d8fc
35049B 不变；registry change_log186 +
evidence；RESULT 落盘。提交带 relay 105658。

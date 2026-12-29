# RESULT ruili-c 段147 tls23 族真实现（2026-12-29）

依据 muse relay 105658：「段146入账uncovered218
到78。段147:tls23族真实现带测试,不切默认。」
基线 d8594669f0e58bc9eef58175aaaf78b8385880e0，
DESIGN 79b2ca9，shadow 9e4e433，切 38c5516，
pin 8206654，registry 44a353e。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读。

## 目标族与基线复核

FAM146 清单 tls 族 23 条/3 例/17 名，
全 sa_std_tls_server_*（ctx_create×3、
ctx_create_memory×2、ctx_free×2、
ctx_set_alpn×2、ctx_set_version_bounds×2、
其余 12 名各×1）。基线现读复核合段146
final：fam_aligned 94528/94606、
uncovered 78、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0，
族计数 tls23 最大、其余同清单。

## 真实现（extern core-link 第十一批）

core_batch_refs 逐臂著录 17 名，arity 守卫
镜像 emit_core 臂：status_json →
sa_cx_probe_const（n>=1）；buffer_len →
sa_cx_probe_len（n>=1）；buffer_free →
sa_cx_probe_free（n>=1）；supported →
sa_cx_oc1_supported（n>=1）；ctx_create →
sa_cx_od1_create_files（n>=5）；
ctx_create_memory → sa_cx_od1_create_memory
（n>=5）；ctx_free → sa_cx_od1_ctx_free
（n>=1）；ctx_require_client_cert →
sa_cx_od1_require（n>=3）；ctx_set_alpn →
sa_cx_od1_set_alpn（n>=3）；
ctx_set_version_bounds →
sa_cx_od1_version_bounds（n>=3）；accept →
sa_cx_od1_accept（n>=3）；negotiated_json/
peer_cert_chain_json →
sa_cx_od1_session_json（n>=2）；
session_verify_result → sa_cx_od1_verify
（n>=2）；read/write → sa_cx_oe1_rw
（n>=4）；close → sa_cx_oe1_close（n>=1）。
全单 helper value、无 prelude、无 status
臂；守卫下 weak stub 登记。每体
extern_core 动态族（root_names 段115
通道），refs 公式 SA_CORE_LINK + 自名 +
helper + 每参 sa_p<i>（+sa_fallible iff
fallible-or-status、+sa_fr iff status）。
独立标记 extern_core_tls_server_cut，
shadow 先行 dual 全零差后切。ctx 十名另在
der/ed/ecdsa/probe 条件 helper 块名单
（既有 od1 guard mirror 承载），
closure_extra 不变 1031，无 conditional/
escapes 缺口冒充；真 TLS 语义由既有
od1/oe1/oc1/probe mirror 承载，本段不新增
语义、不引真 TLS 库。buffer_data 臂存在
但语料无条目（不在 17 名内），本段未登记，
如实列残留。bin/main.ml、lib/compile.ml
diff0。

minim 先败后过：tls_server 六名程序
（supported/ctx_create/accept/read/
buffer_len/status_json）红：fam_aligned
431、fam_uncovered 6、uncovered_list
六名全 func|sa_std_tls_server_*|...|
false|true。shadow 绿：aligned 437、
uncovered 0、span_piece_covered 6；
切后绿：verdict/ref/span_from_family 437、
span_piece_covered 0、uncovered_list []。
C md5 c12f13c4d6774ea9439733fc5e7f2906
红/shadow/切三同，字节不变。

## 读数

shadow（9e4e433）：语料 fam_aligned
94528→94551、uncovered 78→55、named
59190→59213、declared 55021→55044、
families 5844→5867、ref_edges 双侧各 +133
（source 456704→456837、text_sa
280648→280781）、span_piece_covered 23、
fam 名/判定/straddle/declared-missing/
overlap、ref 组 missing/extra/mismatch、
closure-missing、decl-missing 全 0、
ref_fallback 0、closure_extra 1031 不变、
fine_anchored 94606/derived 0、md5 diffs0。
切后（38c5516，final 复跑）：aligned
94551/94606（99.9%）、uncovered 55、
span_covered=span_exact=span_from_family
94551、span_piece 0、verdict/ref_from_family
94551。剩余 55 = process11 + ws9 +
pthread7 + http2 5 + net5 + fd3 + signal3 +
aes2 + bcrypt2 + io2 + last2 + unicode1 +
fs1 + close1 + sha256 1（族计数变化仅
tls 23→0，其余不变）。

478 四模式 1452 份 md5 同段146 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match343/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout12，silent0；单跑 30s 五例解决
（29755ec96b/acfa451075/ad9bab9cfa/
e4bc24474d/cf492840ed interp/C rc0 stdout
同），有效口径 match348/timeout7 同段146；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist147 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned447/uncovered1
aes 残差/named366/unnamed81/families27/
declared349/closure_extra5/pieces 全1/ws
supported2 余1；arity-fallback
ctx_set_alpn 二参登记 weak 非 core；空/
aes-only/arity-fallback 不登记 extern_core；
17 名全量合成 roots17、aligned456/
uncovered1、families36、declared358、
ref 组差 0）。

suite 分段 2735/0/0 非 full（基线
2728+7；A450+450+450+946=2296/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream147/tmpdir；
A1/A2/A3/B/尾日志 md5 同段146
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 189a33d4 含 blocklist147
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 185->186 末条
stream147-tls23-batch ruling105658；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
5f41b955f992b9c36790dd5df49f881ef5715035
29c31be00ce9c34de475a2be。

## 结论

tls23 族 23 条/17 名真登记闭合切默认，
uncovered 78→55，fam_aligned 94551/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 55（process11
最大）、sa_std_tls_server_buffer_data
未登记（语料无条目）。held 与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推。

# RESULT ruili-c 段149 ws9 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段148完工汇报 relay 105866 自选下一段：
剩余最大族 ws9 真实现带测试，不切默认。
基线 bdaf760b6f9d36dcfffb2ba1a3dbd63ffe610023，
DESIGN 6b19f99，shadow 6e2bad1，切 6a2b842，
pin 803608d，registry 33bc063。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族与基线复核

FAM146 清单 ws 族 9 条/2 例/9 名，每名×1：
sa_std_ws_frame_parse、sa_std_ws_client_
{supported,connect,add_ca_file,recv,
send_text,send_binary,ping,close}。基线现读
复核合段148 final：fam_aligned 94562/94606、
uncovered 44、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0，
族计数 ws9 最大、其余同清单。

## 真实现（extern core-link 第十三批）

core_batch_refs 逐臂著录 9 名，arity 守卫
镜像 emit_core 臂：frame_parse →
sa_cx_ws_frame_parse（n>=9）；supported →
sa_cx_oi1_supported（n>=1）；connect →
sa_cx_oi1_connect（n>=3）；add_ca_file →
sa_cx_oi1_add_ca（n>=2）；recv →
sa_cx_oi1_recv（n>=3）；send_text/
send_binary/ping/close → sa_cx_oi1_bad
（n>=1）。全单 helper value、无 prelude、
无 status 臂；守卫下 weak stub 登记。每体
extern_core 动态族（root_names 段115
通道），refs 公式 SA_CORE_LINK + 自名 +
helper + 每参 sa_p<i>（+sa_fallible iff
fallible-or-status、+sa_fr iff status）。
独立标记 extern_core_ws_cut，shadow 先行
dual 全零差后切。frame_parse 另在
core_externs 名单，client 八名另在
core_externs 与 probe_externs 名单（既有
oi1 helper 块承载），closure_extra 不变
1031，无 conditional/escapes 缺口冒充；
真 ws 语义由既有 sa_cx_ws_*/sa_cx_oi1_*
guard mirror 承载，本段不新增语义。
bin/main.ml、lib/compile.ml diff0。

minim 先败后过：ws 九名程序红：
fam_aligned 352、fam_uncovered 9、
uncovered_list 九名全 func|sa_std_ws_*|
...|false|true。shadow 绿：aligned 361、
uncovered 0、span_piece_covered 9；
切后绿：verdict/ref/span_from_family 361、
span_piece_covered 0、uncovered_list []。
C md5 44881dbfee69b93b41c39099dea79ff3
红/shadow/切三同，字节不变。

## 读数

shadow（6e2bad1）：语料 fam_aligned
94562→94571、uncovered 44→35、named
59224→59233、declared 55055→55064、
families 5878→5887、ref_edges 双侧各 +58
（source 456890→456948、text_sa
280834→280892）、span_piece_covered 9、
fam 名/判定/straddle/declared-missing/
overlap、ref 组 missing/extra/mismatch、
closure-missing、decl-missing 全 0、
ref_fallback 0、closure_extra 1031 不变、
fine_anchored 94606/derived 0、md5 diffs0。
切后（6a2b842，final 复跑）：aligned
94571/94606（99.9%）、uncovered 35、
span_covered=span_exact=span_from_family
94571、span_piece 0、verdict/ref_from_family
94571。剩余 35 = pthread7 + http2 5 +
net5 + fd3 + signal3 + aes2 + bcrypt2 +
io2 + last2 + unicode1 + fs1 + close1 +
sha256 1（族计数变化仅 ws 9→0，
其余不变）。

478 四模式 1452 份 md5 同段148 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match345/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout10，silent0；单跑 30s 三例解决
（e4bc24474d/acfa451075/ad9bab9cfa
interp/C rc0 stdout 同），有效口径
match348/timeout7 同段148；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist149 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned369/uncovered1
aes 残差/named288/unnamed81/families24/
declared271/closure_extra5/pieces 全1/ws
frame_parse2 余1；arity-fallback connect
二参登记 weak 非 core；空/aes-only/
arity-fallback 不登记 extern_core；
9 名全量合成 roots9、aligned369/
uncovered1、families24、declared271、
ref 组差 0）。

suite 分段 2749/0/0 非 full（基线
2742+7；A450+450+450+960=2310/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream149/tmpdir；
A1/A2/A3/B/尾日志 md5 同段148
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 3be06293 含 blocklist149
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 187->188 末条
stream149-ws9-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
3c06535f2a8f97c0c010e389490b900c3af38109
3e0991cfbf2040470ecd9dbf。

## 结论

ws9 族 9 条/9 名真登记闭合切默认，
uncovered 44→35，fam_aligned 94571/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 35（pthread7
最大）、sa_std_tls_server_buffer_data
未登记（语料无条目）。held 与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推。

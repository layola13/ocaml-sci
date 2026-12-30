# RESULT ruili-c 段159 unicode 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族
真实现带测试，shadow 后 cut、仍不切默认，
推后报号，不等放行」+ 段158 完工汇报
relay 108171 自选段159。基线
09fa53ce42e831fac5e2f198fa6f0a36a889e1e1
（段158 RESULT，已推远端回读），DESIGN
88d57a3，shadow 1dabce5，切 a958af7，pin
f41a61d41f2e861c94781d4466669c286fe68c76，
registry 2b177da。流式仍 shadow/env
门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

uncovered 4 四族并列各 1 条/1 例/1 名：
unicode（sa_unicode_normalize，unicode_src
e273d37f66）、fs（sa_std_fs_canonicalize，
016f2b8414）、close（sa_std_close，
281fbab89b）、sha256（sa_sha256，
2f82dfa9f3）。选择依据：四族并列最大，
按既有分类清单顺序取首个——段158 final
与本段基线现读 FAM 分类行序均为
unicode/fs/close/sha256，故段159=unicode。
基线现读复核合段158 final：
fam_aligned 94602/94606、uncovered 4、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
dual_consistent 全真，族计数 unicode1、
fs1、close1、sha256 1。

## 真实现（extern core-link 第二十三批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂：
sa_unicode_normalize → sa_cx_unicode_normalize
（n>=5）。单 helper value、无 prelude、
无 status 臂。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_unicode_cut，shadow 先行
dual 全零差后切。该名另在 core_externs 与
unicode_externs/unicode_present helper 名单
（既有 sa_cx_uni_* helper 块承载），
closure_extra 不变 1031，无 conditional/
escapes 缺口冒充；真 normalize 语义由既有
sa_cx_unicode_normalize helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_unicode_normalize 一名
程序红（基线 09fa53c 亲核）：
fam_aligned 241、fam_uncovered 1、
uncovered_list [func|sa_unicode_normalize|
sa_unicode_normalize|false|true]。shadow 绿：
aligned 242、uncovered 0、span_piece 1；
切后绿：verdict/ref/span_from_family 242、
span_piece_covered 0、uncovered_list []。
C md5 7a7efc1ac7e27180f66a62e5b9b1f130
270399B 红/shadow/切三同，字节不变。

## 读数

shadow（1dabce5）：语料 fam_aligned
94602→94603、uncovered 4→3、named
59264→59265、declared 55095→55096、
families 5918→5919、ref_edges source
457126→457134、text_sa 281066→281074、
span_piece_covered 1、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、md5 diffs0。
切后（a958af7，final 亲跑复核）：
aligned 94603/94606、uncovered 3、
span_covered=span_exact=span_from_family
94603、span_piece 0、verdict/ref_from_
family 94603。剩余 3 = fs1 + close1 +
sha256 1（族计数变化仅 unicode 1→0，
其余逐名不变，unc_removed 仅
sa_unicode_normalize×1、unc_added 空，
dual 差仅 unicode 一例 e273d37f66）。

478 四模式 1452 份 md5 同段158 final
diffs0，dual_consistent 全真，dual 差仅
unicode 一例族登记变化，text_only/list_only
0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（fresh 重跑同）。478 全扫
match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；单跑 30s 三例解决
（acfa451075/ad9bab9cfa/e4bc24474d
interp 与 C rc0、stdout 同；
29755ec96b/9167d8f1f9 本轮全扫已
match），有效口径 match348/timeout7
同段158；b035b476ae thr_sig interp 30s
仍 timeout、C rc8、stdout 同 1 字节。

pin blocklist159 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned359/uncovered1
sha256 残差/named287/unnamed72/
families16/declared271/closure_extra0，
refs SA_CORE_LINK,sa_cx_unicode_normalize,
sa_p0..sa_p4,sa_unicode_normalize；条件声明
空/sha256-only/4 参不登记 extern_core、
本名 5 参与多参仍登记；1 名全量合成
ref 组差 0）。

suite 分段 2819/0/0 非 full（基线
2812+7；A450+450+450+1030=2380/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream159/tmpdir；A1/A2/A3/B/尾
日志 md5 同段158 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 88a4e64e
含 blocklist159 7 名；A 整跑 570s 包装
超时于 A1/A2 后 variant 自 pin 版还原、
A3/A4 以 SEG_ONLY 复跑定版；
test/test_sci.ml 分段 variant 已还原为纯
pin 版，tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 197->198 末条
stream159-unicode-batch ruling107679；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
907b29fb63bcc0176115437f84105513f90a2df7
df14bccf38da97f51573812c。

## 结论

unicode 族 1 条/1 名真登记闭合切默认，
uncovered 4→3，fam_aligned
94603/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 3（fs/close/sha256 各 1）。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推。

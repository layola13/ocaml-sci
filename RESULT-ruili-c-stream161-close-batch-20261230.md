# RESULT ruili-c 段161 close 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族
真实现带测试，shadow 后 cut、仍不切默认，
推后报号，不等放行」+ 段160 完工汇报
relay 108237 自选段161=close 族。基线
956d44e3e9e379f6c818b24fe3e72e8e8ecd71ae
（段160 RESULT，已推远端回读），DESIGN
cc85a6a，shadow 69b14c1，切 43261cf，pin
9ad5025e2b674b1a308c681b167b73a74459723e，
registry d559b06。流式仍 shadow/env
门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

uncovered 2 两族并列各 1 条/1 例/1 名：
close（sa_std_close，281fbab89b）、
sha256（sa_sha256，2f82dfa9f3）。选择依据：
段160 完工汇报 relay 108237 自选段161=close，
亦合分类清单顺序 close/sha256 取首个。
基线现读复核合段160 final：
fam_aligned 94604/94606、uncovered 2、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
dual_consistent 全真，1452 份 md5 对段160
final diffs0、dual 差 0，族计数 close1、
sha256 1。

## 真实现（extern core-link 第二十五批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂：
sa_std_close → sa_cx_fs_std_close
（n>=1）。单 helper value、无 prelude、
无 status 臂。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_close_cut，shadow 先行
dual 全零差后切。该名另在 core_externs 与
fs helper 名单（既有 sa_cx_fs_* helper
块承载），closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真
close 语义由既有
sa_cx_fs_std_close helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_std_close
一名程序红（基线 956d44e 亲核）：
fam_aligned 769、fam_uncovered 1、
uncovered_list [func|sa_std_close|
sa_std_close|false|true]。shadow
绿：aligned 770、uncovered 0、span_piece
1；切后绿：verdict/ref/span_from_family
770、span_piece_covered 0、
uncovered_list []。C md5
ea8d3d2896155133db64d96d750262bc 28083B
红/shadow/切三同，字节不变。

## 读数

shadow（69b14c1）：语料 fam_aligned
94604→94605、uncovered 2→1、named
59266→59267、declared 55097→55098、
families 5920→5921、ref_edges source
457140→457144、text_sa 281080→281084、
span_piece_covered 1、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、md5 diffs0。
切后（43261cf，final 现读复核）：
aligned 94605/94606、uncovered 1、
span_covered=span_exact=span_from_family
94605、span_piece 0、verdict/ref_from_
family 94605。剩余 1 = sha256 1
（族计数变化仅 close 1→0，其余逐名不变，
unc_removed 仅 sa_std_close×1、
unc_added 空，dual 差仅 close 一例
281fbab89b）。

478 四模式 1452 份 md5 同段160 final
diffs0，dual_consistent 全真，dual 差仅
close 一例族登记变化，text_only/list_only
0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（fresh 重跑同）。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；单跑 30s 四例解决
（acfa451075/ad9bab9cfa/e4bc24474d/
29755ec96b interp 与 C rc0、stdout 同；
9167d8f1f9 本轮全扫已 match），有效口径
match348/timeout7 同段160；
b035b476ae
thr_sig interp 30s 仍 timeout、C rc8、
stdout 同 1 字节。

pin blocklist161 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned887/uncovered1
sha256 残差/named567/unnamed320/
families18/declared548/closure_extra3，
refs SA_CORE_LINK,sa_cx_fs_std_close,
sa_p0,sa_std_close；条件
声明空/sha256-only/0 参不登记
extern_core、本名 1 参与多参仍登记；
1 名全量合成 ref 组差 0）。

suite 分段 2833/0/0 非 full（基线
2826+7；A450+450+450+1044=2394/0，
B426/0，尾13/0，67 调用恰覆盖一次；
A 整跑 570s 包装超时于 A1/A2 后 variant
自 git+pin 还原，A3/A4 以 SEG_ONLY 复跑
定版；A1/A2/A3/B/尾日志 md5 同段160
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 4d87a90b 含 blocklist161
7 名；test/test_sci.ml 分段 variant 已
还原为纯 pin 版，tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 199->200 末条
stream161-close-batch ruling107679；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
3d726487a08856a19360e5c1001fe80c6dfc257ae
07eabc7de16f22e00a06ad2。

## 结论

close 族 1 条/1 名真登记闭合切默认，
uncovered 2→1，fam_aligned
94605/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 1（sha256 1）。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推。

# RESULT ruili-c 段162 sha256 族真实现（2026-12-30）

依据 muse relay 107679「uncovered 最大族
真实现带测试，shadow 后 cut、仍不切默认，
推后报号，不等放行」+ 段161 完工汇报
relay 108293 自选段162=sha256 族清零 +
watch relay 108296 声明开工。用户
2026-12-28 终局令「分批清零后紧随刀五」：
本段清零，刀五留下一轮，本轮未开。基线
16e0b94efed02c3ea3719bb19773dd59e0ce6f48
（段161 RESULT，已推远端回读），DESIGN
3238a9b，shadow 73ba633，切 352e72a，pin
94225fc58f088be9549baca98efbaf9cf1d1aa30，
registry c888ed5。流式仍 shadow/env
门控，未切默认，未改 cap；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

uncovered 剩 1 末族：sha256（sa_sha256，
2f82dfa9f3 core_c，1 条/1 例/1 名）。
基线现读复核合段161 final：
fam_aligned 94605/94606、uncovered 1、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
dual_consistent 全真，1452 份 md5 对段161
final diffs0、dual 差 0，族计数 sha256 1。

## 真实现（extern core-link 第二十六批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂：
sa_sha256 → sa_cx_cr_hash
（n>=3）。单 helper value、无 prelude、
无 status 臂。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_sha256_cut，shadow 先行
dual 全零差后切。该名另在 core_externs 与
crypto_externs 名单（既有 sa_cx_cr_* helper
块承载），closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真
sha256 语义由既有
sa_cx_cr_hash(2,...) helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_sha256
一名程序红（基线 16e0b94 亲核）：
fam_aligned 343、fam_uncovered 1、
uncovered_list [func|sa_sha256|
sa_sha256|false|true]。shadow
绿：aligned 344、uncovered 0、span_piece
1；切后绿：verdict/ref/span_from_family
344、span_piece_covered 0、
uncovered_list []。C md5
cd4df9388568ab3c97877909dc8e20dc 49979B
红/shadow/切三同，字节不变。

## 读数

shadow（73ba633）：语料 fam_aligned
94605→94606、uncovered 1→0、named
59267→59268、declared 55098→55099、
families 5921→5922、ref_edges source
457144→457150、text_sa 281084→281090、
span_piece_covered 1、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、md5 diffs0。
切后（352e72a，final 现读复核）：
aligned 94606/94606、uncovered 0、
span_covered=span_exact=span_from_family
94606、span_piece 0、verdict/ref_from_
family 94606。剩余 0 清零
（族计数变化仅 sha256 1→0，其余逐名不变，
unc_removed 仅 sa_sha256×1、
unc_added 空，dual 差仅 sha256 一例
2f82dfa9f3）。

478 四模式 1452 份 md5 同段161 final
diffs0，dual_consistent 全真，dual 差仅
sha256 一例族登记变化，text_only/list_only
0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（fresh 重跑同）。478 全扫
match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；单跑 30s 三例解决
（acfa451075/ad9bab9cfa/e4bc24474d
interp 与 C rc0、stdout 同；
29755ec96b/9167d8f1f9 本轮全扫已 match），
有效口径 match348/timeout7 同段161；
b035b476ae
thr_sig interp 30s 仍 timeout、C rc8、
stdout 同 1 字节。

pin blocklist162 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned344/uncovered0
无残差/named273/unnamed71/
families15/declared257/closure_extra0，
refs SA_CORE_LINK,sa_cx_cr_hash,
sa_p0,sa_p1,sa_p2,sa_sha256；条件
声明空/0 参/2 参不登记
extern_core、本名 3 参与多参仍登记；
1 名全量合成 ref 组差 0）。清零连带：
旧残差见证 pin 123/124/129/146-161
共 19 块 73 检期望更新（uncovered
1→0、aligned/named/families/declared/
span 各 +1、uncovered_list []），
同 pin 提交内。

suite 分段 2840 非 full（基线 2833+7；
A450+449+450+1051，B426/0，尾13/0，
67 调用恰覆盖一次），通过 2839、失败 1：
唯一失败 emit_c core_http_client（A2），
基线 16e0b94 同范围 533 复现同红，
定性环境 loopback http、非本段回归
（该程序不声明 sa_sha256，语料 md5
diffs0）；A 包装 570s 超时于 A3 后
variant 自 git 还原，A3/A4 以 SEG_ONLY
复跑定版；A1/A3/B/尾日志 md5 同段161
9d453a81/234c347d/c6cf2b7d/e8e34230，
A4 c6cbee31 含 blocklist162 7 名；
test/test_sci.ml 分段 variant 已
还原为纯 pin 版，tracked 干净。

registry entries/candidates/tombstones
23/0/18 不变，change_log 200->201 末条
stream162-sha256-batch ruling107679；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
09d3ad5b7210d722b0a53e2650f9f841dc7615
d380bf2b51344c25c932640670。

## 结论

sha256 族 1 条/1 名真登记闭合切默认，
uncovered 1→0 清零，fam_aligned
94606/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五下一轮
（用户终局令），47 类型差与切默认
正交登记不变。残留如实：
uncovered 0；suite 1 失败为基线同红
环境项 core_http_client。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推。

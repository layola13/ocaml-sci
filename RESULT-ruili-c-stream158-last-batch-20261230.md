# RESULT ruili-c 段158 last 族真实现（2026-12-30）

依据 muse relay 107679「自选剩余最大族
真实现带测试，先回小节名，推后报号；
流式仍 shadow 不切默认」+ 整点催办
107764/107840/107920/107989/108054/
108129，watch relay 108146 回实况派续跑
收口。基线 c62883aec1a1e9e70e004fadc574
8876b478e0a6（段157 RESULT），DESIGN
f826e3a，shadow 3f10418，切 a7184fd，pin
bffcb7724c36a6de895b86a09e397fed84dc43d3，
registry aeea1cb。流式仍 shadow/env
门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

FAM146 清单 last 族 2 条/2 例/1 名：
sa_last_errno ×2（thr_gaps_src
6bf3e9b1be、146bb75a67），剩余最大族。
基线现读复核合段157 final：
fam_aligned 94600/94606、uncovered 6、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual 差 0、
dual_consistent 全真，族计数 last 2 最大、
其余 unicode1、fs1、close1、sha256 1。

## 真实现（extern core-link 第二十二批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂：
sa_last_errno → sa_cx_last_errno（n>=0，
守卫恒真，任意参声明均登记）。
单 helper value、无 prelude、无 status 臂。
每体 extern_core 动态族（root_names 段115
通道），refs 公式 SA_CORE_LINK + 自名 +
helper + 每参 sa_p<i>（+sa_fallible iff
fallible-or-status、+sa_fr iff status）。
独立标记 extern_core_last_cut，shadow
先行 dual 全零差后切。该名另在
core_externs 与 thr/fd/errno/signal
helper 名单（既有 sa_cx_last_errno
helper 块承载），closure_extra 不变 1031，
无 conditional/escapes 缺口冒充；真 errno
语义由既有 sa_cx_last_errno helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_last_errno 一名程序红
（基线 c62883a 亲核）：
fam_aligned 282、fam_uncovered 1、
uncovered_list [func|sa_last_errno|
sa_last_errno|false|true]。shadow 绿：
aligned 283、uncovered 0、span_piece 1；
切后绿：verdict/ref/span_from_family 283、
span_piece_covered 0、uncovered_list []。
C md5 8cc1ee39c171e05f9876b40c24f6a335
11066B 红/shadow/切三同，字节不变。

## 读数

shadow（3f10418）：语料 fam_aligned
94600→94602、uncovered 6→4、named
59262→59264、declared 55093→55095、
families 5916→5918、ref_edges source
457120→457126、text_sa 281060→281066、
span_piece_covered 2、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、md5 diffs0。
切后（a7184fd，final 亲跑复核）：
aligned 94602/94606、uncovered 4、
span_covered=span_exact=span_from_family
94602、span_piece 0、verdict/ref_from_
family 94602。剩余 4 = unicode1 + fs1 +
close1 + sha256 1（族计数变化仅
last 2→0，其余逐名不变，unc_removed 仅
sa_last_errno×2、unc_added 空，dual 差仅
last 两例 6bf3e9b1be/146bb75a67）。

478 四模式 1452 份 md5 同段157 final
diffs0，dual_consistent 全真，dual 差仅
last 两例族登记变化，text_only/list_only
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
同段157；b035b476ae thr_sig interp 30s
仍 timeout、C rc8、stdout 同 1 字节。

pin blocklist158 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned400/uncovered1
sha256 残差/named291/unnamed109/
families19/declared273/closure_extra0，
refs SA_CORE_LINK,sa_cx_last_errno,
sa_last_errno；条件声明空/sha256-only
不登记 extern_core、本名与多参仍登记；
1 名全量合成 ref 组差 0）。

suite 分段 2812/0/0 非 full（基线
2805+7；A450+450+450+1023=2373/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream158/tmpdir；A1/A2/A3/B/尾
日志 md5 同段157 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 6dfba4da
含 blocklist158 7 名；A3 首跑日志有
NUL 洞、复跑 450/0 定版；test/test_sci.ml
分段 variant 已还原为纯 pin 版，
tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 196->197 末条
stream158-last-batch ruling107679；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
2631aed1964488868373b1b1dbf4682278431f04
18bad8e0a56e62e42f6a9bc6。

## 结论

last 族 2 条/1 名真登记闭合切默认，
uncovered 6→4，fam_aligned
94602/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 4（unicode/fs/close/sha256
各 1）。held 与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/
memory，待 watch 核推。

# RESULT ruili-c 段157 io 族真实现（2026-12-30）

依据 muse relay 107007「uncovered 8 分类后
最大族真实现带测试，shadow 后 cut、仍不切
默认，先回小节名，推后报号，不等放行」+
整点催办 107096/107172/107244/107340/
107456/107570，watch relay 107573 回实况
派续跑收口。基线 c0105f5667a55803acd878d
666387c6625970fdf（段156 RESULT），DESIGN
2335682，shadow fddb57c，切 687ac8e，pin
0f33953，registry 8e9482f。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

FAM146 清单 io 族 2 条/2 例/1 名：
sa_io_read ×2（scanf_mix_src 726af4dbef、
getchar_mix_src 17dc9f1ff3），剩余并列
最大族。基线现读复核合段156 final：
fam_aligned 94598/94606、uncovered 8、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual 差 0、
dual_consistent 全真，族计数 io 2 并列
最大、其余同清单（last2、unicode1、fs1、
close1、sha256 1）。

## 真实现（extern core-link 第二十一批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂（57233）：
sa_io_read → sa_cx_io_read（n>=4）。
单 helper value、无 prelude、无 status 臂；
短参无登记（arity-fallback 路径）。每体
extern_core 动态族（root_names 段115
通道），refs 公式 SA_CORE_LINK + 自名 +
helper + 每参 sa_p<i>（+sa_fallible iff
fallible-or-status、+sa_fr iff status），
refs 行字母序（sa_cx_io_read 在
sa_io_read 前）。独立标记
extern_core_io_cut，shadow 先行
dual 全零差后切。该名另在 core_externs 与
io/time helper 名单（既有 sa_cx_io_read
helper 块承载），closure_extra 不变 1031，
无 conditional/escapes 缺口冒充；真 io
语义由既有 sa_cx_io_read helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_io_read 一名程序红
（基线 c0105f5 worktree 亲核）：
fam_aligned 300、fam_uncovered 1、
uncovered_list [func|sa_io_read|sa_io_read|
false|true]。shadow 绿：aligned 301、
uncovered 0、span_piece 1；切后绿：
verdict/ref/span_from_family 301、
span_piece_covered 0、uncovered_list []。
C md5 508ef0d7d825df99700dbec925ffea2f
40364B 红/shadow/切三同，字节不变。

## 读数

shadow（fddb57c）：语料 fam_aligned
94598→94600、uncovered 8→6、named
59260→59262、declared 55091→55093、
families 5914→5916、ref_edges source
457106→457120、text_sa 281046→281060、
span_piece_covered 2、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（687ac8e，final 亲跑复核）：aligned
94600/94606、uncovered 6、span_covered=
span_exact=span_from_family 94600、
span_piece 0、verdict/ref_from_family
94600。剩余 6 = last2 + unicode1 + fs1 +
close1 + sha256 1（族计数变化仅 io 2→0，
其余逐名不变，unc_removed 仅
sa_io_read×2、unc_added 空，dual 差仅
io 两例 726af4dbef/17dc9f1ff3）。

478 四模式 1452 份 md5 同段156 final
diffs0，dual_consistent 全真，dual 差仅
io 两例族登记变化，text_only/list_only
0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match343/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout12，silent0；单跑 30s 五例解决
（acfa451075/ad9bab9cfa/e4bc24474d/
29755ec96b/9167d8f1f9 interp 与 C rc0、
stdout 同），有效口径 match348/timeout7
同段156；b035b476ae thr_sig interp 30s
仍 timeout、C rc8、stdout 同 1 字节。

pin blocklist157 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned418/uncovered1
sha256 残差/named290/unnamed128/
families16/declared274/closure_extra0/
pieces1/ws2，refs SA_CORE_LINK,
sa_cx_io_read,sa_io_read,sa_p0..sa_p3；
条件声明空/sha256-only/短参不登记
extern_core、多参仍登记；1 名全量合成
roots1、aligned418/uncovered1、
families16、declared274、ref 组差 0；
A4 首跑 family_covers FAIL（refs 序
sa_cx_io_read 在前，pin 修正）复跑
1016/0/0 定版）。

suite 分段 2805/0/0 非 full（基线
2798+7；A450+450+450+1016=2366/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream157/tmpdir；A1/A2/A3/B/尾
日志 md5 同段156 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 ef919981
含 blocklist157 7 名；test/test_sci.ml
分段 variant 已还原为纯 pin 版，
tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 195->196 末条
stream157-io-batch ruling107007；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
c53340ada3f4e8819bd213dea193ad8aca84d4e80
20a5559ad7c842ed574486e。

## 结论

io 族 2 条/1 名真登记闭合切默认，
uncovered 8→6，fam_aligned
94600/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 6（last 2 最大）。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推。

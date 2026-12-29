# RESULT ruili-c 段154 signal 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段153完工汇报 relay 106163 自选下一段：
剩余最大族 signal 3 真实现带测试，不切默认。
基线 a2ac89b0c8078a5c802d317b40d51987bcaa4893，
DESIGN 5e2e726，shadow 43049df，切 36683d2，
pin bfddef5，registry b48f25d。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

接手说明：前 worker 超时中断时本地四提交
（DESIGN/shadow/cut/pin）已在、语料/minim/
hello/probe/suite/sweep 产物已落
.tmp/stream154/，tracked 干净。亲核四提交
diff 与 pin 真实性后补收口：当前 HEAD 亲跑
minim 切后、hello、语料 final 复核
（corpus-recheck 与 final dual 差 0）、
478 sweep 复跑、suite A4 带 TMPDIR 复跑
（日志 md5 与前 worker 同 fc05bd13；
未设 TMPDIR 的一次复跑在 stream141
single_fallback_ignored_lists 处
Sys_error Invalid argument 中断，
设 TMPDIR=.tmp/stream154/tmpdir 后
995/0/0 全过，属运行环境口径非 pin 缺陷），
其余分段日志复核后沿用。

## 目标族与基线复核

FAM146 清单 signal 族 3 条/3 例/1 名：
sa_signal_pending ×3（6bf3e9b1be、
146bb75a67、b035b476ae），剩余最大族。
基线现读复核合段153 final：
fam_aligned 94591/94606、uncovered 15、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual_consistent 全真，
族计数 signal 3 最大、其余同清单。

## 真实现（extern core-link 第十八批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂（54944）：
sa_signal_pending → sa_cx_signal_pending
（n>=0）。单 helper value、无 prelude、
无 status 臂；守卫恒真，无 arity-fallback
路径。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_signal_cut，shadow 先行
dual 全零差后切。该名另在 core_externs
（既有 sa_cx_signal_pending helper 块承载），
closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真 signal
语义由既有 sa_cx_signal_pending helper
承载，本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_signal_pending 一名
程序红：fam_aligned 282、fam_uncovered 1、
uncovered_list [func|sa_signal_pending|
sa_signal_pending|false|true]。shadow 绿：
aligned 283、uncovered 0、span_piece 1；
切后绿：verdict/ref/span_from_family 283、
span_piece_covered 0、uncovered_list []
（接手当前 HEAD 亲跑同读数）。
C md5 781b1f7ad3dd0d3fb82d09540ed49850
11791B 红/shadow/切三同，字节不变。

## 读数

shadow（43049df）：语料 fam_aligned
94591→94594、uncovered 15→12、named
59253→59256、declared 55084→55087、
families 5907→5910、ref_edges source
457054→457063、text_sa 280994→281003、
span_piece_covered 3、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（36683d2，final 与接手 recheck 复跑）：
aligned 94594/94606（99.99%）、
uncovered 12、span_covered=span_exact=
span_from_family 94594、span_piece 0、
verdict/ref_from_family 94594。剩余 12 =
aes2 + bcrypt2 + io2 + last2 + unicode1 +
fs1 + close1 + sha256 1（族计数变化仅
signal 3→0，其余逐名不变，unc_removed
仅 sa_signal_pending 3、unc_added 空）。

478 四模式 1452 份 md5 同段153 final
diffs0，dual_consistent 全真，dual 差仅
signal 三例（6bf3e9b1be/146bb75a67/
b035b476ae）族登记变化，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（接手现生成复核同）。478 全扫
接手复跑 match345/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout10，silent0；单跑 30s 三例解决
（acfa451075/ad9bab9cfa/e4bc24474d
interp 与 C rc0、stdout 同），有效口径
match348/timeout7 同段153；
b035b476ae thr_sig interp 30s 仍
timeout、C rc8、stdout 同 1 字节。

pin blocklist154 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned291/uncovered1
aes 残差/named186/unnamed105/families16/
declared168/closure_extra0/pieces1/ws2，
refs SA_CORE_LINK,sa_cx_signal_pending,
sa_signal_pending；条件声明空/aes-only/
signal_watch-only 不登记 extern_core、
多参仍登记；1 名全量合成 roots1、
aligned291/uncovered1、families16、
declared168、ref 组差 0）。

suite 分段 2784/0/0 非 full（基线
2777+7；A450+450+450+995=2345/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream154/tmpdir；A1/A2/A3/B/尾
日志 md5 同段153 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 fc05bd13
含 blocklist154 7 名，接手带 TMPDIR
复跑 A4 日志 md5 同）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 192->193 末条
stream154-signal-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
4e47d008c458ccf6e1acd37d4d935372e2d7802c
92f0b7d2c66ea89e58e72047。

## 结论

signal 族 3 条/1 名真登记闭合切默认，
uncovered 15→12，fam_aligned
94594/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 12（aes/bcrypt/io/last 各 2
并列最大）。held 与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推。

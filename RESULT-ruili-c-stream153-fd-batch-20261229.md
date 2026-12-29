# RESULT ruili-c 段153 fd 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段152完工汇报 relay 106099 自选下一段：
剩余最大族 fd 3 真实现带测试，不切默认。
基线 f5742a526642b85c50e6a89b8744ce70602d4048，
DESIGN 21c2fb5，shadow d50614e，切 391cce1，
pin 8d443de，registry 0d744e2。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

接手说明：前 worker 超时中断时本地四提交
（DESIGN/shadow/cut/pin）已在、语料/minim/
hello/probe 产物已落 .tmp/stream153/，
test/test_sci.ml 留分段 variant 残留
（OC1 门控 + 删尾部调用，+18/-40）；
亲核确认为分段残留非 pin 修正，已还原
纯 pin 版（git checkout）后重跑 suite
分段全量，其余产物复核后沿用。

## 目标族与基线复核

FAM146 清单 fd 族 3 条/3 例/1 名：
sa_fd_write ×3（6bf3e9b1be、146bb75a67、
b035b476ae），与 signal3 并列最大。
基线现读复核合段152 final：
fam_aligned 94588/94606、uncovered 18、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual_consistent 全真，
族计数 fd 3/signal 3 最大、其余同清单。

## 真实现（extern core-link 第十七批）

core_batch_refs 逐臂著录 1 名，arity 守卫
镜像 emit_core 臂（54938）：
sa_fd_write → sa_cx_fd_write（n>=3）。
单 helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_fd_cut，shadow 先行
dual 全零差后切。该名另在 core_externs
（既有 sa_cx_fd_write helper 块承载），
closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真 fd 语义
由既有 sa_cx_fd_write helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_fd_write 一名程序红：
fam_aligned 282、fam_uncovered 1、
uncovered_list [func|sa_fd_write|
sa_fd_write|false|true]。shadow 绿：
aligned 283、uncovered 0、span_piece 1；
切后绿：verdict/ref/span_from_family 283、
span_piece_covered 0、uncovered_list []。
C md5 21987eedfc83fcc723e6b56488dab3f5
11413B 红/shadow/切三同，字节不变。

## 读数

shadow（d50614e）：语料 fam_aligned
94588→94591、uncovered 18→15、named
59250→59253、declared 55081→55084、
families 5904→5907、ref_edges source
457036→457054、text_sa 280976→280994、
span_piece_covered 3、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（391cce1，final 复跑）：aligned
94591/94606（99.98%）、uncovered 15、
span_covered=span_exact=span_from_family
94591、span_piece 0、verdict/ref_from_
family 94591。剩余 15 = signal3 + aes2 +
bcrypt2 + io2 + last2 + unicode1 + fs1 +
close1 + sha256 1（族计数变化仅
fd 3→0，其余逐名不变，unc_removed 仅
sa_fd_write 3、unc_added 空）。

478 四模式 1452 份 md5 同段152 final
diffs0，dual_consistent 全真，dual 差仅
fd 三例（6bf3e9b1be/146bb75a67/
b035b476ae）族登记变化，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（现生成复核同）。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0，与段152 sweep 同构；有效口径
match348/timeout7 同段152（C 字节 md5
diffs0 + sweep 同构）；b035b476ae
thr_sig interp 仍 timeout、C rc8。

pin blocklist153 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned291/uncovered1
aes 残差/named186/unnamed105/families16/
declared168/closure_extra0/pieces1/ws2，
refs SA_CORE_LINK,sa_cx_fd_write,
sa_fd_write,sa_p0,sa_p1,sa_p2；条件声明
空/aes-only 不登记 extern_core；1 名全量
合成 roots1、aligned291/uncovered1、
families16、declared168、ref 组差 0）。

suite 分段 2777/0/0 非 full（基线
2770+7；A450+450+450+988=2338/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream153/tmpdir；
A1/A2/A3/B/尾日志 md5 同段152
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 5ce98103 含 blocklist153
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 191->192 末条
stream153-fd-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
26c775230dfac9198fa452c4cafcf7b8cac2416
bf3ceef8894146523f47f37d1。

## 结论

fd 族 3 条/1 名真登记闭合切默认，
uncovered 18→15，fam_aligned 94591/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 15（signal3
最大）。held 与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推。

# RESULT ruili-c 段148 process11 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段147完工汇报 relay 105770 自选下一段：
剩余最大族 process11 真实现带测试，不切默认。
基线 770e4ce900697d620b707bda08decce21361b1db，
DESIGN 2318df4，shadow 81c8259，切 edb8dfb，
pin e159d42，registry d041bc3。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族与基线复核

FAM146 清单 process 族 11 条/4 例/5 名，
全 sa_std_process_*（child_id×3、close×3、
spawn×3、id×1、send_signal×1）。基线现读
复核合段147 final：fam_aligned 94551/94606、
uncovered 55、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0，
族计数 process11 最大、其余同清单。

## 真实现（extern core-link 第十二批）

core_batch_refs 逐臂著录 5 名，arity 守卫
镜像 emit_core 臂：spawn → sa_cx_proc_arm
（n>=3，proc_simple/proc_arm_call 单
helper）；child_id → sa_cx_proc_child_id
（n>=2）；send_signal → sa_cx_proc_signal
（n>=2）；close → sa_cx_proc_close（n>=1）；
id → sa_cx_proc_id_field（无守卫）。全单
helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_process_cut，shadow 先行
dual 全零差后切。5 名另在 core_externs 与
proc_externs 名单（既有 proc helper 块
承载），closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真 process
语义由既有 sa_cx_proc_* guard mirror
承载，本段不新增语义。bin/main.ml、
lib/compile.ml diff0。

minim 先败后过：process 五名程序
（spawn/child_id/send_signal/close/id）红：
fam_aligned 843、fam_uncovered 5、
uncovered_list 五名全 func|sa_std_process_*|
...|false|true。shadow 绿：aligned 848、
uncovered 0、span_piece_covered 5；
切后绿：verdict/ref/span_from_family 848、
span_piece_covered 0、uncovered_list []。
C md5 a1aa415772e0b103c46fc1bc33e92cc1
红/shadow/切三同，字节不变。

## 读数

shadow（81c8259）：语料 fam_aligned
94551→94562、uncovered 55→44、named
59213→59224、declared 55044→55055、
families 5867→5878、ref_edges 双侧各 +53
（source 456837→456890、text_sa
280781→280834）、span_piece_covered 11、
fam 名/判定/straddle/declared-missing/
overlap、ref 组 missing/extra/mismatch、
closure-missing、decl-missing 全 0、
ref_fallback 0、closure_extra 1031 不变、
fine_anchored 94606/derived 0、md5 diffs0。
切后（edb8dfb，final 复跑）：aligned
94562/94606（99.9%）、uncovered 44、
span_covered=span_exact=span_from_family
94562、span_piece 0、verdict/ref_from_family
94562。剩余 44 = ws9 + pthread7 + http2 5 +
net5 + fd3 + signal3 + aes2 + bcrypt2 +
io2 + last2 + unicode1 + fs1 + close1 +
sha256 1（族计数变化仅 process 11→0，
其余不变）。

478 四模式 1452 份 md5 同段147 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match345/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout10，silent0；单跑 30s 三例解决
（e4bc24474d/acfa451075/ad9bab9cfa
interp/C rc0 stdout 同），有效口径
match348/timeout7 同段147；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist148 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned856/uncovered1
aes 残差/named490/unnamed366/families20/
declared471/closure_extra3/pieces 全1/ws
spawn2 余1；arity-fallback spawn 二参
登记 weak 非 core；空/aes-only/
arity-fallback 不登记 extern_core；
5 名全量合成 roots5、aligned856/
uncovered1、families20、declared471、
ref 组差 0）。

suite 分段 2742/0/0 非 full（基线
2735+7；A450+450+450+953=2303/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream148/tmpdir；
A1/A2/A3/B/尾日志 md5 同段147
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 676f1110 含 blocklist148
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 186->187 末条
stream148-process11-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
c5ef9a2167263898c622639ce99a818a10267879
9f452cc352fb498bb0aa7eef。

## 结论

process11 族 11 条/5 名真登记闭合切默认，
uncovered 55→44，fam_aligned 94562/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 44（ws9
最大）、sa_std_tls_server_buffer_data
未登记（语料无条目）。held 与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推。

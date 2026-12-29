# RESULT ruili-c 段151 http2 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段150完工汇报 relay 106002 自选下一段：
剩余最大族 http2 5 真实现带测试，不切默认。
基线 47c782d626e238dc70d86afe733a591f096d0596，
DESIGN f8d7a67，shadow f0928a8，切 16a80be，
pin 90e6139，registry 088049c。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族与基线复核

FAM146 清单 http2 族 5 条/1 例/5 名：
sa_std_http2_get_packed_settings、
sa_std_http2_get_unpacked_settings_json、
sa_std_http2_buffer_data、
sa_std_http2_buffer_len、
sa_std_http2_buffer_free，各 ×1。基线现读
复核合段150 final：fam_aligned 94578/94606、
uncovered 28、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0，
族计数 http2 5 与 net5 并列最大、其余同清单。

## 真实现（extern core-link 第十五批）

core_batch_refs 逐臂著录 5 名，arity 守卫
镜像 emit_core 臂（55344 packed、55349
unpacked、55369 data、55409 len、55449
free）：get_packed_settings →
sa_cx_probe_packed（n>=3）；
get_unpacked_settings_json →
sa_cx_probe_unpacked（n>=3）；buffer_data →
sa_cx_probe_data（n>=1）；buffer_len →
sa_cx_probe_len（n>=1）；buffer_free →
sa_cx_probe_free（n>=1）。全单 helper
value、无 prelude、无 status 臂；守卫下
weak stub 登记。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_http2_cut，shadow 先行
dual 全零差后切。五名另在 core_externs 与
probe helper 名单（既有 sa_cx_probe_*
helper 块承载），closure_extra 不变 1031，
无 conditional/escapes 缺口冒充；真 http2
语义由既有 sa_cx_probe_* guard mirror
承载，本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：http2 五名程序红：
fam_aligned 291、fam_uncovered 5、
uncovered_list 五名全 func|sa_std_http2_*|
...|false|true。shadow 绿：aligned 296、
uncovered 0、span_piece_covered 5；
切后绿：verdict/ref/span_from_family 296、
span_piece_covered 0、uncovered_list []。
C md5 708e0a1ea1e25c3a7868f26f79d5d8bd
红/shadow/切三同，字节不变。

## 读数

shadow（f0928a8）：语料 fam_aligned
94578→94583、uncovered 28→23、named
59240→59245、declared 55071→55076、
families 5894→5899、ref_edges source
456982→457006、text_sa 280922→280946、
span_piece_covered 5、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（16a80be，final 复跑）：aligned
94583/94606（99.9%）、uncovered 23、
span_covered=span_exact=span_from_family
94583、span_piece 0、verdict/ref_from_
family 94583。剩余 23 = net5 + fd3 +
signal3 + aes2 + bcrypt2 + io2 + last2 +
unicode1 + fs1 + close1 + sha256 1（族
计数变化仅 http2 5→0，其余逐名不变）。

478 四模式 1452 份 md5 同段150 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（现生成复核同）。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；单跑 30s 四例解决
（29755ec96b/acfa451075/ad9bab9cfa/
e4bc24474d interp/C rc0 stdout 同），有效
口径 match348/timeout7 同段150；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist151 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned304/uncovered1
aes 残差/named232/unnamed72/families19/
declared215/closure_extra5/pieces 全1/
ws packed2 余1；arity-fallback packed
二参不登记 extern_core；空/aes-only/
arity-fallback 不登记 extern_core；
5 名全量合成 roots5、aligned304/
uncovered1、families19、declared215、
ref 组差 0）。

suite 分段 2763/0/0 非 full（基线
2756+7；A450+450+450+974=2324/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream151/tmpdir；
A1/A2/A3/B/尾日志 md5 同段150
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 ce2587d7 含 blocklist151
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 189->190 末条
stream151-http2-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
0c3e90c9d8ce53949c2432da6e13f97861e645d6
94e186eaa4c89bec55b027ef。

## 结论

http2 族 5 条/5 名真登记闭合切默认，
uncovered 28→23，fam_aligned 94583/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 23（net5 最大）、
sa_std_tls_server_buffer_data
未登记（语料无条目）。held 与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推。

# RESULT ruili-c 段152 net 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段151完工汇报 relay 106069 自选下一段：
剩余最大族 net 5 真实现带测试，不切默认。
基线 a75031fcae220d5d343c49d19b4934ebb45ec778，
DESIGN d9ea2d2，shadow 610eff4，切 6b9eeba，
pin d1f3e44，registry 582454d。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族与基线复核

FAM146 清单 net 族 5 条/3 例/5 名：
sa_std_net_interface_addresses_json、
sa_std_net_to_socket_addr_first、
sa_std_net_unix_listen、
sa_std_net_unix_connect、
sa_std_net_tcp_stream_write，各 ×1。基线现读
复核合段151 final：fam_aligned 94583/94606、
uncovered 23、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0、
dual_diff 0，族计数 net 5 最大、其余同清单。

## 真实现（extern core-link 第十六批）

core_batch_refs 逐臂著录 5 名，arity 守卫
镜像 emit_core 臂（58281 tcp_write、
58700 unix_listen、58709 unix_connect、
58925 interface、58952 to_addr）：
interface_addresses_json →
sa_cx_net_ifaddrs_json（n>=1）；
to_socket_addr_first →
sa_cx_net_to_addr_first（n>=4）；unix_listen
→ sa_cx_net_unix_listen_path（n>=3）；
unix_connect →
sa_cx_net_unix_connect_path（n>=3）；
tcp_stream_write →
sa_cx_net_stream_write_std（n>=4）。全单
helper value、无 prelude、无 status 臂；
守卫下 weak stub 登记。每体 extern_core
动态族（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_net_cut，shadow 先行
dual 全零差后切。五名另在 core_externs
（既有 sa_cx_net_* helper 块承载），
closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真 net 语义由
既有 sa_cx_net_* helper 承载，本段不新增
语义。bin/main.ml、lib/compile.ml diff0
（对基线现核）。

minim 先败后过：net 五名程序红：
fam_aligned 777、fam_uncovered 5、
uncovered_list 五名全 func|sa_std_net_*|
...|false|true。shadow 绿：aligned 782、
uncovered 0、span_piece_covered 5；
切后绿：verdict/ref/span_from_family 782、
span_piece_covered 0、uncovered_list []。
C md5 7e137dede7d7884037b59becd1bead9b
72045B 红/shadow/切三同，字节不变。

## 读数

shadow（610eff4）：语料 fam_aligned
94583→94588、uncovered 23→18、named
59245→59250、declared 55076→55081、
families 5899→5904、ref_edges source
457006→457036、text_sa 280946→280976、
span_piece_covered 5、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（6b9eeba，final 复跑）：aligned
94588/94606（99.9%）、uncovered 18、
span_covered=span_exact=span_from_family
94588、span_piece 0、verdict/ref_from_
family 94588。剩余 18 = fd3 + signal3 +
aes2 + bcrypt2 + io2 + last2 + unicode1 +
fs1 + close1 + sha256 1（族计数变化仅
net 5→0，其余逐名不变）。

478 四模式 1452 份 md5 同段151 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（现生成复核同）。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；单跑 30s 四例解决
（29755ec96b/acfa451075/ad9bab9cfa/
e4bc24474d interp/C rc0 stdout 同），有效
口径 match348/timeout7 同段151；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist152 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned790/uncovered1
aes 残差/named469/unnamed321/families21/
declared450/closure_extra3/pieces 全1/
ws interface2 余1；arity-fallback
to_socket_addr_first 三参不登记
extern_core；空/aes-only/arity-fallback
不登记 extern_core；5 名全量合成 roots5、
aligned790/uncovered1、families21、
declared450、ref 组差 0）。

suite 分段 2770/0/0 非 full（基线
2763+7；A450+450+450+981=2331/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream152/tmpdir；
A1/A2/A3/B/尾日志 md5 同段151
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 d00ca969 含 blocklist152
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 190->191 末条
stream152-net-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
769263584a97797f59df4ca43bdd4606b9e62491
ce7487c2af3eae66e02b9499。

## 结论

net 族 5 条/5 名真登记闭合切默认，
uncovered 23→18，fam_aligned 94588/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 18（fd3/signal3
并列最大）。held 与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推。

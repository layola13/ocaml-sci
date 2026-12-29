# RESULT ruili-c 段156 bcrypt 族真实现（2026-12-30）

依据 muse relay 106723「若 seg155 已完工报号
并自选下一段开工，不等放行」+ 段155 完工
汇报 relay 106906 自选段156：剩余并列最大
族 bcrypt 2 真实现带测试，不切默认流式。
基线 808f54e4882bb4b6a126eceadba4afa5a70efa9c，
DESIGN 8223ea0，shadow 6dedb79，切 f7a14f9，
pin 25d4040，registry 87f7e8c。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读汇报。

## 目标族与基线复核

FAM146 清单 bcrypt 族 2 条/1 例/2 名：
sa_bcrypt_hash ×1、sa_bcrypt_verify ×1
（同例 35777ba082），剩余并列最大族。
基线现读复核合段155 final：
fam_aligned 94596/94606、uncovered 10、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual_consistent 全真，
族计数 bcrypt 2 并列最大、其余同清单。

## 真实现（extern core-link 第二十批）

core_batch_refs 逐臂著录 2 名，arity 守卫
镜像 emit_core 臂（55355/55362）：
sa_bcrypt_hash → sa_cx_bcrypt_hash（n>=6）、
sa_bcrypt_verify → sa_cx_bcrypt_verify
（n>=5）。双臂各单 helper value、无 prelude、
无 status 臂；短参无登记（arity-fallback
路径）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_bcrypt_cut，shadow 先行
dual 全零差后切。两名另在 core_externs 与
bcrypt_externs/bcrypt_present 族（既有
sa_cx_bcrypt_* helper 块承载），
closure_extra 不变 1031，无 conditional/
escapes 缺口冒充；真 bcrypt 语义由既有
sa_cx_bcrypt_hash/verify helper 承载，
本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_bcrypt_hash/verify
两名程序红：fam_aligned 241、fam_uncovered
2、uncovered_list [func|sa_bcrypt_hash|
sa_bcrypt_hash|false|true、
func|sa_bcrypt_verify|sa_bcrypt_verify|
false|true]。shadow 绿：aligned 243、
uncovered 0、span_piece 2；切后绿：
verdict/ref/span_from_family 243、
span_piece_covered 0、uncovered_list []。
C md5 85bf96741cd831206320131d4b2ad93c
59561B 红/shadow/切三同，字节不变。

## 读数

shadow（6dedb79）：语料 fam_aligned
94596→94598、uncovered 10→8、named
59258→59260、declared 55089→55091、
families 5912→5914、ref_edges source
457089→457106、text_sa 281029→281046、
span_piece_covered 2、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（f7a14f9，final）：aligned 94598/94606、
uncovered 8、span_covered=span_exact=
span_from_family 94598、span_piece 0、
verdict/ref_from_family 94598。剩余 8 =
io2 + last2 + unicode1 + fs1 + close1 +
sha256 1（族计数变化仅 bcrypt 2→0，
其余逐名不变，unc_removed 仅
sa_bcrypt_hash/verify 各 1、unc_added 空，
dual 差仅 bcrypt 一例 35777ba082）。

478 四模式 1452 份 md5 同段155 final
diffs0，dual_consistent 全真，dual 差仅
bcrypt 一例（35777ba082）族登记变化，
text_only/list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match344/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout11，silent0；单跑 30s 四例解决
（acfa451075/ad9bab9cfa/e4bc24474d/
29755ec96b interp 与 C rc0、stdout 同），
有效口径 match348/timeout7 同段155；
b035b476ae thr_sig interp 30s 仍
timeout、C rc8、stdout 同 1 字节。

pin blocklist156 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned360/uncovered1
sha256 残差/named288/unnamed72/families17/
declared272/closure_extra0/pieces0/ws2/1，
refs SA_CORE_LINK,sa_bcrypt_hash/verify,
sa_cx_bcrypt_hash/verify,sa_p0..sa_p5/sa_p4；
条件声明空/sha256-only/短参不登记
extern_core、多参仍登记；2 名全量合成
roots2、aligned360/uncovered1、families17、
declared272、ref 组差 0）。

suite 分段 2798/0/0 非 full（基线
2791+7；A450+450+450+1009=2359/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream156/tmpdir；A1/A2/A3/B/尾
日志 md5 同段155 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 51cabc6e
含 blocklist156 7 名；A4 首跑 pt1 spawn
nul file 一例 FAIL（pty flake，interp/c/
asm 三路 rc 均 42），A4 复跑 1009/0/0
定版；test/test_sci.ml 分段 variant 已
还原为纯 pin 版，tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 194->195 末条
stream156-bcrypt-batch ruling106723；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
467a9f43f1f95f2778eea0fbba40f97df654174c7
f2f5aedb79bfb2e7605c857。

## 结论

bcrypt 族 2 条/2 名真登记闭合切默认，
uncovered 10→8，fam_aligned
94598/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 8（io/last 各 2 并列最大）。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推。

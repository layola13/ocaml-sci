# RESULT ruili-c 段155 aes 族真实现（2026-12-29）

依据 muse relay 106417「段154完工 c64b57e8
已入账；立即开段155 uncovered 下一族真实现
带测试，先回小节名，完工推远端回读报号，
仍不切默认流式」+ 106848 整点催办，watch
relay 106892 回实况并派续跑收口；依据链含
105690 转用户令「暂停向主会话汇报，成员
自己小组消化、自己抓主意推进」+ 段154完工
汇报 relay 106393 自选段155：剩余并列最大
族 aes 2 真实现带测试，不切默认。基线
c64b57e8be3ea5c829882cfed2eb589125dbd4e9，
DESIGN 67c3545，shadow 87de7e8，切 ca05ab3，
pin d874011，registry d57858d。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

接手说明：前 worker 中断时本地四提交
（DESIGN/shadow/cut/pin）已在、语料/minim/
hello/probe/suite 产物已落 .tmp/stream155/，
tracked 干净，但 478 sweep 只跑到
381/478 目录、sweep.log 仅 cases 478，
未完。亲核四提交 diff 与 pin 真实性后补
收口：当前 HEAD 亲跑 minim 切后、hello、
语料 final 复核（corpus-recheck 与 final
dual 差 0）、478 sweep 全量复跑 + 30s
单跑三例、suite A4 带 TMPDIR 复跑
（日志 md5 与前 worker 同 cba8558d，
1002/0/0），其余分段日志复核后沿用。

## 目标族与基线复核

FAM146 清单 aes 族 2 条/1 例/2 名：
sa_aes_gcm_encrypt ×1、sa_aes_gcm_decrypt
×1（同例 8b38274649），剩余并列最大族。
基线现读复核合段154 final：
fam_aligned 94594/94606、uncovered 12、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0、dual_consistent 全真，
族计数 aes 2 并列最大、其余同清单。

## 真实现（extern core-link 第十九批）

core_batch_refs 逐臂著录 2 名，arity 守卫
镜像 emit_core 臂（55260/55267）：
sa_aes_gcm_encrypt → sa_cx_aes_gcm（n>=10）、
sa_aes_gcm_decrypt → sa_cx_aes_gcm（n>=10）。
双臂同 helper、单 helper value、无 prelude、
无 status 臂；n<10 无登记（arity-fallback
路径）。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_aes_cut，shadow 先行
dual 全零差后切。两名另在 core_externs 与
aes_externs/aes_present 族（既有
sa_cx_aes_* helper 块承载），closure_extra
不变 1031，无 conditional/escapes 缺口
冒充；真 AES-GCM 语义由既有 sa_cx_aes_gcm
helper 承载，本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：sa_aes_gcm_encrypt/decrypt
两名程序红：fam_aligned 234、fam_uncovered
2、uncovered_list [func|sa_aes_gcm_encrypt|
sa_aes_gcm_encrypt|false|true、
func|sa_aes_gcm_decrypt|sa_aes_gcm_decrypt|
false|true]。shadow 绿：aligned 236、
uncovered 0、span_piece 2；切后绿：
verdict/ref/span_from_family 236、
span_piece_covered 0、uncovered_list []
（接手当前 HEAD 亲跑同读数）。
C md5 9520ff6c10617d82f74174133ed97700
46308B 红/shadow/切三同，字节不变。

## 读数

shadow（87de7e8）：语料 fam_aligned
94594→94596、uncovered 12→10、named
59256→59258、declared 55087→55089、
families 5910→5912、ref_edges source
457063→457089、text_sa 281003→281029、
span_piece_covered 2、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（ca05ab3，final 与接手 recheck 复跑）：
aligned 94596/94606（99.99%）、
uncovered 10、span_covered=span_exact=
span_from_family 94596、span_piece 0、
verdict/ref_from_family 94596。剩余 10 =
bcrypt2 + io2 + last2 + unicode1 + fs1 +
close1 + sha256 1（族计数变化仅
aes 2→0，其余逐名不变，unc_removed
仅 sa_aes_gcm_encrypt/decrypt 各 1、
unc_added 空，dual 差仅 aes 一例
8b38274649）。

478 四模式 1452 份 md5 同段154 final
diffs0，dual_consistent 全真，dual 差仅
aes 一例（8b38274649）族登记变化，
text_only/list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变（接手现生成复核同）。478 全扫
接手复跑 match345/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout10，silent0；单跑 30s 三例解决
（acfa451075/ad9bab9cfa/e4bc24474d
interp 与 C rc0、stdout 同），有效口径
match348/timeout7 同段154；
b035b476ae thr_sig interp 30s 仍
timeout、C rc8、stdout 同 1 字节。

pin blocklist155 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned353/uncovered1
sha256 残差/named282/unnamed71/families17/
declared266/closure_extra0/pieces0/ws2/1，
refs SA_CORE_LINK,sa_aes_gcm_encrypt/
decrypt,sa_cx_aes_gcm,sa_p0..sa_p9；
条件声明空/sha256-only/短参不登记
extern_core、多参仍登记；2 名全量合成
roots2、aligned353/uncovered1、families17、
declared266、ref 组差 0；旧 aes 残差 pin
十二处（blocklist123/124/129/146-154）
迁 sha256 残差，计数逐 pin 重探）。

suite 分段 2791/0/0 非 full（基线
2784+7；A450+450+450+1002=2352/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin </dev/null，TMPDIR 落
.tmp/stream155/tmpdir；A1/A2/A3/B/尾
日志 md5 同段154 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 cba8558d
含 blocklist155 7 名，接手带 TMPDIR
复跑 A4 日志 md5 同；test/test_sci.ml
分段 variant 已还原为纯 pin 版，
tracked 干净）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 193->194 末条
stream155-aes-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
130c1a254b8ac57d37f8e0fe494dc3d2b0f8b96f0
53d5e239a855e912851347a。

## 结论

aes 族 2 条/2 名真登记闭合切默认，
uncovered 12→10，fam_aligned
94596/94606，默认/hello 字节不变。
流式仍 shadow，未切默认。刀五、47 类型差
与切默认正交登记不变。残留如实：
uncovered 10（bcrypt/io/last 各 2
并列最大）。held 与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推。

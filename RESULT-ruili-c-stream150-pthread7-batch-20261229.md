# RESULT ruili-c 段150 pthread7 族真实现（2026-12-29）

依据 muse relay 105690 转用户令「暂停向主会话
汇报，成员自己小组消化、自己抓主意推进」+
段149完工汇报 relay 105937 自选下一段：
剩余最大族 pthread7 真实现带测试，不切默认。
基线 1d476a84d3dbc6840b72623e700ba8187ccc78ee，
DESIGN 72f0965，shadow bf10546，切 dfb1f64，
pin 2aa548d，registry 6d1a2e9。流式仍
shadow/env 门控，未切默认；held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、47 类型差未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读组内汇报。

## 目标族与基线复核

FAM146 清单 pthread 族 7 条/3 例/3 名：
pthread_spawn×3、sa_pthread_join×3、
pthread_drop×1。基线现读复核合段149 final：
fam_aligned 94571/94606、uncovered 35、
四模式总量默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only 32385693、
1452 份 md5 diffs0，族计数 pthread7 最大、
其余同清单。

## 真实现（extern core-link 第十四批）

core_batch_refs 逐臂著录 3 名，arity 守卫
镜像 emit_core 臂：pthread_spawn →
sa_cx_tk_pthread_spawn（n>=2）；
sa_pthread_join → sa_cx_tk_pthread_join
（n>=1）；pthread_drop →
sa_cx_tk_pthread_drop（n>=1）。全单 helper
value、无 prelude、无 status 臂；守卫下
weak stub 登记。每体 extern_core 动态族
（root_names 段115 通道），refs 公式
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i>
（+sa_fallible iff fallible-or-status、
+sa_fr iff status）。独立标记
extern_core_pthread_cut，shadow 先行
dual 全零差后切。三名另在 core_externs 与
task_externs 名单（既有 tk helper 块承载），
closure_extra 不变 1031，无
conditional/escapes 缺口冒充；真 pthread
语义由既有 sa_cx_tk_pthread_* guard mirror
承载，本段不新增语义。bin/main.ml、
lib/compile.ml diff0（对基线现核）。

minim 先败后过：pthread 三名程序红：
fam_aligned 413、fam_uncovered 3、
uncovered_list 三名全 func|*pthread*|
...|false|true。shadow 绿：aligned 416、
uncovered 0、span_piece_covered 3；
切后绿：verdict/ref/span_from_family 416、
span_piece_covered 0、uncovered_list []。
C md5 35b799c8e0f9636250a7a093e73ad121
红/shadow/切三同，字节不变。

## 读数

shadow（bf10546）：语料 fam_aligned
94571→94578、uncovered 35→28、named
59233→59240、declared 55064→55071、
families 5887→5894、ref_edges source
456948→456982、text_sa 280892→280922、
span_piece_covered 7、fam 名/判定/
straddle/declared-missing/overlap、ref 组
missing/extra/mismatch、closure-missing、
decl-missing 全 0、ref_fallback 0、
closure_extra 1031 不变、fine_anchored
94606/derived 0、md5 diffs0。切后
（dfb1f64，final 复跑）：aligned
94578/94606（99.9%）、uncovered 28、
span_covered=span_exact=span_from_family
94578、span_piece 0、verdict/ref_from_
family 94578。剩余 28 = http2 5 + net5 +
fd3 + signal3 + aes2 + bcrypt2 + io2 +
last2 + unicode1 + fs1 + close1 +
sha256 1（族计数变化仅 pthread 7→0，
其余逐名不变）。

478 四模式 1452 份 md5 同段149 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match344/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout11，silent0；单跑 30s 四例解决
（29755ec96b/acfa451075/ad9bab9cfa/
e4bc24474d interp/C rc0 stdout 同），有效
口径 match348/timeout7 同段149；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist150 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned424/uncovered1
aes 残差/named281/unnamed143/families16/
declared237/closure_extra260/pieces 全1/
ws spawn2 余1；arity-fallback spawn 一参
登记 weak 非 core；空/aes-only/
arity-fallback 不登记 extern_core；
3 名全量合成 roots3、aligned424/
uncovered1、families16、declared237、
ref 组差 0）。

suite 分段 2756/0/0 非 full（基线
2749+7；A450+450+450+967=2317/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream150/tmpdir；
A1/A2/A3/B/尾日志 md5 同段149
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 0f83b246 含 blocklist150
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 188->189 末条
stream150-pthread7-batch ruling105690；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
0735ffc8eac4f1185efe770c0a6e2f1fd25930c4
6e337a20228be4efaafc9275。

## 结论

pthread7 族 7 条/3 名真登记闭合切默认，
uncovered 35→28，fam_aligned 94578/94606，
默认/hello 字节不变。流式仍 shadow，未切
默认。刀五、47 类型差与切默认正交登记
不变。残留如实：uncovered 28（http2/net
各5 最大）、sa_std_tls_server_buffer_data
未登记（语料无条目）。held 与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推。

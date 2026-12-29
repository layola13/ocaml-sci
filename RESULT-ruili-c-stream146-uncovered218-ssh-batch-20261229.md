# RESULT ruili-c 段146 uncovered218 分类 + 最大族 ssh 登记（2026-12-29）

依据 muse relay 105510：「段145入账（8842f866，
ococ194 --version/--help rc0，suite2721/0/0）。
不等切默认裁定，先开段146：uncovered 218
按族分类清单落盘，挑最大一族真实现带测试
（minim 先败后过），推远端回读报号；流式仍
shadow 不切默认，切默认时机主会话另裁。」
基线 8842f866，DESIGN a9b5433，分类 f99e830，
shadow a91dffb，切 77b52f4，pin 71e8454，
registry 9f9961a。流式仍 shadow/env 门控，
未切默认；held（resweep99、inventory166/169、
residual11/21/24/25）、SAB、47 类型差未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推回读。

## uncovered 218 来源口径与分类清单

口径亲核：fam_uncovered = lib/emit_c.ml
family_align（段83）fine entry 首个非空白
字节落在任一 family span 外的计数，经
SA_EMIT_C_BLOCKLIST_REPORT dual JSON 出；
478 语料（475 + examples/hello|fib|vtable）
363 例 escape_rc=0 求和。基线现读复核合
段145 final：fam_aligned 94388/94606、
uncovered 218、四模式总量默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693、1452 份 md5 diffs0。

原报告只给计数不给成员名，故加只读报告
字段 fam_uncovered_list（kind|name|names|
drop|root，family_result fr_uncovered_list），
默认字节不变。分类工具
tools/fam146_uncovered.py 可复跑，清单
FAM146-UNCOVERED218-CLASSIFY-20261229.md
（族名/条/例/名/成员逐名×条数，总数 218）：

| 族 | 条 | 例 | 名 |
|---|---|---|---|
| ssh | 140 | 16 | 26 |
| tls | 23 | 3 | 17 |
| process | 11 | 4 | 5 |
| ws | 9 | 2 | 9 |
| pthread | 7 | 3 | 3 |
| http2 | 5 | 1 | 5 |
| net | 5 | 3 | 5 |
| fd | 3 | 3 | 1 |
| signal | 3 | 3 | 1 |
| aes | 2 | 1 | 2 |
| bcrypt | 2 | 1 | 2 |
| io | 2 | 2 | 1 |
| last | 2 | 2 | 1 |
| unicode/fs/close/sha256 | 各1 | 各1 | 各1 |

最大族 ssh 140/16/26，不涉 held/SAB/
47 类型差/新语义，取之（无需改挑）。

## 最大族真实现（extern core-link 第十批）

core_batch_refs 逐臂著录 ssh 26 名，arity
守卫镜像 emit_core 臂：buffer_data/len/free
→ sa_cx_probe_data/len/free（n>=1）；
supported → sa_cx_og1_supported（n>=1）；
client_connect → sa_cx_og1_connect（n>=4）；
hostkey_fingerprint/auth_password/auth_keyfile/
exec/sftp_read/sftp_write/sftp_stat/
session_close/channel_write/channel_read/
channel_send_exit/channel_close →
sa_cx_og1_bad（n>=1）；server_listen →
sa_cx_oh1_listen（n>=6）；server_accept/
server_channel_accept → sa_cx_oh1_accept
（n>=2）；server_auth_next/auth_accept/
auth_deny/bind_close/channel_exec/
session_close → sa_cx_oh1_bad（n>=1）。
全单 helper value、无 prelude、无 status、
无条件名；守卫下 weak stub 登记。每体
extern_core 动态族（root_names 段115 通道），
refs 公式 SA_CORE_LINK + 自名 + helper +
每参 sa_p<i>（+sa_fallible iff
fallible-or-status、+sa_fr iff status）。
独立标记 extern_core_ssh_cut，shadow 先行
dual 全零差后切默认。bin/main.ml、
lib/compile.ml diff0。

minim 先败后过：ssh 六名程序（supported/
client_connect/exec/server_listen/
server_accept/buffer_len）红：
fam_aligned 291、fam_uncovered 6、
uncovered_list 六名全
func|sa_std_ssh_*|...|false|true。shadow 与
切后绿：aligned 297、uncovered 0、
uncovered_list []、verdict/ref/span_from_
family 297、span_piece_covered 切后 0；
C md5 b6e4f66cff85e52602afd410197e709d
红/shadow/切三同，字节不变。

## 读数

shadow（a91dffb）：语料 fam_aligned
94388→94528、uncovered 218→78、named
59050→59190、declared 54881→55021、
families 5704→5844、ref_edges 双侧各 +818
（source 455886→456704、text_sa
279830→280648）、span_piece_covered 140、
fam 名/判定/straddle/declared-missing/
overlap、ref 组 missing/extra/mismatch、
closure-missing、decl-missing 全 0、
ref_fallback 0、closure_extra 1031 不变、
fine_anchored 94606/derived 0、md5 diffs0。
切后（77b52f4，final 复跑）：aligned
94528/94606（99.9%）、uncovered 78、
span_covered=span_exact=span_from_family
94528、span_piece 0、verdict/ref_from_family
94528。剩余 78 = tls23 + process11 + ws9 +
pthread7 + http2 5 + net5 + fd3 + signal3 +
aes2 + bcrypt2 + io2 + last2 + unicode1 +
fs1 + close1 + sha256 1（族计数变化仅
ssh 140→0，其余不变）。

478 四模式 1452 份 md5 同段145 final
diffs0，dual_consistent 全真，text_only/
list_only 0；hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
不变。478 全扫 match344/mismatch0/
emit_reject115/match_stub5/stub_surface3/
timeout11，silent0；单跑 30s 四例解决
（29755ec96b/acfa451075/ad9bab9cfa/
e4bc24474d interp/C rc0 stdout 同），有效
口径 match348/timeout7 同段145；
b035b476ae thr_sig interp 30s 仍 timeout、
C rc8 stdout 同 1 字节。

pin blocklist146 7 名（family_covers/
decl_conditional/synthetic_shadow_uncut/
verdict_eq_text/accounting/escapes_
independent/report_fields_byte_eq，A4 含
7 名全 ok；pin 程序 aligned307/uncovered1
aes 残差/named235/unnamed72/families22/
declared218/closure_extra5/pieces 全1/ws
supported2 余1；arity-fallback
server_listen 二参登记 weak 非 core；空/
aes-only/arity-fallback 不登记 extern_core；
26 名全量合成 roots26、aligned325/
uncovered1、families40、declared236、
ref 组差 0）。

suite 分段 2728/0/0 非 full（基线
2721+7；A450+450+450+939=2289/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream146/tmpdir；
A1/A2/A3/B/尾日志 md5 同段145
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 8d136ef1 含 blocklist146
7 名）。

registry entries/candidates/tombstones
23/0/18 不变，change_log 184->185 末条
stream146-uncovered218-ssh-batch
ruling105510；evidence 10 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
07c8f7545d434579cd12e835b37e799f52f8ede8c7
fd70e2825ee4f6c0c97a4c。

## 结论

uncovered 218 按族分类清单落盘（可复跑
工具 + 清单文件），最大族 ssh 140 条/
26 名真登记闭合切默认，uncovered
218→78，fam_aligned 94528/94606，默认/
hello 字节不变。流式仍 shadow，未切默认。
刀五、47 类型差与切默认正交登记不变。
held 与 SAB 未动；不合并 ruili-c；不推送
不发 relay 不改水位/memory，待 watch 核推。

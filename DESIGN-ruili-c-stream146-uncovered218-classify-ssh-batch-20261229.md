# DESIGN ruili-c 段146 uncovered218 分类 + 最大族真实现（2026-12-29）

依据 muse relay 105510：「段145入账（8842f866，
ococ194 --version/--help rc0，suite2721/0/0）。
不等切默认裁定，先开段146：uncovered 218
按族分类清单落盘，挑最大一族真实现带测试
（minim 先败后过），推远端回读报号；流式仍
shadow 不切默认，切默认时机主会话另裁。」
基线 8842f866e4d7092e8a12f431a74aebbb805ea87b，
分支 ruili-c-panic-residual-design，tracked
干净（仅既有 untracked scratch，不提交不删）。
held（residual11/21/24/25、inventory166/169、
resweep99）、SAB、47 类型差不碰；流式仍
shadow/env 门控不切默认；不合并 ruili-c；
不推送不发 relay 不改水位/memory，watch 核推。

## uncovered 218 现行来源与口径（亲核）

- 定义：lib/emit_c.ml `family_align`（段83）：
  fine entry 首个非空白字节落在任一 family
  span 外即计 `fr_uncovered`；报告经
  SA_EMIT_C_BLOCKLIST_REPORT 的 dual JSON
  `fam_uncovered` 字段出（env 门控只读，
  输出字节不依赖）。
- 读数口径：478 语料（.tmp/corpus478/corpus.json
  475 例 + examples/hello|fib|vtable 3 例，
  段145 corpus145.py 同形）中 escape_rc=0 的
  363 例 dual 首行逐字段求和。段145 final：
  fam_aligned 94388/94606、fam_uncovered 218，
  即 fine 总数 94606 = aligned 94388 +
  uncovered 218（name/verdict/straddle/
  overlap 等差全 0）。
- 构成已知链：段129 probe（relay 103383）残差
  245 = core-link 未登记臂（SA_CORE_LINK 581
  去 sa_global 与段117-123 批名），构成
  sa_std_ssh 140/16例/26名、sa_std_tls
  50/3/42、sa_std_process 11/4/5、sa_std_ws
  9/2/9、sa_std_http2 5/1/5、sa_std_net 5/3/5、
  小名 25；段129 登记 tls_client+tls_shaped
  27 条后 uncovered 245→218。段130-145
  未动 core_batch_refs 表，218 应不变，
  本段先现读复核再分类。
- 现报告只给计数不给成员名（fam_examples
  上限 5 且 uncovered 不入例）。分类清单需
  成员逐名：给 family_result 加
  fr_uncovered_list（kind|name|names|drop|root），
  dual JSON 加 fam_uncovered_list 字段，
  只读报告面，默认字节不变（478 md5 证明）。

## 分类清单落盘

tools/fam146_uncovered.py：跑 478 语料四模式
（同 corpus145.py 形，staging .tmp/stream146/），
聚合 fam_uncovered_list，按族分类：族键 =
extern 名去掉 sa_std_/sa_ 前缀后的首段
（ssh/tls/process/ws/http2/net/…，小名按
首段单列），输出族名/条数/例数/名数/成员
逐名（名×条数）清单文件
FAM146-UNCOVERED218-CLASSIFY-20261229.md，
总数对齐 218，口径写清，可复跑。

## 最大族真实现（预判 ssh，分类现读后定）

按段129 构成最大族 sa_std_ssh 140 条/26 名
（buffer 三名 + og1 client/session/channel/
sftp 14 名 + oh1 server 9 名）。若分类现读
最大族仍 ssh 且不涉 held/SAB/47 类型差/
新语义，做 extern core-link 第十批：
core_batch_refs 逐臂著录 ssh 26 名
（arity 守卫镜像 emit_core 臂、helper 名
逐臂亲核 emit_core 原文、status/prelude/
条件名如实记录），独立 cut 标记
extern_core_ssh_cut，shadow 先行
（cut=false）dual 全零差后切默认；
minim 先败后过：红探针先行（ssh 程序
uncovered>0 / 声明缺失原文留档），实现后
绿。pin 测试带 ssh 形 + arity-fallback +
条件声明 + 全量合成。默认/hello 字节不变，
478 mismatch0，uncovered 应 218→78
（140 条入族，分类现读为准）。
若最大族涉 held 等，停下说明并改挑最大
可做族，理由落盘（本文件追加或 RESULT）。

## 验证口径

suite 分段跑（单次上限 10 分钟，judge by
failing names，基线 2721/0/0 + 本段 pin）；
478 四模式 1452 份 md5 对段145 final
diffs0、dual 逐例、mismatch 复核
（match344/mismatch0 口径同段145）；
uncovered 前后数与族计数变化；hello 默认
md5 c522e7de0392ba0f47aab8e55550d8fc 不变；
registry change_log185 + evidence；
RESULT 落盘。提交带 relay 105510。

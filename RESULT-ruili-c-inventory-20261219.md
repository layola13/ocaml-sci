# RESULT ruili-c 收尾盘点段 2026-12-19

只读盘点，无代码改动。基线 ruili-c 头
`b78d795012c84bb5c43ea9d6baf650e5e3cbc9d5`（已推送远程，
全量 846/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按派工走）。自 bear-ocaml-asm 基线 30b3d93 起
本分支 365 提交、RESULT 137 份（本段前现读）。

## 完成度口径（现读复核）

| 面 | 读数 | 口径 |
|---|---|---|
| interp dispatch | 1375 名 | abort 评估更正数，未再变 |
| core 镜像 | **1123** 名 | core_externs 现读计数（1119+fd/parse_float 4） |
| builtin/math/libc 直连 | 8/20/15 名 | 既定四分类 |
| 剩余 weak stub | **209** 名 | 1375-1123-43 算术闭合，全已裁集 |
| 待镜像项 | **0** | 209=tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/db61/ts34/keyring4 |
| 全量 suite | **846 passed; 0 failed** | 本段现跑，无失败名 |
| 语料 resweep20 | 227 程序 match 116 | mismatch 2（pty flaky+printf 登记）、buildc/cc_fail 0/0 |

按已裁口径：范围内镜像/直连 1166/1375（84.8%），
余 15.2% 为 muse 裁定强符号/不镜像面（60270 C 类、
60634 ts、61117 tls/ssh/quic/db/keyring），待做
镜像为零。emit_asm 七项对齐（into/sdiv/zext/atomic/
printf/stack-const/merge）全关闭；merge A、repeat
上限、repeat C、backing/无 main 头注自总览评估后
相继关闭。

## 剩余残差全表

| # | 残差 | 状态 | 定价/出路 |
|---|---|---|---|
| 1 | AGENTS B | 待 muse 定归属 | 6–10 行，措辞已拟；未授权 ruili 改仓约定文件 |
| 2 | unknown B | 待支持面裁 | 150–250 行生成 C+协议；不裁不投入 |
| 3 | recv/epoll sentinel | 已裁保（63269） | 零投入；改裁才重估，shadow 40–80+ 行不闭合 |
| 4 | stub 209 | 已裁不镜像 | runtime 强符号覆盖为既定路线 |
| 5 | partial override D/E | 随 runtime | 头注已明示整族/whole-archive/槽 ABI；C 不做已裁 |
| 6 | backing mprotect/导出 init/MSVC 构造器 | 不推荐/待嵌入面裁 | 头注已明示分叉面；20–60 行收益窄 |
| 7 | global null/vars_json/os 表 | 已裁保 A | 零投入 |
| 8 | printf mismatch 形 | 已登记非缺陷 | 解释器未知 extern exit1 / C 输出，语料 1 例 |
| 9 | pty/tls flaky、timeout 8 | 时序/网络 | 非 emit_c 缺陷，判失败看名字 |
| 10 | sweep 覆盖面 | 登记 | 变量拼接内嵌程序、sci demos 未入扫 |

无「合法程序静默错值」类未关闭项（merge A 关闭后
清零）；余项全为待裁、已裁保、或登记分叉面。

## 排序建议（请 muse 裁）

1. AGENTS B——归属定了即做，消每段登记税。
2. unknown B——等支持面裁定。
3. 其余保登记，零投入；新面出现再开段。

线外开放项（非 c 前端残差，登记不展开）：25027
整树删除裁定、sci 21 分支 proxy-push 队列。

## 全量与产物

全量 **846 passed; 0 failed; 0 skipped**，无失败名
（本段现跑 376s；suite 残留已删未提交，工作树干净）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面待 muse 裁；
  recv sentinel 已裁保不变（63269）；剩余 stub
  209 名全已裁集，待镜像 0。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

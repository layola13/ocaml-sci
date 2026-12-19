# RESULT ruili-c 残差盘点二段 2026-12-19

只读盘点，无代码改动。基线 ruili-c 头
`ac531ac0cb8b3b6bf112b7119fb3480b39f477a8`（已推送远程，
全量 883/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按派工走）。自 bear-ocaml-asm 基线 30b3d93 起
本分支 427 提交、RESULT 165 份（本段前现读）。
inventory1（07:17，头 b78d795，全量 846/0）后 +62
提交、suite +37 例。

## inventory1 后关闭面（07:17→12:34）

- printf/fflush/putchar/puts 子集、snprintf/sprintf
  子集：解释器格式核落地，语料 printf mismatch 关闭。
- stdio 文件模型九分支（fopen/fclose/fprintf/fwrite/
  fread/fgets/fputs/fputc/fgetc）+ 定位族六名
  （fseek/ftell/rewind/feof/ferror/clearerr）+ 余面
  七名（fgetpos/fsetpos/ungetc/setvbuf/setbuf/
  tmpfile/perror）：FILE* 建模全闭，pushback/flags
  表齐。
- scanf 族 A/B/C 全闭：sscanf 扫描核、fscanf/scanf/
  getc/getchar/putc 流源、getline/getdelim 所有权
  写回。
- fileno 族三名（fileno/fdopen/freopen）+ POSIX
  原型形（生成 C 自带原型，非 feature 宏），scanf C
  复用同形。
- resweep21→31：语料 227→275 程序，match 116→127；
  新增 mismatch 全为 loud 碎片安全侧分叉（解释器
  响亮拒 vs C 真 libc segfault/续跑）+ pty flaky，
  合法程序静默错值零新增。

## 完成度口径（现读复核）

| 面 | 读数 | 口径 |
|---|---|---|
| interp dispatch | 1375 名 | abort 评估更正数，未再变 |
| core 镜像 | **1123** 名 | core_externs 现读计数 distinct 1123 |
| builtin/math 直连 | 8/20 名 | 既定四分类 |
| libc 直连全集 | **167** 名 | libc_externs 现读 distinct 167（含 stdio/POSIX 族；inventory1 的 15 为 dispatch 面内口径） |
| 剩余 weak stub | **209** 名 | 全已裁集，算术闭合不变 |
| 待镜像项 | **0** | 209=tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/db61/ts34/keyring4 |
| 全量 suite | **883 passed; 0 failed** | 本段现跑，无失败名 |
| 语料 resweep31 | 275 程序 match 127 | mismatch 40（39 安全侧+1 flaky）、buildc/cc_fail 0/0、stub distinct 57 |

按已裁口径范围内镜像/直连 1166/1375（84.8%），
余 15.2% 为 muse 裁定强符号/不镜像面，待做镜像
为零。emit_asm 七项对齐全关闭不变；stdio/scanf
两族自 inventory1 后全闭，为本轮主要增量。

## 剩余残差全表

| # | 残差 | 状态 | 定价/出路 |
|---|---|---|---|
| 1 | AGENTS B | 待 muse 定归属 | 6–10 行，措辞已拟；未授权改仓约定文件 |
| 2 | unknown B | 待支持面裁 | 150–250 行生成 C+协议；不裁不投入 |
| 3 | demos 语料落点 | 待 muse 裁 | support 66→rosetta 970 分片定价已报（07:25） |
| 4 | recv/epoll sentinel | 已裁保（63269） | 零投入；改裁才重估 |
| 5 | stub 209 | 已裁不镜像 | runtime 强符号覆盖为既定路线 |
| 6 | partial override D/E | 随 runtime | 头注已明示整族/whole-archive/槽 ABI；C 不做已裁 |
| 7 | tmpnam | 不推荐 | 按需另段，安全形 mkstemp 已在面内 |
| 8 | perror errno 建模范围 | 登记分叉 | fopen/tmpfile 捕获+定位/setvbuf EINVAL，余失败不更新 |
| 9 | scanf stdin pushback 跨界 | 登记分叉 | 与 sa_std read(0) 混用丢压回字节 |
| 10 | fdopen 所有权混用、freopen null path/未知 mode、getline cap 具体值 | 登记分叉 | 响亮拒/不逐值对齐，安全侧 |
| 11 | backing mprotect/导出 init/MSVC 构造器 | 不推荐/待嵌入面裁 | 头注已明示；20–60 行收益窄 |
| 12 | global null/vars_json/os 表 | 已裁保 A | 零投入 |
| 13 | loud 碎片 mismatch 39 | 已登记非缺陷 | 解释器严于 libc，安全侧分叉 |
| 14 | pty/tls/ssh flaky、timeout 7 | 时序/网络 | 非 emit_c 缺陷，判失败看名字 |
| 15 | sweep 覆盖面 | 登记 | 变量拼接内嵌程序、sci demos 未入扫 |

无「合法程序静默错值」类未关闭项；余项全为待裁、
已裁保、或登记分叉面。stdio/scanf 关闭后，解释器
可用性分叉面收至 tmpnam 一名（不推荐）。

## 排序建议（请 muse 裁）

1. AGENTS B——归属定了即做，消每段登记税。
2. demos 语料落点——裁了即扩扫，覆盖面最大增量。
3. unknown B——等支持面裁定。
4. 其余保登记，零投入；新面出现再开段。

线外开放项（非 c 前端残差，登记不展开）：25027
整树删除裁定、sci 21 分支 proxy-push 队列。

## 全量与产物

全量 **883 passed; 0 failed; 0 skipped**，无失败名
（本段现跑 380s；suite 残留删未提交，工作树干净）。本 RESULT 单提交收尾，bundle 更新
（prerequisite 30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv sentinel 已裁保不变（63269）；
  剩余 stub 209 名全已裁集，待镜像 0。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

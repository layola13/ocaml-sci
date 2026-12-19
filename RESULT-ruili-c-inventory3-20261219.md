# RESULT ruili-c 残差盘点三段 2026-12-19

只读盘点，无代码改动。基线 ruili-c 头
`54a56f2d9682d329ba028adc8cba1326630e5342`（已推送远程，
全量 894/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按派工走）。自 bear-ocaml-asm 基线 30b3d93 起
本分支 448 提交、RESULT 176 份（本段前现读）。
inventory2（12:42，头 ea57e21，全量 883/0）后 +21
提交、suite +11 例。

## inventory2 后关闭面（12:42→14:37）

- errno A：读/写/关/scanf 流失败路径补 modelled
  errno 置位（消息串模型不变），perror 旧消息残留
  分叉关闭；ftell/fseek 管道 ESPIPE 形未扩登记。
- remove/rename 两分支 + remove 直连：空目录
  EISDIR 后 rmdir 回退、errno 残留镜像 glibc；
  tmpnam 保登记（不推荐）。
- strerror 子集 44 码 + 按码缓存静态块 + 直连；
  未知码各得一块（glibc 共用缓冲）登记分叉；
  __errno_location 保登记（数值全改，选项 B）。
- resweep32→35：语料 275→278 程序，match 124→125；
  新增 mismatch 全 loud 安全侧分叉，转化全负载/
  时序 flaky，合法程序静默错值零新增。

## 完成度口径（现读复核）

| 面 | 读数 | 口径 |
|---|---|---|
| interp dispatch | 1375 名 | abort 评估更正数，未再变 |
| core 镜像 | **1123** 名 | core_externs 现读 distinct 1123，与 inventory2 同 |
| builtin/math 直连 | 8/20 名 | 既定四分类 |
| libc 直连全集 | **170** 名 | libc_externs 现读 distinct 170；inventory2 报 167，同法复算其头为 168，更正登记；本轮 +2（remove/strerror） |
| 剩余 weak stub | **209** 名 | 全已裁集，算术闭合不变 |
| 待镜像项 | **0** | 209=tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/db61/ts34/keyring4 |
| 全量 suite | **894 passed; 0 failed** | 本段重跑现读，无失败名 |
| 语料 resweep35 | 278 程序 match 125 | mismatch 43（42 安全侧+1 flaky）、buildc/cc_fail 0/0、stub distinct 57 |

按已裁口径范围内镜像/直连 1166/1375（84.8%），
余 15.2% 为 muse 裁定强符号/不镜像面，待做镜像
为零。emit_asm 七项对齐、stdio/scanf 两族全闭
不变；errno/remove/strerror 为本轮增量，解释器
可用性分叉面收至 tmpnam 与 __errno_location
两名（均保登记）。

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
| 8 | __errno_location | 保登记 | 数值全改 +120–180 行，别名/宽度风险大 |
| 9 | strerror 未知码缓冲/表外码 | 登记分叉 | 各得一块 vs glibc 共用，安全侧 |
| 10 | scanf stdin pushback 跨界 | 登记分叉 | 与 sa_std read(0) 混用丢压回字节 |
| 11 | fdopen 所有权混用、freopen null path/未知 mode、getline cap 具体值 | 登记分叉 | 响亮拒/不逐值对齐，安全侧 |
| 12 | backing mprotect/导出 init/MSVC 构造器 | 不推荐/待嵌入面裁 | 头注已明示；20–60 行收益窄 |
| 13 | global null/vars_json/os 表 | 已裁保 A | 零投入 |
| 14 | loud 碎片 mismatch 42 | 已登记非缺陷 | 解释器严于 libc，安全侧分叉 |
| 15 | pty/tls/ssh flaky、timeout 9 | 时序/网络 | 非 emit_c 缺陷，判失败看名字 |
| 16 | sweep 覆盖面 | 登记 | 变量拼接内嵌程序、sci demos 未入扫 |

无「合法程序静默错值」类未关闭项；余项全为待裁、
已裁保、或登记分叉面。

## 排序建议（请 muse 裁）

1. AGENTS B——归属定了即做，消每段登记税。
2. demos 语料落点——裁了即扩扫，覆盖面最大增量。
3. unknown B——等支持面裁定。
4. 其余保登记，零投入；新面出现再开段。

线外开放项（非 c 前端残差，登记不展开）：25027
整树删除裁定、sci 21 分支 proxy-push 队列。

## 全量与产物

全量首跑 892 passed; 2 failed（tail 截断未取失败
名，登记失误），重跑 **894 passed; 0 failed;
0 skipped**，无失败名（本段现跑 411s+406s；suite
残留删未提交，工作树干净）。本 RESULT 单提交
收尾，bundle 更新（prerequisite 30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv sentinel 已裁保不变（63269）；
  剩余 stub 209 名全已裁集，待镜像 0。

代推请求：请主会话自 `54a56f2` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。

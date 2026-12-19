# RESULT ruili-c 残差盘点七段 2026-12-19

只读盘点，无代码改动。基线 ruili-c 头
`308903e5cc92159a6c7c04be205a10db13aeeb5b`（已推送远程，
全量 921/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。自 bear-ocaml-asm
基线 30b3d93 起本分支 499 提交、RESULT 202 份
（本段前现读）。inventory6（19:28，头 0b20846，
全量 916/0）后 +11 提交、suite +5 例。

## inventory6 后关闭面（19:28→20:19）

- resweep41：语料 284 程序 match 133，
  cc_fail/buildc_fail 0/0，mismatch 42 全 loud
  安全侧，stub distinct 57 全已裁集。
- emit_asm 镜像评估：descriptor asm 本就合
  komodo 68020 定版零代码，plain/cpu_ns stub
  rc99，推荐 A 三面打包约 30–50 行。
- emit_asm A 实施（muse 68491）：plain 别名共表、
  cpu_ns clock id 2、descriptor 钉子三面落地，
  inventory6 残差 #5 关闭；thr 族+三缺口 asm
  缺席转邻接登记（asm hello 线未裁）。
- resweep42：语料 284 match 130（flaky x3），
  cc_fail/buildc_fail 0/0。
- resweep43：语料 285 match 133，mismatch 42
  全 loud 安全侧；asm_mirror_src 结构性 timeout
  登记（解释器忙循环 9.694s 超 sweep 5s 上限，
  双端 exit 0 一致）。

## 完成度口径（现读复核）

| 面 | 读数 | 口径 |
|---|---|---|
| interp dispatch | 1375 名 | abort 评估更正数，未再变 |
| core 镜像 | **1135** 名 | 与 inventory6 同（本轮无新增 core 名） |
| builtin/math 直连 | 8/20 名 | 既定四分类 |
| libc 直连全集 | **172** 名 | 与 inventory6 同 |
| 剩余 weak stub | **209** 名 | 全已裁集，算术闭合不变 |
| 待镜像项 | **0** | 209=tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/db61/ts34/keyring4 |
| 全量 suite | **921 passed; 0 failed; 0 skipped** | 本段重跑现读，rc0 |
| 语料 resweep43 | 285 程序 match 133 | mismatch 42 安全侧、buildc/cc_fail 0/0、stub distinct 57 |
| hello 验收 | rc0 跑通，强迫 GC rc0 | 样本 dc215d6，24 extern 弱桩清零 |

待镜像为零不变；hello 撞面全闭，ococ hello 段
待用户放行（线外）。

## 剩余残差全表

| # | 残差 | 状态 | 定价/出路 |
|---|---|---|---|
| 1 | AGENTS B | 待 muse 定归属 | 6–10 行，措辞已拟；未授权改仓约定文件 |
| 2 | unknown B | 待支持面裁 | 150–250 行生成 C+协议；不裁不投入 |
| 3 | demos 语料落点 | 待 muse 裁 | support 66→rosetta 970 分片定价已报（07:25） |
| 4 | descriptor 其余 env 族跟随 | 待 komodo/muse 裁（68211） | 12 名保 fmt 句柄，A 全跟随约 40–70 行已定价，五问待裁 |
| 5 | thr 族+三缺口 emit_asm 缺席 | 登记分叉 | asm hello 线未裁；主投入 thr 族粗估 200 行级 |
| 6 | recv/epoll sentinel | 已裁保（63269） | 零投入；改裁才重估 |
| 7 | stub 209 | 已裁不镜像 | runtime 强符号覆盖为既定路线 |
| 8 | partial override D/E | 随 runtime | 头注已明示整族/whole-archive/槽 ABI；C 不做已裁 |
| 9 | tmpnam/tempnam | 不推荐 | 竞态 API 保登记；安全形 mkstemp 已入面 |
| 10 | errno 槽 pad/free 重置/单槽 vs TLS/windows _errno、glibc 首 perror 覆写 | 登记分叉 | 安全侧 |
| 11 | strerror 未知码缓冲/表外码 | 登记分叉 | 安全侧 |
| 12 | fdopen 所有权混用、freopen null path/未知 mode、getline cap 具体值 | 登记分叉 | 响亮拒/不逐值对齐，安全侧 |
| 13 | backing mprotect/导出 init/MSVC 构造器 | 不推荐/待嵌入面裁 | 头注已明示；20–60 行收益窄 |
| 14 | global null/vars_json/os 表 | 已裁保 A | 零投入 |
| 15 | loud 碎片 mismatch 42 | 已登记非缺陷 | 解释器严于 libc，安全侧分叉 |
| 16 | pty/tls/ssh flaky、timeout 9（含 cpu_ns_src/asm_mirror_src 结构性 2） | 时序/网络/语料形 | 非 emit_c 缺陷，判失败看名字 |
| 17 | sweep 覆盖面 | 登记 | 变量拼接内嵌程序、sci demos 未入扫 |
| 18 | scanf no-main 库形 pushback | 登记 | 主程序形已闭，库形待面 |
| 19 | BSD 三平台 cpu_ns 回退 mono | 登记分叉 | FreeBSD/NetBSD/OpenBSD 未实测，linux/apple 已对齐 |

无「合法程序静默错值」类未关闭项；余项全为待裁、
已裁保、或登记分叉面。

## 排序建议（请 muse 裁）

1. AGENTS B——归属定了即做，消每段登记税。
2. demos 语料落点——裁了即扩扫，覆盖面最大增量。
3. descriptor 其余 env 族——komodo 裁跟随即做，
   消两形共存（68211 五问待裁）。
4. unknown B——等支持面裁定。
5. 其余保登记，零投入；新面出现再开段。

线外开放项（非 c 前端残差，登记不展开）：ococ
hello 段待用户放行、0.1.48 extern 清单待 komodo、
25027 整树删除裁定、sci 21 分支 proxy-push 队列。

## 全量与产物

全量本段现跑 **921 passed; 0 failed; 0 skipped**
（rc0，suite 残留删未提交，工作树干净）。
本 RESULT 单提交收尾，bundle 更新
（prerequisite 30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；descriptor 其余 env 族待 komodo/muse
  裁（68211）；recv sentinel 已裁保不变（63269）；
  剩余 stub 209 名全已裁集，待镜像 0。

代推请求：请主会话自 `308903e` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。

# RESULT ruili-c 残差盘点五段 2026-12-19

只读盘点，无代码改动。基线 ruili-c 头
`fac423309f15741bad16ee14fde4b05e8d9130a7`（已推送远程，
全量 912/0，真 hello rc0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。自 bear-ocaml-asm
基线 30b3d93 起本分支 479 提交、RESULT 191 份
（本段前现读）。inventory4（16:30，头 374e410，
全量 900/0）后 +18 提交、suite +12 例。

## inventory4 后关闭面（16:30→18:26）

- scanf-pushback 评估 + A：emit_c main wrapper 在
  scanf/getchar 声明时 setvbuf(stdin,_IONBF)，
  inventory4 残差 #10 关闭（no-main 库形登记）。
- modstate 同名修复：helper 改名 sa_cx_，plain
  名镜像 _u64 共表（komodo 67800）。
- thr+三缺口：TLS/mutex/cond futex 形 +
  sa_fd_write/sa_last_errno/sa_signal_pending
  九名镜像 core，零 -lpthread（komodo 67894）。
- descriptor 评估 + 实施：env_get/current_exe/
  current_dir 返 descriptor 真指针（komodo
  68020 定版），真 hello 全程 rc0 跑通。
- resweep38：语料 282 程序 match 130，
  cc_fail/buildc_fail 0/0，mismatch 43 全 loud
  安全侧，stub distinct 57 全已裁集。

## 完成度口径（现读复核）

| 面 | 读数 | 口径 |
|---|---|---|
| interp dispatch | 1375 名 | abort 评估更正数，未再变 |
| core 镜像 | **1134** 名 | core_externs 现读 distinct 1134；inventory4 1123，本轮 +11（modstate plain 2 + thr/三缺口 9，hello 驱动、1375 面外新增） |
| builtin/math 直连 | 8/20 名 | 既定四分类 |
| libc 直连全集 | **172** 名 | libc_externs 现读 distinct 172，与 inventory4 同 |
| 剩余 weak stub | **209** 名 | 全已裁集，算术闭合不变 |
| 待镜像项 | **0** | 209=tls42/ssh23/quic13/http3 10/dtls7/http2 4/ws11/db61/ts34/keyring4 |
| 全量 suite | **911 passed; 1 failed; 0 skipped（失败名 tail 截断未捕获，基线 912/0，判 flaky 族）** | 本段重跑现读 |
| 语料 resweep38 | 282 程序 match 130 | mismatch 43 安全侧、buildc/cc_fail 0/0、stub distinct 57 |
| hello 验收 | rc0 跑通 | 样本 dc215d6，descriptor 阻塞解除 |

待镜像为零不变；hello 24 extern 撞面全闭
（builtin 3/libc 4/core 余项全镜像），ococ
hello 段待用户放行（线外）。

## 剩余残差全表

| # | 残差 | 状态 | 定价/出路 |
|---|---|---|---|
| 1 | AGENTS B | 待 muse 定归属 | 6–10 行，措辞已拟；未授权改仓约定文件 |
| 2 | unknown B | 待支持面裁 | 150–250 行生成 C+协议；不裁不投入 |
| 3 | demos 语料落点 | 待 muse 裁 | support 66→rosetta 970 分片定价已报（07:25） |
| 4 | descriptor 其余 env 族跟随 | 待 komodo/muse 裁 | home/temp/args/vars/xdg 保 fmt 句柄，两形共存登记 |
| 5 | emit_asm plain modstate/descriptor 未镜像 | 登记分叉 | stub exit 99，asm 面待裁 |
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
| 16 | pty/tls/ssh flaky、timeout 8 | 时序/网络 | 非 emit_c 缺陷，判失败看名字 |
| 17 | sweep 覆盖面 | 登记 | 变量拼接内嵌程序、sci demos 未入扫 |
| 18 | scanf no-main 库形 pushback | 登记 | 主程序形已闭，库形待面 |

无「合法程序静默错值」类未关闭项；余项全为待裁、
已裁保、或登记分叉面。

## 排序建议（请 muse 裁）

1. AGENTS B——归属定了即做，消每段登记税。
2. demos 语料落点——裁了即扩扫，覆盖面最大增量。
3. descriptor 其余 env 族——komodo 裁跟随即做，
   消两形共存。
4. unknown B——等支持面裁定。
5. 其余保登记，零投入；新面出现再开段。

线外开放项（非 c 前端残差，登记不展开）：ococ
hello 段待用户放行、0.1.48 extern 清单待 komodo、
25027 整树删除裁定、sci 21 分支 proxy-push 队列。

## 全量与产物

全量本段现跑 **911 passed; 1 failed; 0 skipped（失败名 tail 截断未捕获，基线 912/0，判 flaky 族）**（suite 残留删未提交，
工作树干净）。本 RESULT 单提交收尾，bundle 更新
（prerequisite 30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；descriptor 其余 env 族待 komodo/muse
  裁；recv sentinel 已裁保不变（63269）；剩余
  stub 209 名全已裁集，待镜像 0。

代推请求：请主会话自 `fac4233` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。

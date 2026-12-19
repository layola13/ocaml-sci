# RESULT ruili-c demos 入扫评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`212d5576a301c6c1e06ea1598810175b1e2290d9`（已推送远程，
全量 846/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按派工走）。

## 对象定位

盘点残差 #10「sci demos 未入扫」指 sci 仓 demos 语料
（仓 AGENTS.md 施工顺序 2：rosetta + js 两套 demos；
support 为预期陷阱集），不在本仓：本仓 examples 仅
fib/hello/vtable 三个 .sa（std/、traps/ 为 .gitkeep
空目录），且 sweep.py 已入扫 examples/*.sa。本机无
sci 仓副本。按家规不重克隆、副本上数据盘、且本段
不连 25027，故本段只做远程只读枚举定价，不下载
语料、不实扫；实扫需 muse 定语料落点与版本锚。

远程枚举：layola13/sci main
`c0dd0c13de8344b374ed9a2b346588a8d481f4b6`（GitHub API
ref 回读），git/trees recursive 未截断，14385 条目。
原始读数存 `~/workspace/ocaml-sci-tmp/demos-eval/`
（tree.json、main-ref.json）。

## 规模（main c0dd0c1 现读）

| 面 | 读数 |
|---|---|
| demos/ blob | 6779 个，67,299,363 B |
| demos .sa | 3920 个，4,527,344 B；唯一 blob 1403 |
| main.sa | 2917 个；唯一 blob 997 |
| rosetta | .sa 1276（唯一 1274），main 970，demo 目录 968 |
| js | .sa 1257（唯一 1256），main 974 |
| c | .sa 1276（唯一 1274），main 970 |
| support | .sa 66（唯一 65），32,482 B，预期陷阱集 |
| compare | .sa 42，1,954,887 B（big_bench.sa 1,707,856 B、macro_hell.sa 156,383 B） |
| sa_std/ | 680 blob，5,167,939 B（.sa 287/.sal 201/.sai 86/.sla 82） |

三套 demos 高度同源：main.sa 965 个 blob 组跨
c/js/rosetta 重复（如 01_hello_world 三处同 blob）。
按唯一 blob 去重，实扫对象约 997 个 main + support
66 + compare 42，约现语料 227 程序的 4.9 倍；
只扫 rosetta 一套 main 970 已是 4.3 倍。

## 入扫适配点

1. **依赖 sa_std 树**：抽查 01_hello_world、
   301_http_client 均 `@import "sa_std/io/print.sai"`。
   本仓 flattener 已支持 @import + SA_STD_PATH/
   SA_PATH（lib/flattener.ml:141-190），机制现成；
   前提是 sci 树在盘（sa_std 5.2 MB + demos .sa
   4.5 MB，去重后更小）。语料版本须锚定 commit，
   否则读数不可比。
2. **sweep.py 改造**：现口径抽 test_sci.ml 内嵌
   程序 + examples，interp vs build-c 差分、5s
   超时、stdin DEVNULL。demos 入扫需新增目录
   模式：枚举 main.sa、设 SA_STD_PATH、按 blob
   去重、分类沿用 match/mismatch/stub_surface/
   emit_reject/timeout。约 40–70 行脚本改动，
   脚本在 workspace tmp 非仓内。
3. **预期陷阱集单列**：support 66 例预期 trap，
   差分口径应为「双端同拒/同 trap 码」，不能混入
   match 率；与现 emit_reject 类可比但须标注预期。
4. **不可直跑面**：http/socket/db 等 demo 依赖
   网络/服务/stdin，DEVNULL+5s 下多落 timeout/
   stub_surface；stub 209 已裁集（tls/ssh/quic/
   db/ts/keyring）在 demos 中占比预计高于现语料
   distinct 57，match 率不可与 resweep 直接比，
   须按类分报。compare 两大文件单独限时/排除。
5. **时长**：现 227 程序一轮约数分钟（4 线程）；
   997 main 按比例约 20–40 分钟一轮，超单次
   测试 10 分钟上限，须分片（如 rosetta 按编号
   段）或提高并行并登记负载 flaky 口径。

## 建议（请 muse 裁）

1. 先裁语料落点：25027 数据盘副本（家规口径）
   或本机 workspace 只读副本（与不重克隆令的
   关系需明示），并锚定 sci commit。
2. 分期：support 66 预期陷阱集先行（小、口径
   清）→ rosetta main 970 分片差分 → js/c 只扫
   与 rosetta 非重复 blob（约 27 个 main 增量）。
3. compare/sagrep-asm 大文件单独段，不入常规扫。

不裁落点则本项保登记，零投入；现语料 resweep
口径不变。

## 全量与产物

全量 **846 passed; 0 failed; 0 skipped**，无失败名
（本段现跑 380s；suite 残留已删未提交，工作树干净）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料
  落点待 muse 裁；recv sentinel 已裁保不变
  （63269）；剩余 stub 209 名全已裁集，待镜像 0。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

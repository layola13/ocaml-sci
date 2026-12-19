# RESULT ruili-c emit_asm 镜像评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`237d235050565cc1db0537ab9149ccc2d7fa2ad3`（已推送远程，
全量 917/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。先读
RESULT-ruili-c-inventory6 残差 #5。探针 scratch
`~/workspace/ocaml-sci-tmp/emit-asm-mirror-eval/`，
三探针 build-asm + as/ld 实跑。

## 三面现形（实测）

| 面 | emit_asm 现形 | 探针读数 |
|---|---|---|
| plain modstate | `sa_modstate_get/set` 无实现，落响亮 stub | plain.sa rc=99，.s 含两 stub 注释 |
| descriptor | env 三 getter 本就是 descriptor 形 | desc.sa rc=0；desc2 hello/empty/miss rc=15/10/3 |
| cpu_ns | `sa_time_cpu_ns` 无实现，落响亮 stub | cpu.sa rc=99 |

- plain：emit_asm 只有 `_u64` 对（lib/emit_asm.ml
  12248 起，表 sa_modstate_tab 64 槽共表形已在）。
  plain 名未声明在任何实现块条件里，stub 循环
  （127201 起）发 exit 99。响亮非静默，但与
  emit_c/interp plain 镜像 _u64（komodo 67800）
  分叉：同一 .sa 在 asm 面死、C 面活。
- descriptor：asm env buffer 本就是
  [len@+0][pad@+8][bytes@+16] 形——`.Lenv_buf_from`
  返 rbx+8、len 写 [rax]、bytes 在 +16；
  current_dir/current_exe 同形；buffer accessor
  data=+16、len=[rdi]、free 空操作。实测
  env_get 命中 len=5 首字节 'h'、空值 len=0 真块、
  缺失返 0、current_exe/current_dir len>0，
  与 komodo 68020 定版逐项合。唯一差：分配/
  syscall 失败返 0，emit_c 返 len=0 块；定版
  「返 0 读作空串」，asm 形合定版，C 形强于
  定版。descriptor 面 asm 无需改形，只缺探针钉子。
- cpu_ns：asm time 块有 instant_ns（clock_gettime
  syscall 228、id=1 MONOTONIC，15693 起）等六名，
  cpu_ns 不在块条件与实现里，落 stub exit 99。
  hello GC collect 无条件调用（komodo 68258），
  asm 面 hello 强迫收集必死于此（若先过 thr）。

## 邻接登记（本段范围外）

thr TLS/mutex/cond、sa_fd_write、sa_last_errno、
sa_signal_pending 在 emit_asm 全缺席（grep 0 命中），
同落 stub exit 99。hello 24 extern 在 asm 面
弱桩未清零，首死 thr 家族。asm 面要 hello 跑通，
thr 族是主投入（futex asm 形，粗估 200 行级），
三缺口次之（fd_write 约 20 行、last_errno 槽
语义待定、signal_pending 约 60–100 行）。
本段只定价 inventory6 #5 三面，邻接请 muse
另裁是否开 asm hello 线。

## 定价与选项（请 muse 裁）

- A 三面打包一段（推荐，约 30–50 行 + 探针
  两例）：plain 两名别名入 _u64 实现块（放宽
  声明条件、plain 标签同体，共表自动成立，
  约 10–20 行）；cpu_ns 克隆 instant_ns 块
  clock id 换 2（CLOCK_PROCESS_CPUTIME_ID，
  linux x86-64 asm 面无 BSD 分叉，约 15 行，
  块条件加名保单独声明可达）；descriptor
  只入探针钉子零代码。消 #5 分叉，asm/C/interp
  三面 plain+descriptor+cpu_ns 同形。
- B 只 plain+cpu_ns 代码（约 25–35 行），
  descriptor 探针不入，形合但无钉子防回归。
- C 保登记零投入：asm 面 plain/cpu_ns 程序
  继续 exit 99 响亮死，descriptor 形合无钉。

两问请裁：asm 面是否开 hello 线（决定 thr 族
投入，本段不含）；descriptor 失败返 0 保定版形
还是跟 C 形 len=0 块（约 10 行，收益仅失败路径
非空保证）。

## 全量与产物

全量本段现跑 **917 passed; 0 failed; 0 skipped**
（rc0，suite 残留删未提交，工作树干净）。
本 RESULT 单提交收尾，bundle 更新
（prerequisite 30b3d93）。

## 残差

- AGENTS B/unknown B/demos 待 muse 裁；
  descriptor 其余 env 族待 komodo/muse 裁
  （68211 未裁不实施 A）；emit_asm 三面镜像
  待 muse 裁（本评估 A/B/C + 两问）；thr 族
  asm 缺席邻接登记；recv sentinel 已裁保不变
  （63269）；剩余 stub 209 名全已裁集，
  待镜像 0；ococ hello 段待用户放行（线外）。

代推请求：请主会话自 `237d235` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。

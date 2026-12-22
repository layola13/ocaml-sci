# DESIGN ruili-c 残项19-3 errno/panic 编码分叉统一方案（2026-12-23）

muse relay 82412 派单第三项：残项18 S1 errno
1 例（interp e=22 / C e=21）与 S2 panic 编码
（interp 233 / C 229）已登记关闭，本项只做
设计稿：分叉成因、统一方案选项（改哪端、影响
面、pin 影响清单）、推荐与风险。不实施语义
改动、不动 pin 预期。基线 9be3fea9 + 残项19-1
d384979 + 残项19-2 745aa30。

## 结论先行（推荐）

- **errno accmode3：推荐方案 E3，emit_c 守卫把
  accmode 3 对齐 interp 的 -1/EINVAL(22)**（改 C
  端一处、pin 改 1 名）。理由：accmode 3 是
  POSIX 未指定形，内核给的 fd 读/写都 EBADF、
  无合法用途；interp 的 -1/EINVAL 是已定价的
  安全侧形，残项18 路线乙已定「C 侧守卫镜像
  interp 严形」，E3 与该路线同向。备选 E1
  （interp 全镜像内核）要加原生 stub 并导入
  陷阱 fd 语义，成本与风险都更高。
- **panic null 解引用：推荐方案 P1，emit_c
  null-base panic 码 101 -> 105 对齐 interp**
  （改 C 端 3 处 null 检查、pin 改 1 名，
  OOB 的 101 不动）。两端出口公式本就同为
  128+(code&127)，分叉只是码分配：interp
  区分 105 null/invalid 与 101 OOB，emit_c
  把 null 并进了 101。P1 恢复同一区分。
- **abort 信号形：推荐保持登记**（interp exit
  134 / C SIGABRT -6），只建议 sweep 口径把
  「exited 134」与「signaled SIGABRT」归一为
  同类。改任一端都要动信号语义，收益只是
  sweep 计数。
- 三项都等 muse 定规格端后再实施；本稿不预判
  定序，E0/P0（保持登记）始终是零成本选项。

## 分叉一：open accmode 3 errno

### 成因（现读 + oracle 实测）

interp（lib/interp.ml open 臂）：flags&3==3 时
显式 `errno_set 22; -1`。注释定价原文：access
mode 3 无 Unix.open_flag，内核接受并返 fd
（读/写 EBADF、lseek/fstat 可用），-1/EINVAL
是登记的安全侧分叉、非 glibc 镜像。

emit_c：open 直连 libc（残项18 L1 守卫只查
null 路径），accmode 3 原样进内核。

native oracle 本机实测（errno 预置 42，
.tmp/r19/acc_oracle.c）：

| 形 | 内核/glibc | interp |
|---|---|---|
| open("/tmp", 3) | fd=-1 e=21 EISDIR | -1 e=22 |
| open("/etc/hostname", 3) | fd=3 e=42，read/write -1 e=9，lseek 0 | -1 e=22 |
| open("/dev/null", 3) | fd=3，read/write -1 e=9，lseek 0 | -1 e=22 |
| open(不存在, 3) | fd=-1 e=2 ENOENT | -1 e=22 |
| open(新文件, 3\|CREAT\|TRUNC) | fd=3 且文件已创建/截断 | -1 e=22 且无副作用 |

即语料 1 例（/tmp）只是 errno 分叉；普通文件
形是「返 fd vs -1」的值分叉 + CREAT 副作用
分叉，面比登记的 1 例大。双端都不是静默错值
（interp 响亮失败形、C 内核真形），但规格端
未定。

### 选项

- **E0 保持登记**：零改动，sweep 该例续记
  mismatch。风险：普通文件形分叉未 pin，
  后续语料扩形时会以新 mismatch 出现。
- **E1 interp 全镜像内核**：interp open 臂
  accmode 3 走原生 stub 直调 open()（pty_stubs.c
  已有 send/recv stub 先例），返真 fd。影响面：
  新增 stub + interp 臂改道；陷阱 fd 进 raw fd
  面（read/write/close/dup/fdopen/fcntl F_GETFL
  显示 accmode 3，都要逐形核）；CREAT 副作用
  随之镜像；Windows 形另议。pin：interp open
  accmode3（e22 -> e21）、r18 errno accmode
  interp（e22 -> e21）改 2 名，新增普通文件
  关系形 pin。风险：把未指定形升格为规格，
  与安全侧姿态相悖；stub 面扩大。
- **E2 interp 只对齐 errno**：accmode 3 时
  stat 预检，目录 e21、缺失 e2、其余仍 -1
  e22。影响面小但只修语料 1 例的观测形，
  普通文件值分叉与 CREAT 副作用仍在，且引入
  预检竞态（open 臂已有 DIRECTORY/NO FOLLOW
  预检竞态登记，同类）。不推荐：半镜像。
- **E3 emit_c 守卫对齐 interp（推荐）**：open
  调用点守卫查 (flags&3)==3 时不调 libc、
  返 -1 并置 errno=22。影响面：emit_c open
  守卫从「前置语句」升级为「条件调用」形
  （现守卫全是前置响亮拒，无返错误码先例，
  须新造一形并核变参 mode 形、fallible 形）；
  或退一步守卫响亮拒 exit 1（与 L 簇同形但
  与 interp 的 -1 形仍分叉，sweep 仍 mismatch，
  不推荐）。pin：r18 errno accmode c
  （e21 -> e22）改 1 名，新增普通文件形
  双端 pin。风险：C 端偏离 glibc 真形，
  依赖 accmode3 陷阱 fd 的既有 C 程序（无
  合法用途）行为变；守卫条件调用形是新机制。
- **E4 sweep 口径归一**：known-fork 名单记该
  例，不动代码。与 E0 等价、只改计数。

## 分叉二：panic 编码（null 解引用 233/229、abort 134/-6）

### 成因（现读）

出口公式双端相同：interp run_module
`128 + (code land 0x7F)`，emit_c sa_panic
`exit(128 + (code & 127))`。分叉在码分配：

- interp：null/invalid 指针解引用 Panic 105
  （lib/interp.ml 6 处，decode 失败形）->
  exit 233；OOB（check_bounds）Panic 101 ->
  exit 229；abort Panic 134 -> exit 134
  （exited 形）；div0 100、alloc 107、
  1402/1215/1216/1704/9001 等与 emit_c 同码。
- emit_c：checked load/store/atomic 的
  null-base 与 OOB、data-cap、派生指针等
  全用 sa_panic(101)（39 处）-> exit 229；
  派生指针的 freed-base 一处已用 105；
  abort 直连 libc abort -> SIGABRT（signaled，
  sweep rc -6，shell 134）。
- stderr 文亦分叉：interp `PANIC: code=105
  null or invalid pointer dereference`，
  C `panic 101`。sweep 只比 rc/stdout，
  文分叉不计 mismatch，但用户可见。
- sa_std_process_abort 双端同为 panic 134
  exit 134 已统一，分叉只在 libc abort 名。

### 选项

- **P0 保持登记**：零改动。语料 2 例续记
  mismatch。
- **P1 emit_c null-base 码 101 -> 105（推荐）**：
  改 checked load/store/atomic 三处
  `if (!base) sa_panic(101)` 为 105（lib/
  emit_c.ml 5790/5820/5869 行量级），OOB 与
  data-cap 的 101 不动，与 interp 的
  105/101 区分对齐。影响面：3 处模板行；
  pin 改 1 名（r18 panic encoding c
  229 -> 233）；suite 内 13 处 229 pin 须
  逐名审计确认都是 OOB/data-cap 形而非
  null 形（实施段做，预期不改）。风险：
  null 形若藏在 229 pin 里会翻红（审计即
  防此）；stderr 文仍分叉（可顺带统一
  sa_panic 文形为 `PANIC: code=%llu`，
  但那会动全部 panic 文，单列选项 P1b，
  影响面另计）。
- **P2 interp 码 105 -> 101**：改 interp 6 处，
  pin 改 interp 侧 1 名（233 -> 229）。代价：
  丢失 null/invalid 与 OOB 的码区分，
  SECURITY_AUDIT 登记的 105/101 区分被抹；
  且 interp 是规格端惯例（守卫镜像 interp），
  反向对齐与路线乙相悖。不推荐。
- **P3 abort 形对齐**：(a) emit_c abort 包装
  exit(134)：丢信号语义（handler、core、
  wait status signaled 形），与 glibc 镜像
  姿态相悖；(b) interp 自发 SIGABRT：杀
  嵌入宿主，与 interp 宿主存活登记相悖。
  两向都不推荐，保持登记 + sweep 归一
  「exited 134 = signaled SIGABRT」同类。
- **P4 sweep 口径归一**：panic 例 known-fork
  或 rc 归一（233/229 同类、134/-6 同类），
  不动代码。与 P0 等价、只改计数；若 muse
  不想动码，P4+E4 是最小收尾。

## pin 影响清单（实施时）

| 方案 | 改 pin | 新增 pin 建议 |
|---|---|---|
| E1 | interp open accmode3、r18 errno accmode interp（e22->e21） | 普通文件 acc3 关系形双端 |
| E3 | r18 errno accmode c（e21->e22） | 普通文件 acc3 双端 -1 e22 |
| P1 | r18 panic encoding c（229->233）；13 处 229 pin 审计 | null store/atomic 形 233 双端 |
| P2 | r18 panic encoding interp（233->229） | 无 |
| E0/E4/P0/P4 | 无 | 无（或 known-fork 名单） |

## 待 muse 定

1. accmode3 规格端：E3（C 对齐 interp 安全侧）
   / E1（interp 镜像内核）/ E0+E4（登记）。
2. panic 码：P1（C null 码对齐 105）/ P0+P4
   （登记 + sweep 归一）；P1b stderr 文统一
   是否顺带。
3. abort 信号形是否只做 sweep 归一。

## 证据

- oracle：.tmp/r19/acc_oracle.c + 实测输出
  （上表）；源码现读 lib/interp.ml open 臂
  与 Panic 105/101/134 处、lib/emit_c.ml
  sa_panic 与 checked load/store/atomic 处
  （行号为基线头现读）。
- 本稿只新增本文档；lib/test 零改动、pin
  预期零改动。未推送、未发 relay、未更新
  水位；残项11/inventory166/169/resweep99/
  hello 未碰。

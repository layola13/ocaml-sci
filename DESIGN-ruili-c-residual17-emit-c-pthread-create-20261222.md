# DESIGN ruili-c 残项17 emit_c 真 pthread_create（设计段，2026-12-22）

muse relay 81852 裁定：「残项16登记分叉关账，残余5到4。另立残项17做
emit_c真pthread_create，先设计+pin影响清单再动core_task_thread同步
语义pin。」本段只做设计 + pin 影响清单 + 复现探针：不改 lib/ 实现、
不动任何 pin、不推送、不发 relay。基线残项16头
495bd0c8a5aa12f9b4c2876e66d62b555c361215（suite 两跑
1338/1 tls mtls flaky → 1339/0），隔离 worktree
~/workspace/ocaml-sci-residual17、分支 ruili-c-residual17 自该头起。
主树/远程 ruili-c 不碰；残项11 held、inventory166/169、resweep99、
ococ hello 不碰。实施与否、范围多大，待 muse 按本文末尾问题清单裁。

## 1. 现状语义（现读 lib/emit_c.ml / interp.ml / emit_asm.ml）

### 1.1 emit_c：同步内联 spawn + 真 futex mutex/cond（错配的来源）

task 族 prelude（emit_c.ml:27762 起，task_present 才发）头注自述登记形：
「The interpreter is a synchronous model: spawn/coop/once run the entry
to completion now … join/yield/wait return 0, zero -lpthread」。相关名
分发（emit_c.ml:43009-43041）：

| SA 名 | emit_c 现形 | 返回/错误码 |
|---|---|---|
| `pthread_spawn(entry,arg)` | `sa_cx_tk_pthread_spawn`（28272）：**当场同步调用** `entry(arg)`，结果存 `sa_cx_tk_results` 单链表，句柄 `sa_nh_alloc()`（共享 next_handle，基 100000，12893） | 恒返句柄；entry=0 不调用、结果 0、仍分配句柄 |
| `pthread_spawn_detached(entry,arg)` | 与 `sa_coop_run_main` 同形 `sa_cx_tk_run_entry`（28247）：同步跑 entry，丢结果 | 恒 0；entry=0 跳过仍 0 |
| `sa_pthread_join(h,out)` | 分发处直接常量 `"0"`（43041）：不等待、不写 out | 恒 0，任意句柄 |
| `sa_thread_raw_pthread_join(raw,&out)` | `sa_cx_tk_raw_join`（28288）：查 results 表，命中写 out 低 32 位（slot32）、摘表释放 | 命中 0；raw=0 或未命中（已消费/未知）2；out 先清 0 |
| `pthread_drop(h)` | 常量 `"0"`，no-op | 恒 0 |
| `sa_task_spawn/supervised` | `sa_cx_tk_spawn`（27978）：分配句柄、写 out、同步跑 entry、入 dones 表 | 0；entry=0 返 2 且不写 out |
| `sa_task_join/detach/monitor` | join 恒 0（42903）；detach 查 dones 表摘除；monitor 要求已 done 才给 chan | detach/monitor 未命中 2 |
| `sa_coop_run_main` / `sa_sync_once_do` | 同步跑 entry（once 有 state 闩） | once 未知句柄 3、entry=0 返 2 |
| `sa_thread_local_slot(key)` | `sa_cx_tk_local_slot`（28256）：**全局**链表 `sa_cx_tk_tls` 按 key 查/建 8 字节 cell | 恒返 cell 指针（calloc 失败 0） |
| `sa_thread_current_id()` | `SA_CX_TK_PID()` = getpid（Windows _getpid，无 unistd 时 0） | pid，非 tid |
| `sa_thread_as/into_pthread_t(h,&out)` | `sa_cx_tk_pthread_t`：out 写 h 本身 | h=0 返 2 否则 0 |
| `sa_thread_yield_now` / `sa_task_yield` | 恒 0，不让出 | 0 |

thr 族 prelude（emit_c.ml:6081 起，thr_present 才发；与 task prelude
是两个独立块，触发名集不重叠）却是**真并发原语**（残项5 后 emit_c/asm
同形）：

- `sa_thr_tls_get/set`：单个 `_Thread_local uint64_t sa_cx_thr_tls`
  （6147；C11 `_Thread_local` / GNU `__thread`；**Windows 退化为普通
  static 全局**，头注登记）。未设读 0，set 返 0。真线程下天然 per-thread。
- `sa_thr_mutex_lock/unlock`（6176/6189）：32 字节槽首字 futex word
  （0/1/2 = 空闲/锁定/锁定且有等待者），CAS + `syscall(SYS_futex)`
  真阻塞，zero -lpthread。非 Linux 无 futex 号时 futex 桩返 -1、
  lock 退化为自旋 CAS（头注登记）。
- `sa_thr_cond_wait(c,m,timeout_ms)`（6195）：seq 计数器 + futex 真等；
  timeout=-1 无界等，定时等超时返 ETIMEDOUT 110，两种都重持 mutex
  返回；允许 spurious wakeup，调用方复检。
- `sa_thr_cond_broadcast`（6231）：seq++ + futex wake 全部，返 0。
- `sa_last_errno` 读 libc `errno`（per-thread，glibc TLS）；`sa_fd_write`
  raw write(2)。errno 槽本身已是真 per-thread，同步形下只是同线程读写。

错配点：spawn 同步内联（单线程模型）× mutex/cond 真 futex（多线程
原语）。主线程持 mutex 时 spawn，worker 在**同一线程**上对已锁 futex
word 再 lock → 自死锁，cond_wait 永不被唤醒。响亮挂死，非静默错值
（残项16停报节）。反之 worker 不碰主线程所持锁时同步形「恰好正确」
（thr_mt2 三面皆 ok，见 §3），这正是它长期未被 pin 抓住的原因。

### 1.2 interp：同步模型 + 模型 mutex（不阻塞，故不挂死）

- `pthread_spawn`（interp.ml:29885）：同步 `call_by_name` 跑 entry，
  结果入 `thread_results` 表，句柄 next_handle。注释自述 synchronous
  model。entry 非 VFn 时结果 0、仍给句柄（与 emit_c 同形）。
- `sa_pthread_join`（29900）：恒 0、不写 out（注释：写 out 会损坏
  调用方块，demo 184）；`pthread_drop` VVoid；`pthread_spawn_detached`
  （36321）同步跑、返 0；`sa_thread_raw_pthread_join`（36335）查表
  写 U32、消费、未命中 2——与 emit_c 现形逐项同语义（emit_c 是镜像）。
- thr 族（16654 起）：`sa_thr_tls` 是单个 `int64 ref`（全局一槽）；
  mutex 是 Hashtbl 模型：已锁再 lock **返 35 不阻塞**、unlock 清除；
  cond_wait 立即返（timeout<0 返 0，否则 110），broadcast 恒 0。
  故 thr_mt 在 interp 是「worker 先跑完、cond_wait 立即返 0」的模型
  读数，ok 但不证明真并发语义。
- `sa_thread_current_id` = Unix.getpid，与 emit_c 同形。

### 1.3 emit_asm：真 clone，但单槽全局（能力弱于拟议 emit_c）

emit_asm.ml:12039 起：`pthread_spawn` 用 mmap 1MiB 栈 + clone(2)
（flags 0x350F00，CLONE_SETTLS 面残项5 RESULT 登记未扩）真起线程，
父返 tid，mmap 失败返 0；`sa_pthread_join` 对全局 `sa_thread_tid`
futex 等到清零、恒返 0、不写 out；`pthread_spawn_detached` 直接 jmp
pthread_spawn（同形，无 detach 区别）；`pthread_drop` ret；
`sa_thread_raw_pthread_join` 是桩：out 非空写 0、raw=0 返 2、否则 0
（**不真等、不给结果**）；`sa_thread_current_id` = gettid(186) 真 tid。
限制：entry/arg/tid 各一个全局槽——同时只容一个未 join 的 worker，
嵌套/并发 spawn 互相覆盖；worker 返回值丢弃。asm 面 pin：
`asm thr cond wake mt`、`asm thr mutex contention mt`（§2）。

三面现状一句话：**asm 真线程（单槽）、interp 同步模型、emit_c 同步
spawn 却配真 futex**——emit_c 是唯一自相矛盾的一面，残项17 只动它。

## 2. pin 影响清单

grep 口径（本 worktree 495bd0c 现读，可复核）：

- `grep -c pthread_spawn test/test_sci.ml` = 14 行；含 spawn 族名的
  emit_c `run_case`（cc -std=c99 -O1 … -lm，24020）按程序块归属计
  2 个：core_task_spawn、core_task_thread（另 thr_gaps 块后文 bleed
  误计已人工排除，thr_gaps_src 无 pthread 名）。
- `sa_thr_tls` test 352 行 / 60 个 run_case 块（sweep_combo_resweep38
  起的 combo 群 + thr_gaps_a/thr_gaps）；`sa_thr_mutex_lock` test 14 行、
  cond_wait 10 行，块计各 4（resweep42、modstate_plain_a、cpu_ns_a、
  thr_gaps 族），全为单线程程序。
- asm 面 report 名 2 个 thr mt + `thr signal drain asm+c` 1 个；
  interp 面 expect_run 1 个。examples/ 无 pthread_spawn（grep 0）。

### 2.1 直接依赖同步 spawn 语义（真线程后必须动）

| pin | 钉住的现语义 | 真 pthread_create 后 | 改法 |
|---|---|---|---|
| `emit_c core_task_spawn`（76 checks，90257）中 spawn 后**join 前**读 `cell2==15`（90626） | worker 已同步跑完、写入 join 前可见 | **变 flaky**：worker 可能未跑，读到 10 | 把该 check 移到 `sa_pthread_join` 之后（join 真等待后确定性 15）；或改读 raw_join 结果。check 总数 76 不变 |
| 同上 detached 后立即读 `cell==168`（90691） | detached 同步跑完 | **变 flaky**，且 detached 无句柄可 join | pin 内加同步点：worker 写完后置标志、主线程有界轮询（或 thr mutex/cond 握手）；或把 detached check 改走 spawn+join 形、detached 只验返 0 + 轮询。需 muse 裁 pin 改法（§6 Q5） |
| 同上句柄号序列 100000..100006（h1/h2/mch/ph=100004/ph2=100005/末 spawn=100006） | spawn 在跑 entry **之前/之后**都只从 sa_nh 分配一次、顺序确定 | 不变（设计 §4.2：句柄仍在 spawn 内、create 前分配） | 无；但 sa_nh 须原子化（§4.6）防 worker 内分配撞号 |
| 同上 `sa_pthread_join(ph)` 后 `raw_join(ph)` 仍得结果 15、再 raw_join 返 2（90636-90667） | join 不消费结果、raw_join 消费 | 不变（设计 §4.3 明确保留此序） | 无；这是 join 语义的关键约束，实施步 1 须先验 |
| 同上 zero-entry spawn 返句柄 100005、raw_join 结果 0（90672） | entry=0 不起线程、结果 0 | 不变（设计保留特例，不 create） | 无 |
| 语料 thr_mt_src（sweep hash 0c5c771cc3，timeout 11 之一） | emit_c 确定性挂死（登记分叉） | **挂死→ok**，语料 timeout 预期 11→10、match +1 | 实施后 resweep 复核；suite 新增 emit_c 面 pin（下行） |
| （缺口）emit_c 面无 thr_mt/mt2 pin | suite 只 pin asm 面两名 | 新增 `emit_c thr cond wake mt` + `emit_c thr mutex contention mt`，同源程序 run_case 形 | 实施步 1 补 pin；mt2 的 200000 总数在真并发下靠 mutex 保证、join 后读，确定性 |

### 2.2 路过/单线程（预期不变，实施后须复跑确认）

| pin | 关系 | 预期 |
|---|---|---|
| `emit_c core_task_thread`（23 checks，91917）：spawn→raw_join 得 15、TLS slot/current_id/pthread_t 转换全单线程 | raw_join 改真等待后仍得 15；slot/current_id 若按 §4.5 改 per-thread/gettid，主线程读数不变（slot 同 key 同 cell、pid→tid 仍非零且两次相等） | 不变 |
| `emit_c core_task_chan_sync`（193 checks）、`core_task_chan_panic`（237） | chan/sync 表单线程状态机；本设计不动 sa_task/chan/sync 同步语义（§4.1 范围） | 不变 |
| `emit_c thr_gaps_a` / `thr_gaps` + `asm thr gaps`（128268/128881/128920）：tls set/get、mutex lock、cond_wait(0)=110、cond_wait(30)=110、broadcast、fd_write、errno、signal | 单线程；cond_wait 定时形不依赖 worker | 不变 |
| sweep_combo 群含 sa_thr_tls 的 60 个 run_case、含 mutex/cond 的 resweep42/modstate_plain_a/cpu_ns_a | 单线程路过 thr 族 | 不变（prelude 触发条件若动须全复跑；设计不动 thr prelude 触发名集） |
| `thr signal drain asm+c`（129062） | 信号面，不涉 spawn | 不变 |
| `asm thr cond wake mt` / `asm thr mutex contention mt` | asm 面不改 | 不变 |
| interp `pthread join does not write out cell in interp`（13810） | interp 不改；emit_c join 须继续不写 out 与之对齐 | 不变 |
| 其余 516 个 run_case 中不含 spawn/thr 名者 | 仅受 prelude 体积/链接面影响（§4.4） | 不变；全量 suite 两跑判失败看名字 |

### 2.3 无 pin 覆盖、真线程后新暴露的面（实施须补 pin 或登记）

- worker 内调 SA alloc/registry、modstate、chan/sync 表、sa_nh 分配：
  全局表无锁（§4.6），现无 pin；真线程后是数据竞争面。
- worker 内 `sa_thr_tls_set` 后主线程 get：现同步形主线程读到 worker
  的值（共享假象），真线程后读到自己的（隔离）——语义**变正确**，
  但无 pin 钉旧形，补隔离 pin。
- worker 内 errno：同上，补 pin 或登记。
- 多个并发未 join 的 spawn、嵌套 spawn（worker 再 spawn）：emit_c
  设计支持（线程表），asm 单槽不支持——新分叉登记（§4.7）。
- 主线程 return 时 detached/未 join worker 未完：POSIX 形进程退出
  即杀（§4.3），无 pin，登记 + 可选 pin。
- spawn 失败（资源耗尽）：现形无失败路径；新形返 0（§4.2），难 pin，
  登记。

## 3. 复现探针（.tmp/probe17/，不提交；命令与读数如下）

探针程序 = test_sci.ml 内嵌 thr_mt_src（1702 字节）/ thr_mt2_src
（1572 字节）原文抽出，未改一字。构建：OCaml 5.3.0/dune 3.25.0
（~/workspace/tools/ocaml/env.sh），`dune build bin/main.exe` rc0；
`sa build-c` + `cc -std=c99 -O1 -lm`；`sa build-asm` + `as` + `ld`；
interp `sa run`。单次 timeout 上限 3s（C）/5s（interp/asm），总探针
墙钟约 9.5s。

| 程序 | emit_c | interp | asm |
|---|---|---|---|
| thr_mt_src（持锁 spawn + cond_wait(-1)） | **3/3 timeout rc124、无输出** | 3/3 rc0 `ok` | 3/3 rc0 `ok` |
| thr_mt2_src（双侧各 100000 次 mutex 自增，join 后验 200000） | 1/1 rc0 `ok`（同步形恰好正确） | 1/1 rc0 `ok` | 1/1 rc0 `ok` |

与残项16登记（emit_c 10/10 timeout、interp 3/3 ok、asm pin ok）
一致，无新静默错值。生成 C 中确认 `sa_cx_tk_pthread_spawn`
（thr_mt_src.c:2509）同步内联 + `sa_cx_thr_mutex_lock` 真 futex
同 TU 共存，即 §1.1 错配的盘上证据。

## 4. 设计：真 pthread_create（仅 emit_c，仅 pthread 族）

### 4.1 范围

只改 emit_c 的 pthread 族五名：`pthread_spawn`、
`pthread_spawn_detached`、`sa_pthread_join`、
`sa_thread_raw_pthread_join`、`pthread_drop`。`sa_task_*` /
`sa_coop_*` / `sa_chan_*` / `sa_sync_*` 维持同步模型（interp 镜像、
193+76 checks 钉住的状态机不动）——worker 线程内调它们仍是「在该
线程内同步跑」，语义自洽；但其全局表须加锁（§4.6）。是否把
sa_task_spawn 也真线程化是新语义面，列 §6 Q1 请 muse 裁，默认不做。

### 4.2 线程表与 spawn

`sa_cx_tk_results` 结果链表升级为线程表（同 prelude、同触发条件
task_present，不新增触发名集）：

```c
typedef struct sa_cx_tk_thread {
  int64_t h;            /* sa_nh 句柄，对外唯一标识 */
  pthread_t tid;        /* 真线程 id，不外露 */
  uint64_t entry, arg;
  int64_t result;
  int state;            /* 0 running, 1 done, 2 joined, 3 dropped */
  int detached;
  struct sa_cx_tk_thread *next;
} sa_cx_tk_thread;
static sa_cx_tk_thread *sa_cx_tk_threads;   /* 表锁保护，§4.6 */
```

- `pthread_spawn(entry,arg)`：先 `h = sa_nh_alloc()`（保持句柄号序
  与现 pin 逐字一致）；entry=0 → 建 done 态表项、result=0、不 create
  （保留现特例）；否则建表项、pthread_create(trampoline)；
  create 失败 → 摘表项、**返 0**（与 asm mmap 失败返 0 对齐；
  raw_join(0)=2 现形自洽），不返假句柄。成功返 h。
- trampoline：`result = entry(arg)`；表锁内置 state=done；若
  dropped/detached 则自摘表释放（见下），否则留表待 join/raw_join。
  entry 返回值即现 result 语义（u64），不改。
- `pthread_spawn_detached(entry,arg)`：entry=0 返 0 不 create；
  否则 create 后立即 pthread_detach、表项 detached=1（不分配对外
  句柄？现形不分配、恒返 0——**保持不占 sa_nh 号**，否则
  core_task_spawn 末尾 100006 错位）；完成时自摘自放。create 失败
  返非 0（建议 errno 形如 EAGAIN=11；现形恒 0 是同步假象，失败码
  列 §6 Q3）。注意：detached 表项仍入表仅为自清理与 §4.6 表锁
  一致性，对外不可见。

### 4.3 join / raw_join / drop / 主线程退出

- `sa_pthread_join(h,out)`：查表；命中 running → pthread_join 真等
  （表外等待，防持锁死等）；done/joined → 立即返；**不写 out**
  （interp demo184 约束、core_task_spawn slot=777 check）；**不消费
  结果、不摘表**（其后 raw_join 仍得结果，§2.1 约束）；置 joined。
  未命中（未知/已 raw_join 消费/0）：现形恒 0，**建议保持 0**
  兼容（asm 面 join 亦恒 0），登记为宽容形；改 2 列 §6 Q2。
  重复 join 幂等 0。join 自己（worker join 自身句柄）= pthread_join
  自身 EDEADLK，现形无此面，登记不 pin。
- `sa_thread_raw_pthread_join(raw,&out)`：out 先清 0（现形）；
  raw=0/未命中返 2（现形）；命中 running → 真等（若已 joined 则
  线程已回收、直接读 result）；写 out 低 32 位、摘表释放、返 0
  （现形逐字保留）。即 raw_join = join + 取结果 + 消费。
- `pthread_drop(h)`：现形 no-op。拟议 detach 语义：命中 running →
  pthread_detach + 置 dropped，worker 完成时自摘自放；命中 done →
  摘表释放；未命中/0 no-op。drop 后 raw_join 返 2（表已摘/将摘）。
  core_task_spawn 现 pin 是 raw_join 消费后 drop(ph) + drop(0)，
  拟议形下均 no-op，兼容。是否采 detach 语义列 §6 Q4（备选：维持
  no-op 仅登记泄漏形）。
- 主线程退出：`int main` wrapper（47894）return 即 exit(3)，POSIX
  形未完 worker 被杀、detached 不等。拟议保持 POSIX 形不 auto-join
  （asm 面同形：main 退出即进程退出），登记；备选 atexit join-all
  会改变「spawn 后不 join 直接 return」的现可观察行为且可能挂死，
  不推荐。worker 内 sa_panic/exit → exit() 杀全进程，与 asm 面
  panic 形一致，登记。

### 4.4 链接面：zero -lpthread 约束如何破

现登记约束 zero -lpthread（task/thr prelude 头注），run_case 链接行
只有 `-lm`（24042），emit_c 无权改调用方链接行。选项：

- **A（推荐）直接调 pthread_create/join/detach + 自声明原型**：
  严格 C99 下自声明（thr prelude 自声明 write/syscall 先例）：
  `int pthread_create(unsigned long*, const void*, void*(*)(void*), void*);`
  等，pthread_t 按 unsigned long 形（glibc/musl/macOS/BSD 皆指针宽）。
  glibc ≥2.34 pthread 在 libc 内（本机 2.39 实测环境），macOS/BSD
  在 libc；旧 glibc 需调用方加 -pthread/-lpthread，emit 头注写明
  链接注记（-ldl 先例，mem prelude 已有同类注记）。风险：旧 glibc
  无 -lpthread 时链接期 undefined reference——**响亮失败**，非静默。
- B weak 符号探测：`__attribute__((weak))` 声明，地址为 0 时回退。
  回退同步形 = 挂死复活（静默降级），回退 abort = 响亮但多一层
  平台属性依赖；且 weak 在 macOS 形不同。不推荐，除非 muse 要求
  旧 glibc 免链接注记。
- C clone(2) syscall 直起（asm 面同形）：Linux-only、TLS/errno/
  栈管理全自理、与 pthread 族名义不符。不推荐。

Windows：现 thr TLS 退化全局、futex 退化自旋。拟议 Windows 保持
同步 spawn + 登记分叉（_beginthreadex 真线程化列后续段），或本段
一并做——列 §6 Q6。非 Linux POSIX（macOS/BSD）：pthread_create
在 libc、futex 退化自旋形下 mutex 仍互斥（CAS 自旋），cond_wait
定时形返 110、无界等自旋 seq——真线程 + 自旋 cond 可工作但忙等，
登记。

### 4.5 TLS / errno / current_id / thread_local_slot

- `sa_thr_tls`：已 _Thread_local，真线程后自动隔离，零改动
  （Windows 全局退化随 Q6）。
- errno：libc per-thread，零改动；`sa_last_errno` 读本线程 errno。
- `sa_thread_local_slot`：全局链表 → 链表头改 `_Thread_local`
  （cell 按线程隔离；同 key 不同线程不同 cell）。单线程 pin
  core_task_thread 读数不变。interp 面 slot 是全局模型——emit_c
  变隔离后与 interp 分叉登记（同 thr_tls 隔离分叉一类）。
  cell 泄漏形不变（线程退出不回收，登记）。
- `sa_thread_current_id`：现 getpid。拟议 Linux gettid
  （syscall 186/178 自声明形，与 asm 面对齐）、其余平台
  pthread_self 截断、Windows GetCurrentThreadId。pin 只验非零 +
  两次相等，不变。是否改列 §6 Q7（备选保持 pid 登记分叉）。

### 4.6 全局状态线程安全（真线程后新竞争面）

emit_c prelude 大量 static 全局（grep `static.*SA_UNUSED` 1747 行
含函数）。与 spawn 直接相关、拟议本段内处理：

- `sa_nh_next`（12893）：改 `__atomic_fetch_add`，防 worker/主线程
  并发分配撞号（句柄唯一性是 pin 面）。
- tk 表群（threads/chans/syncs/dones/tls 链表）：加一把静态 futex
  word 表锁（复用 thr mutex 的 CAS+futex 形，task prelude 内自带
  一份，不依赖 thr_present 触发），所有查/建/摘临界区持锁；
  entry 调用与 pthread_join 等待**在锁外**（once_do 现形持 state
  跑 entry，真线程下 once 并发语义登记：state 先置 1 后跑，
  并发 once_do 可能在 entry 未完时返 0——现同步形无此面，登记
  或改 cond 等，列步 3 评估）。
- alloc registry（sa_reg_tab，4254）、mem 表、modstate 表
  （realloc 扩容）：worker 内 alloc/modstate_set 与主线程并发 =
  数据竞争/静默损坏风险。拟议步 3 单独评估加锁（registry 热路径
  性能面，安全/性能/速度三者权衡需读数）；步 1 先登记 + 补
  worker-alloc 压力 pin 暴露读数，不假装已安全。
- signal mask（sa_cx_sig_mask）已 atomic；modstate/registry 之外
  的家族表（fs/env/http 等）同理登记为「worker 内调用未审计」，
  不在本段扩面。

### 4.7 与 interp / asm 的语义对齐与登记分叉

- 对齐 asm：真线程、join 真等、detached 真分离、current_id tid
  （Q7）、spawn 失败返 0。emit_c 超出 asm：多并发/嵌套 spawn、
  raw_join 真结果、drop detach——asm 单槽分叉登记，asm 扩面另段。
- interp 保持同步模型登记分叉：interp thr_mt 靠模型 mutex（35/
  立即返）ok，emit_c 靠真并发 ok，读数同 `ok` 但机制不同；
  corpus 比对只比 exit/stdout，thr_mt 由 timeout 转 match。
  interp 真线程化（OCaml Thread + 模型表加锁）是大改，不推荐本段。
- core_task_thread 同步语义 pin 的处置：该 pin 本身（§2.2）不依赖
  同步形，**不动**；真正动的是 core_task_spawn 两处 check（§2.1）
  + 新增 emit_c thr mt 两 pin。muse 裁定语「动 core_task_thread
  同步语义pin」按此清单落地，名实差异在此明示请 muse 确认。

## 5. 分步实施计划（每步独立提交、隔离分支、suite 判失败看名字）

| 步 | 内容 | pin / suite 口径 | 估行 |
|---|---|---|---|
| 1 | 线程表 + spawn/detached/join/raw_join/drop 真 pthread（§4.2/4.3/4.4A）；sa_nh 原子化；tk 表锁；core_task_spawn 两 check 同步点修正；新增 emit_c thr cond wake mt / mutex contention mt 两 pin；TLS/errno 隔离 pin | 定向：core_task_spawn/thread、thr_gaps_a、新增两 pin 各连跑 10 次无 flaky；全量 suite 1 跑（基线 1339/0 + 新增 pin 数） | emit_c ~200 行、test ~90 行 |
| 2 | thread_local_slot per-thread 头 + current_id gettid（Q7 裁后） | core_task_thread 不变 + worker slot 隔离 pin；全量 1 跑 | emit_c ~30 行、test ~40 行 |
| 3 | registry/modstate/mem 表加锁评估（先压力 pin + TSan 探针读数，再定锁粒度）；once 并发形处置 | worker-alloc 压力 pin；`cc -fsanitize=thread` 定向跑 thr mt 两 pin + 压力 pin 无 race 报告（或登记残余）；全量 1 跑 | 视评估 50-200 行 |
| 4 | corpus resweep（thr_mt timeout→match、timeout 11→10 预期）+ RESULT 收尾 | sweep 同残项16口径；suite 第二跑确认 flaky 名集无新增（重点新增 mt pin 与 tls mtls 登记名区分） | RESULT 文档 |

回滚：每步单提交在隔离分支，任一步 suite 出现登记外失败名即停报
不叠加；整体回滚 = 弃分支（主树/远程 ruili-c 未动）。风险首位是
detached pin 同步点改法引入新 flaky（步 1 连跑 10 次把关）、句柄号
序漂移（pin 逐字验）、旧 glibc 链接注记遗漏（头注 + RESULT 明示）。

总估：lib/emit_c.ml 改动约 230-430 行（步 3 浮动）、test/test_sci.ml
约 130 行、RESULT 1 份；不动 interp/emit_asm（分叉登记）。

## 6. 待 muse 裁的问题

- Q1 范围：只 pthread 族（本设计默认），还是 sa_task_spawn/coop
  一并真线程化（动 76+193 checks 状态机与 interp 镜像）？
- Q2 `sa_pthread_join` 未知/已消费句柄：保持恒 0 兼容（默认），
  还是改返 2 与 raw_join 对齐（动现宽容形、无 pin 钉）？
- Q3 detached create 失败码：返 errno 形（11，默认拟议）还是保持
  恒 0 假装成功（不推荐）？
- Q4 `pthread_drop` 采 detach 语义（默认拟议）还是维持 no-op
  登记？
- Q5 core_task_spawn detached check 同步点改法：有界轮询标志
  （默认拟议）/ thr cond 握手 / 改走 spawn+join？
- Q6 Windows：本段保持同步+登记（默认），还是一并 _beginthreadex？
- Q7 `sa_thread_current_id` 改 gettid 与 asm 对齐（默认拟议），
  还是保持 getpid 与 interp 对齐？
- Q8 链接面采 §4.4 A（直接 pthread + 旧 glibc 链接注记，默认），
  还是要求 B weak 探测免注记？
- Q9 步 3 registry 加锁是否纳入残项17，还是登记为下一残项
  （步 1-2 先行、worker-alloc 竞争登记在案）？

## 提交

- 本 DESIGN 单提交收尾（见 git log 头）；lib/、test/ 零改动，
  探针 .tmp/probe17/ 不提交。未跑全量 suite（零代码改动）；
  定向探针读数见 §3。完工回 watch 核推回读并汇报 muse 请裁实施；
  本段不推送、不发 relay、不更新水位。

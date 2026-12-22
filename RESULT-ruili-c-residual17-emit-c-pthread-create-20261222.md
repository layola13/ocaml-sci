# RESULT ruili-c 残项17 emit_c 真 pthread_create（2026-12-22/23）

muse relay 81895 裁定：「裁定残项17按设计实施：Q1不扩
sa_task/coop，Q2未知句柄2，Q3 detached失败码非零响亮，
Q4 drop=detach，Q5 pin加同步点，Q6 Windows登记分叉，
Q7 gettid，Q8直链pthread_create，Q9 registry加锁纳入。
实施4步，定向测。」基线设计头
30d0766b007b2d224483afd8eaebf8b60c89d254（suite 1339/0），
隔离 worktree ~/workspace/ocaml-sci-residual17、分支
ruili-c-residual17。主树/远程 ruili-c 不碰；残项11、
inventory166/169、resweep99、ococ hello 不碰。本段不推送、
不发 relay、不更新水位，完工待 watch 核推回读汇报 muse。

## 提交链（RESULT 收尾提交见 git log 头）

| 步 | 提交 | 内容 |
|---|---|---|
| 1 | a2d7ff5 checkpoint(unproven) | 线程表 + pthread 五名真 pthread_create、tk 表 glock、sa_nh 原子化、core_task_spawn 两同步点、emit_c thr mt 两 pin + pthread_real_threads pin；suite 1341/1（atomic ordering 字符串 pin 撞 glock ACQUIRE/RELEASE 字面，改 SEQ_CST 拼写后探针复核） |
| 2 | 36d604d checkpoint(unproven) | thread_local_slot per-thread + current_id gettid、pthread_tls_slot pin |
| 3 | 2082535 checkpoint(unproven) | registry/modstate/mem/fmt/out/checked glock、memo/stage/frame per-thread、pthread_alloc_pressure pin、TSan 探针 |
| 4 | 本 RESULT 提交 | corpus resweep + 收尾（suite 第二跑 1344/0 在步3 头上） |

改动文件（30d0766..2082535）：lib/emit_c.ml +955/-110 行、
test/test_sci.ml +483/-8 行，合计 1438 insertions /
118 deletions（git diff --stat）。interp/emit_asm 零改动。

## 实施口径（Q1-Q9 落地）

- Q1 只动 pthread 族五名：`pthread_spawn`、
  `pthread_spawn_detached`、`sa_pthread_join`、
  `sa_thread_raw_pthread_join`、`pthread_drop`。
  sa_task/coop/chan/sync 维持同步模型；worker 内调用
  在该线程内同步跑，表操作持全局递归锁（sa_cx_glock，
  Linux futex word / 其余原子自旋，TLS 深度递归；
  entry 调用、pthread_join、sleep、cond_wait 不持锁）。
- 线程表 `sa_cx_tk_threads`：state 0 running / 1 done /
  2 joined（结果保留待 raw_join）/ 3 dropped；句柄仍在
  spawn 内 create 前由 sa_nh 分配（号序与现 pin 逐字
  一致，sa_nh 改 __atomic_fetch_add）；entry=0 不 create、
  done 态结果 0（现特例保留）；create 失败摘表返 0
  （句柄号已消费，登记）；detached 不占句柄号、完成
  自摘自放；joining claim 保证单 pthread_join，并发
  join/raw_join/drop 按句柄重查轮询，不经可能已释放的
  指针；created 标志防猜句柄 join 读半写 tid。
- Q2 `sa_pthread_join` 未知/已 raw_join 消费/已 drop/0
  返 2；命中真等、不写 out、不消费结果（其后 raw_join
  仍得结果）、重复 join 幂等 0；自 join 返 pthread_join
  错误码（EDEADLK 形）响亮，登记不 pin。raw_join 现形
  保留：out 先清 0、未知/0 返 2、真等、写低 32 位、
  消费摘表。
- Q3 detached create 失败返 pthread_create 错误码
  （errno 形非零）；calloc 失败返 12；entry=0 返 0。
- Q4 `pthread_drop` = detach：running 未被 join claim
  时 pthread_detach + 置 dropped，worker 完成自摘；
  done/joined 摘表释放；未知/0 no-op；join claim 中
  no-op（joiner 拥有）。drop 后 join/raw_join 返 2。
- Q5 core_task_spawn 两处同步依赖加同步点：cell2==15
  check 移到 sa_pthread_join 之后；detached 后改
  @wait_eq 有界轮询（atomic_load acquire + sleep_ms(1)，
  上限 10000 次）验 168。check 总数 76 不变，
  core_task_thread 本体不动。
- Q6 Windows 登记分叉：保持同步 spawn/detached、join/
  raw/drop 走同一线程表语义、current_id 返 pid、
  TLS 槽/锁深度/memo/stage/frame 为普通 static。
  _beginthreadex 真线程化列后续段。
- Q7 `sa_thread_current_id`：Linux gettid syscall
  （x86_64 186 / aarch64 178，其余 Linux pthread_self
  截断）、其他 POSIX pthread_self 截断、Windows pid。
  interp 保持 getpid，登记分叉。
- Q8 直链 pthread_create/join/detach/self + 自声明原型
  （pthread_t 按 unsigned long 指针宽形），否决 weak
  回退同步。链接注记写进 task prelude 头注：glibc
  >= 2.34 与 macOS/BSD 在 libc 内，旧 glibc 需调用方
  -pthread/-lpthread，否则链接期 undefined reference
  响亮失败。本机 glibc 2.39，run_case 链接行只有 -lm
  照常通过。
- Q9 registry 加锁纳入：单一递归全局锁覆盖 registry
  （exact/page/large/shadow/derived/const）、fmt、
  modstate、mem（sa_mem + libc malloc/free/realloc
  重定向）、funnel out slow 路径、checked load/store/
  atomic/rmw/cmpxchg/memcpy/memset slow 路径、tk 表群。
  热路径不全锁：memo 改 per-thread + 注册表 generation
  戳（每次 registry 变更 bump，他线程 free/重注册后
  旧 memo 不能再证明 in-bounds），inbound_fast 保持
  无锁（一次 relaxed 原子读）；exact_inbound 持锁探表；
  stage 环、frame 栈、thread_local_slot 链表头改
  per-thread。once_do 状态在锁内 claim、entry 锁外跑；
  并发 once_do 可能在 entry 未完时返 0，登记。

## pin 新增（suite +5，1339 -> 1344）

- `emit_c thr cond wake mt`、`emit_c thr mutex
  contention mt`：thr_mt_src/thr_mt2_src 同源程序
  run_case 形（此前只有 asm 面两名）。
- `emit_c pthread_real_threads`（13 checks）：thr_tls
  隔离（主 111 / worker 222）、errno 隔离（主 EBADF 9 /
  worker EINVAL 22）、join 后 raw_join 得结果、消费后
  join=2、未知 join=2、join 0=2、drop 后 raw_join=2 /
  join=2 且 worker 仍完成（有界轮询验 142）。
- `emit_c pthread_tls_slot`（7 checks）：slot 同 key
  跨线程不同 cell、worker 读 0 写 456 不扰主 123、
  current_id 两线程非零且不等。
- `emit_c pthread_alloc_pressure`：worker 与主线程各
  20000 次 alloc/store/load/release + modstate set/get
  （不同 key）并发，总校验 120000。

## 读数

- 复现（实施前，基线头构建）：thr_mt_src emit_c 产物
  3/3 timeout rc124 无输出；interp rc0 ok。
- 实施后探针（最终头重建，cc -std=c99 -O1 -Wall -lm，
  零 warning）：thr_mt / thr_mt2 / pressure 各连跑
  10/10 rc0 ok。TSan（cc -fsanitize=thread，
  setarch -R 运行）三程序均 rc0 ok、无 race 报告。
- suite：步1 后 1341 passed / 1 failed（失败名
  `emit_c atomic ordering strengthen`，glock chunk 含
  __ATOMIC_ACQUIRE/RELEASE 字面撞字符串 pin；glock
  改 SEQ_CST 拼写，x86 同指令，定向探针复核字面
  消失）。步3 头全量第二跑 **1344 passed / 0 failed /
  0 skipped**（rc0；中途一次运行被 runtime 重启打断
  于 1202 ok 无 FAIL，整跑重跑得此读数）。新增五 pin
  与 core_task_spawn/chan_sync/thread/chan_panic、
  atomic ordering 两名均 ok；tls/ssh flaky 名集本跑
  无失败。
- corpus resweep（sweep 脚本同残项16 口径，ROOT/WORK
  改指本 worktree，.tmp/sweep17.py 不提交）：语料
  478（新增 pin 为 prelude ^ 形不入集，与
  core_task_spawn 同例），match 260 -> **261**、
  mismatch 104、timeout 11 -> **10**、emit_reject 71、
  match_stub 20、stub_surface 12、cc_fail/buildc_fail 0。
  thr_mt_src（0c5c771cc3）由 timeout 转 match，如设计
  预期；剩余 timeout 10 逐 hash 与残项16 登记相同
  （httpfetch/httpasync/rsakeygen 网络慢、server 三例、
  m 自跳、cpu_ns/asm_mirror 结构性、thr_sig 语料形）。

## 登记分叉 / 残余

- Windows 同步 spawn 分叉（Q6）；interp 同步模型分叉
  （join 未知恒 0、slot 全局、current_id pid、thr 模型
  mutex）；asm 单槽分叉（多并发/嵌套 spawn、raw_join
  真结果、drop detach 为 emit_c 超出面，asm 扩面另段）。
- 主线程 return 时未 join/detached worker 未完：POSIX
  形进程退出即杀，不 auto-join（asm 同形）；worker 内
  panic/exit 杀全进程。
- spawn create 失败返 0 且句柄号已消费；detached
  失败返错误码；自 join 返 EDEADLK 形。均难 pin，
  登记。
- 全局锁未覆盖面：家族表（fs/env/http 等 helper 自有
  表）worker 内调用未审计；out_begin 返回 shadow
  buffer 后、out_end 前，他线程同块 shadow 扩容可
  realloc 该 buffer（同块并发 funnel 竞争）；块生命
  周期本身跨线程 free/使用为用户数据竞争。slot cell
  线程退出不回收（原泄漏形不变）。
- 性能面：glock 无竞争为一次 CAS 对；slot64 等 funnel
  out slow 路径与 checked slow 路径多一对 CAS；
  inbound_fast 多一次 relaxed 原子读。未做 perf 基线
  对照跑，登记待测。

## 提交

- 本 RESULT 单提交收尾（见 git log 头）；.tmp/ 不提交。
  未推送、未发 relay、未更新水位；待 watch 核推回读
  并汇报 muse。

# RESULT ruili-c task/thread/sync/chan/coop 整族扩面 (2026-12-18)

基线：`ruili-c` 头 `a8ff3a53e9ed28b3cf3b1e1f3ba81ecb0304c056`
（js 组，已推远程），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/解释器。
全量基线 620 passed; 0 failed。

提交链：checkpoint `fe9919d`（4 例探针入 test_sci，
+1920 行）→ 探针修正 `93c3446`（非函数 entry 形改零槽，
见残差）→ 实现 `fb89534`（lib/emit_c.ml +829/-3）
→ 本 RESULT。

## 扩面名清单（51 core）

盘点 task 组 51 名整族进 core 面：

- task 13：sa_task_spawn / sa_task_spawn_supervised /
  sa_task_detach / sa_task_current / sa_task_live_count /
  sa_task_deadlock_guard_arm / sa_task_trap_info /
  sa_task_monitor / sa_task_net_wait / sa_task_sleep_ns /
  sa_task_sleep_ms / sa_task_join / sa_task_yield
- chan 8：sa_chan_make / sa_chan_send / sa_chan_recv /
  sa_chan_len / sa_chan_cap / sa_chan_destroy /
  sa_chan_close / sa_chan_select
- sync 16：sa_sync_mutex_new / sa_sync_mutex_lock /
  sa_sync_mutex_unlock / sa_sync_mutex_try_lock /
  sa_sync_waitgroup_new / sa_sync_waitgroup_add /
  sa_sync_waitgroup_done / sa_sync_waitgroup_wait /
  sa_sync_rwlock_new / sa_sync_rwlock_rlock /
  sa_sync_rwlock_runlock / sa_sync_rwlock_lock /
  sa_sync_rwlock_unlock / sa_sync_once_new /
  sa_sync_once_do / sa_sync_destroy
- coop 3：sa_coop_take_result / sa_coop_finish /
  sa_coop_run_main
- thread 7：sa_thread_local_supported /
  sa_thread_local_slot / sa_thread_current_id /
  sa_thread_yield_now / sa_thread_as_pthread_t /
  sa_thread_into_pthread_t / sa_thread_raw_pthread_join
- pthread 4：pthread_spawn / pthread_spawn_detached /
  pthread_drop / sa_pthread_join

句柄不自起计数器：全族走共享 sa_nh_alloc（next_handle
基数 100000，门控扩到 task_present）。SA_CORE_LINK，
零新链接依赖（不引入 -lpthread；libc only，nanosleep
已在 libc_externs，getpid 新增入表防弱桩劫持）；
arity 不符回落 weak stub（手验哨兵非零）；未声明 task
程序零 sa_cx_tk_/sa_nh_ 符号（手验 grep 0）。

## 语义镜像（逐字对 interp.ml，同步模型）

- spawn/supervised/coop_run_main/once_do/detached：
  entry 同步跑完（共享 arg 块写入 join 前可见）；
  非函数形（零槽）spawn/once 返 2 不耗句柄，
  coop/detached 跳过返 0；spawn 先写 out 句柄再调用，
  完成后入 done 表；supervised sink/ctx 忽略。
- detach：done 表命中删返 0，否则 2。
  current/live_count 写 U64 0 返 0；
  deadlock_guard_arm/join/yield 返 0；trap_info 返 2
  不写。monitor：done 命中分配 chan 句柄（cap 1，
  队列预置 (h,0)，不删 done，可重复），否则 out=0 返 2。
- net_wait：先写 U32 0（高四字节不动）；interest 63 位
  截断后 0 或含 ~7 位返 1，否则 2。
- sleep_ns 真睡；sleep_ms 无符号 >18446744073709 返 1
  不睡，否则睡 ms 返 0。
- chan：值对 (v,second) FIFO；send/recv/select 未知
  句柄自动建队列（chan_of），cap 只记不执法；send
  已关闭 panic 109；recv 空写 (0,0)+closed=1，非空
  弹队 closed=0，不查 closed 标志（关闭后仍可排空）；
  len/cap 缺席返 3 出参不动（自动建队列无 cap 返 3）；
  destroy/close h=0 返 1、缺席返 3、重复 close 返 0。
- select：逐 case，op=0 recv 仅非空成功弹入 slot，
  非零 op send 恒成功入队（不查 closed）；首个就绪
  胜出写 I64 index+U64 closed=0 返 0；无就绪有
  default 写 index=-1 返 0（closed 不动）；无 default
  返 1073741824 出参不动；timeout 忽略。
- mutex：new 未锁；lock/unlock 未知句柄也建条目；
  try_lock 缺席算未锁，锁定时写 U32 0 否则上锁写 1
  （高四字节不动）。
- waitgroup：add count=max(0,count+delta)，未知建
  max(0,delta)；done 未知不建条目；wait 返 0。
- rwlock：仅 new 建状态 0；未知四臂返 3；rlock 状态
  >=0 才增，runlock >0 才减，lock 置 -1，unlock 置 0，
  命中恒返 0。
- once：未知返 3；done 后返 0 不跑；未 done 先置
  done 再查 entry，非函数返 2 且 done 保留（后续
  合法调用返 0 不跑）。
- sync_destroy：h=0 返 1；四表任一命中全删返 0；
  否则 3。
- coop_take_result 写 I32 0（高字节不动）返 1；
  coop_finish 返 0。
- thread_local_supported：null out 返 -22，否则写
  U32 1（高字节不动）返 0；local_slot 同 key 同零
  初始化 8 字节 cell，异 key 新 cell；
  current_id 返 pid（只钉非零稳定）；yield_now 返 0；
  as/into_pthread_t 写 h，h=0 写 0 返 2 否则 0。
- pthread_spawn：同步跑 entry，恒分配 next_handle
  存结果返句柄，零 entry 结果 0；sa_pthread_join
  返 0 不写 out；raw_join 先写 U32 0，raw=0/缺席
  返 2，命中写 U32 结果删条目返 0；detached 不耗
  句柄；pthread_drop void 空转。
- 句柄参全经 63 位截断（interp Int64.to_int）。

## 探针与读数

4 例差分探针共 292 检查（core_task_spawn 76 /
core_task_chan_sync 193 / core_task_thread 23 /
core_task_chan_panic exit 237 = 128 + (109 & 127)），
期望值先经解释器 `sa run` 四例核实（spawn/chan_sync/
thread ok exit 0，panic exit 237）再编码；探针修正后
解释器复验四例同读数。

- fail-before 全量（修正探针）：619 passed; 5 failed;
  0 skipped，FAIL 为 4 例新探针 + 预存 tls mtls
  flaky，无其他失败名。（修正前探针同形态 619/5，
  第五名为 asm e2e pty flaky。）
- pass-after 全量：624 passed; 0 failed; 0 skipped
  （620+4），无新失败名。
- 手工 build-c 四例 `-std=c99 -pedantic-errors
  -Wall -Wextra` 全 ok（警告仅 unused-parameter 既有
  形态）；ASan/UBSan（detect_leaks=0）三例干净；
  arity 不符回落 weak stub；未声明程序零符号。

## 残差

- 非零数据指针作 entry：解释器非 VFn（spawn/once
  返 2、coop/detached 跳过、pthread_spawn 结果 0），
  C 无法与函数指针区分会野跳。探针非函数形只钉
  零槽（93c3446 修正，初版误钉数据指针，手工差分
  段错误暴露）；该分歧登记，不宣称等价。
- null out/value 指针：C 守卫跳过写/读返正常码，
  解释器 Runtime_error 崩溃，安全侧分歧登记
  （local_supported null 返 -22 为解释器明文，已钉）。
- arity 不符时 helper 块仍按声明名发射（全 static
  SA_UNUSED，无链接符号），同既有族形态。
- task/chan/sync 表与解释器 handles 表分离：跨族
  读（如 ui_username(task 句柄)）分叉同 env/js 段
  登记，未合并。
- 超大正长度/小缓冲过读、窄声明参数截断 ABI
  分歧沿既往登记，未扩探针。sleep_ms 精确上界
  不探（会真睡约 292 年量级秒数换算后仍过大）。
- partial override、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉、json 空 key 崩溃对齐
  未变。F 类序下一段 mem/dl/signal。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

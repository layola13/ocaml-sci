# sart 第六轮 线程8/8 interp 拼装 run/test 执行接整链（2026-12-31）

帮助对象：我自己后端。结论：**run/test 执行通了**——以第五轮
线程8 整链为基，新增 `src/parts/22_interp.rtfrag`（2745 行）
interp 核心，`bin/sa run <file> [args] [--gas N]` 与
`bin/sa test [--list/--filter]` 真执行，不再 rc2。门禁
**33/33 PASS**（gate.py，与 OCaml oracle 逐字节比
stdout+stderr+rc；oracle 复用 /tmp/sart-r4t6-ocaml，
lib/interp.ml 与 bin/main.ml sha256 与 sart-wt 一致）。
未 push，sart-wt 只读未改（git status 空），bob/sci 未碰，
样本自写。app.rt 27,010 行，rattle 编译 ~1.5s，bin/sa
2,408,088B，0 错误。

## 拼装

- 基：r5t8 parts 01–21 原样拷贝；19 glue 改三处：do_test 执行
  （main.ml 3484–3525：ignored skipped、void 只怕 panic/runtime、
  非 void VInt≠0/VFallible status≠0 fail、should_panic 只反转
  panic、汇总与退出码）、新增 do_run（409–422：load+verify、
  argv=path::prog_args、--gas）、run 分发接通；file_arg 缺参补
  usage（main.ml 350–356，全命令受益）。
- 22_interp 按 interp.ml 核心段转：tvalue/Flow（异常→Result）、
  create（@const/vtable overlay/repeat 物化、label 表）、
  step_gas（trap print_trap 人/JSON 两形）、block/overlay
  内存模型（slack 增长、101/105/107 panic、live cap、
  decode_ptr u64 编码指针）、mem_load/store（overlay 兼容规则、
  f32/f64 字节规范）、eval_value、eval_op 全 58 op（含
  f32 单舍入、ctsel、bitcast、div0 panic100）、exec_body 全
  Body 分发（alloc/stack_alloc 槽复用、load/store/atomic/
  cmpxchg/rmw/borrow/release 单定义 heap root/assign/op/
  ptr_add/jmp/br/br_null/call/call_indirect/try/early_return/
  panic/panic_msg/return/cast/assume/assert_pred/memcpy/
  memmove/memset/rdtsc/va 响亮/native 空模板/label）、
  call_by_name/wrap_fallible、run_module（Panic→stderr
  `PANIC: code=%d`+128+(code&0x7F)、Exit→code、Runtime→CLI
  `error[Runtime]` rc1）、call_named（quiet 吞 print，镜像
  do_test 空回调）、SA_TRACE。
- extern 子集 **97 名**：print/exit/println、sys_argc/argv、
  fmt 全家+into+buffer 三件套、malloc/free/realloc/mmap/
  munmap/mprotect/sa_mem_free/realloc、memcpy/memmove/memset/
  memcmp/strlen、sa_math_*（23）、assert_eq、bytes_buffer、
  env get/has/set/remove/current_dir/home+buffer、io 三件套+
  write/write_all、sa_fd_write（仅 fd1/2）、sa_last_errno、
  time unix/instant/sleep、modstate、heap mark/release、
  sla_str retain/free、test_fallible。未知 extern 保持原版
  响亮文案 `unknown extern 'X' (not implemented by the
  ocaml-sci interpreter)` + SA_DEBUG_EXTERN 注。

## 亲测（gate.py → logs/gate.log，33 PASS / 0 FAIL）

- run 正例逐字节同 oracle：hello/fib/args8/unit/vt/mem
  （alloc/store/load/ptr_add/memcpy/memset/atomic_rmw/
  cmpxchg）/ops（int/float/转换/fmt 打印 150）/fallible
  try/vtable2 call_indirect/envbuf（env 描述符+bytes_buffer）/
  misc（循环+stack_alloc+borrow+modstate+malloc/free+sqrt）/
  argv（1 参 rc2、2 参 rc3，argv[0]=path 口径同）。
- run 错误形逐字节同：panic_msg rc135、div0 rc228
  （PANIC 100）、unknown extern rc1、sys_exit rc3、无 main
  rc1、递归 2000 层 rc236（PANIC 108）、--gas 超限 rc1
  （人形与 --json 形均同）、gas 足够正常、缺参 rc2+usage。
- test 执行逐字节同：tests 2/2 ok；tests2 全形
  3 passed/2 failed/1 skipped rc1（pass/fail/ignored/
  should_panic/void/void panic）；--list、--filter 命中与
  无命中、缺参 rc2+usage。
- 整链回归：version/check 同 oracle；build-asm hello
  as+ld 运行对；另手工验 dynamic pie 与 object+emit-runtime
  两路运行对（r5 四姿态未破）。

## 通到哪 / 剩余

通：parse→verify→{emit 四姿态→.s/.o→运行 | interp run/test
执行} 双路闭环；ASM+interp 子命令面除非 ASM 后端外接齐。
剩余（按挡路程度）：
1. extern 余约 1,300 名未转（原版共约 1,396 名）：http/fs/
   net/json/toml/yaml/regex/cookie/crypto/db/ssh/tls/proc/
   pty/thread/chan/tui 等整族，命中即原版响亮 unknown
   extern rc1，不静默假成功。sa_std 全量程序 run 仍挡在这。
2. Release_prov home-slot 扩展未转（release_prov.ml 342 行）：
   只做单定义 heap Alloc root，home 槽 load 的 Release 漏放
   不释放（安全方向；可观测差仅复用后读/内存 cap）。
3. 偏差（响亮注）：sa_math_random 序列与 OCaml
   Random.State 不同（xorshift）；f64_shortest 指数形可能与
   原版不同；sa_fd_write 非 stdio fd 回 -1/EBADF（无 host
   fd 表）；test 中 sys_exit 按 Panic 计（原版未捕获崩溃）；
   --gas 非整数 rc2（原版 Failure 未捕获）；unix_fork_child
   路径未转。
4. r5 剩余不变：builtins batch2+（整 .s 字节等价前提）、
   DCE/inline/constprop、--strip、float offload、--cache-dir、
   fork 并行 batch、非 ASM 后端 build/build-sla/js/wasm/c/ll、
   sla/init/lint。

## 错误（已修）

1. gas trap 首版用 trap_human 形（`error[GasExceeded-1016]:
   <line 0>:`）与 oracle print_trap 形不符 → 改
   `error[GasExceeded]: …` + JSON 形双带。
2. 样本 mem 和数算错（226→225）、ops 期望算错（130→300）、
   cap 前缀缺 & 三处——样本问题，非引擎；两边同错时靠
   trace/手算定位，未放宽门禁。
无字节 diff 未解释项。

复现：`python3 build.py && python3 gate.py`
（oracle 复用 /tmp/sart-r4t6-ocaml，lib 基线同）。

# RESULT ruili-c js/deno/ee/misc 整族扩面 (2026-12-18)

基线：`ruili-c` 头 `1f0970e0477866c5e16d7b1a0c00ced475dda46d`
（io+time_rest，已推远程），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/解释器。
全量基线 616 passed; 0 failed。

提交链：checkpoint `76885bb`（4 例探针入 test_sci）
→ 实现 `68d2dd0`（lib/emit_c.ml +424/-4）
→ 本 RESULT。

## 扩面名清单（15 core）

盘点 js/deno/ee/misc 族 16 名，`sa_std_last_error` 已随
io+time_rest 段扩面，余 15 名整族进 core 面：

- deno 3：sa_deno_btoa / sa_deno_atob / sa_deno_random_uuid
- sa_math_random
- ee 4：ee_new / ee_max_listeners / ee_on / ee_emit
- js callback 3：sa_js_make_callback / sa_js_callback_poll /
  sa_js_value_release
- assert/test 4：sa_assert_eq_i64 / sa_assert_eq_i64_at /
  sa_test_debug_i64 / sa_test_fallible_i32_value

句柄不自起计数器：deno 产出走既有 sa_fmt 表（next_fmt
基数 1）；ee/js callback 走共享 sa_nh_alloc（next_handle
基数 100000，门控扩到 js_present）。SA_CORE_LINK，零新
链接依赖（libc only，uuid fopen/fread 已在 libc_externs）；
arity 不符回落 weak stub（手验哨兵 -1）；未声明 js 程序
零 sa_cx_js_/sa_nh_ 符号（手验 grep 0）。

## 语义镜像（逐字对 interp.ml）

- btoa：标准 base64 带 padding；len<=0（63 位截断后）
  空串句柄；二进制全字节。
- atob：严格四字符组，rem<4 返 0 不耗句柄；'=' 仅
  c2/c3 位特殊，c0/c1 '=' 返 0；怪癖钉死：c2='='
  c3 非 '=' 输出 2 字节（"TW=u" → "M."）；空格/换行
  返 0。len<=0 空串句柄。
- uuid：/dev/urandom 16 字节，version/variant 位，
  小写 hex 连字符形，fmt 句柄；失败返 0。只钉格式。
- sa_math_random：解释器 OCaml Random.State LXM 流
  种子 [|42; 2048|] 逐位镜像。初始 state 由
  Random.State.make [|42; 2048|] 经 to_binary_string
  实测导出硬编码；步进为 OCaml 5.3 runtime
  caml_lxm_next（反汇编 prng.n.o 读出，Python 对拍
  bits64 前 8 值全等）；rawfloat 形 next>>11 非零
  乘 2^-53。探针钉前 4 值位型。
- ee_new：next_handle 分配，listeners 空表。
  ee_max_listeners 恒 10。ee_on 无条件 prepend
  （self 不存在也建条目）返 self；ee_emit 按表序
  （后注册先触发）匹配事件名，cb 在 cb 表才入队
  计数，未注册 cb 不计数；空事件名可注册/触发。
- make_callback：next_handle 分配，值原样存；
  callback_poll FIFO，空队列返 0 且三出参不动，
  非空写 fnv/flag=1/arg f64 位型返 1；
  value_release ee/cb 两表同删，miss/double 恒 0，
  释放后句柄号不复用。
- assert_eq 两名：相等继续，不等 sa_panic(code)
  exit 128+(code&127)，code 经 63 位截断。
- test_debug_i64：(name, v) prepend 上限 16 表，
  异常形（null 名 len>0）吞掉返 void，同解释器。
- test_fallible_i32_value：fallible {0, v} 原样。

## 探针与读数

4 例差分探针共 103 检查（core_js_deno 53 /
core_js_ee 45 / core_js_misc 5 / core_js_assert_panic
exit 172），期望值先经解释器 `sa run` 四例核实
（deno/ee/misc ok exit 0，panic exit 172）再编码。

- fail-before 全量：615 passed; 5 failed; 0 skipped，
  FAIL 为 4 例新探针 + 预存 tls mtls flaky，无其他
  失败名。
- pass-after 全量：620 passed; 0 failed; 0 skipped
  （616+4），无新失败名。
- 手工 build-c 四例 `-std=c99 -pedantic-errors
  -Wall -Wextra` 全 ok（警告仅探针 helper 未用与
  既有 fallible 发射形，非本段 helper）；
  ASan/UBSan（detect_leaks=0）三例干净；
  arity 不符回落 weak stub；未声明程序零符号。

## 残差

- ee_new 在解释器 handles 表置 ""，C 侧 ee 表独立：
  ui_username(ee 句柄) 解释器返 ""、C 返 "user"，
  跨族表分离分叉同 env 段登记，未合并。
- len>0 null 指针：btoa/atob C 返 0、ee_on 事件名
  取零字节、poll null 出参跳过写，解释器
  Runtime_error 崩溃，安全侧分歧登记。
- assert 负 code：exit 码同，stderr 文本形分叉
  （解释器 PANIC code=-x，C panic 大 uint64）。
- 超大正长度/小缓冲过读、窄声明参数截断 ABI
  分歧沿既往登记，未扩探针。
- partial override、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉、json 空 key 崩溃对齐
  未变。剩余 stub 约 834 名，F 类序下一段 task 组。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

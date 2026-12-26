# SA → WebAssembly 后端（build-wasm）

状态：2026-12-26，分支 `xiaohuoche-sa-wasm`（叠 sunny-wasm）。
目标模型已裁定：**wasm32 线性内存**，不用 WasmGC / JS-string builtins；
设计思路借鉴 MoonBit 编译器（clean-room 重写，其 MPSL 许可证不允许移植源码）。

## 用法

```bash
sa build-wasm prog.sa -o prog.wasm   # 同时写 prog.wasm.glue.mjs
```

```js
import { instantiateSaWasm } from './prog.wasm.glue.mjs';
import fs from 'fs';
const api = await instantiateSaWasm(fs.readFileSync('prog.wasm'), host, grants);
const rc = api.instance.exports.main();
```

glue 做 marshalling + 默认 host（cluster 14）：capability grant 检查、
缺 host 响亮报错（不静默 stub）、host throw 包裹为 JS throw、
`readString(ptr,len)`（ptr+len UTF-8，重取 view）、BigInt `tagInt/untagInt`、
`makeClosure`、`arenaCheckpoint/arenaRestore`、`hostError()`。
调用方未供给的 extern 由默认 host 填（调用方优先，grant 检查在前；
`options.defaultHost:false` 关闭，`{fsRoot}` 限 fd_open 路径、
`{username}`、`{httpTimeoutMs}`）：npm os/path/util 形、EventEmitter/
hash（真 SHA-256）/userInfo JS 句柄表、JS callback 队列纯 JS 可跑浏览器；
fd/sa_fd/mmap 形 Node fs 同步实现（浏览器无 node:fs，实例化响亮拒绝）；
http client 同步 send Node 下走 curl 子进程（浏览器无同步 fetch，
send 返回错误码 2、`hostError()` 说明）；signal/dlopen 家族/sqlite3 三件套
为合成句柄表（cluster 15，镜像 interp 桩：不投递 OS 信号、不加载原生库、
不碰数据库文件）；http server accept 不能同步阻塞，默认 host 伺服调用方
seed 的请求队列 `options.httpServerRequests=[{path,headers,body}]`、
响应经 `api.httpServerResponses()` 取回（不开 socket；无 seed 实例化
响亮拒绝，队列空 accept 响亮 throw）。`fd_read(fd)` ABI 无缓冲区：
读 4096 scratch 返回计数（interp 桩恒返 3，181 demo 因此与 interp 差一形）。
mmap(fd,len) 为快照形（pread 入线性内存，非活映射）。

## 布局（`sa.layout` custom section 同步声明）

- `word = i64` tagged int（与 SA 原生布局一致）；`ptr = i64` 装零扩展 i32 线性偏移，null = 0。
- 0..1024 空指针守卫/静态保留；静态数据 packed 自 1024 起；
  heap bump 起点 = `max(1024, align8(静态末尾))`，8 对齐、零填充、`memory.grow` 按需。
- memory 导出名 `memory`，非 shared，maximum 16384 页（1 GiB）。
- ADT `{tag = kind<<56 | ctor_tag, payload@8}`；小标量 kind 进 tag 空间
  （0=int 1=bool 2=char 3=byte 4=tag 5=option-char 6=unit 7=ptr）。
- 数组 `{len, cap, elems@16}`；闭包 `{code_index, ncaptures, captures@16}` + table/`call_indirect`。
- load/store/memcpy/memset/atomic base 先查 `[0, 2^32)` 再 wrap，越界响亮 trap，不别名。

## 异常三类

1. SA exception：panic/panic_msg 置导出全局 `sa_exn_flag/code/msg_ptr/msg_len` 后 trap；
   opt-in 第二形态 `SA_WASM_EXN=try_table` 改 throw 导出 tag `sa_exn_tag(code,msg_ptr,msg_len)`
   （glue `isSaExn/saExnArgs`），默认 exn-flag 不变。
2. wasm trap（越界/除零/伪造 ptr）：`sa_exn_flag = 0`。
3. JS throw（host extern 抛出）：glue 包裹，`sa_exn_flag = 0`。

fallible 多值 `(status, value)`；`?` 在 fallible 帧传播 status；
在非 fallible 帧按 interp 语义把 status 作帧返回值（main rc = status），
`early_return` 同理返回 1。

## extern capability import

- 只导入被 call 的 extern（按需登记）；capability mask 对齐 cap-dump，
  编进 import module 名：`sa` / `sa_cap_fs` / `sa_cap_net` / `sa_cap_fs_net`，
  另 wasm 侧第三类 `cap_host`（bit 4，module 名后缀 `_cap_host` 可与 fs/net 组合）。
- 归类（cluster 13，提案待 muse/bear 裁定）：`fd_*`/`sqlite3_*`/`dlopen`/`dlsym`/
  `dlclose` → `cap_fs`；`signal`、`npm_*`、`sa_js_*` 及 JS-handle 精确名
  （`ee_new`/`ee_on`/`ee_emit`/`ee_max_listeners`/`os_user_info`/`ui_username`/
  `hash_new`/`hash_update`/`hash_digest`/`buf_length`）→ `cap_host`。
  `cap_contract` 注解面仍只有 FS/NET，前端校验不变。
- 未授予 capability 实例化 LinkError 响亮失败（glue 先 grant 检查响亮 throw）；
  `sa.capability` custom section 列 extern 与 required 并集，module 名同步。
- 线程面（`sa_task_*`/`sa_chan_*`/`sa_sync_*`/`sa_coop_*`/`pthread_*`/`sa_thr_*`，
  共 55 个）内建同步运行时随模块发射，不需 host；不假装并行（见限制）。
- compress（gzip/zlib/raw stored deflate，brotli fmt=4 返回 8）与 multipart
  （parse/builder/buffer 全面）内建运行时随模块发射，镜像 interp 语义
  （builder boundary 为 `----sa-std-multipart-0-<handle>`，interp 含 pid，
  boundary 不入可比数据）；签名不符的同名 extern 仍走 host import。

## shrink（默认全开，`emit_wasm_stage 0..4` 可分级）

可达裁剪 → capability 敏感去重 → 单用内联 → 复查不动点 + dead-assign 消除；
另有发射期常量折叠（除零不折，保留 trap）。无根 library 不裁，保导出。

## 覆盖与验证（2026-12-26）

- sa_std 全量 287 个 .sa 逐个 build-wasm：ok 281，发射类缺口清零；
  残余 6 为前端 borrow verify（UseAfterMove，`check`/`build-asm` 同样拒绝，非 wasm 缺口）。
- 语料 @main 1936 程序全数定性（cluster 15 残余 38 逐个清）：
  comparable（extern ⊆ `sa_print_bytes`）1898 interp vs Node wasm 逐字全 match；
  externs-other 28 经默认 host 全可跑，27 与 interp 逐字 match，
  181 差一形（interp `fd_read` 桩恒返 3，真 fs 读 /dev/null 返 0，披露）；
  interp-timeout 4 中 http server ×2 以 seeded 队列跑通（输出与 demo 逻辑
  期望逐字，响应体 `data: first\n\ndata: second\n\n`），
  minim_task107 ×2 有限慢跑（interp ~8s rc=0，wasm ~17–35ms rc=0，match）；
  build-fail 6 全前端预期拒绝 demo（cyclic import ×2 / DuplicateDef ×2 /
  CapabilityMismatch / bare crossdir import，非 wasm 缺口）。
  合计 1930 可跑、1929 match、1 已披露差形、6 前端拒绝。
- test_wasm 128/128（Node）；Chrome for Testing 159 headless 真机探针每簇跑通
  （cluster 15：183/185/186/302 seeded 浏览器内逐字）。

## 残余 38 定性表（cluster 15，1936 语料口径）

| 类 | 数 | 定性 |
|---|---|---|
| build-fail | 6 | 前端预期拒绝 demo（205/207/226/227/243/502），非 wasm 缺口 |
| interp-timeout | 4 | 302 http server ×2 seeded 队列清；minim_task107 ×2 慢跑误报，wasm/interp 均 rc=0 |
| externs-other | 28 | 默认 host 全覆盖（下表），27 match + 181 已披露差形 |

| 类 | demo | extern | 定性 |
|---|---|---|---|
| cap_fs | 181 fd RAII / 182 mmap | `fd_open`/`fd_read`/`fd_close`/`mmap`/`munmap` | 默认 host Node fs 同步（cluster 14），浏览器响亮拒绝 |
| cap_host | 183 signal | `signal` | 合成句柄表（cluster 15），不投递 OS 信号 |
| cap_fs | 185 dlopen | `dlopen`/`dlsym`/`dlclose` | 合成句柄表（cluster 15），不加载原生库 |
| cap_fs | 186 sqlite | `sqlite3_prepare`/`sqlite3_step`/`sqlite3_finalize` | 合成句柄表（cluster 15），step 恒 101，不碰 DB 文件 |
| cap_net | 301 http client / 302 http server | `sa_http_client_*`（12）/ `sa_http_server_*`（13） | client Node curl 同步（cluster 14）；server seeded 队列（cluster 15），真 socket 须 host 供给 |
| cap_host | 496–501 npm os/path/util | `npm_totalmem`/`npm_parallelism`/`npm_isabs`/`npm_iseq`/`npm_ns_isabs`/`npm_ns_iseq` | 默认 host 纯 JS（cluster 14） |
| cap_host | 965–968 npm handle | `ee_*`/`os_user_info`/`ui_username`/`hash_*`/`buf_length`/`sa_js_*` | 默认 host JS 句柄表（cluster 14） |

真 host 残余（默认 host 不做、须调用方供给）：真 OS 信号投递、真动态加载、
真 sqlite、http server 真 socket accept、websocket/SSE。websocket/SSE 在
1936 语料中无 demo（cluster 14 定性时列入，语料内计数为 0）。

## 性能读数（cluster 15，Node v24.22.1，stage 0 vs 4）

`SA_WASM_STAGE=0..4` 选 shrink 级（默认 4）。冷编为 build-wasm 进程
中位（5 次），instantiate/run 为 Node 中位（20 次，去首）。

| prog | stage | wasm B | glue B | 冷编 ms | instantiate ms | run ms |
|---|---|---|---|---|---|---|
| hello | 0 | 559 | 30974 | 23.56 | 0.119 | 0.013 |
| hello | 4 | 559 | 30974 | 21.17 | 0.112 | 0.006 |
| fib | 0 | 718 | 30982 | 20.95 | 0.130 | 0.010 |
| fib | 4 | 712 | 30982 | 21.44 | 0.077 | 0.006 |
| vtable | 0 | 1063 | 30982 | 21.3 | 0.097 | 0.004 |
| vtable | 4 | 1057 | 30982 | 21.94 | 0.112 | 0.006 |
| 964_multipart | 0 | 27346 | 32231 | 27.75 | 0.432 | 0.086 |
| 964_multipart | 4 | 22305 | 31800 | 52.11 | 0.256 | 0.082 |
| minim_task107 | 0 | 1052 | 30909 | 11.86 | 0.402 | 22.425 |
| minim_task107 | 4 | 1037 | 30909 | 12.61 | 0.338 | 16.578 |
| 302_http_server | 0 | 4025 | 32589 | 22.02 | 0.178 | 0.047 |
| 302_http_server | 4 | 3993 | 32589 | 24.62 | 0.265 | 0.078 |

glue 约 31KB（默认 host 全面，cluster 14/15）；shrink 对大模块体积
收益明显（964: 27346→22305，-18%），小模块近零。

cluster 16 起 glue 按需发射默认 host 面：只含模块实际 import 的
extern 的 face 与 helper（无默认 face 时整段 saDefaultHost 不发射，
`defaultHostExterns` 只列实际存在的 face）。读数：hello glue
30974→5954B（-81%），npm_isabs 单 face 8651B，967 handle 12511B，
302 http server 14016B（原 32589B），181 fd 10035B。

cluster 17 起基本块 dispatch 做 fallthrough 优化：转移到顺序下一块
不发射 pc-set/br/br_table（嵌套块布局下自然落入），条件分支一侧
为下一块时只对另一侧做条件 dispatch。读数（Node v24.22.1，
instantiate+run 20 次合计）：10M 迭代求和循环 459.7→~189ms
（-59%，原生 ASM 同程序 20 次进程 user 约 115ms 含启动），
fib(25) 约 20→19ms（以 call/return 为主，收益小）；体积
bench_loop 683→668B、fib 714→706B、964_multipart 22305→21305B。
Chrome 159 真机 bench_loop 20 次 main 210.7ms、fib 15.6ms，
输出逐字一致。

## 已知限制（诚实留债）

- `release` no-op：bump 不回收（arena checkpoint / stack 窄形恢复是最小还债形）。
- atomic 为普通序列降级（memory 非 shared、无线程簇，ordering 不可观测）；
  shared 落地须换真 atomic；float atomic 响亮报错。
- 线程同步模型：sleep/yield/select 超时不走墙钟；supervised sink 永不触发；
  `sa_thr_exit` trap 不 unwind；chan cap 只记不 enforce。
- `call_indirect` 无 carried_sig 时同 arity 歧义响亮报错（有 carried_sig 则收窄校验）。

cluster 18 起可归约 CFG 发射结构化控制流（嵌套 block/loop/if
替代 pc dispatch）：前向跳转目标是恰在目标块前关闭的 block
构造（br 跳出即落目标块），自然循环 [header..latch] 是 loop
构造（回边 = br 到 loop 即 continue，出口 br 到前向目标块）；
构造按区域嵌套（循环内目标块在 loop 内打开，header 自身的
目标块在 loop 外打开）。不可归约形状（跳入循环中部、回跳
非 header、循环范围不连续/非层叠、不可达块）回退 dispatch，
计数写入 `sa.controlflow` custom section
（structured_funcs/dispatch_funcs），不静默；
`SA_WASM_NO_STRUCTURED=1` 强制 dispatch（A/B），
`SA_WASM_STRUCTURED_STATS=1` 打印计数到 stderr。读数
（Node v24.22.1，instantiate+run 20 次）：10M 求和循环
dispatch ~189ms → 结构化 ~118ms（再 -38%，相对 cluster 16
前 459.7ms 累计 -74%）；fib(25) 约 19ms 不变（call/return
为主）；964_multipart 体积 21359→19766B（-7.5%，
30 结构化 / 2 dispatch 函数），运行约 6ms 同级。语料差分
抽样（comparable 每 8 取 1，214 程序）interp 对照 214/214
match，样本函数结构化 374 / dispatch 1。Chrome for Testing
159.0.8154.112 真机 bench_loop/964 BROWSER_OK 输出逐字。

cluster 19 起 locals 合并（槽复用）：首遍一 (name,width) 一槽，
name 级 CFG backward liveness 后同 wty 且从不同时活跃的槽图着色
共享索引，第二遍按着色发射（激活顺序不变）。param 保持 ABI
索引；scratch/status 槽（名含 `$`）钉住不合并（读写是发射器
内部行为，不在 IR operand 集）；读前未定义的名字是 live-in，
不会与读前定义的槽合并。计数写入 `sa.controlflow`
（`locals=before>after`），不静默；`SA_WASM_NO_COALESCE=1`
强制单遍形（A/B）。1936 语料全量差分回归（结构化控制流后）：
1928 match、2 DIFF（181 fd_read interp 桩差形，js/rosetta 两份，
已披露）、6 build-fail（前端预期拒绝 demo），与 cluster 15
口径一致（其 1 差形只计 rosetta 一份）。locals 总数
34127→31572（-7.5%）；同 payload 口径语料 wasm 字节
1966479→1925589 中合并本身 -2290B 量级（payload 计数每模块
约 +11B，相对 cluster 18 净 +21750B，已披露）；bench_loop/fib
体积不变、运行同级，964 -24B 运行同级。test_wasm 143/143；
Chrome for Testing 159.0.8154.112 真机 bench_loop/964
BROWSER_OK 输出逐字。

cluster 24 起元数据 custom section 默认紧凑形：`sa.layout`
payload 为 `v1 adt8 arr16 clo16 mem16384 heap1024 kind<<56`，
`sa.controlflow` 为 `s=<structured> d=<dispatch> l=<locals before>><after>`，
`sa.capability` 每 extern 一行 `<name> <cap> <module>` + `required=` 行；
完整声明以本文为准，`SA_WASM_METADATA=full` 恢复旧 verbose payload
（审计形）。旧 verbose 文本每模块约 245B（hello 形占 44%）；
1936 语料 build-ok 1930 全量 A/B：1871698→1436762B（-23.2%），
1930 模块全变小、无一变大，单模块最少 -199B；变化模块差分
1930/1930 输出逐字。test_wasm 161/161；Chrome for Testing
159.0.8154.112 真机 832/1803 紧凑形 BROWSER_OK 输出逐字。
return_call 尾调用已评估暂不落地：Node v24/Chrome 159 支持，
但引擎支持面不齐（Safari/Firefox 未验）且 MoonBit 亦以
contification 替代，模块级校验失败风险大于收益。

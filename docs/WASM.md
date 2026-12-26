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
send 返回错误码 2、`hostError()` 说明）；http server accept 不能同步阻塞，
默认 host 实例化响亮拒绝，须调用方供给。`fd_read(fd)` ABI 无缓冲区：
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
- 语料 @main 1936 程序：comparable（extern ⊆ `sa_print_bytes`）1898，
  interp vs Node wasm stdout/rc 逐字对拍全 match；build-fail 6 全前端预期拒绝；
  interp-timeout 4（http server 阻塞 ×2 + 有限慢跑误报 ×2）。
- test_wasm 126/126（Node）；Chrome for Testing 159 headless 真机探针每簇跑通。
- cluster 14 默认 host 差分：496–501/965–968/182/301 与 interp 逐字 match
  （12/13），181 因 interp fd_read 桩恒返 3 与真 fs 读 /dev/null 返 0 差一形。

## 残余真 host extern 定性（cluster 13，语料 16 个唯一 demo）

| 类 | demo | extern | 定性 |
|---|---|---|---|
| cap_fs | 181 fd RAII / 182 mmap | `fd_open`/`fd_read`/`fd_close`/`mmap`/`munmap` | 默认 host Node fs 同步（cluster 14），浏览器响亮拒绝 |
| cap_host | 183 signal | `signal` | 进程信号，host 供给 |
| cap_fs | 185 dlopen | `dlopen`/`dlsym`/`dlclose` | 动态加载代码，host 供给 |
| cap_fs | 186 sqlite | `sqlite3_prepare`/`sqlite3_step`/`sqlite3_finalize` | 数据库文件，host 供给 |
| cap_net | 301 http client / 302 http server | `sa_http_client_*`（12）/ `sa_http_server_*`（13） | client 默认 host Node curl 同步（cluster 14），浏览器 send 错误码；server 须 host 供给 |
| cap_host | 496–501 npm os/path/util | `npm_totalmem`/`npm_parallelism`/`npm_isabs`/`npm_iseq`/`npm_ns_isabs`/`npm_ns_iseq` | 默认 host 纯 JS（cluster 14） |
| cap_host | 965–968 npm handle | `ee_*`/`os_user_info`/`ui_username`/`hash_*`/`buf_length`/`sa_js_*` | 默认 host JS 句柄表（cluster 14） |

## 已知限制（诚实留债）

- `release` no-op：bump 不回收（arena checkpoint / stack 窄形恢复是最小还债形）。
- atomic 为普通序列降级（memory 非 shared、无线程簇，ordering 不可观测）；
  shared 落地须换真 atomic；float atomic 响亮报错。
- 线程同步模型：sleep/yield/select 超时不走墙钟；supervised sink 永不触发；
  `sa_thr_exit` trap 不 unwind；chan cap 只记不 enforce。
- `call_indirect` 无 carried_sig 时同 arity 歧义响亮报错（有 carried_sig 则收窄校验）。

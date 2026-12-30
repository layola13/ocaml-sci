# SA → WebAssembly 后端（build-wasm）

状态：2026-12-26，分支 `xiaohuoche-sa-wasm`（叠 sunny-wasm）。
目标模型已裁定：**wasm32 线性内存**，不用 WasmGC / JS-string builtins；
设计思路借鉴 MoonBit 编译器（clean-room 重写，其 MPSL 许可证不允许移植源码）。

## 用法

```bash
sa build-wasm prog.sa -o prog.wasm   # 同时写 prog.wasm.glue.mjs
                                     # （fs 面另写同目录 sa-authfs.mjs 懒 chunk）
```

```js
import { instantiateSaWasm } from './prog.wasm.glue.mjs';
import fs from 'fs';
const api = await instantiateSaWasm(fs.readFileSync('prog.wasm'), host, grants);
const rc = api.instance.exports.main();
```

`instantiateSaWasm` 的 source 也可传已编译
`WebAssembly.Module`、`Response`（流式实例化）、
`ReadableStream`/`Blob`/URL，避免调用方驻留整份
wasm Buffer；`compileSaWasmModule(source)` 单独编译、
`api.module` 回已编译 Module（见文末小节）。
name section 缺省保留，`build-wasm --strip-names`
剥离省体积。

glue 做 marshalling + 默认 host（cluster 14）：capability grant 检查、
缺 host 响亮报错（不静默 stub）、host throw 包裹为 JS throw、
`readString(ptr,len)`（ptr+len UTF-8，重取 view）、BigInt `tagInt/untagInt`、
`makeClosure`、`arenaCheckpoint/arenaRestore`、`hostError()`。
调用方未供给的 extern 由默认 host 填（调用方优先，grant 检查在前；
`options.defaultHost:false` 关闭，`{fsRoot}` 限 fd_open 路径、
`{username}`、`{httpTimeoutMs}`）：npm os/path/util 形、EventEmitter/
hash（真 SHA-256）/userInfo JS 句柄表、JS callback 队列纯 JS 可跑浏览器；
fd/sa_fd/mmap 与 sa_fs_* 核心面 Node 下走真 fs、浏览器走 localStorage
虚拟 FS（cluster 25，见下节；两者皆无实例化响亮拒绝）；
http client 同步 send Node 下走 curl 子进程、浏览器走 seeded 预取队列
（无 seed 返回错误码 2、`hostError()` 说明），异步面走真 fetch；
signal/dlopen 家族/sqlite3 三件套
为合成句柄表（cluster 15，镜像 interp 桩：不投递 OS 信号、不加载原生库、
不碰数据库文件）；http server accept 不能同步阻塞，默认 host 伺服调用方
seed 的请求队列 `options.httpServerRequests=[{path,headers,body}]`、
响应经 `api.httpServerResponses()` 取回（不开 socket；无 seed 实例化
响亮拒绝，队列空 accept 响亮 throw）。`fd_read(fd)` ABI 无缓冲区：
读 4096 scratch 返回计数（interp 桩恒返 3，181 demo 因此与 interp 差一形）。
mmap(fd,len) 为快照形（pread 入线性内存，非活映射）。

## 网页版 host（cluster 25）

同一 .wasm + glue 直接放网页：`instantiateSaWasm(bytes, host, grants, options)`，
grant 检查在前（未授予 cap_fs/cap_net 响亮 throw，不填面）。

### 文件读写：localStorage 虚拟 FS

浏览器无 node:fs 时 fd/sa_fd/sa_fs 面自动落 localStorage（也可
`{webHost:true}` 强制、`{localStorage:shim}` 注入任意同步 Storage 形，
Node 探针即此形）。同步 Storage 与同步 extern 面天然对齐，无需改 SA 代码。

- 面：`fd_open/read/write/close`、`sa_fd_read/write/close`（1/2 走
  `options.onStdout` 或 console，未知 raw fd 响亮 -1）、`mmap/munmap` 快照形、
  `sa_fs_file_open/create/close/read/read_exact/write/write_all/flush/sync/
  sync_data/truncate/seek`（flags 位 read1/write2/create4/trunc8/append16，
  同 interp）、`sa_fs_read_file/read_to_string/write_file`（+base64 形、
  read_buffer 三件套）、`sa_fs_read_dir_json`（+dir_buffer 三件套）、
  `remove_file/rename/make_dir/create_dir/mkdir_p/remove_dir/remove_dir_all/
  remove_path/copy_file`、`sa_fs_metadata/metadata_json/len/is_file/
  is_directory/free`。错误码同 interp fs_err_code（ENOENT 3、EACCES 4、
  EINVAL 1、EBADF 2、其余 6）。watch 已填（cluster 54/55/56）；chown/hardlink 模拟层已填（cluster 56），授权面 overlay-only/响亮拒；symlink 模拟层已填（cluster 55），授权面响亮拒。
- 键前缀隔离：`sa-fs:<fsRoot>|<规范化路径>`（`{fsPrefix}` 可覆写），
  值 `f:`+base64 文件 / `d:` 目录标记；`..` 越根拒绝（4），`/dev/null` 空文件。
  同源同 fsRoot 跨实例/跨会话持久；不同 fsRoot 互不可见。
- 配额：localStorage 约 5MB/源（base64 膨胀 4/3）。超限响亮错误 6 +
  `hostError()` 说明、旧值不变、不静默截断；`{fsQuotaBytes}` 可预检
  （探针/自限形）。`{webFsFiles:{path:string|Uint8Array}}` seed 缺失文件
  （不覆盖已持久值）；`api.webFsFiles()` 快照回 `{path:Uint8Array}` 供下载/导出。
- Node 侧同一组面走真 fs（`{fsRoot}` 限路径），同一 SA 程序两边同形。

### 真用面：用户授权本地文件（cluster 26）

口径（用户直令 2026-12-26）：**测试用模拟的，真正用时用用户授权的。**
模拟 localStorage FS 是测试/默认面；真用走 File System Access API，
用户在系统选择器里授权后网页才拿到本地文件/目录句柄：

- `api.fsAuthorizeFile({path?})` → `showOpenFilePicker`（须用户手势），
  请求 readwrite 权限，文件预载进**内存 overlay**（`path` 缺省用文件名），
  SA 同步面照常跑；返回 `{path,size,persisted}`。
- `api.fsAuthorizeDirectory({path?})` → `showDirectoryPicker`，
  递归预载整棵目录（相对路径入 overlay），返回
  `{name,files,skipped,totalBytes}`。
- `api.fsFlushAuthorized(path?|{path,force,confirmDeletes})`：
  dirty 文件经 `createWritable` 写回（见下硬化条）；无句柄/权限拒绝
  响亮 throw，不静默丢写。
- 句柄存 IndexedDB（库 `sa-fs-handles`，键同 fsPrefix 前缀）；
  `api.fsRestoreAuthorized({requestPermission})` 下次会话恢复：
  权限已 granted 直接预载，prompt 态默认跳过并报 `skipped`
  （浏览器要求手势内重确认，传 `requestPermission:true` 时请求）。
- 支持面：Chromium 系（Chrome/Edge）；Safari/Firefox 无
  showOpenFilePicker 时响亮 throw，不回退模拟冒充真文件。
  `options.picker`/`options.indexedDB` 可注入（headless 探针形，
  真选择器无法在 headless 弹出，探针以句柄注入验证并披露）。

硬化（cluster 27，komodo 98163 / lion 98172 评审落地）：

- **授权内容 memory-only**：真文件内容只驻内存 overlay，**不落
  localStorage**（localStorage 只留模拟/测试数据；授权路径上的旧
  残留会被清掉，`api.webFsFiles()` 快照也不含授权内容）。IndexedDB
  只存句柄不存内容副本；跨会话恢复只恢复句柄并重走权限确认。
  `api.fsRevokeAuthorized(path?)` / `api.fsClearAuthorized()`：
  句柄、overlay 副本、IndexedDB 条目三样一起清（宿主 UI 触发）。
- **目录预载上限 + 排除**：默认单文件 8MiB、总字节 32MiB、文件数
  1000（`{maxFileBytes,maxTotalBytes,maxFiles}` 或实例化
  `fsMax*` 覆写）；默认排除 `.git`/`node_modules`/`_build`/`target`/
  `dist`/`.next`/`__pycache__`/`.cache`（按名任意深度匹配，
  cluster 41；`{excludeNames}` 覆写、
  `{includeExcluded:true}` 关闭）。先扫描计数再预载：文件数/总字节
  超限响亮拒绝且什么都不预载；排除项与单文件超限项列入返回的
  `skipped`（不静默截断）。`{confirmPreload(info)}` 可在预载前
  看计数/总大小并取消。整树预载只适合小目录；项目树二档终局是
  分块懒读/OPFS Worker 同步句柄，未落地，不冒充能吞整个项目。
- **flush dirty-only + 冲突检测**：只写预载后改过的文件（与预载
  快照逐字节比对），干净文件列入 `result.skippedClean`。写回前比对
  预载时记录的 size/lastModified：外部已改且本地也改 → 响亮 throw
  列冲突（`error.conflicts`）、什么都不写，宿主决定后
  `{force:true}` 才覆盖；本地干净但外部已改列入
  `result.externalChanges` 不动它。授权目录下新建文件 flush 时真
  创建（`result.created`）；删除默认只报 `result.pendingDeletes`，
  `{confirmDeletes:true}` 才经父目录句柄真删；改名 = 新路径创建 +
  旧路径待删。目录建/删经父句柄传播（cluster 38，见下条）。
  `createWritable` 是截断写非原子写，中途崩溃可能留半截文件
  （File System Access 无 temp+rename 面，披露不假装）。
- **flush 时机**：程序退出时、宿主显式调用、长会话周期检查点；
  崩溃/关页面未 flush 的改动会丢（`beforeunload` 只能启动不能
  await flush，尽力而为示例）：
  `addEventListener('beforeunload', () => { api.fsFlushAuthorized(); })`。

### OCaml 运行时 host 面 + 负偏移（cluster 27）

komodo 98133 试编三卡点后端两项落地（第三项 GC 虚拟预留缩减归
前端 wasm profile）：

- **负偏移 load/store**：`hdr = load v-8`（OCaml 块头在 ptr-8）折进
  checked base——base 仍须是真零扩展 i32 ptr（伪造 base 即使有效
  地址落界内也 trap），有效地址 `base+offset` 须在 `[0,2^32)` 否则
  trap，不 wrap 别名。界内正偏移保持 memarg 形，代码体积不变。
  atomic/cmpxchg/rmw 同路。
- **默认 host OCaml extern 集**（镜像 interp 形状，调用方供给优先）：
  `sa_io_stdin/stdout/stderr/write/write_all/read`（句柄 1/2/3，
  stdout 走 `options.onStdout`/process/console，stdin 走
  `options.stdin` 或 Node fd0）、`sys_exit`/`sa_sys_exit`/`exit`/
  `abort`（记 `api.exitCode()` 后 throw，JS 无法 unwind wasm 栈）、
  `sys_argc`/`sys_argv`/`sa_env_argc`/`sa_env_args_json`
  （`options.argv`）、`sa_env_get/has/set_var/remove_var` +
  `sa_env_buffer_len/data/free`（descriptor `[len][pad][bytes]`，
  `options.env` 缺省 process.env）、`sa_modstate_get_u64/set_u64/slot`
  （64 槽上限同 interp）、`memset/memmove/memcpy/memcmp/strlen`、
  `mprotect`（canonical 形内建运行时分段 commit，见
  mmap 懒提交条；签名不符形落 glue no-op 0）、`time`/`sa_time_unix_s/ms/ns`/`sa_time_instant_ns`/
  `sa_time_cpu_ns`、`getpid`、`signal`（合成句柄表）。env/argv/exit/
  modstate/time/mprotect/signal 归 `cap_host`，grant 须含之。
- **mmap**：canonical 6 参形是内建运行时面，签名不符形落默认 host
  同语义：匿名（fd=-1、addr=0）零填充 bump 分配；固定地址/文件
  映射/单次 >512MiB 返 `MAP_FAILED(-1)` 不说谎成功也不 trap
  （GC 大预留由前端 profile 缩，host 不伪造）。demo 形 `mmap(fd,len)`
  快照形不变。
- hello 探针（负偏移块头 + 上述 extern 集）在 Node 无 host 供给
  跑通，入 test_wasm（`ocaml hello default host node`）。

### GC 预留 profile + 大程序编译缩放（cluster 28）

- **预留懒提交（2026-12-28 修订，见文末条）**：`PROT_NONE`
  reserve 只推进 VA 前沿不 grow，`mprotect` 分段 commit
  才 grow；RW 匿名形仍成功即 bump + grow 真占页。
- **profile 口径**：emit 期 `SA_WASM_GC_RESERVE_MIB=<1..960>`
  （默认 512）封顶内建运行时单次匿名 mmap；签名不符落默认
  host 的形由 glue `options.gcReserveMiB` 同口径封顶。
  超限返 `MAP_FAILED(-1)`；非法 env 值 build 响亮报错。
  `api.memoryPages()` / `api.gcReserveMiB()` 可读回。
- **munmap 复用 + errno（cluster 29，lion 98299 探针）**：wasm
  memory 不能 shrink，`munmap(addr,len>=16)` 入运行时 free list，
  后续同尺寸/更小匿名 `mmap` first-fit 复用并清零（64MiB
  mmap→munmap→mmap 同基址、pages 不涨，入 test_wasm）；不复用
  的释放不回 OS，峰值页数只涨不落，披露。失败 errno 经
  `sa_wasm_last_errno()` 读：超 profile 上限 `ENOMEM(12)`；
  固定地址/`MAP_FIXED`/文件映射/零长/坏 munmap `EINVAL(22)`，
  一律 `MAP_FAILED(-1)` 响亮不静默近似。`PROT_NONE(prot=0)`
  懒预留、mprotect 分段 commit（文末条）。
  默认 512 是**单次上限非立即提交**，不 mmap 不占页；ococ
  轻量口径建议 profile 显式调小（如 64/128）。
- **caps 只影响性能（cluster 29）**：coalesce 槽上限/inline
  body 上限在默认、极小（=1）、极大（=100000）三档下对
  >128 活跃槽 + 互递归（SCC dedup 不误合并）程序结果逐字
  相同（20401），入 test_wasm。glue 实际字节随程序面浮动
  （hello 形 8106B，e2e 形约 60KB 含全 default host），slim
  阈值 6400 只约束最小 hello 形，不追体积跑。
- **网页端到端（cluster 29）**：模拟 FS 写读 + 授权文件预载/
  dirty flush 写回（授权内容不入 localStorage）+ seeded
  fetch 同步命中 + mmap 复用，一程序 Chrome 159 真机
  main=42、跨实例持久 main2=42（headless 句柄/IDB 注入披露）。
- **lion 98333 七项（cluster 30）**：
  1. `PROT_NONE` 懒预留（2026-12-28 修订）：未 commit 段
     不占 byteLength，mprotect 分段 commit 后读写；guard
     page 仍不护（已 commit 段内 prot 变化不强制）。
  2. 部分 `munmap` 已支持：子区间释放、余块 split（16 对齐，
     余 >=16 回 free list）、相邻块 coalesce（含桥接两块）、
     跨相邻映射整段释放；与已有 free 块重叠/重复 munmap
     `EINVAL` 响亮。first-fit 扫描 O(free 块数)，无压缩，
     长期碎片靠 coalesce 缓解不消除，披露。len<16 不入
     free list（成功但不复用）。
  3. 清零在**复用时**不在 munmap 时（munmap 只写 16B 链表头，
     旧字节仍在，探针证）；复用 memset 触页，RSS 口径带
     **峰值已提交页**（`api.memoryPages()`），不只 cap：
     memory 不能 shrink，峰值只涨不落。
  4. `sa_wasm_last_errno` 全局单槽（单线程模型）：成功调用
     **不清除** errno（POSIX 保留语义，探针证）；嵌套失败
     覆盖、嵌套成功不覆盖；初值 0。
  5. caps 钳制护栏：coalesce 槽 <=1024、inline body <=4096、
     multi max/sites/growth <=256/64/4096，荒谬 env 值
     （100000000 探针）钳后语义同、编译成本有界。
  6. 真实 fetch：同源真 fetch Chrome 159 真机 200、跨源/
     连接拒绝响亮 reject（Node + Chrome 探针）；seeded 同步
     命中仍是模拟语义。授权 flush 写失败响亮 reject 且
     dirty 保留可重试（探针证）；真实文件选择手势流程
     headless 未证（句柄/IDB 注入披露在案）。
  7. slim e2e 实际字节（cluster 29 e2e 形，face-filtered
     glue）：wasm 2610B + glue **60497B** = 63107B；ococ
     profile 用 slim 时以此数预算，不是最小形阈值 6400。
     （cluster 31 后更新见下条。）
- **glue 段级瘦身（cluster 31）**：default host 前导段
  （状态表/辅助/web-fs/授权 FS/http/ws/OCaml 运行时段）
  按段可达性剔除——段仅当从保留 entry 或门控 ctx api 根
  （授权 FS 根仅 fd/sa_fd/sa_fs 面、httpSendAsync/
  prefetchHttp 仅 http client/fetch 面、websocketSent
  仅 websocket 面、httpServerResponses 仅 server 面）
  可达时才 emit；生成 glue 剥离注释行（模板与本文保留
  说明）；api 面方法仅当模块导入对应面时存在（无面 =
  无方法，cluster 16 先例），capability 授予检查与
  缺面响亮 throw 不变。实测同 e2e 形：wasm 2610B +
  glue **38932B**（60497→38932，-35.6%）= 41542B，
  模拟 FS/授权 FS/fetch 面保留，ws/SSE/OCaml 运行时/
  fd openEntry 等死段消失；fetch-only/fs-only/mmap-only
  段探针入 test_wasm（mmap 为内建运行时面，glue 5393B
  无 default host）。残余：授权 FS 段本身约 19KB 是
  fs 面模块的地板（cluster 32 拆懒加载，见下条）；
  PROT_NONE 非强制、errno 全局单槽、碎片无压缩、
  真实文件选择手势 headless 未证（cluster 30 披露延续）。
- **授权 FS 懒加载分包（cluster 32）**：picker/IndexedDB/
  flush/restore/revoke 段移出主 glue，emit 为同目录
  `sa-authfs.mjs` chunk（`installAuthFs(env)`），主 glue
  仅留 stub，首次 `fsAuthorize*/fsFlush*/fsRestore*/
  fsRevoke*/fsClear*` 调用时动态 `import()`（默认
  `./sa-authfs.mjs` 相对 glue，`options.authFsModuleUrl`
  可覆盖；build-wasm 自动把 chunk 写在 glue 同目录，
  部署须一并带上）。内存 overlay 与同步面留在主 glue，
  模拟 FS/fetch 与已授权同步读写不等待 chunk；chunk
  加载失败响亮 throw（指明部署/覆盖口径）且可重试，
  不静默回退模拟冒充真文件。实测同 e2e 形：wasm
  2610B + 主 glue **23374B**（38932→23374，-39.9%）
  + 懒 chunk 17348B（仅真用授权时加载；部署总字节
  40722B，stub/header +1790B 披露）。
- **懒 chunk 加载语义（cluster 33，lion 待证）**：并发
  首次授权面调用共享同一次 import+install（in-flight
  promise 在任何用户代码——opts getter/import/install——
  运行前即存槽）；import 或 install 任一失败都不缓存
  （identity-guarded 清槽后 reject），条件恢复后下一次
  调用真重试（install 失败重试时模块走 import 缓存、
  install 重跑）；成功才缓存。计数探针 chunk 入
  test_wasm（并发 6 面 imp=1/inst=1、import 失败后
  写回 chunk 重试成功、install 首抛后重试成功）。
  实测同 e2e 形主 glue 23374→**23532B**（+158B）。
- **懒 chunk 残余两项 + OPFS 大文件层（cluster 34，
  muse 98592）**：① `options.authFsModuleUrl` getter
  抛错与 import/install 失败同口径——响亮 reject、
  不缓存、条件恢复后真重试（计数探针 gets=2/imp=1/
  inst=1）；② install 部分副作用（先覆写部分 ctx 面
  再抛）失败时面覆写回滚到 stub wrapper，无半装面
  可调用，重试 install 幂等重跑（探针 PARTIAL 不泄漏、
  inst=2 成功）。③ OPFS：模拟 localStorage 约
  5MB/源、授权面需手势，OPFS
  （`navigator.storage.getDirectory`）源私有、配额
  GB 级、无手势。`api.fsOpfsLoad({path?,subdir?,
  createSubdir?,caps?,confirmPreload?})` 预载进同一
  内存 overlay（不入 localStorage），同步面不变；
  `api.fsOpfsFlush({force?,confirmDeletes?})` 走同一
  dirty-only/冲突/删除语义但作用域限 OPFS（不写授权
  文件），新建文件落 OPFS；`api.fsStorageEstimate(
  {persist?})` 回 `{usage,quota,persisted}`。caps
  默认 64MiB/文件、256MiB 总、1000 文件（overlay
  内存 bound，披露），超限响亮零预载、skipped 列明，
  排除表同授权目录。OPFS 面同在懒 chunk
  `sa-authfs.mjs`；revoke/clear 只清 overlay，OPFS
  内容留盘、下次 load 回来。实测同 e2e 形主 glue
  23532→**24729B**、chunk 22430B（仅真用授权/OPFS
  时加载）；Chrome 159 真 OPFS 预载→main=42→flush
  写回 hello-web、localStorage 键 0、quota>0。
- **网页自动 flush（cluster 35）**：dirty 授权/OPFS 数据
  只在内存 overlay，关页/隐藏不 flush 即丢。
  `await api.fsInstallAutoFlush({target?,document?,
  onError?,authorized?,opfs?,force?,confirmDeletes?})`
  装 `pagehide` + `visibilitychange`(hidden) 监听，
  触发时 flush 授权+OPFS 两作用域（dirty-only/冲突/
  删除语义不变，未加载作用域跳过不报错）；并发触发
  合并为一次 in-flight，flush 中再触发只排一轮。
  返回 `{flushNow,stats,uninstall}`；事件路径错误走
  `onError`（缺省 console.error + lastError），
  `flushNow()` 响亮 reject。pagehide 异步 flush 是
  best-effort（浏览器可能先杀页），不冒充持久保证。
  面在懒 chunk；实测同 e2e 形主 glue 24729→**25042B**、
  chunk 22430→25349B；Chrome 159 真 OPFS 预载→
  main=42→派发 pagehide→写回 hello-web、triggers=1。
- **定时 flush + dirty 摘要 + 关页警告（cluster 36）**：
  `fsInstallAutoFlush` 增 `intervalMs` 定时 flush（崩溃/
  杀页损失界定在一个间隔内；timer 可注入
  `options.setInterval/clearInterval`，宿主支持时 unref
  不阻 Node 退出，非法值响亮 throw，uninstall 清 timer，
  `stats().intervalTicks` 计数，定时触发同计 triggers）；
  返回句柄增 `dirty()` 同步摘要（授权/OPFS 两作用域
  dirty/created/pendingDeletes 路径表 + total，无 IO，
  与 flush 同 dirty 判定）；`warnOnUnload:true` 装
  `beforeunload` 守卫，dirty 非空才 preventDefault 请
  浏览器确认离开，干净永不警告。实测同 e2e 形主 glue
  **25042B 不变**、chunk 25349→**27883B**；Chrome 159
  真机 intervalMs=200 定时写回 hello-web、dirty
  total 1→0、beforeunload dirty 时 prevented=1 干净
  prevented2=0、lsKeys=0。
- **外部变更检查 + 重载（cluster 37）**：flush 冲突此前
  只有 force 覆盖或重新授权/恢复（重新预载会静默丢
  本地 dirty 编辑）。`api.fsCheckExternal(path?|{path,
  opfsOnly})` 只读扫描授权/OPFS 句柄（size/mtime 对
  base 快照，与 flush 同判定），回 `{checked,conflicts
  (dirty+外部),externalChanges(干净+外部),missing,
  pendingDeletes,dirty}`，不写不改 overlay；
  `api.fsReloadExternal(...)` 把外部版载入 overlay+base：
  干净文件自由重载，dirty/待删文件拒绝（列明、本地版
  保留）除非显式 `{discardDirty:true}`；外部缺失只
  列明永不删 overlay；超 cap 候选在重载前响亮拒绝
  （`maxFileBytes`，OPFS 缺省 64MiB）。flush 冲突错误
  文案指向两面。面在懒 chunk；实测同 e2e 形主 glue
  25042→**25625B**、chunk 27883→**32369B**、wasm
  2610B；Chrome 159 真 OPFS 外部改写→conflicts=1→
  reload refused=1→discardDirty reloaded=1→干净、
  lsKeys=0。
- **目录建/删父句柄传播（cluster 38）**：预载目录记入
  base 集；本地 `mkdir`/`mkdir_p` 新目录 flush 时浅到深经
  父句柄 `getDirectoryHandle(name,{create:true})` 真建
  （`result.createdDirs`，在新建文件之前）；预载目录
  `rmdir`/`remove_dir_all` 是待删（并入
  `result.pendingDeletes`，另列 `result.pendingDeleteDirs`），
  `{confirmDeletes:true}` 时文件删完后深到浅非递归
  `removeEntry`（`result.deletedDirs`），外部文件残留使
  删除响亮失败、目录保持待删。建后未 flush 又删的目录
  磁盘上从未存在，墓碑直接丢弃不报。`dirty()` 摘要增
  `createdDirs`/`pendingDeleteDirs` 并计入 total。授权与
  OPFS 两作用域同口径（`fsOpfsFlush` 限 OPFS 根）。
  面在懒 chunk；实测同 e2e 形主 glue 25625→**25683B**、
  chunk 32369→**35099B**、wasm 2610B；Chrome 159 真
  OPFS mkdir_p new/deep + 写 f.txt + rmdir old→flush
  createdDirs=new|new/deep、deep=deep、old 待删保留→
  confirm 后 old 真删、lsKeys=0。
- **外部新增发现 + 创建冲突防护（cluster 39）**：外部在
  授权/OPFS 根下新增的文件/目录此前不可见（check/reload
  只认预载句柄），且本地新建文件 flush 到外部同名新增
  路径会经 `getFileHandle(create)`+截断静默覆盖。
  `fsCheckExternal` 现亦遍历根（排除表同预载，
  `{maxScanEntries}` 默认 10000 界定遍历，超界响亮拒绝
  不做部分扫描）：未知外部文件/目录列
  `addedExternal`/`addedExternalDirs`，与本地新建/墓碑/
  模拟条目碰撞者并入 `conflicts`（reason
  `external-added`）；`fsReloadExternal` 把干净新增载入
  overlay+base（目录浅到深，`reloaded[].added`、
  `result.addedDirs`），碰撞拒绝除非
  `{discardDirty:true}`，超 cap 仍先响亮拒绝零载入。
  flush 写前预检新建路径父句柄：外部同名文件是冲突
  （什么都不写，含 dirty 文件）除非 `{force:true}`；
  类型不符（外部目录 vs 本地文件、外部文件 vs 本地
  目录、父段被文件挡）force 亦冲突。面在懒 chunk；
  实测同 e2e 形主 glue **25683B 不变**、chunk
  35099→**41699B**、wasm 2610B；Chrome 159 真 OPFS
  外部新增 collide/fresh/freshdir→check
  added=collide|fresh conflicts=1→reload fresh、
  collide 拒绝→flush 冲突 external 原样→force 覆盖
  local、lsKeys=0。残余：排除表内新增（.git 等）不
  发现（同预载口径）；扫描成本随根大小线性，界外
  响亮拒绝须显式抬界或扫子目录；单文件授权无根可
  遍历，新增发现只对目录/OPFS 根。
- **lion 四点修复（cluster 40）**：① TOCTOU 收窄——
  flush 新建文件/目录在 create 前紧邻复检外部同名，
  建后写前查 size（预存非空即响亮中止、外部字节
  不动，错误带 `conflicts` 与已 flush 部分）；残余
  窗口是最后一瞬新建的外部空文件，与真新建不可
  区分，明写。② 排除表条目不计 `maxScanEntries`
  也不下钻（大 `.git` 不吃扫描界）。③ 碰撞判定
  折叠键（NFC + 小写）：大小写/Unicode 规范化
  碰撞列 `external-added-folded`（带 `foldedWith`），
  flush force 亦冲突、reload `discardDirty` 亦拒绝
  （载入会成歧义折叠对，须改名一侧）；非完整
  Unicode case folding（ß/İ 等仍 distinct）。
  ④ 父拒子拒：被拒新增目录的子文件/子目录列
  `external-added-parent-refused` 不载入；墓碑/文件
  挡住的祖先下新增列 `external-added-parent-deleted`
  /`-parent-file`，discard 亦拒绝（父目录同批
  discard 载入复活时子文件放行）；墓碑删除后
  flush 前重建标 `resurrected`（`dirty()` 摘要
  `resurrected` 表、flush 结果 `result.resurrected`
  与条目 `resurrected:true`，干净复活亦报，total
  仍只计待办动作）；reload 新增目录入 base 集
  探针锁定（其后 rmdir 为待删）。面在懒 chunk；
  实测同 e2e37 形 wasm 2610B 不变、主 glue
  25683→**25923B**、chunk 41699→**49864B**；
  Chrome 159 真 OPFS main=42 scanned=4（.git 20
  文件不计数）conflicts=box/inner:external-added|
  collide:external-added-folded→reload 父拒子拒→
  discard 载入 box/inner→force flush 折叠冲突
  external 原样、Collide 未建、lsKeys=0。
- **lion 补探针四项（cluster 41）**：① 中止时已 flush
  部分状态锁定：已写文件 base 已更新（`dirty()` 不再
  报 dirty）、已建目录入 base 集、已建文件入句柄集；
  中止错误带 `error.flushed`/`error.created`/
  `error.createdDirs`/`error.resurrected` 部分结果；
  移除冲突后重试只写剩余项收敛，不重复冲突、不重写
  已 flush 部分。新建文件条目带
  `emptyAdoptionPossible:true`（写前 size=0，最后一瞬
  外部空文件接管与真新建不可区分，归属不明示不冒充）。
  ② 排除匹配**按条目名、任意深度**：嵌套
  `sub/.git`/`sub/node_modules` 同样排除（预载/OPFS/
  外部扫描同口径），`{excludeNames}` 换名集、
  `{includeExcluded:true}` 关闭；扫描结果新增
  `excluded` 计数（不计 `scanned`/`maxScanEntries`，
  但排除条目本身仍占父目录一层遍历步，数量无界时
  父层成本线性，残余明写）。③ 本地-本地折叠对
  （同时新建 `Collide.txt`+`collide.txt`）flush 预检
  `local-folded-duplicate` 什么都不写，删一侧后重试
  收敛；本地墓碑与外部折叠新增分类
  `external-added-folded`（`foldedWith` 墓碑路径），
  且 `{confirmDeletes:true}` 删除预检新增
  `delete-folded-sibling` 冲突（force 亦不越）——
  大小写不敏感卷上 `removeEntry(精确名)` 可能误删
  折叠文件，须先改名/移除折叠兄弟再重试。④
  `resurrected` 消费方契约：墓碑删除后 flush 前重建
  的路径出现在三处——`dirty().authorized/opfs.
  resurrected`（字符串数组，flush 前）、flush 结果
  `result.resurrected`（字符串数组，含干净复活）与
  对应条目 `resurrected:true`；它只报「曾删又建」
  事实、不计入 `dirty().total` 待办数，flush 后
  清空；消费方据此提示用户而非当普通 dirty 处理。
  面在懒 chunk；实测同 e2e37 形 wasm 2610B、主 glue
  **25923B 不变**、chunk 49864→**51185B**；test_wasm
  **219/219**（215 不退化 +4）；Chrome 159 真 OPFS
  main=42 nested skipped=sub/node_modules|sub/.git
  scanned=5 excluded=2 conflicts=collide:
  external-added-folded|Collide flushErr=
  delete-folded-sibling|collide both=true→移除后
  deleted=Collide lsKeys=0。
- **lion/komodo 探针四项（cluster 42）**：①
  `emptyAdoptionPossible` 生命周期：标记跨同 flush
  后续中止保留，`dirty()` 每作用域
  `emptyAdoptionPossible` 表可见，下一次**成功**
  flush 结果 `result.emptyAdoptionPossible`（数组）
  报告后清空——重试只见 skippedClean 也不丢归属
  警告；中止错误带 `error.emptyAdoptionPossible`。
  已建目录入 base 集，中止重试 `createdDirs` 只剩
  未建部分收敛。② 排除名折叠匹配（NFC+小写：
  `.GIT`/`Node_Modules` 同样排除，普通文件同名亦
  排除）；`{allowPaths:[...]}` 路径 allowlist
  （精确路径或目录前缀绕过排除，祖先目录仅为到达
  allowlist 路径而遍历、其内非 allowlist 兄弟仍
  排除，allowlist 目录本身整棵纳入）；枚举上限：
  预载 `skipped` 默认上限 1000
  （`{maxSkippedPaths}`，溢出计 `skippedTruncated`），
  外部扫描回传 `excludedPaths` 路径清单默认上限
  100（`{maxExcludedPaths}`，溢出计
  `excludedTruncated`，`excluded` 计数仍全量）。
  ③ 折叠对内容：`local-folded-duplicate` 冲突带
  `localSize`/`collidesSize`/`contentsDiffer`；
  覆盖范围扩到 dirty 预载文件之间（komodo 双
  dirty：两边都改不同内容零写冲突，不再后写静默
  覆盖先写）；删一侧前可用新面
  `api.fsOverlayFiles()` 快照 overlay 字节恢复被删
  侧（`webFsFiles` 仍不含 overlay，这是显式
  opt-in 副本）；双折叠兄弟**都**待删时
  `confirmDeletes` 不再误拦（精确名双删放行），
  只删一侧仍 `delete-folded-sibling` 守卫。④
  `resurrected` 中止保留：标记只在 flush 成功后
  清空，中止错误 `error.resurrected` 带全量在域
  标记，`dirty()`/重试结果不漏报；删-建循环
  Set 去重单条；`dirty()` 新增 `attentionPaths`/
  `attentionTotal`（全部表并集，含 resurrected 与
  emptyAdoptionPossible）——只看 `total` 的消费方
  在 total=0 时会漏报这两类标记，判干净须看
  attention。面在懒 chunk（fsOverlayFiles 在主
  glue）；实测同 e2e37 形 wasm 2610B 不变、主 glue
  25923→**26478B**、chunk 51185→**56138B**；
  test_wasm **223/223**（219 不退化 +4）；Chrome
  159 真 OPFS main=42 files=node_modules/keep.txt|
  keep.txt|collide.txt|Collide.txt（allowlist 载入）
  skipped=node_modules/other.txt skippedTruncated=1
  resurrected=keep.txt total=0 attention=1
  conflict=local-folded-duplicate:true
  snap=upper-content|lower
  deleted=collide.txt|Collide.txt bothGone=true
  excluded=3 excludedPaths=node_modules/other.txt
  excludedTruncated=2 lsKeys=0。
- **lion 五组探针（cluster 43）**：① 标记 stale/
  作用域清理：`resurrected`/`emptyAdoptionPossible`
  按 `opfsPaths` 分作用域（授权与 OPFS 根同为 `""`
  时不再误入 OPFS），overlay 已消失/墓碑化的标记
  在 `dirty()` 时剪除；本地删除 adopted 文件、外部
  重载（`discardDirty` 含）退役对应标记，不留 stale
  attention。② 截断计数契约：
  `skippedTruncated`/`excludedTruncated` 是**计数**
  （number，0=无省略）永不为布尔，布尔形为
  `hasSkippedTruncated`/`hasExcludedTruncated`；
  上限须非负整数（0=清单为空全计数，Infinity=
  无界），负数/小数/NaN 响亮拒绝；
  `confirmPreload` 与超限错误亦带
  `skippedTruncated`。③ `allowPaths` 折叠规范化：
  反斜杠、`.`/`..` 段、首尾斜杠规范化后按
  NFC+小写折叠匹配（allow `.git/config` 可达
  `.GIT/config`，大小写敏感卷上两拼写都在则都
  允许，披露）；越根/空条目响亮拒绝不静默丢弃；
  前缀匹配保留 `/` 边界（`node_modules` 不放行
  `node_modules2`）。④ 同内容折叠对仍零写冲突
  （`identicalContents:true`、`contentsDiffer:false`、
  `resolution:"delete-one-side"`——双写会造出守卫
  要防的歧义对）；`api.fsOverlayFiles(options)`
  有界快照：`{paths:[...]}` 只复制指定路径、
  `{includeDeleted:true}` 墓碑报 `null`、
  `{maxTotalBytes}` 超限响亮拒绝，副本改动不触
  overlay（api wrapper 透传 options，此前丢参已修）；
  `confirmDeletes` 逐项删前复检：折叠兄弟中途
  外部重建/外部改动中止并带 `error.deleted`/
  `error.pendingDeletes`/`error.alreadyMissing`
  可重试收敛，外部已删收敛为 `alreadyMissing`
  不再 NotFound 中止，`force` 只越外部改动复检
  不越折叠兄弟。⑤ `dirty({maxAttentionPaths})`：
  `attentionPaths` 为去重并集（一路径多类只计
  一次），上限截断清单、`attentionTruncated` 计
  省略数、`attentionTotal` 保持全量并集大小；
  每作用域表不截断；非法上限响亮拒绝。实测同
  e2e37 形 wasm 2610B 不变、主 glue
  26478→**27531B**、chunk 56138→**61085B**；
  test_wasm **228/228**（223 不退化 +5）；Chrome
  159 真 OPFS main=42 files=.GIT/config|Collide.txt|
  collide.txt|gone.txt|keep.txt|mod.txt|
  node_modules/keep.txt（折叠 allowlist 载入）
  skippedTruncated=1:number:true
  resurrected=keep.txt attention=3 capPaths=2
  capTruncated=1 identical=true:delete-one-side
  overlayKeys=Same.txt capErr=true
  deleted=collide.txt|Collide.txt
  alreadyMissing=gone.txt
  modAbort=delete-external-modified modDeleted=mod.txt
  excludedTruncated=2:true lsKeys=0。
- **跨标签页协调（cluster 44）**：两标签页同授权目录/
  OPFS 根各持私有 overlay，此前他页 flush 只以冲突
  形式被发现。`api.fsInstallCrossTab({id?,channel?|
  channelName?,BroadcastChannel?,locks?,lockName?,
  requireLock?,autoCheck?,onExternal?,onError?})`
  加入 BroadcastChannel（缺省 `sa-wasm-fs`，无
  BroadcastChannel 响亮 throw，Node/非浏览器注入
  channel/构造器；channel 有 unref 时调用不阻
  Node 退出）；句柄 `flushExclusive({authorized?,
  opfs?,force?,confirmDeletes?})` 在 Web Lock
  （`navigator.locks`，缺省名 `sa-wasm-fs-flush`）
  内串行 flush 两作用域（OPFS 先行分区 paths，
  授权 flush 不再代写 OPFS 误标作用域；空作用域
  不通知），成功后按作用域广播
  `{type:"sa-wasm-fs-flushed",id,scope,paths}`；
  `announce(scope,result|paths)` 手工广播锁外
  flush。接收方忽略自 id 与异类/畸形消息，缺省
  自动 `fsCheckExternal` 后把 `(message,check)` 交
  `onExternal`——是否 `fsReloadExternal`（dirty
  安全）由消费方决定，本面不自动重载/覆盖。无
  Web Locks 时 `requireLock:true` 响亮拒绝，否则
  无锁运行且 `stats().unlockedFlushes` 计数披露
  不冒充独占；接收错误走 `onError`/stats 不崩页；
  `uninstall()` 摘监听、自建 channel 关闭。面在
  懒 chunk；实测同 e2e37 形 wasm 2610B 不变、主
  glue 27531→**27829B**、chunk 61085→**66447B**；
  test_wasm **231/231**（228 不退化 +3）；Chrome
  159 真 OPFS+真 BroadcastChannel+真
  navigator.locks：main=42 flushed=notes/hello.txt
  locked=1 sent=1 scope=opfs paths=notes/hello.txt
  external=notes/hello.txt received=1 checks=1
  reloaded=notes/hello.txt back=hello-web lsKeys=0。
- **拖放/文件输入导入 + 导出（cluster 45）**：picker
  不是唯一真用入口。`api.fsImportFiles(files,{into?,
  overwrite?,maxFiles?,maxFileBytes?,maxTotalBytes?})`
  收 FileList / DataTransfer / File 可迭代（拖放、
  `<input type=file>`，含 `webkitRelativePath` 目录形），
  无需 File System Access 支持（Safari/Firefox 亦可）；
  整批预检（caps 缺省 1000 文件/32MiB 单文件/64MiB
  总量、路径逃逸、批内重复含 NFC+小写折叠重复、
  已有目标缺省拒绝 `{overwrite:true}` 才覆写、父为
  文件）后才读字节，拒批零导入；写中 quota 失败
  throw 带 `error.imported` 部分清单。落点同三层：
  授权/OPFS 根下进内存 overlay（dirty，flush 写回，
  不入 localStorage），否则模拟 FS。
  `api.fsExportFile(path,{name?,type?})` 回
  `{path,name,type,size,bytes,blob}`（缺失/目录响亮）；
  `api.fsDownloadFile(path)` Blob+anchor 下载
  （document/URL 可注入，无浏览器面响亮指 fsExportFile）；
  `api.fsInstallDropImport(target,{into?,overwrite?,
  onImport?,onError?})` 接 dragover/drop（preventDefault
  + dropEffect copy），句柄 `stats()/uninstall()`。
  面在懒 chunk（stub async）；实测同 e2e37 形 wasm
  2610B 不变、主 glue 27829→**29047B**、chunk
  66447→**74931B**；test_wasm **234/234**（231 不退化
  +3）；Chrome 159 真 File/DataTransfer/OPFS：
  main=42 imported=new.txt|deep.txt conflict=true
  flushed=notes/hello.txt|new.txt|deep.txt
  newBack=dropped sim=in/a.txt exp=a.txt:5:alpha
  blob=5 drops=1 dropImported=dropped/d.txt
  dropBack=dropdata lsNew=0。残余：目录拖放的
  webkitGetAsEntry 递归未接（FileList/相对路径形已接）；
  导入不保留 mtime/权限。
- **导入/导出七组探针（cluster 46，lion 99121）**：
  ①授权根导入先过外部扫描预检：外部新增（预载后
  出现/被排除）同名/折叠目标缺省拒批，
  `{overwrite:true}` 导入亦回 `externalConflicts`
  且 flush 仍 external-added/external-modified 冲突、
  `{force:true}` 才覆盖——导入覆写不静默盖外部新
  内容。②部分导入 throw 带 `error.imported/
  remaining/failed/createdDirs`，同批 `{resume:true}`
  重试跳过已导入同内容（`skipped`）、异内容拒，
  收敛不重写；模拟 FS quota 失败目标不变、无截断
  文件可见。③caps 按实际读入字节复核（File.size
  谎报/NaN 拒），串行逐文件读-写，峰值内存一文件
  + overlay 副本而非整批。④导入名须相对文件路径：
  绝对形、任意 `..` 段、尾斜杠目录项全拒批；存名
  NFC 规范形（NFD 相对路径与 NFC 孪生同目标）。
  ⑤`fsExportFile` bytes 为副本（改之不污染 overlay/
  Blob），type 缺省按小扩展名表猜且 `typeGuessed`
  明示、未知 octet-stream，不冒充存的 mime。
  ⑥`fsDownloadFile` 文件名清洗为裸名（分隔符/敌对
  字符去除），revokeObjectURL 延迟（缺省 1000ms，
  可注入）防取消下载，anchor click 抛错亦清理。
  ⑦drop 只认 Files 拖拽（文本 dragover 不
  preventDefault、文本 drop 计 `ignored`），嵌套/
  双装同一 drop 只导入一次，`uninstall()` 真摘。
  实测同 e2e37 形 wasm 2610B 不变、主 glue
  29047→**29059B**、chunk 74931→**80717B**；
  test_wasm **238/238**（234 不退化 +4）；Chrome
  159 真 File/OPFS/DataTransfer：main=42
  e1ext=true extConf=external-added flushConf=true
  extBefore=external extAfter=mine
  nfc=in/café.txt|in/a.md
  exp=text/markdown:true:hello ignored=1 drops=1
  imported=1 lsExt=0。残余：排除表内外部新增扫描
  不见（flush probe 仍冲突）；webkitGetAsEntry
  递归未接；导入不保留 mtime/权限。
- **目录拖放递归（cluster 47）**：`fsImportFiles` 接
  `DataTransferItem.webkitGetAsEntry()` 条目树（drop
  面同路），`readEntries` 循环至空批递归展开进同一
  整批预检；items 带条目时条目优先于 `dt.files`
  （同文件加结构，不重复导入），无条目时
  FileList/getAsFile 面不变。条目数/深度 caps
  （`{maxEntries}` 缺省 10000、`{maxDepth}` 缺省 32）
  与遍历错误在读字节前拒批零导入；空目录保留，
  结果回 `directories`，授权/OPFS 根下 flush 真建
  （含空目录）。也可直接传单个条目/条目可迭代。
  实测同 e2e37 形 wasm 2610B 不变、主 glue 29059B
  不变、chunk 80717→**85057B**；test_wasm
  **241/241**（238 不退化 +3）；Chrome 159 真
  File/OPFS：main=42 imported=proj/a.txt|
  proj/sub/b.txt directories=proj|proj/empty|
  proj/sub aBack=alpha bBack=beta emptyOk=true
  capErr=true lsProj=0（合成 DataTransfer 的
  webkitGetAsEntry 为 null，目录树以条目形对象+
  真 File 验证，真拖放手势 headless 未证延续）。
  残余：导入不保留 mtime/权限。
- **混合 items 与同名根目录（cluster 48，lion
  99225 两点）**：items 逐项判定——有条目走条目
  树，`webkitGetAsEntry()` 为 null/抛错时回退
  `getAsFile()`（结果回 `fallbackFiles`，不再因
  兄弟项有条目而静默漏文件）；文件项两者皆无
  响亮拒批零导入。同名（折叠）根目录在同一批
  合并：不相交文件同落一处，结果回
  `mergedDirectories`；其中重复文件目标仍整批
  预检拒批零导入。`maxEntries` 计每个条目含
  目录，`maxDepth` 按 fullPath 段数（根=1 段）。
  实测 wasm 2610B、主 glue 29059B 不变、chunk
  85057→**85938B**；test_wasm **244/244**（241
  不退化 +3）；Chrome 159 真 File/OPFS：
  main=42 imported=proj/a.txt|loose.txt|proj/b.txt
  fallback=loose.txt merged=proj aBack=alpha
  bBack=beta looseBack=loose emptyOk=true
  unreadErr=true dupErr=true lsProj=0。
- **折叠目录规范化 + ZIP 整目录带走/带入（cluster
  49，lion 99311 A–F 补注后修三洞）**：A 口径
  `lsProjKeys` = localStorage 含 proj 键数（OPFS
  内容不入 localStorage 之证）。修：①空/非 file
  items 不再吞 `dt.files`（回退之）；②折叠目录
  拼写规范化（既有拼写优先、否则首见，文件父段
  按规范名改写，proj/Proj 真合并，
  `mergedDirectories` 报保留的全规范路径）；
  ③批内 file-vs-directory、父为批内文件整批
  预检拒批（此前只查预存）；④`maxDepth` 覆盖
  fallback/FileList/ZIP 相对路径（into 不计，
  与条目口径一致；fallback 不计 maxEntries、
  计 maxFiles；合并两根 maxEntries 计 2）。
  原子边界不变：预检类零导入，中途读错/实际
  cap/quota/resume 异内容 partial 带
  `error.imported/remaining/failed/createdDirs`。
  新增 `api.fsExportZip(path,{includeRoot?,name?,
  date?,maxFiles?,maxTotalBytes?})` 整目录（或单
  文件/根）打 ZIP：stored 条目+CRC-32+UTF-8 名，
  空目录保留，隐含父目录补齐，caps 缺省
  1000/64MiB，zip64 需求响亮拒；FS 无 per-file
  mtime，条目日期固定 1980-01-01（`{date}` 可给，
  不冒充存的时间）。`api.fsDownloadZip` 同
  download 清洗/延迟 revoke。
  `api.fsImportZip(file|blob|bytes,{into?,overwrite?,
  resume?,caps})` 读 stored/deflate
  （DecompressionStream），中央目录 caps 预检、
  全条目解压+size+CRC 校验后才进
  `fsImportFiles` 同一整批预检（折叠重复/已有/
  外部冲突/resume 同口径）；zip-slip（绝对/`..`/
  盘符）、symlink/非普通条目、加密、多盘、zip64、
  损坏 CRC 全整包拒零导入。导入峰值内存为整包
  + caps 内解压总量（先全校验后写的取舍，明示）。
  面在懒 chunk；实测 wasm 2610B 不变、主 glue
  29059→**29895B**、chunk 85938→**105584B**；
  test_wasm **248/248**（244 不退化 +4）；
  Chrome 159 真 File/OPFS：main=42
  imported=proj/a.txt|proj/b.txt merged=proj
  zip=proj.zip:proj/a.txt|proj/b.txt:407
  zipImported=restored/proj/a.txt|restored/proj/b.txt
  emptyItems=loose.txt fvdErr=true aBack=alpha
  bBack=beta rbBack=beta emptyOk=true
  lsProjKeys=0。残余：ZIP 写出 stored 无压缩
  （读入支持 deflate）；导入不保留 mtime/权限；
  真拖放手势 headless 未证。
- **全量差分 harness 入仓 + 最新头重跑（cluster
  50）**：`tools/wasm_differential.py`（cluster
  11/15/19 证据目录脚本泛化入仓）：sci 语料全部
  @main 程序同二进制三跑——interp `sa run` 基准、
  `build-wasm`、Node 经 glue 默认 host
  （cap_fs/cap_net/cap_host 全授）运行，stdout/rc
  逐字对照（fallible main 多值归一、302 seeded
  队列、interp-timeout 口径工具头明写）。Cluster49
  头 1db1dbc5 fresh interp 基准重跑（语料
  sci-corpus c0dd0c13）：**1936 程序，1930
  build-ok，1928 match / 2 DIFF / 6 build-fail**；
  2 DIFF 仍为 181_file_descriptor_raii js+rosetta
  两份（interp fd_read 桩返 3 vs 真 /dev/null
  error 形，已知差形）；6 build-fail 全前端预期
  拒绝 demo（205/207/226/227/243/502）。wasm
  总量 1438351B。明细
  `~/workspace/sa-wasm-evidence/diff-cluster49/`
  （summary/full json + log）。1708/1708 为
  cluster11 print-only comparable 旧读数，已被
  本全量口径取代。
- **流式 inflate + ZIP 导出压缩（cluster 51，
  komodo 99372 残余）**：`fsImportZip` deflate
  条目改流式解压边读边计数——上限为中央目录
  声明 size（解压前已过 maxFileBytes/累计
  maxTotalBytes 预检），实际字节一过声明即
  `reader.cancel()` 中止并响亮拒整包，错误带
  `streaming abort at N bytes seen`；declared
  小/actual 巨大条目峰值保留 = 声明 + 一个引擎
  chunk，不再整条物化后才比长度。CRC 逐 chunk
  增量折叠（无二次扫描）；stored 条目
  comp 长过声明亦预检拒（不复制）。import
  caps（maxFiles/maxFileBytes/maxTotalBytes）
  校验非负整数/Infinity，NaN/负/小数响亮拒。
  `api.fsExportZip(path,{compress:true})` 经
  CompressionStream deflate（不小于 stored 时
  保留 stored，结果回 `compressedFiles`；此形
  返回 Promise，await 两形皆可；无
  CompressionStream 响亮拒），`fsDownloadZip`
  同步/压缩两形同路。实测 wasm 2610B、主 glue
  29895B 不变、chunk 105584→**108506B**；
  test_wasm **251/251**（248 不退化 +3：4MiB
  实际/声明 10 流式中止 seen<1MiB+stored 谎报
  拒、compress 往返+download、caps 校验+CRC/
  截断拒）；Chrome 159 真 File/OPFS：
  main=42 storedSize=131381 zipSize=524
  compressed=1 abortSeen=65536（4MiB 实际在
  64KiB chunk 处中止）bombAbsent=true
  bigOk=true lsProjKeys=0。残余：chunk 粒度由
  引擎定（峰值含一个 chunk，明示）；导入不
  保留 mtime/权限；真拖放手势 headless 未证。
- **mtime 保留（cluster 52）**：关闭历簇「导入不
  保留 mtime」残余。模拟 FS 值形 `f:<mtimeMs>:<b64>`
  （旧 `f:<b64>` 仍可读，lastModified=null）；overlay
  条目带 lastModified（授权/OPFS 预载取真文件值）。
  `fsImportFiles` 默认保留 File.lastModified
  （目录拖放 entry 形同路，`{preserveMtime:false}`
  关；无效戳忽略不拒批），结果回 `mtimes`，
  resume 同内容亦收敛元数据（`mtimeUpdated`）。
  `fsExportFile` 回 `lastModified` + 带戳 `file`
  （File 构造可用时）。ZIP 导出逐条目盖存储 mtime
  （无戳固定 1980-01-01，`{date}` 覆盖全部），
  导入读 DOS 日期回 mtime（2 秒粒度、本地时，
  DOS 格式固有限制）。新写入（wasm/种子）盖当前
  时间。残余：权限仍不保留；授权/OPFS flush 后
  真文件 mtime 为回写时刻（File System Access
  无 utimes，盖不回去，明示）；真拖放手势
  headless 未证。实测 wasm 2610B、主 glue
  29895→30767B、chunk 108506→110447B；
  test_wasm **254/254**（251 不退化 +3）；Chrome
  159 真 File/OPFS BROWSER_OK main=42
  mtimeKept/expMtime/fileMtime/zipBack/zipBackB
  全 true、lsProjKeys=0。
- **权限 mode 保留（cluster 53）**：关闭历簇「权限
  不保留」残余（web 面可携带的范围）。模拟 FS 值形
  `f2:<mtimeMsOrEmpty>:<modeOctal>:<b64>` / 目录
  `d2:<modeOctal>`（独立前缀，旧 `f:`/`d:` 值仍可读，
  mode=null）；overlay 条目带 mode。`fsImportFiles`
  默认保留 File.mode（ZIP external attrs 经此路，
  目录 mode 同路，`{preserveMode:false}` 关；无效
  mode 忽略不拒批；源无 mode 时不剥已有 mode），
  结果回 `modes`，resume 同内容收敛 mode
  （`modeUpdated`，与 mtime 一次写）。ZIP 导出
  external attrs 盖存储 mode（无 mode 默认
  0o644/0o775），导入读 unix 权限位（DOS-only
  档案高半字为零 → mode=null 不是 0）。新面
  `api.fsStat(path)`（dir/size/lastModified/mode/
  executable，不存在回 null）与
  `api.fsChmod(path,mode|null)`（同步，主 glue；
  模拟 FS 真改，授权/OPFS 路径只记 overlay 并回
  `appliedTo:"overlay",flushApplies:false`——
  File System Access 无 chmod，不冒充真文件已改）。
  种子 `webFsFiles` 值可为 `{text|bytes,mode,
  lastModified}`。rename 带 mode+mtime。残余：
  授权 flush 后真文件权限不变（FSA 无 chmod）；
  真拖放手势 headless 未证。实测 wasm 2610B、
  主 glue 30767→34471B（fsStat/fsChmod 同步面）、
  chunk 110447→112976B；test_wasm **257/257**
  （254 不退化 +3）；Chrome 159 真 File/OPFS
  BROWSER_OK main=42 modeKept=true statMode=755
  exec=true chmodApplied=overlay
  flushApplies=false zipRun=755 zipDoc=640
  lsProjKeys=0。
- **fsWatch + 差分 harness 六修（cluster 54）**：
  `api.fsWatch(cb,{path?,recursive?,storageEvents?,
  eventTarget?})` 同步主 glue，关闭 watch 残余
  （模拟 + overlay 层）。`vfsSet`/`vfsRemove` 统一
  发事件：程序 fd/sa_fs 写、import、chmod（type
  `chmod`）、rename（set+remove 对）、delete 均在
  写落地后同步发 `{type:create|modify|delete|chmod,
  path,dir,size,lastModified,mode,source}`；quota
  等失败写不发。授权/OPFS preload、外部 reload、
  revoke 从懒 chunk 发 source
  `preload`/`external`/`revoke`；flush 不改 overlay
  内容故不发。跨标签模拟 FS 变更走 storage 事件
  （source `storage`，发起标签不触发故不双发；
  `eventTarget` 可注入探针）。path 过滤 +
  recursive（缺省 true），回调抛错隔离并计入
  handle `errors`，`unsubscribe()` 幂等摘监听。
  File System Access 无 watch：真外部编辑仍走
  `fsCheckExternal`/`fsInstallCrossTab` 的
  onExternal，不冒充。实测 wasm 2610B、主 glue
  34471→38025B（e2e 形）、chunk
  112976→113933B；test_wasm **260/260**
  （257 不退化 +3）；Chrome 159 真 OPFS/File/
  iframe-storage BROWSER_OK main=42
  ev=create:notes:preload|create:notes/hello.txt:
  preload|modify:notes/hello.txt:local|
  create:proj:local|create:proj/run.sh:local|
  create:proj/doc.txt:local|chmod:proj/run.sh:
  local|create:other.txt:storage
  unsubQuiet=true lsProjKeys=0。
  同簇 BEAR 六处修 `tools/wasm_differential.py`：
  ①路径参数化（--corpus/--exe/--out 或
  SA_DIFF_CORPUS/SA_DIFF_EXE，缺省由脚本位置推导，
  无 home 字面量）；②summary 钉
  backend_head+corpus_head（git rev-parse 或
  --backend-head/--corpus-version 覆盖）；
  ③临时名唯一（mkdtemp run dir、per-item build
  目录隔离 sa-authfs.mjs 同名、per-item batch
  文件）；④run_batch 单项超时（每程序独立 Node
  进程，--item-timeout 缺省 10s，超时杀进程计
  wasm-timeout 不拖整 chunk）；⑤match 与
  both-trap 分计（match_detail exact/seeded-302/
  interp-timeout 子计数，标题行分开打）；
  ⑥sa_print_bytes 字节累积一次解码（跨 print
  切分的 UTF-8 多字节不损坏）。最新头全量差分
  重跑读数见证据 cluster54（summary 钉头）。
- **watch 三点 + symlink（cluster 55）**：lion 99556
  三点亲核皆真缺口并修：①rename 改单事件
  `{type:"rename",path,oldPath}` 两侧落地后发，
  回调不再见瞬态双见（旧 set+remove 对退役）；
  ②watch path 过滤 NFC+lowercase 折叠（同 import
  重复键），未存在路径可先订、异拼写 create 可见，
  `ev.path` 保留存储拼写，rename 任一侧命中即发；
  ③opt-in `{coalesceMs}` 按路径合并突发（create+
  delete 抵消、delete+create 读 modify、create+
  modify/chmod 保持 create，`coalesced`/`pending`
  计数，`flush()` 同步排空，unsubscribe 丢弃
  pending），缺省 0 同步契约不变；`errors` 累计
  按订阅隔离。自选净项 symlink（模拟层）：
  `api.fsSymlink(target,path,{overwrite?,mode?,
  lastModified?})`/`fsReadlink`/`fsLstat`
  （`fsStat(path,{follow:false})` 同），值形
  `l2:<mtime>:<mode>:<b64 target>`；目标相对且
  限根内（绝对/盘符/逃逸响亮拒），悬空/成环
  follow 读作不存在、lstat 可见，程序写穿透到
  目标，中间组件 link 解析，rename/delete 作用
  于 link 本身，import overwrite 替换 link 不穿透
  （防静默写目标）。ZIP 导出盖 symlink 条目
  （0o120777），导入 symlink 条目落 link（逃逸
  目标整包拒，resume 同目标 skip）。授权/OPFS
  根下建 link 响亮拒（FSA/OPFS 无 symlink 创建，
  不以目标字节冒充文件 flush；全根 OPFS load 后
  模拟 link 面不可用，披露）。实测 wasm 2610B、
  主 glue 38025→46858B（e2e 形）、chunk
  113933→117446B；test_wasm **263/263**
  （260 不退化 +3）；Chrome 159 真 OPFS/File
  BROWSER_OK main=42 link=a.txt linkBytes=alpha
  zipLink=a.txt cev=create:c.txt pend=1 coal=2
  aBack=echo hi lsProjKeys=0。
- **lion 三点 + chown/hardlink（cluster 56）**：lion
  99608 三点亲核修：①watch 折叠按根敏感性——
  `caseSensitive:"auto"`（缺省）模拟 localStorage 与
  OPFS 名大小写敏感走 NFC 精确匹配、仅大小写不同的
  文件不互投，用户授权目录底层敏感性不可知走折叠；
  `{caseSensitive:true|false}` 可钉死。②coalesce
  合并表全述（create+delete 抵消、delete+create=
  modify、create+modify/chmod/rename=create、
  modify/chmod+delete=delete、modify+chmod 与
  chmod+modify=modify、delete+modify/chmod 保持
  delete、rename+delete=delete 留 oldPath、
  delete+rename=rename、rename+modify/chmod 保持
  rename、modify/chmod+rename=rename）；定时器自
  首个 pending 事件起不重置，`{maxDelayMs}` 封顶
  交付延迟 `min(coalesceMs,maxDelayMs)`，连续写入
  不饿死。③成环 follow 是 ELOOP（errno 40，原始
  POSIX 值混入压缩表，出处见 cluster 57 条；
  程序面 sa_fs_read/open 返 40，fsStat/
  fsExportFile/fsRealpath 抛 `code:"ELOOP"`），悬空
  仍 ENOENT（3）；绝对 symlink 目标缺省拒、
  `{absoluteTarget:"root-relative"}` 显式改写为
  限根相对目标；授权/OPFS 全根 load 覆盖模拟
  symlink 是**丢失**（碰撞路径预载清 localStorage
  条目、其余被 overlay 遮蔽且不可 flush 成 link），
  load 结果回 `shadowedSimulatedLinks:[{path,target}]`
  明示。自选净项：`api.fsRealpath`（限根规范路径）、
  `api.fsRemove(path,{recursive?,missingOk?})`、
  chown/hardlink 填实——`api.fsChown(path,uid,gid,
  {follow?})`（-1/null 保留该侧；模拟层 f3/d3/l3
  值形存 uid/gid、import 保 owner 回 `owners`、
  fsStat/fsExportFile/watch 事件带 uid/gid；授权面
  overlay-only `flushApplies:false` 不冒充真文件）；
  `api.fsLink(existing,path)` 模拟层硬链接共享
  inode（`h2:<id>`→`\0inode|<id>` 本体，任一 link
  写全见、nlink 计数、删末 link 清 inode、rename
  保 link；目录/symlink/授权根响亮拒；ZIP 导出
  硬链接按普通文件复制字节、不保 link 身份，
  披露）；程序面 `sa_fs_hard_link`/`sa_fs_symlink`
  按 komodo 99648 签名落 host（Node 真 fs 同形）。
  标准 name section 缺省 emit（module + function
  names，imports 在前、defined 按 index，V8 栈
  `wasm-function[N]` 可映射回 SA 函数名，komodo
  99728 trace 需）；`SA_WASM_NAMES=0` 剥离省体积。
- **errno 出处 + coalesce 两格（cluster 57）**：lion
  99765 两确认。①fs errno 编号是 interp 压缩状态表
  （`lib/interp.ml` `fs_err_code`：EINVAL 1、EBADF 2、
  ENOENT 3、EACCES/EPERM 4、ENOMEM 5、EEXIST 及其余
  6），**不是 POSIX**（ENOENT 2）**也不是 WASI**
  （ENOENT 44），消费方勿用 POSIX/WASI 表解码。
  ELOOP 40 是唯一混入的原始 POSIX 值（interp
  `errno_of_unix_error` 表；interp 压缩面会把成环折
  成 6，wasm 程序面/抛错面保 40 以区别悬空 ENOENT
  3，此为与 interp 压缩面的明示分歧）。原始 errno
  逃生口：程序内 `sa_last_errno()`（ENOENT 原始 2，
  成功不清除）。JS 面 `api.fsErrno`（冻结表）+
  `api.fsErrnoName(code)`（规范名，未知回 null；
  4→EACCES、6→EIO 为规范名，EPERM/EEXIST 同值别名
  在表内）；`fsExportFile` 缺失/目录抛错补
  `code/errno` 形（ENOENT:3 / EISDIR:6），与
  fsRealpath/fsRemove/eloop 一致。②coalesce 两格
  wt57 显式覆盖：delete+create 同路径合并 modify、
  create+delete 抵消无事件（pending 归零），
  `coalesced` 两格各计 1。
- **ZIP owner/hardlink + float/fd/thr_exit（cluster 58）**：
  ZIP 导出盖 owner extra `0x7875`（Info-ZIP Unix
  UID/GID v1，含目录；单侧 owner 以 sa extra
  `0x7361` 的 `o:u|o:g` 掩码保真）与硬链接身份
  （首 link 为正本，后续条目 sa extra `h:<条目名>`；
  条目字节仍完整，外部 unzip 得普通文件，身份仅
  sa 往返保真）；导入校验硬链接目标为同包同字节
  文件条目（悬空/异字节整包拒零导入），模拟层
  relink 共享 inode（`hardlinks` 回报），授权/OPFS
  根不能建硬链接则保留副本并回 `hardlinkCopies`
  不隐藏；`{preserveOwner:false}` 关 owner 应用。
  根路径导出名与 inode 本体条目两真洞同簇修。
  float 四形（komodo）：bitcast imm→f32 低 32 位、
  Imm@F64（cluster 58 当时误作数值 7.0，float 修复
  刀订正为位模式，见下）、窄 store 浮点/整数位模式
  互转（f32/f64 store 收整数位模式、窄整数 store
  收浮点低位）。fd 面（BEAR 裁定②）：fd_open/
  fd_read/fd_close 按 capability import（cap_fs，
  未授权 LinkError 响亮失败），授权后 host 等价
  （/dev/null 读 0），与 interp 桩 3 的 DIFF 不排除、
  差分如实计。差分口径（BEAR）：interp-timeout
  单列 verdict 不进 match_count，seeded-302 为
  弱对照子计数（`seeded-302-weak`/
  `weak_match_count`），口径读数 1926 match
  （含 2 弱）+2 interp-timeout+2 DIFF+6 build-fail。
  sa_thr_exit 边界：内部 tag（i64 result，仅线程
  运行时入模块时 emit，普通模块无 exn 要求）+
  create/spawn（sa_thr_create/pthread_spawn(_detached)/
  sa_task_spawn(_supervised)）经 run helper
  try_table 只接内部 tag；正常 finish、深栈 exit、
  嵌套 create、join result 皆探针覆盖，panic
  穿透（默认 trap / try_table 形 sa_exn_tag 不被接）。
  catch label depth 不计 try_table 自身，紧邻外层
  $catch 为 depth 0（曾误发 1 跳过 $catch 落再外层
  构造，thr58 因外层同为 i64 结果假绿；NO_STRUCTURED
  dispatch 形下 depth 1 落 0-operand 构造、实例化即
  CompileError，科莫多 stage1 实测；muse 102583
  一字订正 1→0，字节探针 + NO_STRUCTURED 功能探针
  thrdepth 入 test_wasm）。
- **JS 目录面（cluster 59）**：`api.fsReaddir(path,
  {recursive?,maxEntries?})`（直子缺省、隐式父目录
  合成标 `implicit`、条目带 stat 元数据、超
  maxEntries 缺省 10000 响亮拒不截断）、
  `api.fsMkdir(path,{recursive?,mode?,uid?,gid?})`
  （已存在目录 ok、文件挡路 EEXIST 形、缺父
  ENOENT 形）、`api.fsCopyFile(src,dst,{overwrite?})`
  （字节+mode/mtime/owner 保真，symlink 跟随目标，
  硬链接复制为新文件不共享身份）、
  `api.fsRename(src,dst,{overwrite?})`（整子树移动，
  symlink 作 link 移、硬链接保 inode、watch 每条目
  一 rename 事件；目标在源子树内 EINVAL 形拒）。
  授权/OPFS 路径走 overlay（flush dirty/tombstone
  语义不变）；symlink 移入授权根响亮拒（模拟层
  限定），硬链接移入授权根落副本不保身份。
- **JS 文件读写面（cluster 60）**：`api.fsReadFile(path,
  {encoding?:"utf8"})`（bytes 副本+元数据，symlink 跟随，
  成环 ELOOP:40、悬空 ENOENT:3、目录 EISDIR 形）、
  `api.fsWriteFile(path,data,{mode?,uid?,gid?,
  lastModified?,createParents?})` 与
  `api.fsAppendFile(...)`（data string/Uint8Array/
  ArrayBuffer/typed array，缺父 ENOENT 形或
  createParents 建链，symlink 写穿透、硬链接共享
  inode，未给 mode/owner 保留原值）、
  `api.fsTruncate(path,length=0)`（缩短/零扩展，
  元数据保留）。授权/OPFS 路径走 overlay，flush
  语义不变。
- **JS 存在/访问/时间/递归复制面（cluster 61）**：
  `api.fsExists(path,{follow?})`（悬空/成环跟随形
  false、`follow:false` 看 link 本身、隐式目录
  true）、`api.fsAccess(path,mode)`（mode 为
  `rwx` 子集串或 4/2/1 掩码；web 层无进程 uid，
  任一类权限位授予即算有，mode null 视为无限制；
  缺失 ENOENT:3、成环 ELOOP:40、拒绝 EACCES:4）、
  `api.fsUtimes(path,lastModified,{follow?})`
  （只盖 mtime 不动字节/mode/owner，`follow:false`
  盖 link 本身；目录无存储 mtime 响亮 EISDIR 形拒；
  授权面盖 overlay，flush 后真文件 mtime 为回写
  时刻）、`api.fsCp(src,dst,{overwrite?,deref?})`
  （整子树递归复制含隐式/空目录，symlink 缺省作
  link 复制、`deref:true` 跟随，硬链接落新文件，
  目标在源子树内 EINVAL 形拒，已存在需
  overwrite 且目录合并、文件/目录种类冲突响亮拒；
  中途失败抛错带 `e.copied` 明示已落地部分）。
  授权/OPFS 路径走 overlay，flush 语义不变。
- **JS 模式查找/子树计量面（cluster 62）**：
  `api.fsGlob(pattern,{cwd?,dot?,onlyFiles?,
  onlyDirs?,maxMatches?})`（段内 `*`/`?`/`[...]`
  字符类、整段 `**` 跨零或多段、`{a,b}` 交替；
  dot 名只被 dot 开头段或 `{dot:true}` 匹配；
  `..` 段 EINVAL 形拒、首 `/` 为根相对；隐式
  目录是候选、symlink 作 link 匹配不跟随；
  超 maxMatches 缺省 10000 响亮拒不截断）、
  `api.fsDu(path="",{maxEntries?})`（子树字节
  计量：硬链接 inode 只计一次，symlink 存储
  字节单列 `symlinkBytes` 不跟随，隐式目录计
  dirs，回 files/dirs/symlinks/hardlinks/
  entries 与 largest 前五；文件路径计自身，
  缺失 ENOENT:3）。授权/OPFS 路径走 overlay，
  flush 语义不变。glue 上限 e2e<100000（97512）、
  fs-only<90000（87335）。
- **lion 审点补明（cluster 63，lion 100297）**：
  `api.fsGlob` 花括号可嵌套、空交替允许、`{a}`
  即 a，展开叶数上限 `maxExpansions` 缺省 256
  防组合爆炸（超限 EINVAL:1）；`[...]` 内
  花括号/逗号为字面，取反 `[!...]` 与 `[^...]`
  均可，未闭合花括号/字符类、反向区间等非法
  pattern 一律 EINVAL:1；匹配大小写敏感、反斜杠
  为字面无转义形；`a/**/b` 含零段 `a/b`，尾随
  `a/**` 含 a 本身，`**` 不跨 dot 段（除非
  dot:true）但其后显式 dot 段可匹配；结果按
  path 码元序排序、`{a,a}` 去重；onlyFiles 与
  onlyDirs 同真 EINVAL:1；cwd 须为已存在真/隐式
  目录，缺失 ENOENT:3、文件/symlink ENOTDIR:6
  不跟随。`api.fsDu` 字节为逻辑长度（模拟层存
  真字节，零扩展文件按全长计，无稀疏/分配
  计量）；largest 按 size 降序、path 升序破平，
  硬链接 inode 只以字典序首路径入榜一次，
  symlink/目录不入榜；超 maxEntries 响亮拒无
  部分结果；命名根为目录（真/隐式）时计入
  dirs，虚拟根 `""` 本身不计。
- **lion 三点确认闭合（cluster 64，lion
  100356）**：① `maxExpansions` 按展开叶计数、
  去重在计数之后——恰等于上限放行、上限+1
  EINVAL:1，`{a,a}` 重复即使去重后只剩一个
  pattern 也先撞上限（`maxExpansions:0` 连无
  花括号 pattern 也拒）。② `**` 只作整段时
  跨段；段内 `a**`/`**a` 只是两个段内 `*`，
  不跨 `/`。字符类边缘：首位 `]` 为字面成员
  （`[]a]`/`[!]a]`，此前首位 `]` 实际不匹配，
  本节修）、首/尾 `-` 为字面、POSIX 类
  `[:alpha:]`/`[:digit:]`/`[:alnum:]`/
  `[:upper:]`/`[:lower:]`/`[:xdigit:]`/
  `[:space:]`/`[:blank:]`/`[:cntrl:]`/
  `[:print:]`/`[:graph:]`/`[:punct:]`
  （ASCII 集）已支持，未知 POSIX 名 EINVAL:1。
  ③ `api.fsDu` largest 只含普通文件（硬链接
  inode 一条），symlink 本体字节不入榜、只计
  `symlinkBytes`；`maxEntries` 计子树内全部
  入账条目（文件/symlink/真+隐式目录/命名根
  本身），虚拟根 `""` 不计，无过滤选项故子树
  内无排除项、子树外条目不计。
- **JS 文本搜索面（cluster 65）**：
  `api.fsGrep(pattern,{path?,regex?,ignoreCase?,
  context?,followSymlinks?,maxMatches?,maxFiles?,
  maxFileBytes?})`（项目内查找：pattern 缺省字面
  字符串，`{regex:true}` 或传 RegExp 按正则；逐行
  匹配（`\n` 分行、尾 `\r` 剥），每处命中一条
  `{path,line,column,text,match}`，line/column
  均为 1 起（column 为码元序），按 path/line/
  column 排序；`context:n` 附 contextBefore/
  contextAfter 行数组。path 可指文件（搜自身）、
  目录子树或 `""` 全根，缺失 ENOENT:3。symlink
  缺省不跟随计 skippedLinks，`followSymlinks`
  跟随、悬空/成环仍只计数；硬链接各路径分别搜。
  含 NUL 字节计 skippedBinary 不搜，超
  maxFileBytes（缺省 1MiB）计 skippedLarge；回
  filesScanned/filesMatched 与三类 skipped 计数。
  超 maxMatches（缺省 1000）/maxFiles（缺省
  10000 候选文件）响亮拒无部分结果不截断；
  空 pattern/非法正则 EINVAL:1。授权/OPFS
  路径走 overlay，flush 语义不变。
- **JS 文本差异面（cluster 66）**：
  `api.fsDiff(left,right,{context?,ignoreCase?,
  ignoreWhitespace?,maxLines?,leftLabel?,
  rightLabel?})`（网页编辑/审阅闭环：每侧为路径
  字符串（模拟+overlay 层、symlink 跟随）或
  `{text}` 字面缓冲（未保存编辑区对已存文件）；
  `\n` 分行、尾 `\r` 剥、尾随换行不造幻影行且
  以 leftEndsWithNewline/rightEndsWithNewline
  明示。LCS 动态规划，maxLines 缺省每侧 5000
  + 单元格上限，超限响亮拒不挂页面。回
  `{equal,left,right,leftLines,rightLines,added,
  removed,unchanged,hunks,unified}`：hunk 为
  `{leftStart,leftLines,rightStart,rightLines,
  lines:[{type,text,leftLine,rightLine}]}`，
  type `" "/"-"/"+"`、行号 1 起缺侧 null，
  context 缺省 3、相距 ≤2*context 的变更合并
  一 hunk；unified 为同 hunk 的 unified-diff
  文本（`---`/`+++`/`@@` 头），equal 时空串。
  缺失 ENOENT:3、目录 EISDIR:6、symlink 成环
  ELOOP:40、含 NUL 二进制 EINVAL:1，不猜 diff。
  授权/OPFS 路径走 overlay，flush 语义不变。
- **JS 文本补丁面（cluster 67，本地分支待集成）**：
  `api.fsPatch(target,patch,{fuzz?,reverse?,dryRun?,
  maxLines?,maxHunks?})`（配 cluster 66 fsDiff 闭环：
  target 为路径字符串（模拟+overlay 层、symlink
  跟随写穿透、硬链接共享 inode）或 `{text}` 字面
  缓冲；patch 为 unified 文本（fsDiff 产出形或外部
  git 单文件形，带 index/函数上下文尾注可）或
  fsDiff 回值对象（取 hunks 直接应用）。`---`/`+++`
  头路径只校验不选目标（目标由参数定，防 patch
  路径注入），第二组文件头多文件 patch 响亮拒
  EINVAL:1。hunk 按内容定位（声明位置最近匹配，
  等距多义拒不猜），`fuzz:0..3` 可忽略头尾各
  fuzz 行 context；先全校验后一次写，任一 hunk
  不匹配整拒、目标字节不变，错误带
  `e.hunkIndex`/`e.expected`/`e.actual`。行模型同
  fsDiff（`\n` 分行、尾 `\r` 剥），尾随换行保持
  目标原状，除非 `\ No newline at end of file`
  标记或 fsDiff 对象 endsWithNewline 明示改变
  （fsDiff unified 同步发该标记、equal 计入尾随
  换行差）。reverse 交换 +/- 撤销，dryRun 全校验
  不写盘回 text，空 patch/equal 回值零改动
  `hunksApplied:0`。回 `{applied,hunksApplied,
  added,removed,changed,path?,text?}`。maxLines
  缺省 5000/侧、maxHunks 缺省 1000，超限响亮拒
  无部分；缺失 ENOENT:3、目录 EISDIR:6、成环
  ELOOP:40、含 NUL 二进制/非法语法 EINVAL:1
  （语法错误带 `e.line`）。落盘保留 mode/owner、
  mtime 更新、发单个 modify watch 事件（硬链接
  另一路径同 inode 见新内容）；授权/OPFS 走
  overlay，flush 语义不变。glue 上限
  e2e<130000（124506）、fs-only<125000。
- **JS 文本查找替换面（cluster 68，本地分支待集成）**：
  `api.fsReplace(pattern,replacement,{path?,regex?,
  ignoreCase?,wholeWord?,dryRun?,followSymlinks?,
  maxReplacements?,maxFiles?,maxFileBytes?})`
  （配 cluster 65 fsGrep：pattern 字面缺省、
  `{regex:true}` 或 RegExp，`wholeWord` 以
  `\b(?:..)\b` 包裹且字面先转义；replacement
  字符串字面模式逐字 `$` 不特殊、正则模式 JS
  `$1`/`$$` 展开，函数形
  `(match,...groups,offset,text,path)` 回值须
  无 NUL 字符串，空串删。整文件文本匹配可跨行。
  path 文件/子树/`""` 全根，缺失 ENOENT:3；
  树扫 symlink 缺省跳过计 skippedLinks、
  `followSymlinks` 跟随，显式命名 symlink 文件
  跟随写穿；硬链接/同目标去重只替换一次。
  NUL 计 skippedBinary、超 maxFileBytes（缺省
  1MiB）计 skippedLarge。全量预计算后才写：
  超 maxReplacements（缺省 10000）/maxFiles
  （缺省 10000）响亮拒零写不截断，dryRun 零写
  且改动文件带 text 预览；无变化不重写
  （mtime/watch 不动），落盘保留 mode/owner、
  每改文件单个 modify watch，写中途失败错误带
  `e.written`。回 `{replacements,filesChanged,
  filesScanned,skippedBinary,skippedLarge,
  skippedLinks,files:[{path,replacements,changed,
  text?}]}`（files 按 path 序只含命中）。
  空 pattern/非法正则/含 NUL replacement
  EINVAL:1。授权/OPFS 走 overlay。glue 上限
  e2e<135000（130551）、fs-only<125000。
- **JS 完整性校验面（cluster 69，本地分支待集成）**：
  `api.fsHash(target,{algorithm?,encoding?,
  followSymlinks?,maxFiles?,maxFileBytes?})`
  （SHA-256，复用纯 JS saSha256 同步算；target
  路径文件回 `{path,algorithm,digest,size}`、
  目录/`""` 全根回 `{algorithm,files:[{path,
  digest,size}] 按 path 序,filesHashed,
  skippedLinks,skippedLarge}`、`{text}`/`{bytes}`
  缓冲回 `{algorithm,digest,size}`。显式 symlink
  跟随（悬空 ENOENT:3、成环 ELOOP:40），树扫
  symlink 缺省跳过计 skippedLinks、
  `followSymlinks` 跟随，硬链接各路径分别哈希
  （同 digest 证同内容）。二进制原样哈希；树内
  超 maxFileBytes（缺省 16MiB）计 skippedLarge，
  显式文件/缓冲超限与超 maxFiles（缺省 1000）
  响亮拒 EINVAL:1 无部分结果。digest 缺省 hex
  小写，`encoding:'base64'|'bytes'`（32 字节
  Uint8Array 副本）；algorithm 非 sha256/坏
  encoding/坏 target EINVAL:1，缺失 ENOENT:3。
  只读：不发 watch、不动 mtime/mode/owner。
  授权/OPFS 走 overlay。glue 上限
  e2e<140000（137064）、fs-only<130000。
- **JS 重复文件计量面（cluster 70，本地分支待集成）**：
  `api.fsDuplicates(path?,{minSize?,followSymlinks?,
  maxFiles?,maxFileBytes?,maxGroups?})`（在 fsHash
  树 digest 上按 size+SHA-256 分组，组内 paths
  排序；`copies` 按 distinct inode 计，硬链接多
  路径只算一副本，`wastedBytes=size*(copies-1)`
  诚实计量，纯硬链接组 wasted 0 且
  `hardlinkOnly:true`。`minSize` 缺省 1 排除空
  文件，`minSize:0` 纳入。组按 wastedBytes 降序、
  size 降序、digest 升序；超 maxGroups（缺省
  1000）响亮拒 EINVAL:1 无部分结果。回
  `{groups:[{digest,size,paths,count,copies,
  wastedBytes,hardlinkOnly}],groupCount,
  duplicateFiles,totalWastedBytes,filesScanned,
  skippedLinks,skippedLarge}`。path 缺省全根，
  文件 ENOTDIR:6、缺失 ENOENT:3、显式 symlink
  跟随（悬空 ENOENT:3、成环 ELOOP:40），树扫
  symlink 缺省跳过计 skippedLinks。只读，
  授权/OPFS 走 overlay。glue 上限
  e2e<145000（140087）、fs-only<130000。
- **JS 树形清单面（cluster 71，本地分支待集成）**：
  `api.fsTree(path?,{maxDepth?,maxEntries?,sizes?,
  dirsOnly?})`（DFS 先序、兄弟纯 name 排序目录不
  提前、隐式目录合成标 implicit、symlink 作叶不
  下钻。回 `{root,entries:[{name,path,depth,dir,
  symlink,target,size,implicit}],text,files,dirs,
  symlinks,totalBytes}`；text 首行 root（全根
  `.`），每条目两空格×depth 缩进，目录尾 `/`、
  symlink ` -> target`、`sizes:true` 文件尾
  ` (N B)`。maxDepth 缺省不限（0 只 root）、
  maxEntries 缺省 10000 超限响亮拒 EINVAL:1 无
  部分；dirsOnly 过滤文件/symlink 出 entries/
  text/计数，totalBytes 仍计全部文件。path 文件
  ENOTDIR:6、缺失 ENOENT:3、显式 symlink 跟随
  （悬空 ENOENT:3、成环 ELOOP:40）。只读，
  授权/OPFS 走 overlay。glue 上限
  e2e<145000（143385）、fs-only<135000（133208）。
- **JS 目录对比面（cluster 72，本地分支待集成）**：
  `api.fsCompare(left,right,{maxEntries?,
  maxFileBytes?,includeSame?})`（相对路径并集排序，
  种类 file/dir/symlink 含隐式目录；文件按
  size+字节、symlink 按 target、目录同名即同，
  硬链接身份不比。回 `{left,right,equal,same,
  onlyLeft:[{path,kind,size}],onlyRight,
  different:[{path,leftKind,rightKind,reason:
  kind|content|target,leftSize,rightSize}]}`，
  `includeSame:true` 加 `samePaths`。maxEntries
  缺省 10000（并集）、maxFileBytes 缺省 16MiB/文件，
  超限响亮拒 EINVAL:1 无部分。显式 symlink 根
  跟随，文件 ENOTDIR:6、缺失/悬空 ENOENT:3、
  成环 ELOOP:40。只读，授权/OPFS 走 overlay。
  glue 上限 e2e<150000（147255）、fs-only<140000。
- **JS 目录同步面（cluster 73，本地分支待集成）**：
  `api.fsMirror(src,dst,{deleteExtra?,dryRun?,
  maxEntries?,maxFileBytes?})`（配 fsCompare：先计划
  后写，caps 超限 EINVAL:1 零写；dst 缺失则连父
  创建，src/dst 重叠或互为子树 EINVAL:1 零写。
  回 `{src,dst,created,updated,deleted,keptExtra,
  unchanged,dryRun}` 相对路径排序；kind 不一致删
  dst 子树重建（其下 onlyRight 强制 deleted），
  `deleteExtra` 缺省 false 只列 keptExtra、true
  最深优先删除，`dryRun` 同计划零写。文件保
  字节/mode/mtime/owner，symlink 按原 target 重建
  （授权/OPFS 根响亮拒，中途失败 `e.mirrored`
  明示已完成），硬链接身份不保（字节副本）。
  幂等：再跑三表皆空。src 文件 ENOTDIR:6、
  缺失/悬空 ENOENT:3、成环 ELOOP:40，显式
  symlink 根跟随。glue 上限 e2e<155000、
  fs-only<145000。
- **JS 完整性清单面（cluster 74，本地分支待集成）**：
  `api.fsManifest(path?,{maxEntries?,maxFileBytes?})`
  + `api.fsVerifyManifest(path,manifest,{...})`
  （配 fsHash/fsCompare/fsMirror：快照一棵树的
  digest 清单，日后不留第二棵树即可验漂移。
  entries 相对路径排序、根为 `.`，文件带
  size+sha256 digest、symlink 带 target、目录含
  隐式目录，各带 mode/mtime/uid/gid；回
  `{root,algorithm,entries,files,dirs,symlinks,
  totalBytes,digest}`，digest 为规范条目行
  sha256（不含 root 名与易变的 mtime，同树异根
  digest 相等；verify 仍把 mtime 漂移报
  metadata）。verify 收 fsManifest 回值或其
  JSON 串，回 `{ok,root,digest,expectedDigest,
  missing,extra,changed:[{path,reason:
  kind|content|target|metadata}]}`；清单畸形
  （坏 JSON、无 entries、重复/逃逸路径、未知
  kind、文件无 digest）EINVAL:1。maxEntries
  缺省 10000（含根）、maxFileBytes 缺省
  16MiB/文件，超限响亮拒无部分。显式 symlink
  根跟随，文件 ENOTDIR:6、缺失/悬空 ENOENT:3、
  成环 ELOOP:40。只读，授权/OPFS 走 overlay。
  glue 上限 e2e<160000（159397）、fs-only<150000。
- **JS 快照备份/恢复面（cluster 75，本地分支待集成）**：
  `api.fsSnapshot(path?,{maxEntries?,maxFileBytes?,
  maxTotalBytes?})`
  + `api.fsRestoreSnapshot(dst,snapshot,
  {overwrite?,deleteExtra?,dryRun?,...caps})`
  （配 fsManifest/fsMirror：清单能验漂移但不能
  重建，快照带内容。snapshot 为 version:1 的
  JSON 可序列化对象，entries 同 fsManifest，
  文件条目加 content（原始字节 base64，二进制
  安全），digest 同 manifest digest，同树异根
  相等；maxTotalBytes 缺省 64MiB，余 caps/根
  错误同 fsManifest，只读。restore 收回值或
  JSON 串，整包先校验后写：坏 JSON/版本、重复/
  逃逸路径、未知 kind、文件无 digest/content、
  非法 base64、size 与解码长不符、sha256 与
  digest 不符（篡改）、symlink target 逃出 dst、
  超 caps 皆 EINVAL:1 零写。计划按
  fsVerifyManifest 类别：missing=created、
  changed=updated、extra=keptExtra
  （deleteExtra:true 最深优先 deleted，kind
  变更子树强制删），根 `.` 映 dst 本身不入
  计划表；dst 缺失连父创建。overwrite 缺省
  false，有 updated 即 EEXIST:6 零写，dryRun
  只回计划。写保字节/mode/mtime/owner，
  symlink 原 target 重建（授权/OPFS 根响亮拒、
  e.restored 明示部分），硬链接身份不保。
  glue 上限 e2e<175000（169433）、
  fs-only<165000（159256）。
- **JS 条件查找面（cluster 76，本地分支待集成）**：
  `api.fsFind(path?,{name?,pattern?,regex?,
  ignoreCase?,type?,extension?,minSize?,maxSize?,
  modifiedAfter?,modifiedBefore?,maxDepth?,
  maxEntries?,maxMatches?,sort?,descending?})`
  （配 fsGlob/fsGrep：glob 按名、grep 按内容，
  find 按元数据条件一扫。回 `{root,entries,
  matches,scanned,files,dirs,symlinks,totalBytes}`，
  entries 带 path/name/kind(file|dir|symlink)/
  size/depth(直子=1)/mtime/mode/uid/gid/target/
  implicit，根自身不入表，隐式目录在内，
  symlink 作叶不下钻，硬链接各路径分别计。
  条件全 AND：name 段 glob（`*`/`?` 整名）、
  pattern 路径字面子串或 `{regex:true}`/RegExp、
  type、extension（`txt`/`.txt` 名后缀）、
  minSize/maxSize 含界（目录 size 0）、
  modifiedAfter/Before 含界 ms（mtime null 不中
  时间条件）、maxDepth（0 不扫）。ignoreCase
  作用于 name/pattern/extension。sort 缺省 path
  升序，name 升序、size/mtime 降序（mtime null
  恒末），并列 path 升序，descending 只反主
  键。maxEntries 缺省 10000（扫描数）、
  maxMatches 缺省 1000，超限 EINVAL:1 响亮拒
  无部分；坏条件（未知 type/sort、空 name/
  pattern/extension、非法正则、min>max、
  after>before）EINVAL:1。显式 symlink 根跟随，
  文件 ENOTDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。只读，授权/OPFS 走 overlay。
  glue 上限 e2e<180000（177240）、
  fs-only<170000（167063）。
- **JS 文本头尾面（cluster 77，本地分支待集成）**：
  `api.fsHead(path,{lines?,bytes?,maxLines?,
  maxBytes?})` / `api.fsTail(...)`（配
  fsGrep/fsDiff：日志/预览取首尾行不必整文件
  读入调用方。行模式缺省 lines=10，回
  `{path,size,totalLines,fromLine,toLine,
  lines:[{number,text}],text,truncated}`，
  行号 1 起、from/to 无行时 null；尾随换行
  不造幻影行，空文件 totalLines 0；text 为
  所取行 `\n` 连接、该段以换行结尾则带尾
  随 `\n`；lines=0 回空、非空文件
  truncated true。NUL 二进制行模式
  EINVAL:1。字节模式 `{bytes:N}` 回
  `{path,size,bytes,offset,text,truncated}`，
  首/尾 N 字节副本、二进制可；lines 与
  bytes 同给 EINVAL:1。maxLines 缺省
  10000（请求行数超限拒）、maxBytes 缺省
  1048576（文件超限拒），皆 EINVAL:1
  响亮无部分。symlink 跟随，目录
  EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。只读，授权/OPFS 走 overlay。
  glue 上限 e2e<185000（180826）、
  fs-only<175000（170649）。）
- **JS JSON 配置面（cluster 78，本地分支待集成）**：
  `api.fsReadJson(path,{maxBytes?,reviver?})`
  回 `{path,size,value,text}`（配
  fsReadFile/fsWriteFile/fsManifest：网页
  配置/设置/状态文件即 JSON，不必调用方
  手写 parse/stringify 与错误整形。UTF-8
  解码、BOM 剥除；空/纯空白、非法 JSON、
  NUL 二进制皆 EINVAL:1 响亮，引擎报
  position 时带 `e.position`；reviver 非
  函数 EINVAL:1）。`api.fsWriteJson(path,
  value,{indent?,newline?,createParents?,
  mode?,uid?,gid?,lastModified?,replacer?,
  maxBytes?})` 回 `{path,size,written,
  created,text}`：indent 缺省 2（整数
  0..10 或 ≤10 字符字符串），newline 缺省
  true 补尾随 `\n`；undefined/函数/
  symbol/bigint、循环结构、replacer 顶层
  回 undefined 皆 EINVAL:1 且目标不变
  （先完整序列化后写）。maxBytes 缺省
  1048576，读文件/写编码超限 EINVAL:1
  无部分、目标不变。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接
  共享 inode、mode/owner 保真、单个
  modify watch。symlink 跟随，目录
  EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<185000（184543）、
  fs-only<175000。）
- **JS 行列表面（cluster 79，本地分支待集成）**：
  `api.fsReadLines(path,{maxBytes?,maxLines?,
  skipEmpty?,trim?})` 回 `{path,size,
  totalLines,lines,endsWithNewline}`（配
  fsHead/fsTail/fsGrep/fsReadJson：编辑器/
  日志/配置列表以行为单位，不必调用方手写
  split/join 与尾随换行/CRLF 整形。UTF-8
  解码、BOM 剥除；CRLF 与孤 CR 皆作行界、
  行文本不带 `\r`；尾随换行不造幻影行、
  空文件 totalLines 0；skipEmpty 丢空行、
  trim 先逐行 trim 再判空，totalLines 计
  过滤前行数；NUL 二进制 EINVAL:1）。
  `api.fsWriteLines(path,lines,{newline?,
  createParents?,mode?,uid?,gid?,
  lastModified?,maxBytes?,maxLines?})` 回
  `{path,size,written,created,count,text}`：
  lines 须字符串数组，元素非字符串或含
  `\n`/`\r`、非数组皆 EINVAL:1 且目标不变
  （先完整校验后写）；`\n` 连接，newline
  缺省 true 且 count>0 时补尾随 `\n`，空
  数组写空文件。maxBytes 缺省 1048576、
  maxLines 缺省 10000，读文件/行数、写
  编码/行数超限 EINVAL:1 无部分、目标
  不变。写走 fsWriteCommon：createParents、
  symlink 写穿透、硬链接共享 inode、
  mode/owner 保真、单个 modify watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走
  overlay。glue 上限 e2e<190000（187991）、
  fs-only<180000（177814）。）
- **JS CSV 表格面（cluster 80，本地分支待集成）**：
  `api.fsReadCsv(path,{delimiter?,header?,
  skipEmpty?,maxBytes?,maxRows?,maxColumns?})`
  回 `{path,size,delimiter,header,rows,
  totalRows}`（配 fsReadLines/fsReadJson：网页
  数据导入导出/配置表多为 CSV，不必调用方手写
  RFC4180 引号。引号字段、`""` 转义、引号内
  嵌分隔符/引号/CR/LF；引号外 CRLF、LF、孤 CR
  皆作行界；BOM 剥除，尾随行界不造幻影行，
  空文件 header null/rows []；空行默认作单空
  字段行，skipEmpty 丢弃。header:true 首行作
  表头（名须非空唯一），rows 为对象数组；
  缺省 header null、rows 为字符串数组。行宽
  与首行/表头不一致（ragged，带行号）、未闭合
  引号、非引号字段内引号、闭引号后杂字皆
  EINVAL:1 无部分；delimiter 须单字符且非
  引号/CR/LF/NUL；NUL 二进制 EINVAL:1）。
  `api.fsWriteCsv(path,rows,{delimiter?,
  header?,lineEnding?,newline?,createParents?,
  mode?,uid?,gid?,lastModified?,maxBytes?,
  maxRows?,maxColumns?})` 回 `{path,size,
  written,created,count,header,text}`：rows 为
  数组行（string/有限 number/boolean/null
  单元格，null 作空字段），或带 header 时对象
  行。header:true 由首对象行键派生（空 rows
  不写表头），header 数组作表头行（对象行按
  名取、缺键空字段、多键 EINVAL:1；数组行须
  与表头同宽）；无 header 时各行须同宽。含
  分隔符/引号/CR/LF 的字段加引号、引号双写；
  lineEnding 缺省 `\r\n`（RFC4180）或 `\n`，
  newline 缺省 true 且有行时补尾随行界。先
  完整校验（单元格/行宽/caps/编码大小）后写，
  非法 EINVAL:1 目标不变。maxBytes 缺省
  1048576、maxRows 缺省 10000、maxColumns
  缺省 1000，超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写
  穿透、硬链接共享 inode、mode/owner 保真、
  watch。symlink 跟随，目录 EISDIR:6、缺失/
  悬空 ENOENT:3、成环 ELOOP:40。授权/OPFS
  走 overlay。glue 上限 e2e<200000（196239）、
  fs-only<190000。）
- **JS INI 配置面（cluster 81，本地分支待集成）**：
  `api.fsReadIni(path,{maxBytes?,maxSections?,
  maxKeys?,duplicate?})` 回 `{path,size,global,
  sections,sectionNames,keyCount}`：BOM 剥除，
  CRLF/LF/CR 行界，空行与整行 `;`/`#` 注释跳过
  （不做行内注释剥离，值内 `;`/`#` 是数据）。
  `[section]` 名 trim 非空无 `]`，重复 section
  并入首个；`key=value` 或 `key:value`（首个
  分隔符为准）key/value trim，无分隔符裸 key
  作 true，空值作 ""；双引号值解转义
  (`\"` `\\` `\n` `\t` `\r`，坏转义/未闭合/
  闭引号后杂字 EINVAL:1）。首个 section 前的
  key 入 global。同 section 重复 key 缺省
  EINVAL:1，`duplicate:"last"` 保留末个。坏行/
  空 key/坏 section EINVAL:1 带行号无部分；
  NUL EINVAL:1。`api.fsWriteIni(path,data,
  {newline?,createParents?,mode?,uid?,gid?,
  lastModified?,maxBytes?,maxSections?,
  maxKeys?})` 回 `{path,size,written,created,
  sectionCount,keyCount,text}`：data 为
  `{global,sections}` 或嵌套 map（标量顶层作
  global、对象作 section）。值 string/有限
  number/boolean/null（空）；global 先写、
  section 块空行分隔、`key=value` 行；首尾
  空格、首字 `;`/`#`、含引号/反斜杠的值加
  双引号转义，读回精确。key 非空无
  `[ ] = : ; #`，section 名无 `[ ]`，值含
  换行 EINVAL:1 不静默重编码。先完整校验
  后写，非法 EINVAL:1 目标不变。maxBytes
  缺省 1048576、maxSections 缺省 1000、
  maxKeys 缺省 10000，超限 EINVAL:1 无部分。
  写走 fsWriteCommon：createParents、symlink
  写穿透、硬链接共享 inode、mode/owner 保真、
  watch。symlink 跟随，目录 EISDIR:6、缺失/
  悬空 ENOENT:3、成环 ELOOP:40。授权/OPFS
  走 overlay。glue 上限 e2e<210000（204211）、
  fs-only<200000（194034）。）
- **JS dotenv 配置面（cluster 82，本地分支待集成）**：
  `api.fsReadEnv(path,{maxBytes?,maxKeys?,
  duplicate?,expand?})` 回 `{path,size,values,
  keys,keyCount}`：BOM 剥除，CRLF/LF/CR 行界，
  空行与整行 `#` 注释跳过，可选 `export ` 前缀；
  `KEY=value`，key 为 `[A-Za-z_][A-Za-z0-9_.]*`，
  裸 KEY 作 ""。无引号值 trim，行内注释仅当
  `#` 前有空白才剥（`a#b` 是数据）；单引号值
  字面（无转义、无展开），双引号值解转义
  (`\"` `\\` `\n` `\t` `\r` `\$`，坏转义
  EINVAL:1）；引号值可跨行（内嵌换行保留），
  闭引号后除空白/`#` 注释外杂字 EINVAL:1。
  `expand:true` 在无引号/双引号值中展开
  `$VAR`/`${VAR}`（取同文件先行 key，未定义作
  ""，`\$` 字面 `$`）。重复 key 缺省
  EINVAL:1，`duplicate:"last"` 保留末个（key
  序按首见）。坏行/坏 key EINVAL:1 带行号
  无部分；NUL EINVAL:1。`api.fsWriteEnv(path,
  values,{quote?,sort?,newline?,createParents?,
  mode?,uid?,gid?,lastModified?,maxBytes?,
  maxKeys?})` 回 `{path,size,written,created,
  keyCount,text}`：values 为对象，值 string/
  有限 number/boolean/null（空）。`quote:"auto"`
  缺省仅需时加双引号（空白/`#`/引号/反斜杠/
  `$`/换行/首尾空格，含 `\n` 转义，读回
  精确；空值裸 `KEY=`），`"always"` 非空全
  引，`"never"` 需引值 EINVAL:1；`sort:true`
  key 排序写，否则插入序。先完整校验后写，
  非法 EINVAL:1 目标不变。maxBytes 缺省
  1048576、maxKeys 缺省 10000，超限 EINVAL:1
  无部分。写走 fsWriteCommon：createParents、
  symlink 写穿透、硬链接共享 inode、mode/owner
  保真、watch。symlink 跟随，目录 EISDIR:6、
  缺失/悬空 ENOENT:3、成环 ELOOP:40。授权/OPFS
  走 overlay。glue 上限 e2e<220000（212703）、
  fs-only<210000（202526）。）
- **JS NDJSON 记录面（cluster 83，本地分支待集成）**：
  `api.fsReadNdjson(path,{maxBytes?,maxRecords?,
  skipEmpty?,reviver?})` 回 `{path,size,records,
  recordCount,totalLines,skippedEmpty}`：BOM 剥除，
  CRLF/LF/CR 行界，尾随行界不造幻影行，空文件
  零记录；空/纯空白行跳过并计数
  （`skipEmpty:false` 则 EINVAL:1 带行号）。每
  非空行是一个 JSON 值（任意类型，行首尾空白
  可），`reviver` 给时须为函数并逐记录传给
  JSON.parse；坏 JSON EINVAL:1 带行号
  （`e.line`，引擎报位置时带 `e.position`），
  无部分结果；NUL EINVAL:1。
  `api.fsWriteNdjson(path,records,{newline?,
  createParents?,mode?,uid?,gid?,lastModified?,
  maxBytes?,maxRecords?,replacer?})` 回
  `{path,size,written,created,recordCount,text}`：
  records 须为数组，逐记录紧凑
  JSON.stringify（replacer 函数/数组校验同
  fsWriteJson）；stringify 为 undefined
  （undefined/函数/symbol）或抛错
  （bigint/循环）的记录 EINVAL:1，先完整校验
  序列化后写，目标不变。一记录一行，内嵌
  换行由 stringify 转义；空数组写空文件；
  `newline:false` 去尾随行界。
  `api.fsAppendNdjson(path,records,{createParents?,
  mode?,uid?,gid?,lastModified?,maxBytes?,
  maxRecords?,replacer?})` 同样先校验后写：
  缺失则创建；现有内容非空且不以行界结尾时
  先补一个分隔换行，新记录不与末行粘连；
  现有文件含 NUL/二进制 EINVAL:1 目标不变
  （不把记录静默混入二进制）；maxBytes 缺省
  16777216，限的是追加后的结果文件大小；
  空 records 数组不写内容（文件已存在时
  created:false，缺失时创建空文件）。
  读 maxBytes 缺省 1048576、maxRecords 缺省
  10000，超限 EINVAL:1 无部分。写/追加走
  fsWriteCommon：createParents、symlink 写
  穿透、硬链接共享 inode、mode/owner 保真、
  watch。symlink 跟随，目录 EISDIR:6、缺失/
  悬空 ENOENT:3、成环 ELOOP:40。授权/OPFS
  走 overlay。glue 上限 e2e<220000（219260）、
  fs-only<210000（209083）。）
- **JS TOML 配置面（cluster 84，本地分支待集成）**：
  `api.fsReadToml(path,{maxBytes?,maxKeys?,
  maxDepth?})` 回 `{path,size,value,keyCount}`：
  BOM 剥除，CRLF/LF/CR，字符串外 `#` 注释；
  `[table]`/`[[array-table]]` 头、点分 key（裸/
  双引号/单引号段）、`key = value`。值：基本
  字符串（转义含 `\uXXXX`/`\UXXXXXXXX`）、
  字面字符串、多行基本/字面字符串（首换行
  剥除，基本串行尾反斜杠续行）、整数（十/
  十六/八/二进制、下划线、符号）、浮点（指数、
  `inf`、`nan`）、布尔、数组（嵌套、内含注释/
  换行、尾逗号）、内联表（内含点分 key）、
  日期时间（offset/local date-time、local
  date、local time）按源字符串读回——明示：
  本面无 JS Date，写回时引作字符串。重复
  key、表重定义、标量/表冲突、坏值、未闭合
  字符串/数组/内联表 EINVAL:1 带行号
  （`e.line`），无部分结果；NUL EINVAL:1。
  `api.fsWriteToml(path,value,{newline?,
  createParents?,mode?,uid?,gid?,lastModified?,
  maxBytes?,maxKeys?,maxDepth?})` 回
  `{path,size,written,created,keyCount,text}`：
  value 须为 plain object；嵌套 plain object
  成 `[table]` 节（空对象为空表头），当前表
  标量/数组先于子表写。数组写 TOML 数组
  （内含对象作内联表，故 `[[x]]` 读回写成
  `x = [{...}]`，语义等价）。字符串 JSON
  转义基本串；整数十进制；浮点保留小数/
  指数形态，`inf`/`nan` 照拼。key 合
  `[A-Za-z0-9_-]+` 裸写否则引号。null/
  undefined/函数/symbol/bigint/Date/非 plain/
  循环 EINVAL:1，先完整校验序列化后写，
  目标不变。maxBytes 缺省 1048576、maxKeys
  缺省 10000、maxDepth 缺省 100，超限
  EINVAL:1 无部分。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink
  跟随，目录 EISDIR:6、缺失/悬空 ENOENT:3、
  成环 ELOOP:40。授权/OPFS 走 overlay。glue
  上限 e2e<240000（235917）、fs-only<230000
  （225740）。）
- **JS 二进制编码面（cluster 85，本地分支待集成）**：
  `api.fsReadBase64(path,{maxBytes?,wrap?})` 回
  `{path,size,text}`：标准字母表带 `=` padding；
  `wrap>0` 须为 4 的倍数，按 wrap 字符折行、
  尾随换行，wrap=0 单行无尾随换行；空文件
  text=""。`api.fsWriteBase64(path,text,{urlSafe?,
  maxBytes?,createParents?,mode?,uid?,gid?,
  lastModified?})` 回 `{path,size,written,created,
  text}`（text 为规范标准编码）：空白任意位置
  忽略；严格校验——标准字母表、长度 %4==0、
  padding 仅在末尾至多 2 个、尾随位规范
  （重编码须一致），坏字符 EINVAL:1 带
  `e.position`；`urlSafe:true` 接受 `-_` 字母表
  且 padding 可省，仍须规范，`+/` 与 `-_` 混用
  EINVAL:1。`api.fsReadHex(path,{maxBytes?,
  uppercase?,wrap?})` 回 `{path,size,text}`：缺省
  小写，wrap>0 须为偶数（每行字符数）折行尾随
  换行。`api.fsWriteHex(path,text,{...})`：空白
  忽略，可选单个 `0x`/`0X` 前缀，大小写混排
  可；奇数位或坏字符 EINVAL:1（坏字符带
  `e.position`）；空/纯空白/`0x` 写空文件，text
  为规范小写 hex。二进制安全（NUL 与 0..255
  往返）。解码先完整校验后写，坏输入目标不变；
  maxBytes 缺省 1048576（读限文件大小、写限
  解码后大小），超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走
  overlay。glue 上限 e2e<250000（243014）、
  fs-only<240000。
- **JS YAML 配置面（cluster 86，本地分支待集成）**：
  `api.fsReadYaml(path,{maxBytes?,maxKeys?,
  maxDepth?})` 回 `{path,size,value,keyCount}`：
  单文档（`---`/`...` 标记可，多文档 EINVAL:1）；
  空格缩进块映射（tab 缩进 EINVAL:1）、块序列
  含序列之映射、flow `[..]`/`{..}` 嵌套；plain
  标量定型（null/`~`/true/false、整数十进制/
  `0x`/`0o`、浮点/`.inf`/`.nan`，时间戳留字符串
  已披露）；单/双引号、literal `|`/folded `>`
  块标量含 `-`/`+` chomping；锚点 `&a` + 别名
  `*a`（同一对象）、合并键 `<<: *a`/`<<: [*a,*b]`
  （显式键胜、先到合并源胜）；标签仅
  `!!str/!!int/!!float/!!bool/!!null`，余标签
  EINVAL:1。重复键、复杂 `?` 键、未知别名、坏
  缩进、未闭合引号/flow 皆 EINVAL:1 带 `e.line`
  无部分；空/纯注释文件 value=null。
  `api.fsWriteYaml(path,value,{indent?,newline?,
  maxBytes?,maxKeys?,maxDepth?,createParents?,
  mode?,uid?,gid?,lastModified?})` 回
  `{path,size,written,created,keyCount,text}`：
  任意 JSON 形值，块风格，plain 安全才裸写
  （`yes`/数字形/含 `: `/` #` 等双引号），空
  `{}`/`[]` flow；indent 须整数 1..8；循环/
  undefined/function/symbol/bigint/Date/非 plain
  EINVAL:1，先完整序列化后写、目标不变。
  maxBytes 缺省 1048576、maxKeys 10000、
  maxDepth 100，超限 EINVAL:1 无部分。BOM 剥、
  NUL 二进制 EINVAL:1。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink
  跟随，目录 EISDIR:6、缺失/悬空 ENOENT:3、
  成环 ELOOP:40。授权/OPFS 走 overlay。glue
  上限 e2e<275000（268654）、fs-only<265000。
- **JS XML 配置面（cluster 87，本地分支待集成）**：
  `api.fsReadXml(path,{maxBytes?,maxElements?,
  maxDepth?})` 回 `{path,size,root,value,
  elementCount}`：plain-object 映射
  `value={根名:内容}`，属性 `@name`（字符串值
  不定型）、有属性/子元素时文本入 `#text`、
  纯文本元素回 trim 后字符串、空元素回 `""`、
  重复子元素成数组（单个不包数组）、混合内容
  文本块 trim 后空格拼接（与子元素相对序不保
  已披露）。XML 声明/注释/处理指令跳过；实体
  仅预定义 amp/lt/gt/apos/quot + 十进制/十六
  进制字符引用，CDATA 字面；命名空间前缀按
  字面保留（`ns:tag`/`@xmlns:ns`，不做命名
  空间解析已披露）；CRLF/CR 归一 LF，属性值
  字面 tab/换行归一空格（字符引用保留）。
  DOCTYPE 大声 EINVAL:1（无 DTD/实体展开）；
  未知实体、裸 `&`、重复属性、标签不配对/
  未闭合、多根、根外非空白文本、非法名、控制
  字符皆 EINVAL:1 带 `e.line` 无部分。
  `api.fsWriteXml(path,value,{indent?,
  declaration?,newline?,maxBytes?,maxElements?,
  maxDepth?,createParents?,mode?,uid?,gid?,
  lastModified?})` 回 `{path,size,written,
  created,elementCount,text}`：value 须恰一根
  键的 plain object（数组根 EINVAL:1），嵌套
  对象为子元素、数组为重复元素、`@name` 为
  属性（标量值）、`#text` 为文本，number/
  boolean 经 String()，null/空串/空对象自闭合
  （null 不往返、读回 `""` 已披露）；文本转义
  `&<>`、属性转义 `&<"` 且 tab/换行/CR 写字符
  引用；indent 整数 0..8（0 紧凑），declaration
  缺省写 UTF-8 XML 声明。非法元素/属性名、循环/
  undefined/function/symbol/bigint/Date/非 plain、
  嵌套数组、控制字符 EINVAL:1，先完整序列化后
  写、目标不变。maxBytes 缺省 1048576、
  maxElements 10000、maxDepth 100，超限
  EINVAL:1 无部分。BOM 剥、NUL 二进制
  EINVAL:1。写走 fsWriteCommon：createParents、
  symlink 写穿透、硬链接共享 inode、mode/owner
  保真、watch。symlink 跟随，目录 EISDIR:6、
  缺失/悬空 ENOENT:3、成环 ELOOP:40。授权/
  OPFS 走 overlay。glue 上限 e2e<290000
  （283804）、fs-only<280000。
- **JS Java properties 配置面（cluster 88，本地分支待集成）**：
  `api.fsReadProperties(path,{maxBytes?,maxKeys?,
  duplicate?})` 回 `{path,size,values,keys,
  keyCount}`，值恒字符串。java.util.Properties
  load 语义：空行与 `#`/`!` 注释（前导空白后）
  跳过；键由未转义 `=`/`:`/空白终止，其后空白
  与至多一个分隔符跳过（`key=value`/`key:value`/
  `key value`/裸键回 `""`）；奇数尾反斜杠续行
  并剥下行前导空白；键值转义 `\t \n \r \f
  \\ \' \"` 与 `\uXXXX`（多 u 容许），其余
  转义字符即自身（`\ \= \: \# \!`）；值尾
  空白保留；空键容许（`=value` Java 形）。
  坏 `\u` 转义、裸控制字符、重复键（缺省
  `duplicate:"error"`，`"last"` 保末）皆
  EINVAL:1 带 `e.line` 无部分。BOM 剥、NUL
  二进制 EINVAL:1。
  `api.fsWriteProperties(path,values,{sort?,
  ascii?,newline?,maxBytes?,maxKeys?,
  createParents?,mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,keyCount,text}`：
  扁平对象，值 string/有限 number/boolean/null
  （null 写空）；键转义空格 `=:#!` 反斜杠与
  控制字符，值转义前导空格 `=:#!` 反斜杠与
  控制字符；非 ASCII 缺省写 `\uXXXX`（Java
  store 形），`{ascii:false}` 保 UTF-8。嵌套/
  数组/bigint/Date/undefined/function/symbol
  值、键值含 NUL 皆 EINVAL:1，先完整序列化后
  写、目标不变。maxBytes 缺省 1048576、
  maxKeys 10000，超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走
  overlay。glue 上限 e2e<295000（290817）、
  fs-only<285000。
- **JS URL query 配置面（cluster 89，本地分支待集成）**：
  `api.fsReadQuery(path,{maxBytes?,maxPairs?})`
  回 `{path,size,values,keys,keyCount,pairCount}`，
  值恒字符串，重复键成数组（出现序）。
  form-urlencoded 语义：段以 `&` 分、空段跳过；
  段 `key[=value]`，裸键回 `""`，空键容许
  （`=value`）；首个 `=` 分键值、其后 `=` 为值
  数据；`;`/`#` 为数据非分隔/片段。`+` 解空格，
  `%XX` 解字节，键值须合法 UTF-8。单前导 `?`
  剥、首尾空白/换行 trim、BOM 剥。坏 `%` 转义、
  非法 UTF-8、裸控制字符、段内空白/换行皆
  EINVAL:1 带 `e.segment` 无部分。NUL 二进制
  EINVAL:1。空文件零对。
  `api.fsWriteQuery(path,values,{sort?,prefix?,
  newline?,maxBytes?,maxPairs?,createParents?,
  mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,keyCount,
  pairCount,text}`：扁平对象，值 string/有限
  number/boolean/null（null 写空）或其数组
  （重复键，空数组不写）；编码 unreserved
  `A-Za-z0-9-._~` 直写、空格 `+`、其余字节
  `%XX` 大写 UTF-8（严格，含 `!'()*`）。
  `{prefix:true}` 写前导 `?`。嵌套对象/bigint/
  Date/undefined/function/symbol、键值含 NUL 皆
  EINVAL:1，先完整序列化后写、目标不变。
  maxBytes 缺省 1048576、maxPairs 10000，超限
  EINVAL:1 无部分。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink 跟随，
  目录 EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。授权/OPFS 走 overlay。glue 上限
  e2e<315000（314076）、fs-only<310000。
- **JS Cookie 配置面（cluster 90，本地分支待集成）**：
  `api.fsReadCookie(path,{maxBytes?,maxCookies?})`
  回 `{path,size,cookies,values,keys,keyCount,
  cookieCount}`，cookies 为
  `[{name,value,attributes}]` 出现序，值恒字符串，
  重复名成数组。文件形：可选前导
  `Cookie:`/`Set-Cookie:` 标签剥（大小写不敏感）；
  段以 `;` 分（尊重双引号值）、空段跳过、段
  trim、BOM 剥。段 `name[=value]`，裸名回 `""`，
  名须 RFC7230 token；值 raw cookie-octet
  （不 percent 解码，已披露）或双引号形
  （反斜杠转义下一字符，可含 `;`/`=`/空格/
  UTF-8）。属性段（Path/Domain/Expires/Max-Age/
  Secure/HttpOnly/SameSite/Partitioned，大小写
  不敏感）挂前一 cookie，无前置 EINVAL；未知
  名作 cookie（Cookie 头形，已披露）。
  Path/Domain/Expires 须有值（Expires 保字符串
  须 Date.parse）；Max-Age 整数可负；SameSite
  Strict/Lax/None 归一；Secure/HttpOnly/
  Partitioned 为 flag，带值 EINVAL；同 cookie
  重复属性 EINVAL。attributes 键
  path/domain/expires/maxAge/secure/httpOnly/
  sameSite/partitioned。坏名/坏值/控制字符/
  未闭合引号皆 EINVAL:1 带 `e.segment` 无部分。
  NUL EINVAL:1。空文件零 cookie。
  `api.fsWriteCookie(path,data,{header?,sort?,
  newline?,maxBytes?,maxCookies?,createParents?,
  mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,keyCount,
  cookieCount,text}`：data 为扁平对象
  name->scalar/数组（重复名）或
  `[{name,value,attributes?}]`；scalar string/
  有限 number/boolean/null（null 写空）。值
  cookie-octet 安全直写、否则双引号转义
  `\` 与 `"`，控制/NUL EINVAL。属性同读侧
  校验（expires string/Date/有限 number 写
  UTC 串；maxAge 整数；sameSite 枚举；flag
  须 boolean，false 省略；未知属性键 EINVAL；
  保留属性名作 cookie 名 EINVAL）。
  `{header:"cookie"|"set-cookie"}` 写标签前缀。
  先完整序列化后写、目标不变。maxBytes 缺省
  1048576、maxCookies 10000，超限 EINVAL:1
  无部分。写走 fsWriteCommon：createParents、
  symlink 写穿透、硬链接共享 inode、mode/owner
  保真、watch。symlink 跟随，目录 EISDIR:6、
  缺失/悬空 ENOENT:3、成环 ELOOP:40。
  授权/OPFS 走 overlay。glue 上限
  e2e<315000（314076）、fs-only<310000。
- **JS HTTP headers 配置面（cluster 91，本地分支待集成）**：
  `api.fsReadHeaders(path,{maxBytes?,maxHeaders?})`
  回 `{path,size,headers,values,keys,keyCount,
  headerCount}`，headers 为 `[{name,value}]` 出现序
  （name 保原大小写），值恒字符串，keys/values 键
  小写归一（大小写不敏感，已披露），重复名
  （任意大小写）成数组。文件形：行以 CRLF/LF/CR
  分、BOM 剥、空行跳过（无头块终止语义，已披露）。
  行 `Name: value`：name 须 RFC7230 token，冒号前
  空白 EINVAL，冒号必需（状态/请求行 EINVAL，
  已披露），值 OWS trim、内部保留，空值 `""`。
  obs-fold：SP/HTAB 起行续前一头，单空格拼接
  （续行 trim），无前置 EINVAL。值字符仅
  HTAB/SP/VCHAR/obs-text（>=0x80 UTF-8），其余
  控制字符 EINVAL。坏行 EINVAL:1 带 `e.line`
  无部分。NUL EINVAL:1。空文件零头。
  `api.fsWriteHeaders(path,data,{sort?,newline?,
  lineEnding?,maxBytes?,maxHeaders?,createParents?,
  mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,keyCount,
  headerCount,text}`：data 为扁平对象
  name->scalar/数组（重复名）或
  `[{name,value}]`；scalar string/有限 number/
  boolean/null（null 写空）。name 按给写
  （token 校验），值写前 OWS trim（已披露），
  CR/LF/控制字符（内部 HTAB 可）EINVAL。
  行 `Name: value`（空值 `Name:`），lineEnding
  缺省 CRLF 或 LF（其余 EINVAL），末行行尾除非
  `newline:false`。sort 按 name 大小写不敏感。
  先完整序列化后写、目标不变。maxBytes 缺省
  1048576、maxHeaders 10000，超限 EINVAL:1
  无部分。写走 fsWriteCommon：createParents、
  symlink 写穿透、硬链接共享 inode、mode/owner
  保真、watch。symlink 跟随，目录 EISDIR:6、
  缺失/悬空 ENOENT:3、成环 ELOOP:40。
  授权/OPFS 走 overlay。glue 上限
  e2e<315000（314076）、fs-only<310000。
- **JS iCalendar 配置面（cluster 92，本地分支待集成）**：
  `api.fsReadIcs(path,{maxBytes?,maxProperties?,
  maxComponents?,maxDepth?})`
  回 `{path,size,calendar,events,componentCount,
  eventCount}`，calendar/组件为 `{name,properties,
  values,keys,propertyCount,components}`，properties
  为 `[{name,params,value}]` 出现序（name/param 名
  大写归一，已披露），params `{NAME:string|数组}`
  （引号 param 值去引号，可含 `:;,`），values 键
  小写归一、值恒字符串、重复属性成数组（params
  仅在 properties）。events 为顶层 VEVENT 组件。
  文件形：单一 `BEGIN:VCALENDAR..END:VCALENDAR`
  根必需（空/无根/多根/根外内容 EINVAL），嵌套
  BEGIN/END 须配对、未闭合 EINVAL。行以
  CRLF/LF/CR 分、BOM 剥、空行跳过（已披露）。
  行折叠：SP/HTAB 起行续前一属性，去首字符后
  原样拼接（RFC5545），无前置 EINVAL。属性
  `NAME(;PARAM=v[,v])*:value`，name
  `[A-Za-z0-9-]+`，冒号须在引号 param 外。TEXT
  反转义仅 `\\ \n \N \, \;`，其余反斜杠转义
  EINVAL（已披露，施于所有值）。DTSTART/DTEND/
  SUMMARY 等恒字符串、不解析日期（已披露）。
  控制字符 EINVAL。坏行 EINVAL:1 带 `e.line`
  无部分。NUL EINVAL:1。
  `api.fsWriteIcs(path,data,{lineEnding?,fold?,
  maxBytes?,maxProperties?,maxComponents?,
  maxDepth?,createParents?,mode?,uid?,gid?,
  lastModified?})`
  回 `{path,size,written,created,propertyCount,
  componentCount,eventCount,text}`：data 为日历
  对象 `{properties,components}`（读回结果
  `{calendar}` 亦可）；properties 为扁平对象
  name->scalar/数组或 `[{name,params?,value}]`，
  components 为 `[{name,properties,components}]`，
  根名给定时须 VCALENDAR（缺省 VCALENDAR）。
  scalar string/有限 number/boolean/null（null
  写空）。params 对象 name->scalar/数组，含
  `:;,`/空格时引号。TEXT 转义反斜杠/分号/逗号/
  换行，控制字符 EINVAL。行按 75 字节 UTF-8
  安全折叠（`fold:false` 关）。lineEnding 缺省
  CRLF 或 LF（其余 EINVAL）。先完整序列化后写、
  目标不变。maxBytes 缺省 1048576、
  maxProperties 10000、maxComponents 1000、
  maxDepth 100，超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走
  overlay。glue 上限
  e2e<330000（327346）、fs-only<320000。
- **JS vCard 联系人面（cluster 93，本地分支待集成）**：
  `api.fsReadVcard(path,{maxBytes?,maxProperties?,
  maxCards?})`
  回 `{path,size,cards,cardCount,propertyCount}`，
  card 为 `{properties,values,keys,propertyCount}`，
  properties 为 `[{group,name,params,value}]` 出现序
  （group 无为 null，name/param 名大写归一，已披露），
  params `{NAME:string|数组}`（引号 param 值去引号，
  可含 `:;,`；vCard3 裸 param `TEL;HOME;VOICE` 收进
  `params.TYPE` 数组，已披露），values 键小写归一
  （group 不入键，已披露）、值恒字符串、重复属性成
  数组（params/group 仅在 properties）。文件形：零或
  多张 `BEGIN:VCARD..END:VCARD`（空文件零卡，已
  披露）；卡外属性、嵌套 BEGIN、END 不配、未闭合
  EINVAL。行以 CRLF/LF/CR 分、BOM 剥、空行跳过
  （已披露）。行折叠：SP/HTAB 起行续前一属性，去
  首字符后原样拼接，无前置 EINVAL。属性
  `[group.]NAME(;PARAM=v[,v]|;BARE)*:value`，name
  `[A-Za-z0-9-]+`，冒号须在引号 param 外。TEXT
  反转义仅 `\\ \n \N \, \;`，其余反斜杠转义
  EINVAL（已披露，施于所有值；结构化 N/ADR 的分号
  留在反转义字符串内、不拆字段，已披露）。
  FN/N/TEL/EMAIL 等恒字符串，VERSION/FN 不强制
  （已披露）。控制字符 EINVAL。坏行 EINVAL:1 带
  `e.line` 无部分。NUL EINVAL:1。
  `api.fsWriteVcard(path,data,{lineEnding?,fold?,
  maxBytes?,maxProperties?,maxCards?,createParents?,
  mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,cardCount,
  propertyCount,text}`：data 为卡数组、单卡
  `{properties}` 或读回结果 `{cards}`；properties
  为扁平对象 name->scalar/数组（键可 `group.NAME`）
  或 `[{group?,name,params?,value}]`。scalar
  string/有限 number/boolean/null（null 写空）。
  params 对象 name->scalar/数组，含 `:;,`/空格时
  引号。TEXT 转义反斜杠/分号/逗号/换行，控制
  字符 EINVAL。行按 75 字节 UTF-8 安全折叠
  （`fold:false` 关）。lineEnding 缺省 CRLF 或 LF
  （其余 EINVAL）。空卡数组写空文件。先完整
  序列化后写、目标不变。maxBytes 缺省 1048576、
  maxProperties 10000、maxCards 1000，超限
  EINVAL:1 无部分。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink 跟随，
  目录 EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。授权/OPFS 走 overlay。glue 上限
  e2e<345000（339213）、fs-only<335000（329036）。
- **JS M3U 播放列表面（cluster 94，本地分支待集成）**：
  `api.fsReadM3u(path,{maxBytes?,maxEntries?})`
  回 `{path,size,extended,headerAttributes,entries,
  entryCount}`，entry 为 `{location,duration,title,
  attributes,directives,relative}`。文件形：可选
  `#EXTM3U` 头须为首个非空行，其后属性
  `key="value"`/`key=value`（如 x-tvg-url）入
  headerAttributes，重复属性 EINVAL。
  `#EXTINF:<duration> [attrs],<title>`：duration
  为 -1（直播/未知）或 >=0 数（小数可），attrs 同
  形，title 为引号外首个逗号后原文（可空）；
  EXTINF 后须跟 location 行。其余 `#EXT...`
  指令原样挂下一 entry 的 directives（不解释，
  已披露），文件尾悬空指令/EXTINF EINVAL（不静默
  丢）。普通 `#` 注释行跳过（已披露）。location
  行 trim 后原文保留，相对路径不按播放列表目录
  解析（已披露），`relative` 为无 scheme 且不以
  `/` 起。无 EXTINF 的普通条目 duration/title
  为 null。空行跳过、BOM 剥、CRLF/LF/CR 分行；
  空文件 extended=false 零条目（已披露）。控制
  字符、坏 EXTINF/duration/属性、头不在首行或
  重复，EINVAL:1 带 `e.line` 无部分。NUL
  EINVAL:1。
  `api.fsWriteM3u(path,data,{extended?,lineEnding?,
  maxBytes?,maxEntries?,createParents?,mode?,uid?,
  gid?,lastModified?})`
  回 `{path,size,written,created,entryCount,text}`：
  data 为 entry 数组、`{entries,extended?,
  headerAttributes?}` 或读回结果；entry 为
  location 字符串或 `{location,duration?,title?,
  attributes?,directives?}`。extended 缺省 true
  （写 `#EXTM3U`+头属性）；`extended:false` 只写
  location，带 duration/title/attributes/
  directives/headerAttributes 则 EINVAL。有
  title/attributes 无 duration 写 -1；duration
  须 -1 或有限 >=0。location 非空、无换行/控制
  字符、不以 `#` 起；title 无换行/控制字符；
  属性键 `[A-Za-z0-9_-]+`、值 scalar 恒引号，
  值含 `"`/换行/控制字符 EINVAL（无转义标准，
  已披露）；directives 为原样 `#EXT...` 行
  （非 EXTM3U/EXTINF）。lineEnding 缺省 LF 或
  CRLF（其余 EINVAL）。先完整序列化后写、目标
  不变。maxBytes 缺省 1048576、maxEntries
  10000，超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走
  overlay。glue 上限
  e2e<355000（350891）、fs-only<345000。
- **JS SRT 字幕面（cluster 95，本地分支待集成）**：
  `api.fsReadSrt(path,{maxBytes?,maxCues?})`
  回 `{path,size,cues,cueCount}`，cue 为
  `{index,startMs,endMs,start,end,text,lines,
  settings,coordinates}`。块以空行分隔；块形为
  可选数字序号行（正整数保留、序号连续性不强制
  已披露，缺省按 1 起位置赋值）、时间轴行、
  >=1 文本行。时间轴
  `HH:MM:SS,mmm --> HH:MM:SS,mmm [settings]`：
  小时 1+ 位、分/秒 00-59 两位、毫秒恰 3 位，
  毫秒点分隔接受并归一逗号（已披露）；start/end
  回规范形（小时补零至 2 位、更宽展开），
  startMs/endMs 为整数毫秒，end 须 > start；
  cue 间重叠/次序不强制（已披露）。settings 为
  end 后原文 trim 保留或 null（不解释，已披露），
  唯坐标 `X1:n X2:n Y1:n Y2:n`（非负整数像素）
  解析入 `coordinates {x1,x2,y1,y2}`（无则
  null），有 `X1:` 无完整四元组 EINVAL。文本行
  原文保留不 trim、`<i>` 等标记不解释（已披露），
  `lines` 数组、`text` 以 LF 连接。空行分隔、
  BOM 剥、CRLF/LF/CR 分行；空文件零 cue
  （已披露）。坏序号/时间轴、end<=start、无文本
  cue、控制字符，EINVAL:1 带 `e.line` 无部分。
  NUL EINVAL:1。
  `api.fsWriteSrt(path,data,{lineEnding?,
  maxBytes?,maxCues?,createParents?,mode?,uid?,
  gid?,lastModified?})`
  回 `{path,size,written,created,cueCount,text}`：
  data 为 cue 数组、`{cues}` 或读回结果，写时
  序号自 1 顺序重编（已披露）。cue 为
  `{startMs|start,endMs|end,text|lines,
  settings?,coordinates?}`：毫秒整数 >=0 或时间
  戳串，两形同给须一致；end > start。text 按
  CRLF/LF/CR 切或 lines 数组，>=1 行、无空行/
  控制字符行（空行会切块）。settings 原文串；
  coordinates `{x1,x2,y1,y2}` 非负整数写
  X1:/X2:/Y1:/Y2: 后缀，settings 已带 X1: 时
  须与 coordinates 一致（读回往返去重、不一致
  EINVAL）。lineEnding 缺省 CRLF 或 LF（其余
  EINVAL），块间空行、文件尾空行；空 cue 数组
  写空文件。先完整序列化后写、目标不变。
  maxBytes 缺省 1048576、maxCues 10000，超限
  EINVAL:1 无部分。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink 跟随，
  目录 EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。授权/OPFS 走 overlay。glue 上限
  e2e<365000（360938）、fs-only<355000（350761）。
- **JS WebVTT 字幕面（cluster 96，本地分支待集成）**：
  `api.fsReadVtt(path,{maxBytes?,maxCues?,maxBlocks?})`
  回 `{path,size,header,notes,styles,regions,cues,
  cueCount,blockCount}`，cue 为 `{id,startMs,endMs,
  start,end,text,lines,settings}`。BOM 剥、CRLF/LF/CR
  分行；首行须 `WEBVTT` 可带空格/Tab+header 文本
  （header，无则 null），空文件/无签名 EINVAL
  （WebVTT 须签名，已披露）。块以空行分隔：NOTE
  注释块、STYLE、REGION 块内容行原文保留入
  notes/styles/regions 字符串数组（NOTE 首行原文
  含入，STYLE/REGION 只存内容），不解释（已披露）；
  类别间交错次序写时不保留（已披露）。cue 块为
  可选 id 行（无 `-->` 的行，缺省 null）、时间轴行、
  >=1 文本行。时间戳 `[HH:]MM:SS.mmm`：分/秒
  00-59 两位（无小时时分钟可 >59、2+ 位），毫秒
  恰 3 位点分隔；start/end 回规范形（<1h 为
  `MM:SS.mmm`，否则 `HH:MM:SS.mmm`），startMs/
  endMs 整数毫秒，end 须 > start，cue 间重叠/次序
  不强制（已披露）。settings 为 end 后原文 trim
  保留或 null，不解释（已披露）；文本行原文保留、
  标记不解释（已披露）。坏签名/时间轴、end<=start、
  无文本 cue、仅 id 块、控制字符 EINVAL:1 带
  `e.line` 无部分；NUL EINVAL:1。
  `api.fsWriteVtt(path,data,{lineEnding?,maxBytes?,
  maxCues?,maxBlocks?,createParents?,mode?,uid?,
  gid?,lastModified?})`
  回 `{path,size,written,created,cueCount,
  blockCount,text}`：data 为 cue 数组、
  `{cues,header?,notes?,styles?,regions?}` 或读回
  结果；写序为 WEBVTT 头、notes、styles、regions、
  cues（已披露）。cue 为 `{id?,startMs|start,
  endMs|end,text|lines,settings?}`，两形时间同给
  须一致，id 非空且不含 `-->`/控制字符，文本
  >=1 非空行；notes 块须以 NOTE 起，styles/regions
  为内容字符串（空串写裸关键字行）。lineEnding
  缺省 LF 或 CRLF（其余 EINVAL），块间空行、文件
  尾换行。先完整序列化后写、目标不变。maxBytes
  缺省 1048576、maxCues 10000、maxBlocks 10000，
  超限 EINVAL:1 无部分。写走 fsWriteCommon：
  createParents、symlink 写穿透、硬链接共享
  inode、mode/owner 保真、watch。symlink 跟随，
  目录 EISDIR:6、缺失/悬空 ENOENT:3、成环
  ELOOP:40。授权/OPFS 走 overlay。glue 上限
  e2e<380000（373130）、fs-only<370000。
- **JS ASS/SSA 字幕面（cluster 97，本地分支待集成）**：
  `api.fsReadAss(path,{maxBytes?,maxEvents?,maxStyles?})`
  回 `{path,size,scriptInfo,info,styles,styleFormat,
  events,eventFormat,extraSections,sectionCount,
  styleCount,eventCount}`。BOM 剥、CRLF/LF/CR 分行，
  空行与 `;` 注释行跳过（注释不保留，已披露）。
  段头 `[Name]`：已知段 Script Info / V4+ Styles
  （V4 Styles 同）/ Events 大小写不敏感、重复
  EINVAL；未知段原文 `{name,lines}` 入 extraSections。
  首段前内容、空文件（无段）EINVAL；缺 Script
  Info/Styles/Events 容许为空（已披露）。
  Script Info 行 `Key: Value`（首冒号分、值 trim），
  scriptInfo 出现序 `[{key,value}]`，info 小写键
  映射（重复成数组），无冒号 EINVAL。Styles 须
  Format 行在 Style 行前且仅一次，styleFormat
  原名，style 对象小写格式名键、值 trim，字段
  少于 Format EINVAL、多余逗号并入末字段；其余
  行 EINVAL。Events 须 Format 在 Dialogue/Comment
  前且仅一次，Format 须含 Start/End；event 为
  `{kind,...小写格式字段,startMs,endMs,start,end,
  text}`，Text 可含逗号（多余逗号并入末字段），
  时间 `H:MM:SS.cc` 厘秒、start/end 规范形、
  startMs/endMs 整数毫秒（10 的倍数），end 须
  > start，文本覆盖标记原文不解释（已披露）；
  其余行 EINVAL。坏行 EINVAL:1 带 `e.line` 无
  部分；NUL EINVAL:1。
  `api.fsWriteAss(path,data,{lineEnding?,maxBytes?,
  maxEvents?,maxStyles?,createParents?,mode?,uid?,
  gid?,lastModified?})`
  回 `{path,size,written,created,styleCount,
  eventCount,sectionCount,text}`：data 为 event
  数组、`{scriptInfo?,styles?,styleFormat?,events?,
  eventFormat?,extraSections?}` 或读回结果。缺省
  标准 ASS style Format（23 字段）与 event Format
  （Layer,Start,End,Style,Name,MarginL,MarginR,
  MarginV,Effect,Text）；Styles 段仅 styles/
  styleFormat 给时写，Events 恒写，scriptInfo
  缺省写 `ScriptType: v4.00+`。scriptInfo 为
  `[{key,value}]` 或扁平对象；style 为格式名键
  对象（大小写不敏感）或原始字段串；event 为
  `{kind?,startMs|start,endMs|end,text,...}`，其余
  格式字段小写名取（layer/style/name/margin*
  缺省 0/Default//0），两形时间同给须一致，ms
  须 10 的倍数（厘秒精度，已披露）。字段值无
  换行/控制字符，非末字段无逗号，text 逗号可、
  换行 EINVAL（用 `\N` 字面，已披露）。
  extraSections 原文写于 Events 后、已知段名
  EINVAL；段交错次序不保留（已披露）。
  lineEnding 缺省 CRLF 或 LF（其余 EINVAL），
  段间空行、文件尾换行。先完整序列化后写、
  目标不变。maxBytes 缺省 1048576、maxEvents
  10000、maxStyles 10000，超限 EINVAL:1 无部分。
  写走 fsWriteCommon：createParents、symlink
  写穿透、硬链接共享 inode、mode/owner 保真、
  watch。symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<400000（391197）、fs-only<390000。
- **JS LRC 歌词面（cluster 98，本地分支待集成）**：
  `api.fsReadLrc(path,{maxBytes?,maxLines?})`
  回 `{path,size,metadata,info,offsetMs,lines,
  lineCount}`。BOM 剥、CRLF/LF/CR 分行，空行跳过
  （已披露）；空文件零 metadata/lines（已披露）。
  行 = 一或多个前导 `[tag]` + 文本，无 tag 纯文本
  行 EINVAL（已披露）。时间 tag `[mm:ss]`/
  `[mm:ss.x]`/`[mm:ss.xx]`/`[mm:ss.xxx]`：分钟
  1+ 位可 >59、秒 00-59、小数 1-3 位缩放毫秒；
  多 tag 行展开为每 tag 一条 lines、保文件序不
  排序（已披露），条目 `{timeMs,time,text}`，
  time 规范 `mm:ss.xx`（ms 非 10 倍数
  `mm:ss.xxx`），文本原文可空（间奏），增强型
  `<mm:ss.xx>` 词级 tag 原文不解释（已披露）。
  元数据 tag `[key:value]`，key
  `[A-Za-z][A-Za-z0-9_-]*`（ti/ar/al/by/offset/
  length/re 等任意），metadata 出现序
  `[{key,value}]`（key 原样、value trim），info
  小写键映射（重复成数组）；仅元数据行余文须空。
  `[offset:]` 须带符号整数毫秒且仅一次，
  offsetMs 报告之（缺省 0），lines 的 timeMs
  不按 offset 平移（已披露，播放器应用）。
  元数据与时间 tag 同行容许。坏 tag（秒 60+/
  无冒号/未闭合 `[`/值含 `[`）EINVAL:1 带
  `e.line` 无部分；NUL EINVAL:1。
  `api.fsWriteLrc(path,data,{lineEnding?,maxBytes?,
  maxLines?,createParents?,mode?,uid?,gid?,
  lastModified?})`
  回 `{path,size,written,created,lineCount,
  metadataCount,text}`：data 为 line 数组、
  `{metadata?,offsetMs?,lines}` 或读回结果。
  metadata 为 `[{key,value}]` 或扁平对象，写于
  lines 前（交错次序不保留，已披露）；offsetMs
  无 offset 元数据时写 `[offset:n]`，两给须一致。
  line 为 `{timeMs|time,text}` 或
  `{times:[...],text}`（times 元素毫秒数或时间
  串，写一行多 tag）；timeMs 与 time 两给须一致；
  读回再写多 tag 展开为多行、条目相同（已披露）。
  text 无换行/控制字符且不以 `[` 起（会重解析
  为 tag，已披露）；元数据值无 `[`/`]`/换行/
  控制字符。lineEnding 缺省 LF 或 CRLF（其余
  EINVAL），文件尾换行。先完整序列化后写、
  目标不变。maxBytes 缺省 1048576、maxLines
  10000（展开条目数），超限 EINVAL:1 无部分。
  写走 fsWriteCommon：createParents、symlink
  写穿透、硬链接共享 inode、mode/owner 保真、
  watch。symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<410000（402084）、fs-only<400000。
- **JS OPML 大纲/feed 订阅面（cluster 99，本地分支待集成）**：
  `api.fsReadOpml(path,{maxBytes?,maxOutlines?,
  maxDepth?})`
  回 `{path,size,version,attributes,head,
  headValues,outlines,outlineCount}`。复用
  fsReadXml 解析器：BOM 剥、XML 声明/注释/PI
  跳过、预定义+数字实体、CDATA；DOCTYPE
  EINVAL（无 DTD/实体展开），解析错 EINVAL:1 带
  `e.line` 无部分，NUL EINVAL:1。根须 `<opml>`
  （大小写敏感，已披露）；version 属性报告
  （缺失 null，已披露），其余根属性入
  attributes。子元素可选 `<head>` 后必需
  `<body>`、序不可换、无其他（已披露）；
  opml/head/body 内杂文本 EINVAL。head 子元素
  为扁平文本：head 出现序 `[{name,value}]`、
  headValues 映射（重复成数组）；嵌套/带属性
  head 元素 EINVAL（已披露）。body 子元素仅
  `<outline>`；outline
  `{text,attributes,children}`，attributes 全
  属性字符串（text/type/title/xmlUrl/htmlUrl
  等），text 即 attributes.text（必需、缺失
  EINVAL 已披露），children 嵌套 outline；
  非 outline 子元素或 outline 内文本 EINVAL
  （已披露）。
  `api.fsWriteOpml(path,data,{indent?,
  declaration?,maxBytes?,maxOutlines?,maxDepth?,
  createParents?,mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,outlineCount,
  text}`：data 为 outline 数组、
  `{version?,attributes?,head?,outlines}` 或读回
  结果。version 缺省 `"2.0"`；head 扁平对象或
  `[{name,value}]`（标量值）；outline
  `{text?,attributes?,children?}` 加额外标量键
  作属性（已披露），text 取 text 或
  attributes.text、两给须一致且必需；属性值
  标量字符串化、控制字符 EINVAL、换行/tab
  实体转义往返。indent 0..8 缺省 2，
  declaration 缺省 true（`{declaration:false}`
  省）；空 outlines 写 `<body/>`。先完整序列化
  后写、目标不变。maxBytes 缺省 1048576、
  maxOutlines 10000、maxDepth 100（outline
  嵌套），超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<420000（414633）、fs-only<410000。
- **JS RSS feed 面（cluster 100，本地分支待集成）**：
  `api.fsReadRss(path,{maxBytes?,maxItems?,
  maxDepth?})`
  回 `{path,size,version,attributes,channel,
  items,itemCount}`。复用 fsReadXml 解析器：BOM
  剥、XML 声明/注释/PI 跳过、预定义+数字实体、
  CDATA；DOCTYPE EINVAL（无 DTD/实体展开），
  解析错 EINVAL:1 带 `e.line` 无部分，NUL
  EINVAL:1；命名空间前缀为字面名不解析（已披露）。
  根须 `<rss>`（大小写敏感，已披露）；version
  属性报告（缺失 null，已披露），其余根属性入
  attributes；恰一个 `<channel>` 子元素、无其他，
  rss 内杂文本 EINVAL。channel/item 皆
  `{attributes,elements,values}`；element
  `{name,attributes,text,children}`，text trim、
  混合块空格拼接（解析器形，已披露），无则
  `""`；values 映射无子元素叶名到 text（重复成
  数组），嵌套元素（image/textInput 等）仅在
  elements（已披露）。channel 的 `<item>` 入
  items 保序，与 channel 元素交错次序不保留
  （已披露）；channel/item 内非空直文本 EINVAL；
  空 channel/item 容许、title/link 不强制
  （已披露）。
  `api.fsWriteRss(path,data,{indent?,
  declaration?,maxBytes?,maxItems?,maxDepth?,
  createParents?,mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,itemCount,
  text}`：data 为 item 数组、
  `{version?,attributes?,channel?,items?}` 或读回
  结果。version 缺省 `"2.0"`，attributes 内
  version EINVAL。channel/item 为
  `{attributes?,elements?,values?}` 加扁平键
  name->元素 spec，或纯扁平对象；元素 spec 为
  标量 text、spec 数组（重复）或
  `{name?,attributes?,text?,children?}`，children
  为带 name 的 spec 数组或扁平对象。elements 与
  values 两给时 values 须等于 elements 派生叶值
  （读回往返），否则 EINVAL（已披露）；扁平键
  追加于 elements 后。indent 0..8 缺省 2，
  declaration 缺省 true（`{declaration:false}`
  省）；空 channel 写 `<channel/>`；text+children
  先写 text 行（已披露）。先完整序列化后写、
  目标不变。maxBytes 缺省 1048576、maxItems
  10000、maxDepth 100（channel/item 下元素
  嵌套），超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<430000（429045）、fs-only<420000。
- **JS Atom feed 面（cluster 101，本地分支待集成）**：
  `api.fsReadAtom(path,{maxBytes?,maxEntries?,
  maxDepth?})`
  回 `{path,size,attributes,feed,entries,
  entryCount}`。复用 fsReadXml 解析器：BOM
  剥、XML 声明/注释/PI 跳过、预定义+数字实体、
  CDATA；DOCTYPE EINVAL（无 DTD/实体展开），
  解析错 EINVAL:1 带 `e.line` 无部分，NUL
  EINVAL:1；命名空间前缀为字面名不解析（已披露）。
  根须 `<feed>`（大小写敏感，已披露）；根属性入
  attributes（xmlns 等），feed.attributes 同值。
  feed/entry 皆
  `{attributes,elements,values,links}`；element
  `{name,attributes,text,children}`，text trim、
  混合块空格拼接（解析器形，已披露），无则
  `\"\"`；values 映射无子元素叶名到 text（重复成
  数组，link/category 等属性形元素 text 为
  `\"\"`，已披露），嵌套元素（author 等）仅在
  elements（已披露）；links 为 link 元素属性
  对象表（href/rel/type 等，link 文本仅在
  elements，已披露）。feed 的 `<entry>` 入
  entries 保序，与 feed 元素交错次序不保留
  （已披露）；feed/entry 内非空直文本 EINVAL；
  空 feed/entry 容许、title/id/updated 不强制
  （已披露）。
  `api.fsWriteAtom(path,data,{indent?,
  declaration?,maxBytes?,maxEntries?,maxDepth?,
  createParents?,mode?,uid?,gid?,lastModified?})`
  回 `{path,size,written,created,entryCount,
  text}`：data 为 entry 数组、
  `{attributes?,feed?,entries?}` 或读回结果。
  attributes 缺省
  `{xmlns:\"http://www.w3.org/2005/Atom\"}`，
  给则原样用（空对象容许）；attributes 与
  feed.attributes 两给须一致否则 EINVAL
  （已披露）。feed/entry 为
  `{attributes?,elements?,values?,links?}` 加
  扁平键 name->元素 spec，或纯扁平对象；元素
  spec 为标量 text、spec 数组（重复）或
  `{name?,attributes?,text?,children?}`，
  children 为带 name 的 spec 数组或扁平对象。
  elements 与 values 两给时 values 须等于
  elements 派生叶值（读回往返），否则 EINVAL
  （已披露）；links 与已有 link 元素两给须
  派生一致、否则 EINVAL，无 link 元素时 links
  追加为 link 元素（已披露）；扁平键追加于
  elements 后。indent 0..8 缺省 2，
  declaration 缺省 true（`{declaration:false}`
  省）；空 feed 写 `<feed .../>`；text+children
  先写 text 行（已披露）。先完整序列化后写、
  目标不变。maxBytes 缺省 1048576、maxEntries
  10000、maxDepth 100（feed/entry 下元素
  嵌套），超限 EINVAL:1 无部分。写走
  fsWriteCommon：createParents、symlink 写穿透、
  硬链接共享 inode、mode/owner 保真、watch。
  symlink 跟随，目录 EISDIR:6、缺失/悬空
  ENOENT:3、成环 ELOOP:40。授权/OPFS 走 overlay。
  glue 上限 e2e<450000（444105）、fs-only<440000。
- **JS JSON Feed 面（cluster 102，本地分支待集成）**：
  `api.fsReadJsonFeed(path,{maxBytes?,maxItems?,
  maxDepth?})`
  回 `{path,size,version,title,feed,items,
  itemCount}`。BOM 剥，NUL EINVAL:1，空/非法
  JSON EINVAL:1 带 `e.position`（解析器给时）
  无部分；顶层须普通对象。version 必需字符串
  且以 `https://jsonfeed.org/version/` 起
  （已披露），title 必需字符串，items 必需数组；
  feed 为整文档去 items，其余字段/扩展原样
  保留（已披露）。已知 feed 字段类型校验：
  home_page_url/feed_url/description/
  user_comment/next_url/icon/favicon/language
  字符串，expired 布尔，author 对象、authors
  对象数组（name/url/avatar 字符串），hubs
  `{type,url}` 字符串对象数组；未知/扩展字段
  不校验保留（已披露）。item 须普通对象，id
  必需字符串或有限数字，content_html/
  content_text 至少一字符串（已披露）；已知
  item 字段类型校验（url/external_url/title/
  summary/image/banner_image/language 字符串，
  date_published/date_modified RFC3339 形可
  解析，tags 字符串数组，author/authors 同上，
  attachments 对象数组须 url/mime_type 字符串、
  title/size_in_bytes/duration_in_seconds
  类型校验）；未知字段保留（已披露）。caps
  maxBytes 1048576、maxItems 10000、maxDepth
  100（JSON 嵌套），超 EINVAL:1 无部分；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteJsonFeed(path,data,{title?,indent?,
  newline?,maxBytes?,maxItems?,maxDepth?,
  createParents?})`：data 为 item 数组
  （须 `{title}` 选项）/feed 对象
  `{version?,title,items,...}`/读回结果
  `{feed,items,...}`。version 缺省
  `https://jsonfeed.org/version/1.1`，title
  必需，options.title 与字段 title 两给须一致
  否则 EINVAL（已披露）；读回形 feed.items 与
  items、顶层 version/title 与 feed 内两给须
  一致否则 EINVAL（已披露）。校验同读侧；
  非 JSON 值（undefined/function/symbol/
  bigint/循环/Date/非有限数字）EINVAL:1，
  先序列化后写目标不变。indent 0..10 缺省 2，
  newline 缺省尾换行；键序 version、title、
  其余 feed 字段按给序、items 最后（已披露）。
  写走 fsWriteCommon（createParents、符号链接
  写穿、硬链接共享 inode、mode/owner、watch），
  回写结果加 text 与 itemCount。
  glue 上限 e2e<465000（454209）、fs-only<455000。
- **JS sitemap 面（cluster 103，本地分支待集成）**：
  `api.fsReadSitemap(path,{maxBytes?,maxUrls?,
  maxDepth?})` 回 `{path,size,kind,attributes,
  entries,entryCount}`，kind 为 `urlset` 或
  `sitemapindex`（根元素名，大小写敏感已
  披露），attributes 为根属性。BOM 剥，NUL
  EINVAL:1，DOCTYPE/解析错 EINVAL:1 带
  `e.line` 无部分；根须 `<urlset>` 或
  `<sitemapindex>`，子元素须分别为 `<url>`/
  `<sitemap>`，根/条目内文本 EINVAL（已
  披露）。条目 `{loc,lastmod,changefreq,
  priority,attributes,extensions}`，缺省可选
  字段 null；loc 必需恰一次、纯文本、绝对
  http/https URL、至多 2048 字符（已披露）；
  lastmod 至多一次，W3C 日期（YYYY/YYYY-MM/
  YYYY-MM-DD/带时区完整 datetime，已披露）；
  changefreq 至多一次，always/hourly/daily/
  weekly/monthly/yearly/never 之一；priority
  至多一次，0.0..1.0 数字回 number；
  sitemapindex 内 changefreq/priority EINVAL
  （已披露）。已知字段带属性/子元素、重复
  已知字段皆 EINVAL（已披露）；未知子元素
  （image:image 等，命名空间前缀字面名已
  披露）入 extensions `{name,attributes,text,
  children}` 保留，条目属性保留。caps
  maxBytes 1048576、maxUrls 50000（协议上限
  已披露）、maxDepth 100（扩展嵌套），超
  EINVAL:1 无部分；EISDIR:6、ENOENT:3、
  ELOOP:40。
  `api.fsWriteSitemap(path,data,{indent?,
  declaration?,maxBytes?,maxUrls?,maxDepth?,
  createParents?})`：data 为条目数组/
  `{kind?,attributes?,entries?|urls?|
  sitemaps?}`/读回结果。kind 缺省 `urlset`；
  urls 仅 urlset、sitemaps 仅 sitemapindex，
  entries 与 urls/sitemaps 两给须一致否则
  EINVAL（已披露）；attributes 缺省 sitemap
  0.9 xmlns，给则原样（空容许已披露）。条目
  为 loc 字符串或 `{loc,lastmod?,changefreq?,
  priority?,attributes?,extensions?}`，校验同
  读侧；lastmod 亦收 Date 写 ISO（已披露），
  priority 收 number 或数字字符串、写无尾零
  （已披露），null 可选字段视为缺省，未知
  条目键 EINVAL（已披露）；extensions 为
  `{name,attributes?,text?,children?}` spec。
  字段写序 loc、lastmod、changefreq、
  priority、extensions（已披露）。indent 0..8
  缺省 2，declaration 缺省 true；先序列化后
  写目标不变。写走 fsWriteCommon
  （createParents、符号链接写穿、硬链接共享
  inode、mode/owner、watch），回写结果加
  kind、entryCount 与 text。
  glue 上限 e2e<480000（471234）、fs-only<470000。
- **runtime 内存探针（cluster 104）**：
  `api.memSnapshot(label)` 在三验收点
  （实例化后 / `--version` 后 / 真实 turn 后）
  记录 `{label,byteLength,pages,heapPtr,rss,
  heapUsed,codeSectionBytes,moduleBytes,at}`：
  byteLength 为 linear memory 当前字节数
  （grow 只进不退，尾 reserve 未 commit 不计，
  见 mmap lazy-commit），heapPtr 为 bump 前沿
  （无 sa_heap_ptr 导出时 null），rss/heapUsed
  为 Node `process.memoryUsage()`（浏览器
  null，已披露），codeSectionBytes 为源字节
  解析的 code section（id 10）字节数、
  moduleBytes 为源字节总数；Module/流式源
  无字节可解析，两者 null（已披露），字节源
  引用被保留供解析（已披露）。label 须非空
  字符串否则 EINVAL:1；同名 label 容许追加
  （已披露）。`api.memReport()` 回
  `{snapshots,deltas,sections,codeSectionBytes,
  moduleBytes}`，deltas 为相邻点
  byteLengthDelta/rssDelta（rss 任一 null 时
  null），sections 为全部 section
  `{id,name,bytes}` 表（Module/流式源 null）。
  `api.memReset()` 清空快照。探针只读，不
  grow、不分配 linear memory。
- **JS robots 面（cluster 105）**：
  `api.fsReadRobots(path,{maxBytes?,maxGroups?,
  maxRules?})` 回 `{path,size,groups,sitemaps,
  extensions,groupCount,ruleCount}`，group 为
  `{userAgents,rules,crawlDelay,extensions}`，
  rule 为 `{type:"allow"|"disallow",path}`。
  BOM 剥，NUL EINVAL:1，CRLF/LF/CR 行；
  `#` 起注释剥（含行内，已披露，路径内 `#`
  不可表）；空行忽略、不作组分界（已披露）：
  连续 `User-agent` 行成一组，组内任一非
  UA 字段后下一 UA 行起新组。字段名大小写
  不敏；无冒号行、坏字段名 EINVAL:1 带
  `e.line` 无部分。user-agent 须 `*` 或产品
  token `[A-Za-z0-9_-]`（已披露）；allow/
  disallow 在任何 UA 前 EINVAL，path 须空
  （无限制，保留空串）或以 `/`/`*` 起且无
  空白/`#`/控制符（已披露，百分编码原样
  保留不解码）；crawl-delay 非负数回 number、
  每组至多一次、UA 前 EINVAL（非 RFC9309
  字段，已披露）；sitemap 须绝对 http/https
  URL、任意位置收集入 sitemaps 保序。未知
  字段不丢弃：组内入 group.extensions、首组
  前入顶层 extensions `{name,value}`（name
  原样、value trim；组后未知字段归末组已
  披露）。空文件零组零 sitemap（已披露）。
  caps maxBytes 1048576、maxGroups 1000、
  maxRules 10000，超 EINVAL:1 无部分；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteRobots(path,data,{lineEnding?,
  newline?,maxBytes?,maxGroups?,maxRules?,
  createParents?})`：data 为 group 数组/
  `{groups?,sitemaps?,extensions?}`/读回
  结果。group `{userAgents|userAgent,rules|
  allow+disallow,crawlDelay?,extensions?}`：
  userAgent 与 userAgents 两给须一致、rules
  与 allow/disallow 两给 EINVAL（已披露），
  allow/disallow 数组写序 allow 后 disallow
  （已披露）；校验同读侧，crawlDelay 亦收
  数字字符串（已披露），未知 group/rule/顶层
  键 EINVAL，extension name 为已知字段
  EINVAL。写序顶层 extensions、groups（组间
  空行，组内 UA、rules、Crawl-delay、
  extensions）、sitemaps（已披露）；空 data
  写空文件。lineEnding 缺省 LF 或 CRLF，
  newline 缺省尾换行；先序列化后写目标
  不变。写走 fsWriteCommon（createParents、
  符号链接写穿、硬链接共享 inode、mode/
  owner、watch），回写结果加 text、
  groupCount 与 ruleCount。
  glue 上限 e2e<495000（490693）、fs-only<485000。
- **JS gitignore 面（cluster 106）**：
  `api.fsReadGitignore(path,{maxBytes?,
  maxPatterns?})` 回 `{path,size,patterns,
  patternCount,negatedCount,dirOnlyCount,
  anchoredCount,commentCount,blankCount}`，
  pattern 为 `{pattern,negated,dirOnly,
  anchored,line}`。仅解析/写回、无匹配引擎
  （已披露，`**` 等 glob 原样保留不求值）。
  BOM 剥，NUL EINVAL:1，CRLF/LF/CR 行；
  `#` 起行注释、空行计数不入 patterns
  （注释内容不保留已披露）；`\#`/`\!` 字面
  首字符；`!` 前缀 negated、尾 `/` dirOnly、
  首 `/` 或含内部 `/` anchored（pattern 存
  去 `!`/首尾 `/` 的核心，写回按 anchored
  补首 `/`，含内部 `/` 的 pattern 写回亦补
  首 `/` 已披露）；尾随未转义空格剥、`\ `
  保留一个尾空格（已披露）；`!`/`/` 单独、
  尾 lone 反斜杠、控制符 EINVAL:1 带
  `e.line` 无部分。空文件零 pattern（已披露）。
  caps maxBytes 1048576、maxPatterns 10000，
  超 EINVAL:1 无部分；EISDIR:6、ENOENT:3、
  ELOOP:40。
  `api.fsWriteGitignore(path,data,{lineEnding?,
  newline?,maxBytes?,maxPatterns?,
  createParents?})`：data 为 pattern 数组
  （字符串按读侧解析，空/注释字符串 EINVAL
  已披露；或 `{pattern,negated?,dirOnly?,
  anchored?}`，pattern 以 `#`/`!` 起为字面
  写回转义、尾 `/` EINVAL 用 dirOnly、
  首 `/` 与 anchored:false 矛盾 EINVAL、
  未知键 EINVAL）/`{patterns}`/读回结果。
  空 data 写空文件。lineEnding 缺省 LF 或
  CRLF，newline 缺省尾换行；先序列化后写
  目标不变。写走 fsWriteCommon
  （createParents、符号链接写穿、硬链接共享
  inode、mode/owner、watch），回写结果加
  text、patternCount、negatedCount、
  dirOnlyCount 与 anchoredCount。
  glue 上限 e2e<505000（499205）、fs-only<500000。
- **JS dockerignore 面（cluster 107）**：
  `api.fsReadDockerignore(path,{maxBytes?,
  maxPatterns?})` 回 `{path,size,patterns,
  patternCount,negatedCount,dirOnlyCount,
  commentCount,blankCount}`，pattern 为
  `{pattern,negated,dirOnly,line}`。仅解析/
  写回、无匹配引擎（已披露，`**` 等 glob
  原样保留不求值）；与 gitignore 不同，
  pattern 恒为构建上下文根相对、无 anchored
  字段（已披露）。BOM 剥，NUL EINVAL:1，
  CRLF/LF/CR 行；行首尾空白剥（已披露，
  尾空格 pattern 不支持）、`#` 起行注释、
  空行计数不入 patterns（注释内容不保留
  已披露）；`\#`/`\!` 字面首字符；`!` 前缀
  negated、尾 `/` dirOnly、首 `/` 与 `./`
  清理（pattern 存清理后核心，写回不补首
  `/` 已披露）；空段/`.`/`..` 段、`!` 单独、
  尾 lone 反斜杠、控制符 EINVAL:1 带
  `e.line` 无部分。空文件零 pattern（已披露）。
  caps maxBytes 1048576、maxPatterns 10000，
  超 EINVAL:1 无部分；EISDIR:6、ENOENT:3、
  ELOOP:40。
  `api.fsWriteDockerignore(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxPatterns?,createParents?})`：data 为
  pattern 数组（字符串按读侧解析，空/注释
  字符串 EINVAL 已披露；或 `{pattern,
  negated?,dirOnly?}`，pattern 以 `#`/`!`
  起为字面写回转义、尾 `/` EINVAL 用
  dirOnly、首 `/`/`./` 清理、空段/`.`/`..`
  段 EINVAL、未知键 EINVAL）/`{patterns}`/
  读回结果。空 data 写空文件。lineEnding
  缺省 LF 或 CRLF，newline 缺省尾换行；
  先序列化后写目标不变。写走 fsWriteCommon
  （createParents、符号链接写穿、硬链接共享
  inode、mode/owner、watch），回写结果加
  text、patternCount、negatedCount 与
  dirOnlyCount。
  glue 上限 e2e<515000（507856）、fs-only<510000。
- **JS editorconfig 面（cluster 108）**：
  `api.fsReadEditorconfig(path,{maxBytes?,
  maxSections?,maxProperties?})` 回
  `{path,size,root,preamble,preambleValues,
  sections,sectionCount,propertyCount,
  commentCount,blankCount}`，section 为
  `{name,properties,values,keys,propertyCount,
  line}`，property 为 `{key,value,line}`。
  仅解析/写回、无 glob 匹配/生效合并引擎
  （已披露）；key 小写化、value 保留字符串
  （已知键 root/indent_style/indent_size/
  tab_width/end_of_line/charset/
  trim_trailing_whitespace/
  insert_final_newline/max_line_length 校验
  取值，`unset` 全键允许，未知键保留
  已披露）；BOM 剥，NUL EINVAL:1，
  CRLF/LF/CR 行；`;`/`#` 整行注释计数不保留、
  行内注释不剥留在 value（已披露）；空行
  计数；section 头 `[glob]` 反斜杠转义
  `]`/`\`、头后仅注释可跟、未闭合/空名/
  头后 junk EINVAL:1 带 `e.line` 无部分；
  `key = value`/`key : value` 首分隔符分，
  无分隔符/坏 key/空 value EINVAL:1；
  重复 section 保序保留、重复 key values
  后者胜（properties 全留，已披露）；root
  取 preamble 末个 root 值、无则 null。
  空文件零 section、root null（已披露）。
  caps maxBytes 1048576、maxSections 1000、
  maxProperties 10000，超 EINVAL:1 无部分；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteEditorconfig(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxSections?,maxProperties?,createParents?})`：
  data 为 section 数组/`{root?,preamble?,
  sections?}`/读回结果；preamble 与 section
  properties 收对象或 `{key,value}` 数组，
  value 收字符串/数字/布尔，root 与
  preamble root 两给须一致否则 EINVAL，
  properties 与 values 两给须一致否则
  EINVAL（已披露），未知键 EINVAL；写序
  preamble、空行、section，section 名
  转义 `\`/`]`。空 data 写空文件。
  lineEnding 缺省 LF 或 CRLF，newline
  缺省尾换行；先序列化后写目标不变。
  写走 fsWriteCommon（createParents、
  符号链接写穿、硬链接共享 inode、
  mode/owner、watch），回写结果加 text、
  sectionCount 与 propertyCount。
  glue 上限 e2e<530000（519878）、
  fs-only<525000。
- **JS gitattributes 面（cluster 109）**：
  `api.fsReadGitattributes(path,{maxBytes?,
  maxEntries?,maxAttributes?})` 回
  `{path,size,entries,macros,entryCount,
  macroCount,attributeCount,commentCount,
  blankCount}`，entry 为 `{pattern,dirOnly,
  anchored,attributes,values,line}`，macro
  为 `{name,attributes,values,line}`，
  attribute 为 `{name,state,value}`，state
  为 set/unset/unspecified/value，values
  映射 set=true、unset=false、
  unspecified=null、value=字符串。
  仅解析/写回、无匹配/属性解析引擎、
  macro 使用不展开（已披露）；BOM 剥，
  NUL EINVAL:1，CRLF/LF/CR 行；`#` 整行
  注释计数不保留、行内注释不剥（会作
  坏 attribute 名 EINVAL，已披露），空行
  计数；pattern 引号 C 式（`\"`/`\\`/
  `\n`/`\t`/`\r` 转义）或空白分隔、
  `\ ` 转义空格，负 pattern `!...`
  EINVAL（git 禁止，已披露），`\#`/`\!`
  字面，尾 `/` 为 dirOnly、首 `/` 或含
  `/` 为 anchored（同 gitignore 口径）；
  每行至少一个 attribute（已披露）；
  attribute 形 `name`/`-name`/`!name`/
  `name=value`，名 `[A-Za-z0-9][A-Za-z0-9_.-]*`，
  已知校验 eol=lf/crlf、text 值仅 auto、
  export-subst/export-ignore/ident/binary/
  delta 无值，未知 attribute 保留
  （已披露）；`[attr]name` macro 定义，
  内置 binary 不得重定义 EINVAL；
  重复 attribute 全留、values 后者胜
  （已披露）。空文件零 entry（已披露）。
  caps maxBytes 1048576、maxEntries 10000
  （entry+macro 合计）、maxAttributes
  10000，超 EINVAL:1 带 `e.line` 无部分；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteGitattributes(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxEntries?,maxAttributes?,
  createParents?})`：data 为 entry 数组/
  `{entries?,macros?}`/读回结果；entry
  收字符串行或 `{pattern,attributes,
  dirOnly?,anchored?}`，attributes 收
  字符串/`{name,state,value?}` 数组或
  对象映射（true/false/null/字符串），
  attributes 与 values 两给须一致否则
  EINVAL（已披露），未知键 EINVAL；写序
  macro 在前、entry 在后（读回交错序
  不保留，已披露），pattern 空格转义。
  空 data 写空文件。lineEnding 缺省 LF
  或 CRLF，newline 缺省尾换行；先序列化
  后写目标不变。写走 fsWriteCommon
  （createParents、符号链接写穿、硬链接
  共享 inode、mode/owner、watch），回
  写结果加 text、entryCount、macroCount
  与 attributeCount。
  glue 上限 e2e<545000（536810）、
  fs-only<540000。
- **JS bibtex 面（cluster 110）**：
  `api.fsReadBibtex(path,{maxBytes?,
  maxEntries?,maxFields?})` 回
  `{path,size,entries,strings,preambles,
  comments,entryCount,stringCount,
  preambleCount,commentCount,fieldCount}`，
  entry 为 `{type,key,fields,values,line}`，
  field 为 `{name,parts,value}`，part 为
  `{kind,value}`，kind 为
  string/number/macro；string 为
  `{name,parts,value,line}`，preamble 为
  `{parts,value,line}`，comment 为
  `{text,line}`。仅解析/写回、无样式/
  crossref 解析引擎（crossref 作普通
  field 保留，已披露）；BOM 剥，NUL
  EINVAL:1；entry 定界 `{}` 或 `()`，
  type/field/string 名小写化（已披露），
  key 原样、大小写不敏查重 EINVAL；
  值收花括号嵌套、引号（内花括号须
  平衡）、整数、macro 名，`#` 拼接；
  values 解析 @string 与内置月份
  jan..dec（已披露），@string 可在用后
  定义（两遍解析，已披露），未定义/
  循环 macro EINVAL；重复 field/
  @string EINVAL；`%` 行注释与
  @comment 入 comments，entry 外其他
  文本 EINVAL（已披露，BibTeX 本会
  忽略）；空文件零 entry（已披露）。
  caps maxBytes 1048576、maxEntries
  10000、maxFields 10000，超 EINVAL:1
  带 `e.line` 无部分；EISDIR:6、
  ENOENT:3、ELOOP:40。
  `api.fsWriteBibtex(path,data,
  {lineEnding?,newline?,indent?,
  maxBytes?,maxEntries?,maxFields?,
  createParents?})`：data 为 entry 数组/
  `{entries?,strings?,preambles?,
  comments?}`/读回结果；entry
  `{type,key,fields?,values?}`，fields
  收 `{name,value|parts}` 数组或对象
  映射，value 字符串写花括号（须平衡
  否则 EINVAL）、整数裸写，parts 按
  kind 写回、与 value 两给时单
  string/number part 须一致否则
  EINVAL、macro/拼接 part 以 parts 为
  准（已披露）；type 为
  string/preamble/comment 的 entry
  EINVAL（走对应表，已披露）；未知键
  EINVAL；写序 strings、preambles、
  entries、comments（读回交错序不
  保留、% 注释写成 @comment，已
  披露），空 data 写空文件。lineEnding
  缺省 LF 或 CRLF，indent 0..8 缺省 2，
  newline 缺省尾换行；先序列化后写
  目标不变。写走 fsWriteCommon
  （createParents、符号链接写穿、硬链接
  共享 inode、mode/owner、watch），回
  写结果加 text 与各计数。
  glue 上限 e2e<565000（558639）、
  fs-only<560000。
- **JS desktop 面（cluster 111）**：
  `api.fsReadDesktop(path,{maxBytes?,
  maxGroups?,maxKeys?})` 回
  `{path,size,groups,entry,values,
  localized,actions,groupCount,keyCount}`，
  group 为 `{name,entries,values,
  localized,line}`，entry 为
  `{key,locale,value,line}`。仅解析/
  写回、无 Exec 启动/icon 查找（已
  披露）；BOM 剥，NUL EINVAL:1；
  首组须 `[Desktop Entry]`，其余组
  须 `Desktop Action <id>` 或 `X-*`
  （已披露），重复组/键 EINVAL，
  注释 `#` 与空行跳过不保留（已
  披露）；`Key[locale]=` 入 localized，
  values 只收无 locale 键；布尔键
  Terminal/NoDisplay/Hidden/
  StartupNotify/DBusActivatable/
  PrefersNonDefaultGPU/SingleMainWindow
  须 true/false 回 boolean，列表键
  Categories/Keywords/MimeType/
  Actions/OnlyShowIn/NotShowIn/
  Implements 按未转义 `;` 切分回
  数组（已披露），其余值字符串；
  转义 `\s \n \t \r \\ \;`
  解码、坏转义 EINVAL 带 `e.line`
  无部分；空文件 EINVAL（已披露）。
  caps maxBytes 1048576、maxGroups
  1000、maxKeys 10000，超 EINVAL:1；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteDesktop(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxGroups?,maxKeys?,createParents?})`：
  data 为 group 数组/`{groups}`/
  `{values,localized?}`/读回结果；
  group `{name?,entries?|values?,
  localized?}`，entries 与
  values/localized 两给须一致否则
  EINVAL（已披露）；布尔键须 boolean、
  列表键须字符串数组（写回尾 `;`），
  其余字符串（number/boolean 裸写，
  已披露），未知键 EINVAL；写序
  组序原样、组间空行，注释不保留
  （已披露）。lineEnding 缺省 LF 或
  CRLF，newline 缺省尾换行；先
  序列化后写目标不变。写走
  fsWriteCommon（createParents、
  符号链接写穿、硬链接共享 inode、
  mode/owner、watch），回写结果加
  text、groupCount 与 keyCount。
  glue 上限 e2e<580000（572620）、
  fs-only<575000。
- **JS gitmodules 面（cluster 112）**：
  `api.fsReadGitmodules(path,{maxBytes?,
  maxSubmodules?,maxKeys?})` 回
  `{path,size,submodules,submoduleCount,
  keyCount}`，submodule 为 `{name,path,
  url,branch,update,ignore,
  fetchRecurseSubmodules,shallow,entries,
  values,line}`，entry 为
  `{key,value,line}`。仅解析/写回、无
  submodule init/update 或网络拉取（已
  披露）；BOM 剥，NUL EINVAL:1；仅
  `[submodule "<name>"]` 段（其它段
  EINVAL 已披露），段名大小写不敏、
  name 大小写敏感保真，重复
  name/path/键 EINVAL；键名小写化
  （已披露），`#`/`;` 注释与空行跳过
  不保留、行尾 `\` 续行、双引号值与
  转义 `\n \t \b \\ \"` 按
  git-config 解码、坏转义/未闭合引号
  EINVAL 带 `e.line` 无部分；无 `=`
  键回 true；每 submodule 须非空
  path 与 url（已披露），branch 字符串，
  update 须 checkout/rebase/merge/none
  或 `!<command>`，ignore 须
  none/untracked/dirty/all，
  fetchRecurseSubmodules 布尔或
  on-demand，shallow 布尔（
  true/yes/on/1 与 false/no/off/0/空
  归一，已披露），未知键入 values
  保留；空文件零 submodule（已披露）。
  caps maxBytes 1048576、
  maxSubmodules 1000、maxKeys 10000，
  超 EINVAL:1；EISDIR:6、ENOENT:3、
  ELOOP:40。
  `api.fsWriteGitmodules(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxSubmodules?,maxKeys?,
  createParents?})`：data 为 submodule
  数组/`{submodules}`/读回结果；
  submodule `{name,path,url,branch?,
  update?,ignore?,
  fetchRecurseSubmodules?,shallow?,
  entries?|values?}`，entries 与
  values/字段两给须一致（布尔归一后
  比，已披露）否则 EINVAL，未知键
  EINVAL；写序 submodule 原序、键
  entries 原序后补字段，tab 缩进
  `key = value`，含注释符/引号/反斜杠/
  控制符或首尾空白的值双引号转义，
  true 裸写键名，注释不保留（已
  披露）。lineEnding 缺省 LF 或 CRLF，
  newline 缺省尾换行（空数组写空
  文件）；先序列化后写目标不变。写走
  fsWriteCommon（createParents、符号
  链接写穿、硬链接共享 inode、
  mode/owner、watch），回写结果加
  text、submoduleCount 与 keyCount。
  glue 上限 e2e<595000（587104）、
  fs-only<590000。
- **JS netrc 面（cluster 113）**：
  `api.fsReadNetrc(path,{maxBytes?,
  maxMachines?,maxMacros?})` 回
  `{path,size,machines,default,macros,
  machineCount,macroCount}`，machine 为
  `{name,login,password,account,entries,
  values,line}`，default 同形 name 为
  null（无则 default 为 null），macro 为
  `{name,body,lines,line}`。仅解析/写回、
  无凭据查找或网络使用（已披露）；无
  引号与注释语法、token 为空白分隔
  原样词（已披露）；BOM 剥，NUL
  EINVAL:1；`machine <name>`/`default`
  开条目，`login`/`password`/`account`
  各取一 token 值（可跨行），缺项回
  null（已披露），`macdef <name>` 后
  原样行至空行或 EOF 为 macro body；
  重复 machine/default/键/macro、条目
  外键、未知 token、缺值、macdef 名后
  junk 皆 EINVAL:1 带 `e.line` 无部分；
  空文件零 machine（已披露）。caps
  maxBytes 1048576、maxMachines 1000、
  maxMacros 1000，超 EINVAL:1；EISDIR:6、
  ENOENT:3、ELOOP:40。
  `api.fsWriteNetrc(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxMachines?,maxMacros?,
  createParents?})`：data 为 machine
  数组/`{machines,default,macros}`/读回
  结果；条目 `{name,login?,password?,
  account?,entries?|values?}`，entries
  与 values/字段两给须一致否则 EINVAL
  （已披露），未知键 EINVAL，name/值须
  非空无空白 token（含空白密码不可
  表示，已披露），macro `{name,body?|
  lines?}` 两给须一致、body 无空行；
  写序 machines、default、macros
  （交错序不保留，已披露），tab 缩进
  `key value`，macro 后空行分隔。
  lineEnding 缺省 LF 或 CRLF，newline
  缺省尾换行（空数据写空文件）；先
  序列化后写目标不变。写走
  fsWriteCommon（createParents、符号
  链接写穿、硬链接共享 inode、
  mode/owner、watch），回写结果加
  text、machineCount 与 macroCount。
  glue 上限 e2e<610000（599263）、
  fs-only<605000。
- **JS npmrc 面（cluster 114）**：
  `api.fsReadNpmrc(path,{maxBytes?,
  maxKeys?})` 回 `{path,size,entries,
  values,registries,entryCount,keyCount,
  authCount,commentCount,blankCount}`，
  entry 为 `{key,value,line}`，registries
  为 `[{scope,url}]`（`registry` 的 scope
  为 null、`@scope:registry` 取 scope）。
  仅解析/写回、无 registry 查找、auth
  使用或网络（已披露）；`${VAR}` 环境
  引用原样保留不展开（已披露）；BOM
  剥，NUL EINVAL:1；`;`/`#` 整行注释
  计数不保留、行内注释不剥（已披露）；
  `key=value`，裸 key 回 true，空值回
  `""`，未引号 true/false 回 boolean、
  null/undefined 回 null、双引号值去
  引号并解 `\"`/`\\`（其余反斜杠
  原样，已披露），其余值字符串；重复
  key entries 全留、values 后者胜（已
  披露）；`[section]` 头、含空白/`=`/
  `;`/`#`/括号的坏 key、registry 值非
  非空字符串、控制字符皆 EINVAL:1 带
  `e.line` 无部分；authCount 计
  `_authToken`/`_auth`/`_password`/
  `username`/`email` 结尾键；空文件零
  entry（已披露）。caps maxBytes
  1048576、maxKeys 10000，超 EINVAL:1；
  EISDIR:6、ENOENT:3、ELOOP:40。
  `api.fsWriteNpmrc(path,data,
  {lineEnding?,newline?,maxBytes?,
  maxKeys?,createParents?})`：data 为
  values 对象/`{entries}`/`{values}`/
  读回结果，entries 与 values、
  registries 与 values 两给须一致否则
  EINVAL（已披露），未知结构键 EINVAL；
  值须字符串/有限数/boolean/null，
  boolean 写 `true`/`false`（裸 key 写
  回 `key=true`，已披露），含 `;`/`#`/
  引号/反斜杠/首尾空白或字面
  true/false/null/undefined 的字符串
  双引号转义写回。lineEnding 缺省 LF
  或 CRLF，newline 缺省尾换行（空数据
  写空文件）；先序列化后写目标不变。
  写走 fsWriteCommon（createParents、
  符号链接写穿、硬链接共享 inode、
  mode/owner、watch），回写结果加
  text、entryCount 与 keyCount。
  glue 上限 e2e<610000（609631）、
  fs-only<605000。
- **glue Module 分支修复（cluster 115）**：
  `instantiateSaWasm` 首参 `bytes |
  WebAssembly.Module` 直传定形（komodo
  107753 实测旧后端检出只有 bytes 路径、
  传 Module 解构 `instance` 为
  undefined；muse 107756 派单）。Module
  路径走 `WebAssembly.instantiate(module,
  imports)` 直接得 Instance（不解构
  `{instance}`，那是 bytes 形的返回），
  bytes 保持现 `{module, instance}` 路径
  不变；不加 `options.module`，避免两处
  传参歧义——调用方 `compileStreaming`
  得 Module 后首参直传即可全程流式实例
  化、不驻留整份 wasm Buffer，
  `api.module` 回传同一 Module 供复用多
  实例（内存互不共享），`Promise<Module>`
  亦可；只给 `options.module` 而首参非
  合法 source 仍响亮报错（探针覆盖）。
  glue 上限 e2e<610000、fs-only<605000
  不变。
- **float 修复刀（BEAR 试拼前解冻，cluster 66 后）**：
  寄存器跨槽宽读一律位模式 reinterpret（interp
  统一表示：VFloat 按整数读为 bits、VInt 按浮点读
  为 float_of_bits），读当前（末次定义）槽不读被
  影子的旧同宽槽：f64 槽→i64 `i64.reinterpret_f64`、
  f64 槽→i32 低 32 位、i64 槽→f64
  `f64.reinterpret_i64`、i32 槽→f64（f32 prim 走
  f32 位模式 promote，其余按 prim 符号/零扩展后
  reinterpret）。整数 op（含 neg/not/trunc/zext/
  sext、整数比较、br 条件判零）作用于 f64 槽操作
  数时走 bits（`d = fadd x, x; r = add d, 1` 不再
  width mix，ocaml_round 形）；fptosi/fptrunc 的
  整数槽操作数先 reinterpret 为浮点、sitofp/uitofp
  的 f64 槽操作数先 reinterpret 为整数。Imm@F64
  为位模式（store/return 7 as f64 = bits 7 的
  denormal，非 7.0），NaN payload 与 -0.0 位级直通；
  cluster 58 的数值口径与 test 期望已订正。
- **komodo FS extern 批（2026-12-28，用户「全力配合
  komodo、它开始测试用了」）**：22 个 FS/stat/fd extern
  + `sa_md5` 落 default host（此前缺面响亮抛错），另补
  两缺面 `sa_last_errno()`（单槽、成功不清除）与
  `sa_std_fd_is_terminal(handle,&out)`（web 恒 0、Node
  stdio isTTY）。两套返回约定不混：status 家族 i64
  （0 成功、非零失败且 `sa_last_errno` 为原始 POSIX
  errno：create_dir_mode/set_times_ms/dup_raw/
  canonicalize/open_options/read_dir_entries/read_link/
  remove；dir_entries_len 直回计数、entry 写三 i64 槽；
  exists 0=存在跟随 symlink）与负 errno 家族 i32
  （access/chmod/dup2/fchmod/fcntl/fstat/lstat/pipe/
  stat）；`sa_ioctl` 原始形（FIONREAD 真值、终端请求
  `-ENOTTY` 不假成功）；`sa_md5` 恰写 16 字节。
  handle 编码 `fd+1000000`，与 sa_fd/sa_fs_file 共用
  fd 表（最低空闲分配、stdio 0/1/2 按需实体化、关后
  不复活、dup/dup2/fcntl 别名同一打开描述共享 pos
  且引用计数关、pipe 真方向/EOF/EPIPE、空读
  EAGAIN 同步模型不阻塞披露）；字符串描述符
  len+0/bytes+16。open_options：sa_std 位
  1/2/4/8/16 + custom Linux 位（CREAT/EXCL/NOCTTY/
  TRUNC/APPEND/NONBLOCK/DSYNC/DIRECTORY/CLOEXEC/
  SYNC/O_PATH，未知位 EINVAL 响亮；NONBLOCK 对普通
  文件/目录无读行为变化故接受，web 无 FIFO、Node
  真标志入核）；O_PATH 只读元数据 fd（跟随 symlink、
  断链 ENOENT、000 可、+O_DIRECTORY 非目录
  ENOTDIR=20、fstat 可、read/write EBADF）；目录 fd
  read EISDIR。stat/lstat/fstat 填 144B x86-64 布局
  （web 合成稳定 dev/ino、硬链接身份、nlink、mode
  类型位、atime=ctime=mtime 因 web 只存 mtime 披露、
  隐式目录作目录、pipe FIFO/stdio 字符设备形；Node
  bigint 真字段）。dir_entries 快照（跳 dot/dotdot、
  max_entries 硬截断、kind d_type 形、保留最近 8
  快照回收）。canonicalize 断链 ENOENT 不抄 native
  谎言、read_link 全长不截断。set_times 目录 mtime
  落新 d4 格式、atime web 不存披露。新面 cap_fs
  分类（未授权响亮）；glue 瘦身：新代码单
  komodoFs 段 + saMd5 函数，未导入即整段丢弃。
  net/pty/fork/exec 未动、无假成功。112 项程序内
  探针 web/Node 双跑同程序。
- **54571 行形读数**（合成链式 5456 函数，komodo 全 hello
  源码/计数不在手，披露）：修复前 build-wasm >240s 未完
  （dedup 全局 refine O(函数²) + 无上限单用内联造巨函数 +
  coalesce 超线性）；修复后（SCC 顺序 dedup、批量独立内联
  + body 上限 256、线性 rebuild、coalesce 槽上限 128）
  build 中位 1.67s、wasm 226698B、glue 8106B，Node rc=42
  instantiate 1.47ms / run 10.55ms，Chrome 159 真机 rc=42
  （virtual-time 下 instantiate 读数失真，披露）。

OPFS 已落地（cluster 34，见上条）：async 预载形——工作集载入
内存 overlay、dirty flush 回写，代价是崩溃丢未回写数据 + 预载
体积/时延；OPFS 同步访问句柄（`createSyncAccessHandle`）仅
Worker 内可用，未用。IndexedDB 仍只存授权句柄。小文件/配置/
存档类 localStorage（同步、跨会话、零预载）；大文件走 OPFS；
真本地文件走用户授权。三层同虚拟 FS 接口，SA 面不变。

### 网络请求：fetch 异步面 + seeded 预取

- 同步面：`sa_http_client_req_send`/`sa_http_fetch_bytes` 先消费 seeded
  预取队列 `options.httpPrefetch=[{url,method,status,headers,body}]`
  （与 http server seeded 对称）；Node 无 seed 走 curl；浏览器无 seed
  返回错误码 2/6 + `hostError()`（无同步 fetch，废弃的同步 XHR 不用）。
- 异步面：`api.prefetchHttp(url|{method,url,headers,body})` 真 fetch 后
  入 seeded 队列，随后 SA 同步 send 直接命中；`api.httpSendAsync(...)`
  Promise 形返回 `{status,headers,body,text()}`。
  extern 异步形 `req_send_async`+`async_poll`+`async_take_response`
  浏览器走真 fetch：op 在 JS 事件循环上完成，SA 须跨事件循环轮次 poll
  （紧 poll 循环会饿死 fetch），take 未完成响亮错误 2。
- websocket/SSE 异步句柄表：`sa_http_client_websocket_connect(_v2)` +
  `sa_http_websocket_read/write/poll_v2/close_v2/free(_v2)`，
  `sa_http_client_sse_post/read/poll/status/free`。有 WebSocket/fetch
  流时真连（消息/分片入队），或 seeded 队列
  `{websocketMessages:[...]}` / `{sseChunks:[...],sseStatus}`。
  读非阻塞：ws 空队列返回 3（先 poll_v2，events bit0=可读），
  SSE read 运行中返回 0 字节、poll done 0=运行/1=完成/2=错误；
  ws 发送帧经 `api.websocketSent()` 取回（seeded 形断言用）。
  CORS/混合内容仍受浏览器同源策略约束，host 不绕过。

### 网页用法示例

```js
import { instantiateSaWasm } from './prog.wasm.glue.mjs';
const bytes = await (await fetch('prog.wasm')).arrayBuffer();
const api = await instantiateSaWasm(bytes, {}, ['cap_fs', 'cap_net'], {
  fsRoot: 'myapp',                       // localStorage 前缀隔离
  webFsFiles: { 'config.txt': 'seed' },  // 首次 seed，不覆盖存档
  onStdout: (t) => console.log(t),
});
await api.prefetchHttp('https://api.example.com/data'); // SA 同步 send 命中
const rc = api.instance.exports.main();
const files = api.webFsFiles();          // 导出虚拟 FS 快照
```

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
| cap_fs | 181 fd RAII / 182 mmap | `fd_open`/`fd_read`/`fd_close`/`mmap`/`munmap` | 默认 host Node fs 同步（cluster 14）；浏览器 localStorage 虚拟 FS（cluster 25） |
| cap_host | 183 signal | `signal` | 合成句柄表（cluster 15），不投递 OS 信号 |
| cap_fs | 185 dlopen | `dlopen`/`dlsym`/`dlclose` | 合成句柄表（cluster 15），不加载原生库 |
| cap_fs | 186 sqlite | `sqlite3_prepare`/`sqlite3_step`/`sqlite3_finalize` | 合成句柄表（cluster 15），step 恒 101，不碰 DB 文件 |
| cap_net | 301 http client / 302 http server | `sa_http_client_*`（12）/ `sa_http_server_*`（13） | client Node curl 同步 / 浏览器 seeded 预取 + fetch 异步（cluster 14/25）；server seeded 队列（cluster 15），真 socket 须 host 供给 |
| cap_host | 496–501 npm os/path/util | `npm_totalmem`/`npm_parallelism`/`npm_isabs`/`npm_iseq`/`npm_ns_isabs`/`npm_ns_iseq` | 默认 host 纯 JS（cluster 14） |
| cap_host | 965–968 npm handle | `ee_*`/`os_user_info`/`ui_username`/`hash_*`/`buf_length`/`sa_js_*` | 默认 host JS 句柄表（cluster 14） |

真 host 残余（默认 host 不做、须调用方供给）：真 OS 信号投递、真动态加载、
真 sqlite、http server 真 socket accept、sa_fs chown/link 授权面（watch cluster 54/55/56、symlink/chown/hardlink 模拟层 cluster 55/56 已落地）。
websocket/SSE 在 1936 语料中无 demo（计数为 0），cluster 25 已给异步句柄表形。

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

编译内存 profile（komodo stage1 定位，2026-12-28）：5.45M 行
前端 SA 编译峰值约 3GB。合成 ococ 形程序（分支/调用/字符串
const）三档实测峰值随行数线性：44 万行 stage1 275MiB、
132 万行 696MiB，外推 5.45M 行约 3.0GB 与 komodo 实测吻合。
峰值大头是 parse+verify 的活数据（check 单独 132 万行
545MiB），stage/structured/coalesce/name-section 杠杆对峰值
几乎无影响（只影响耗时与体积）。`build-wasm` 默认把 GC
`space_overhead` 设为 30（默认 120）：132 万行峰值
697→534MiB（-23%），墙钟个位数百分比代价；显式
`OCAMLRUNPARAM` 优先、不覆盖。外推 ococ stage1 峰值约
3.0→2.3GB。更深压峰值需动 parse/verify 表示（字符串驻留、
指令记录瘦身）或流式分段，属后续小节。

parse/verify 表示瘦身（2026-12-28，续上）：指令不再保留
raw 源行文本（`instruction.raw_text` 字段删除；Dce 改为扫描
结构化 body 全部标识符/文本字段保活，注释-only 引用不再
保活，trace/dump 改打印指令 kind+文件:行），const 不再保留
只写不读的 `literal_text`；非缓存路径 flatten 前释放闭包
文件全文 contents（INCLUDE 按需重读，缓存路径仍用入参表
保证与缓存键同字节）；emit 改数组消费并逐行清槽，行表
不再整表驻留到 emit 结束；build-wasm 的 wasm+glue 共用
单次 prepare（shrink 链只跑一遍）。合成同口径实测：
132 万行 stage1 峰值 534→385MiB（-28%）、墙钟 24.8→12.5s，
check 545→397MiB；44 万行 stage1 180→138MiB。wasm/glue
与瘦身前逐字节相同。外推 ococ stage1 峰值约 2.3→1.7GB。

运行内存第一压（2026-12-28，服务器版 Node byteLength 口径）：
linear memory byteLength = 初始页（静态区）+ bump 分配总量，
后端隐藏池约 0，memory max 声明/glue/Node 对 byteLength 贡献 0；
mmap reserve 申请即全额 grow、永不 shrink，munmap free-list 复用。
`sa_mem_free`/`realloc` 改走独立 free list（first-fit + split，
double-free 扫描拒绝，realloc 缩小/容量内原地、放大搬移后旧块入列，
realloc(0) 清零语义不变）：合成 churn 64×1MiB realloc+free 的
byteLength 65.0625→2.0625 MiB，reserve 形 194.0625 不变。
残余：SA `alloc` 对象 `release` 仍 no-op 不复用（下一池子，
需先定 release 边界）；free list first-fit 线性扫描、无 size class；
mmap 新鲜区全量 memset 使 RSS≈byteLength（RSS 池子，非 byteLength）。

运行内存第二压（2026-12-28，alloc 对象 release 复用）：
heap `alloc` 改走 `sa_wasm_mem_alloc`（free-list take 或 bump，
清零语义不变、`alloc_nozero` 不清零，最小 16 字节保证每块
可容 free-list 节点），`release`（`!r`）对 provenance root
改走 `sa_wasm_mem_give` 入同一 free list，与
`sa_mem_free`/`realloc`/`munmap` 共池。边界即 Release_prov
（ASM/interp 共用，防三路漂移）：单定义 heap Alloc root +
home-slot load 继承，多次 release 的 alias 组整组剔除
（ABA 防护）；stack/arena alloc、borrow、scalar、assign、
call 结果、param、@const 的 release 仍 no-op（漏但安全）。
stack alloc 仍 bump（stack-exit restore 回绕），arena alloc
仍 bump（所有权已转 arena/GC）。无 runtime extern 调用时
只注入三个 mem helper + 状态 const，不带整套 thread runtime。
合成同口径：64×1MiB alloc+release churn byteLength
65.0625→2.0625 MiB；100000×24B 小对象 churn
3.0625→0.0625 MiB。残余：free list first-fit 线性扫描、
无 size class（长链 alloc 扫描成本）；glue bump 分配
（allocBytes/makeClosure/descriptor）不取 free list；
arenaRestore 回绕后 free-list 节点可能被 glue bump 覆盖
重用（既有 arena 债）；mmap 新鲜区 memset 的 RSS 池子不变。

运行内存第三压（2026-12-28，free list size class 分级）：
单链 first-fit 改 14 桶（16B–64KiB 幂二分级 + >64KiB
大块独立桶，桶头在状态 const 偏移 80 起，状态 96→192B）。
take 从请求尺寸所属桶起向上找首个合身块（桶内 first-fit，
split 余块按自身尺寸入对应桶），小请求不再切碎链头大块、
大请求不再扫小块长链；split/coalesce 语义不变（本池
仍无 coalesce，munmap 池独立不变）。double-free 拒绝改
header 高位标记 O(1)（入列置位、take 清位），不再全链
扫描，拒绝语义不变。合成同口径：5000 个 4096B 块入列后
2000 次 1MiB alloc/free，Node 墙钟 2032.7→240.4ms，
byteLength 20.625MiB 不变；64×1MiB churn 2.0625MiB、
小对象 churn 0.0625MiB 均不回退。残余：桶内仍
first-fit（同级碎片不合并）；glue bump 不取 free list；
arenaRestore 陈旧节点债不变。

code section 瘦身（2026-12-28，structured/coalesce 打通
ococ 规模）：structured 分析原为 nblocks² dominator
矩阵 + 逐块重扫 loop 表，合成 8k 菱形函数（24k 块）
46s OOM 5.9GiB（NO_STRUCTURED 也付，分析在 env 检查前），
大程序只能走 dispatch 形（syn20k 实测 +30B/函数，
code +22%）。改 Cooper idom + tin/tout 支配查询、
时间戳 natural-loop 走（count/min/max）、区间扫掠
laminar/region、header/latch/target/depth 哈希查找，
全迭代无块数级递归；peephole rewrite 改尾递归累加器、
decode 构造栈改数组 O(1) br 深度查询。资格语义不变：
syn20k 七组合体积与改前逐字节同量，mega8k structured
6.9s/68MiB、417290B vs dispatch 608595B（-31%）。
coalesce：>128 slots 改保守 live-interval 着色
（区间 [首定义, 末使用]，使用在 loop 内延到 latch，
末定义也延区间；小函数保留精确干涉图），默认 cap
128→32768（SA_WASM_COALESCE_MAX_SLOTS 可调，钳
131072）。mega8k structured+coalesce 353459B
（vs 不 coalesce 417290B，-15%；编译时间约翻倍，
第二遍 emit）。残余：interval 比干涉图保守（同级
合并更少）。

name section 剥离 + glue 流式入口（2026-12-28，komodo
排队项）：name section 缺省保留（trace 映射
wasm-function[N]→SA 函数名）；`build-wasm
--strip-names` 显式剥离省体积、`--names` 强制保留，
flag 胜 `SA_WASM_NAMES=0|1` env，两 flag 同给或 env
未知值响亮报错（不再静默保留）。小探针实测
324→290B（-34B），ococ 规模 name section 约
1.27MiB（komodo 读数）整段可省；剥离后实例化/运行
不变（探针覆盖）。glue `instantiateSaWasm(source,
host, grants, options)` 的 source 除旧 bytes
（BufferSource，兼容不变）外接受已编译
`WebAssembly.Module`（glue 不驻留整份 wasm Buffer，
一 Module 多实例、内存互不共享）、`Response`/
`Promise<Response>`（instantiateStreaming，需
application/wasm）、`ReadableStream`/`Blob`（包成
流式 Response）、string/URL（fetch 后流式）；其余
形状响亮报错。新增 `compileSaWasmModule(source)`
同形入口（Module 直通、Response 走
compileStreaming、bytes 走 compile），返回值
`api.module` 暴露已编译 Module 供复用。

mmap reserve 懒提交（2026-12-28，PROT_NONE 分段
commit）：canonical `mmap(prot=0)` 只推进堆 VA 前沿
（16 对齐）不 `memory.grow`、不清零，尾部 64MiB
reserve byteLength 实测 64.0625→0.0625MiB；内建
`mprotect(addr,len,prot!=0)` 分段 commit（grow 到
段尾，8+8MiB 两段实测 16.0625MiB，commit 段零填充
由 grow 新页保证）；`mprotect(prot=0)` 不 de-commit
（memory 不能 shrink，披露），坏 addr/len=0 EINVAL、
grow 失败 ENOMEM。边界（探针钉死）：线性内存连续，
reserve 之后再分配越过它时 grow 覆盖整段
byteLength 回到 64.0625MiB——interior reserve 不省
byteLength（RSS 仍页懒，未触页不驻留），只有尾部
reserve / 前缀分段 commit 省；gc_init 交错预留形
须把大 reserve 排尾或接受 byteLength 全额。
相容：RW mmap 复用 free 块先 commit 再清零；
munmap 入列先 commit 16B 节点头（尾部 reserve
munmap 至多 grow 一页）；prot=0 不取 free list
（恒新 VA，churn 循环 VA 只进，披露）；未 commit
段直接读写 trap（旧「已提交零填充可写」语义作废，
探针改先 mprotect）。

glue 分配取 free list（2026-12-28，运行内存第四压）：
host 侧分配（`allocBytes`/`allocZero`/env descriptor/
`makeClosure`）改走导出的 `sa_wasm_mem_alloc`/
`sa_wasm_mem_give`，与 `sa_mem_free`/`realloc`/
alloc-release 同一 size-class free list 共池：8 对齐、
最小 16 字节、ptr-8 处 8 字节尺寸 header，`allocZero`
与 `api.memAlloc(size)` 清零，`allocBytes`/`makeClosure`
写入前不清零（内容全覆盖）。`sa_env_buffer_free`
不再 no-op，descriptor 块入池复用；程序对 host 块
`sa_mem_free` 同样有效；double-free 由 give 的
header 高位标记拒绝，语义不变。mem helpers 的注入
条件扩到「模块 import 任意 extern」（default-host 面
可能分配），alloc/give 导出供 glue；纯模块（无
extern、无 heap alloc/release）不注入，glue 走旧
bump fallback（free list 本为空）、`api.memFree`
no-op（漏但安全）。新增 `api.memAlloc(size)`/
`api.memFree(ptr)` host 入口。合成同口径：64×
sa_env_get 1MiB descriptor + buffer_free churn
byteLength 64.0625→1.0625MiB；程序 release 的块
被 `api.memAlloc`/`makeClosure` 原址复用（探针
覆盖）。残余：arenaRestore 回绕后 free-list 节点
陈旧债不变；handle 型 buffer（read/dir/metadata）
的 data 块靠程序 `sa_mem_free` 回收，handle free
本身只删 JS 表项。

arenaRestore 陈旧节点清理（2026-12-28，运行内存第五压）：
`arenaRestore(ptr)` 回绕 bump 前沿前先调用导出的
`sa_wasm_mem_arena_restore(ptr)`，过滤 14 个 size-class
free-list 桶与 munmap 池：节点块不完全在 ptr 以下
（块尾 > ptr，含跨界节点）一律摘除——回绕后 bump
再分配会与陈旧块别名（探针红：checkpoint 上方
alloc/free 后 restore，两次 memAlloc 返回同址）；
完全在 ptr 以下的节点保留复用（探针覆盖原址复用）。
munmap 节点同口径（块尾 > ptr 摘除）。helper-less
纯模块无池，glue 只回绕 heap 指针即精确。调用方仍须
保证无活引用指向回绕区（arena 语义不变）；restore 到
任意 ptr（非 checkpoint 值）同规则过滤。残余：handle 型
buffer data 块回收口径不变（见上）。

free-list 相邻块合并（2026-12-28，运行内存第六压）：
`sa_wasm_mem_push` 入列前扫描全部 14 个 size-class 桶，
与物理相邻的 free 块合并（块跨度为 ptr-8 header 起、
ptr+size 止；相邻即一端恰接另一端 header），合并回收
中间 8 字节 header，重复扫描至无相邻块（桥接两块、
链式多块一次入列全合并），合并后按新尺寸入对应桶
（跨桶迁移）。take split 的余块入列同走合并。double-free
语义不变：合并块 header 高位标记拒绝重复 give，被吸收
块的旧 header 留在合并块内部仍带标记，其 ptr 重复
free 同样拒绝（探针覆盖）。arenaRestore 过滤相容：
合并节点按合并后块尾判定，跨界整节点摘除（此前两
节点时 ptr 以下那块可保留，合并后整块摘除，安全但
少复用，披露）。合成碎片 churn 同口径：64 轮
alloc 2×512KiB、free 两块、alloc 1MiB、free，
byteLength 65.0625→1.0625MiB（无合并时 1MiB 每轮
bump）。残余：入列扫描全桶为 O(池节点数)，take 仍
桶内 first-fit；munmap 池与 free-list 桶之间不跨池
合并（mmap 块与 alloc 块相邻不拼）。

munmap 池与 free-list 跨池相邻合并（2026-12-28，
运行内存第七压）：入列扫描两池——`sa_wasm_mem_push`
（alloc free/release/take split 余块）扫描 munmap 池，
`munmap` 扫描 14 个 size-class 桶；物理相邻（alloc 块
跨度 ptr-8..ptr+size 与 munmap 节点 addr..addr+len
一端恰接另一端）即吸收合并，重复扫描至无相邻
（桥接两池多块一次全合并）。合并块归属 munmap 池
（节点跨度为合并全跨度）；alloc take 桶内无合身块时
跨池扫描 munmap 节点（addr 8 对齐、len>=size+8，
header 占 8 字节，commit 到取用段+余块头，余块经
mem_push 再入列可继续合并），mmap 池内无合身节点时
跨池扫描桶块（跨度 cap+8>=len，返回 header 起址，
余块同走 mem_push，16..23 字节余块入 munmap 节点）。
语义边界：与任一池节点重叠（非相邻）入列拒绝——
alloc double-free 跨池合并后重复 give 拒绝、重复
munmap 合并区 EINVAL（探针覆盖）；未 commit 的
reserve 段被 alloc 跨池取用时先 commit 取用段
（grow 到该段尾，懒提交收益保留在未取用余段）；
addr 非 8 对齐的 munmap 节点不供 alloc 取用（仍供
mmap）。arenaRestore 过滤相容：合并节点在 munmap
池按合并块尾判定，跨界整节点摘除。合成跨池碎片
churn 同口径：64 轮 mmap 512KiB+相邻 alloc 512KiB、
munmap+free、alloc 1MiB、free，byteLength
2.0625→1.0625MiB、合并复用 64/64（无跨池合并时
两池各自复用但 1MiB 块另占一跨度）。残余：入列
扫描两池 O(池节点数)，take 桶内/池内 first-fit；
mmap bump 块 header 8 字节在 munmap 节点跨度之外，
与前邻 alloc 块之间留 8 字节缝不拼（mmap 块后邻
alloc 块无缝可拼）。

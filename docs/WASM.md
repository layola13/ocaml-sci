# WASM 后端（xiaohuoche-wasm 分支，单元 1-8）

`sa build-wasm prog.sa -o prog.wasm` 直接把 SA IR 发射为
WebAssembly 二进制（wasm32 + bulk-memory），不经 LLVM/C/zig cc。
裁判参照：sci（Zig）`src/emit_wasm/{encoder,sections,opcodes}.zig`
的 section id / opcode 编号；sci 自身 build-wasm 走 LLVM 或 C
回退路线，本工程直接发码。

## 值模型

- 每个 SA 寄存器 = 一个 wasm local。整数/ptr/blob 为 i64
  （地址在访存时 wrap 成 i32，模块保持 wasm32），f32/f64
  寄存器为 f32/f64 local；比较结果为 i64 的 0/1。
- 函数结果同此映射：i32/u32 等结果以 i64 返回（JS 侧 BigInt），
  void 无结果。`@main` 与 `@export` 函数导出，内存导出为 `memory`。
- `@extern` 从 `env` 模块导入同名函数；指针/i64 跨界为 BigInt。
  `tools/wasm_run.mjs` 是 Node 宿主：print 家族
  （sa_print_bytes/sys_print/sa_std_println）、sa_time_unix_*/
  instant_ns/sleep_*、sa_env_has/set_var/remove_var（interp
  返回码）、sa_modstate_get/set_u64、sa_math_*（f64）；未提供
  的 extern 调用时响亮抛错。argv：sys_argc/sys_argv
  （argv[0]=wasm 路径，`--` 后为程序参数，NUL 结尾）。fs 标量
  子集：sa_fs_read_file/read_to_string（fallible [status,handle]，
  interp 错误码 ENOENT=3 等）、read_buffer_data/len/free、
  sa_fs_write_file。宿主分配（argv/fs 缓冲）grow 内存后把导出
  的 heap global 推过该区，程序 alloc 不覆盖。fallible 导出返回 [status,payload]，
  宿主退出码 = status 非零取 status 否则 payload。

## 内存与控制流

- `@const` 字节放在 offset 1024 起的 active data segment
  （utf8/hex/struct/repeat；vtable 槽存被调函数 index 的 i64）。
  文本字面量值（`"..."` 操作数）去重 intern 在 @const 之后同一
  data segment 区，值为其地址（单元 2）。
- `alloc`/`stack_alloc`：16 字节头块（[size][magic/next] 在用户
  指针前），地址有序 first-fit free-list 优先回收块，不足时 heap
  global bump + `memory.grow`（单元 8）：alloc 对过大回收块
  split（余块 >= 头+16 保持 free），release 与物理相邻的 free
  邻居 coalesce。`release` provenance 是 must-owning 分析（单元
  8）：寄存器非参数且每个定义都产生 owned 堆块才回收——heap
  alloc（stack_alloc 在本后端 heap-backed，照常回收；
  arena_alloc ownership 已离开到 arena，除外）、assign/try/
  raw-cast/assume-safe 链、null assign、`^ptr`（Move）call 返回、
  must-return-owning 的 defined callee（每条 return 给 owning
  寄存器或 null，call graph 最小不动点，递归本身不证明
  ownership；含 `ptr!` try 结果）、untracked extern ptr 返回、
  call_indirect 返回（carried sig 指向 borrowed-return callee
  时除外）。值逃逸过的寄存器（store 成值、by-value/move/raw
  传参、transfer；assign/try/raw-cast/borrow alias 传播）release
  也不发码——ownership 已随逃逸目标走，SA 代码常把 call 返回的
  handle 存 slot 后 release 寄存器再 load 回来，真回收会 free
  掉 slot 仍指向的块（962/964 vec 实证）。借用（`&ptr` 返回/
  borrow/assume-borrow）/内部指针（ptr_add）/load/arena/浮点
  寄存器 release 不发码；
  发码的 release 仍校验 heap 范围+头 magic+块 size（对齐、>=16、
  不越 heap top），重复 release、const 指针、stale alias 均为
  no-op，不 double-free。
- fallible 函数多值返回 (i64 status, payload)；fallible 调用
  结果寄存器带 companion status local，`load r+0`=status、
  `load r+8`=payload。`try`（`v = ? r`）status 非零时：fallible
  调用者传播 (status,payload)，普通调用者返回裸 status（asm
  rax/rdx 约定）。`early_return`：fallible 返回 (1,0)，普通
  整数返回 1（注：early_return 行形当前 flattener 不接受，
  既有问题，非 wasm 面）。
- 标签/跳转是任意 CFG：先试整函数结构化发射（单入口循环头
  block/loop/br、forward join block、fallthrough，单元 22），
  成功则无 dispatch；否则单入口循环段成结构化 region unit，
  其余段走 dispatch loop（pc local + br_table 分发到逐 unit
  block）兜底，referee 接受的标签图都如实发射。
- `call_indirect` 经 funcref 表（表 index = 函数 index，
  定义函数排在导入之后）。

## 已覆盖指令

alloc/stack_alloc/release、try、load/store（各宽度符号/零扩展）、原子
load/store/cmpxchg/rmw（单线程降级）、fence、borrow/move/release/
assign/raw_cast/assume_*/transfer、整数与浮点 op 全族（除 v128 与
ctsel）、ptr_add、jmp/br/br_null、call/call_indirect、return/
early_return、panic/panic_msg（unreachable）、memcpy/memmove/
memset（memory.copy/fill）。

## 响亮报错（未覆盖，不静默误编译）

- 非空模板 native 逃逸（空模板为 no-op，与 interp/asm 一致）、
  va_*、v128 op（interp 同样响亮拒，已对齐）。
- 单元 39 补齐：ctsel/ctsel_mask（select 降级）、rdtsc
  （合成 sa_time_unix_ns 导入，墙钟微秒对齐 interp）、
  `@sys_exit`（宿主 env.sys_exit 哨兵展开设退出码）。

## 验证

语料普查（tools/wasm_census.py）：rosetta+js 共 1942 程序，interp
作 oracle 对比 stdout+rc。单元 5 通过 1880（96.8%）；单元 6 补齐
宿主面（fmt/malloc/fd/npm/ee/hash/task/chan/sync/coop/global/
compress/multipart，interp stub 语义；table 恒发恒导出供宿主回调
spawn/coop 入口）后通过 1927（99.2%），host 缺 0、trap 0；
余 build_fail 8（2 native 响亮+6 预期拒绝）、oracle 超时 4
（http 301/302）、mismatch 3（2 oracle 自身 panic、1 random 非确定）。
详见 RESULT-WASM-UNIT5.md / RESULT-WASM-UNIT6.md。单元 7 补
net/http 宿主面（tools/wasm_net_host.mjs）：真 socket 在 worker
线程，wasm 主线程 Atomics.wait 同步桥（1ms 轮询，waitAsync 在
Node 24 worker 不唤醒）；http client/server（含 v2、async 同步
模型、fetch_bytes、重试包装）、SSE（post/read/poll/turn）、
websocket client/server（帧编解码、掩码、ping→pong）、
net tcp/udp/addr parse-format，语义与错误码镜像 interp。
301/302 对 node 对端 loopback 均 ok，examples/http_loopback_*
wasm 对 wasm（http+ws+udp bind+addr）双 ok；普查复跑仍
1927/1942（oracle 对 301/302 仍超时，无回归）。阻塞 op 上限
默认 120s（WASM_NET_TIMEOUT_MS），interp 无限阻塞处宿主响亮
失败。http2/3、netx 仍未提供（响亮抛错）。
详见 RESULT-WASM-UNIT7.md。单元 8 做 call 返回 provenance +
free-list split/coalesce（见上内存段）：examples/
release_provenance.sa 精确断言 split 偏移（256 切 32+32+160）、
coalesce 后整块回归、^ptr/ptr!/call_indirect 返回回收复用、
borrowed/interior/load stale alias/arena/float release
no-op、500 轮双块 alloc/release 压力；普查复跑仍 1927/1942。
详见 RESULT-WASM-UNIT8.md。单元 9 补 sa_std_net 大面（interp
166 名分五小节逐节推报）：9a misc/addr（错误码/摘要/hostname/
接口 JSON/解析/addr list/format/reverse/close/last_error）、
9b tcp 核心（connect/timeout/listen/accept/read/peek/write/
vectored/poll_wait）、9c tcp opts/clone/raw_fd/send_file
（opts 存值照 interp、try_clone refcount 别名、raw_fd 无真
socket、send_file 无 fs 句柄面恒 2）、9d udp 全族+sockopt
透传+raw_socket（校验照 interp 后权限状态 4）、9e unix
stream+datagram（datagram 由 worker 内 python3 helper 持
socket，udp 族函数共表路由）。examples/std_net_*.sa 五例
wasm 与 interp 双 ok；普查复跑仍 1927/1942，host 缺 0。
详见 RESULT-WASM-UNIT9.md。单元 10 补 http2/3 + netx：
10a 恢复 dune（apt ocaml 4.14.1 + dune 3.14.0，clean build
rc=0）；10b http2 纯面（supported/JSON/settings 打包解包/
server handshake/probe buffer）；10c http2 h2c client 真连接
（HPACK Huffman+动态表解码，url/connect 失败返 error-JSON
句柄 quirk）；10d quic/http3 面（node 无 QUIC 栈，照 interp
缺库路径 supported=0/构造 -1/坏句柄码，不假造传输）；
10e netx reactor（accept/http/ws/raw 分类 ticket 队列）。
examples/http2_misc.sa、http2_client.sa、quic_misc.sa、
netx_server.sa wasm 与 interp 双 ok。
详见 RESULT-WASM-UNIT10.md。单元 11 合并 bear 最新头，普查
差分零差异。单元 12 分诊 mismatch 3：全 oracle 侧（973
random 53-bit 网格、hashmap/hashset interp Release 无 escape
分析），修 interp 后普查 1929/1942、mismatch 0。单元 13
分诊 build_fail 8：117 空模板 native 逃逸 wasm 改 no-op
（照 interp/asm，非空仍响亮）、6 预期拒绝 demo 普查改
both-reject 逐字相同错误记 pass；普查 1937/1942、
build_fail 0，余 oracle_fail 5（301/302×2 oracle 超时 +
963 并行负载超时抖动）。详见 RESULT-WASM-UNIT13.md。单元 14
分诊 oracle_fail 5：301/302 是普查无对端双双阻塞，普查改每
阶段配本地对端（301 echo 服务器、302 POST 客户端，锁串行）；
963 是 oracle 本身慢（单跑 2.0s），普查改 oracle 超时重试
一次 3x 时限并记录；普查 **1942/1942 全 pass**，build_fail/
oracle_fail/mismatch/host 缺/trap 全 0。详见
RESULT-WASM-UNIT14.md。单元 15 跟随 bear 新头 `0250c53`
（0663ad7 后 7 笔）干净合并，普查复跑仍 **1942/1942 全
pass**，逐例差分零移动。详见 RESULT-WASM-UNIT15.md。单元 16 性能/体积对拍
（tools/wasm_bench.py）：语料抽样 wasm 中位 727B、gzip 中位
462B；合成计算 wasm 净时间快 interp 50-460x，短程序输在
node 启动 ~90ms。体积异常根因是无 DCE 且 sa_std 全库
@export；发射器加 reachability DCE（根 main/Test/Ffi/Gpu/
vtable 槽，有 main 时 Exported 非根、无 main 库模块保留，
死函数保索引发 unreachable stub，死导出条目删除）：81_kv_store
42497→8888B、963 20831→7281B，普查仍 1942/1942。详见
RESULT-WASM-UNIT16.md。单元 17 extern 导入裁剪：量化抽样未用
导入 81/344（963 独占 69/75、1724B），布局期按 DCE 可达集过滤
导入表再赋函数索引（call/vtable/element/export 全走 func_index
一致重映射）：963 7281→5472B、81 8888→8767B，抽样中位 727B
不变，普查仍 1942/1942。审计工具 tools/wasm_import_audit.py
（SA_WASM_AUDIT=1）。详见 RESULT-WASM-UNIT17.md。单元 18 启动
优化：net 宿主解析占宿主开销过半，wasm_run.mjs 改懒加载
net/zlib/os + 同步实例化，hello 超 node 空跑开销 25.3→
5.4-8.4ms，普查仍 1942/1942。详见 RESULT-WASM-UNIT18.md。
单元 19 wasm 与 js 差分（sunny-js 只读引用）：1942 例 1865
一致、wasm_wrong 0，非一致全 js 侧（数值宽度/i64 舍入 23、
宿主面未长 41、响亮拒绝 10）。详见 RESULT-WASM-UNIT19.md。
单元 20 体积优化（tools/wasm_size_audit.py 量化）：alloc/
release 内联对 ~605B/对是主项，可达位点 >=2 抽共享
$alloc/$release helper（单例内联）、scratch locals 按需
声明、locals 同类型 run 分组、data 段相邻合并、trunc 短
编码（extend*_s/wrap+extend）：语料抽样总 200655→158374B
（-21.1%）、中位 727→620B、max 8767→4048B，examples 总
67580→35828B（-47.0%），普查仍 1942/1942。详见
RESULT-WASM-UNIT20.md。单元 21 性能优化（tools/wasm_perf.py
放大合成例 + tools/wasm_perf.mjs 进程内 ABAB 计时）：段尾
jmp/br 直落下一段免 dispatch、单段无分支函数直行、cmp+br
与 ptr_add+load/store 段内 peephole 融合。loop20m
131.5→49.9ms（0.379x）、mem20 144.5→96.7ms（0.669x）、
alloc500k 9.63→8.96ms、fib28 持平，普查仍 1942/1942。
详见 RESULT-WASM-UNIT21.md。单元 22 结构化 loop 变换
（tools/wasm_loop_audit.py 量化：语料抽样循环头 20/20 单入口）：
整函数结构化试发射 + region unit + dispatch 兜底，回边/
continue/exit/forward join 全结构化 br。loop20m
49.2→23.9ms（0.486x）、mem20 95.2→32.3ms（0.339x）、
alloc500k 8.76→7.48ms（0.853x）、fib28 持平；语料抽样体积
总 150295→144123B（-4.1%）、中位 595→574B，普查仍
1942/1942。详见 RESULT-WASM-UNIT22.md。单元 23 assign
拷贝消除（tools/wasm_copy_audit.py 量化：语料 assign 多为
立即数、reg 拷贝稀少，热型为循环 acc=acc2/i=i2）：发射前
IR 改写，生产者相邻单用拷贝（中间可隔无关 release、非
owning dst 的 release）重命名生产者 dst 并删拷贝，自拷贝/
死拷贝删除；borrow/assume_borrow/try 不作拷贝消费者以保
provenance/status 语义。合成例体积 -8/-8/-12B、examples
总 -24B、语料抽样不变；perf 进程内 ABAB 与 A/A 噪声内持平
（V8 已合并 get/set），普查仍 1942/1942。详见
RESULT-WASM-UNIT23.md。单元 24 与 js 差分复跑（sunny-js
aefe310e）：一致 1865→1898（js 宿主面长齐 +33），js_wrong
23 逐例未变，wasm_wrong 仍 0，普查仍 1942/1942。详见
RESULT-WASM-UNIT24.md。单元 25 宿主启动再优化：复测宿主
开销仅 ~1.6ms，wasm_run.mjs 自身 parse 0.75ms 占半；unit6
宿主面（fmt/chan/sync/multipart 等 ~20KB）拆
tools/wasm_host_ext.mjs 与 net 宿主同法懒加载（名字前缀
路由、另一文件兜底），核心 30354→10638B、parse
0.75→0.26ms，hello ABAB -0.8ms；census/diff/bench spawn
带 NODE_COMPILE_CACHE 再 -1.0ms。普查仍 1942/1942。详见
RESULT-WASM-UNIT25.md。单元 26 体积再优化：审计扩
导入/导出名、type 使用、opcode/模式普查。无可达
call_indirect/vtable/宿主回调导入的模块省 table+element
段与 "table" 导出（209/243）；非负 load/store offset
折入 memarg；函数体 peephole set+get->tee、const0+eq->eqz。
语料抽样总 144123→129974B（-9.8%）、中位 574→519B，
examples 总 34874→32868B（-5.8%），普查仍 1942/1942。
详见 RESULT-WASM-UNIT26.md。单元 27 性能再优化
（tools/wasm_perf_audit.py 量化：alloc 98% const-size、
单用 producer 1545、alloc/release ~5.8ns/对为最大单项）：
const-size alloc normalize 编译期折叠；alloc 精确适配
表头快路径与 release 空表快路径（验证链不变）；
单用 producer 栈转发直发 consumer 操作数槽（owning/
fallible/status dst 排除，不可 trap 者可跨无关 release，
cmp-br 融合亦跨 release）；dead 纯 producer 消除。
进程内 ABAB 中位15 累计：fib28 4.10→1.79ms（0.436x）、
alloc500k 2.88→1.82ms（0.631x）、loop20m/mem20 持平，
普查仍 1942/1942。详见 RESULT-WASM-UNIT27.md。单元 28
体积再优化：审计扩未用/set-only local 与 const/模式
普查。死 defined 函数彻底删除（索引经 func_index
重映射，unit16 的 4B 桩取消）；函数体后处理 local
压缩（未引用删声明重编号、set-only 改 drop、get-only
改 const 0，含 pc/aux scratch）；heap magic 缩至
32 位（每 alloc/release 站 -5B）。语料抽样总
134633→130612B（-3.0%）、中位 531→514B，examples
总 30867→30515B，普查仍 1942/1942。export/import
名缩短（约 3200B）属宿主契约变更，未做待裁。详见
RESULT-WASM-UNIT28.md。单元 29 启动再优化：复测宿主
开销 ~2.6ms、net 首 import 6.85ms 为剩余主项；http2
纯面+quic/http3 缺库面逐字拆 tools/wasm_host_pure.mjs
懒加载（probe 句柄状态 core 持有保跨面读回，
packSettings 经 core 懒传 net client），http2_misc
ABAB 99.2→85.1/86.8ms。普查仍 1942/1942。详见
RESULT-WASM-UNIT29.md。单元 30 性能再优化：fallthrough
if{br} 折 br_if（语料 353 处，perf 持平、体积 -6~-9B/模块）；
链式栈转发（ptr_add→load→op、call→add，consumer dst 单用
递归转发，no-op release 可被 trap producer 跳过，后段 gap
只跳 no-op release 防提前释放）；release 堆顶回退定价为负
（alloc500k 1.142x）已回退。ABAB fib28 0.952x、其余持平，
普查仍 1942/1942。详见 RESULT-WASM-UNIT30.md。单元 31
体积再优化：函数体后处理加 terminator 后死码消除
（显式 return 后默认返回值尾巴整删，语料 -1115B）、
恒等 const-op 整删（x+0 等）、extend;i64.eqz 折
i32.eqz、pure producer;drop 整删，peephole 改不动点
迭代。语料抽样总 128820→127392B（-1.1%）、中位
509→503B，examples 总 30411→30221B，普查仍
1942/1942。审计模式计数全归零；剩余为契约项
（export/import 名缩短待裁、memory64 去 wrap）。
详见 RESULT-WASM-UNIT31.md。单元 32 启动再优化：
分段复测 node 空 83.3ms、hello 86.3ms（宿主 +3.0）、
http2_misc 91.4、quic_misc 88.9；新定位 net 首 rpc 的
worker 桥启动 93-120ms（空 worker 地板 70-93ms，isolate
启动本身，缩源码无用）。桥逐字拆
tools/wasm_net_bridge.mjs，core 按 Module.imports 含
net 名（pure-only 不算）在 instantiate 前 startBridge，
启动与 main 首 rpc 前执行重叠；net host parse 仍懒加载，
worker unref 不挡退出，WASM_NET_EAGER=0 回懒启动。
ABAB sleep60+listen 264.6→188.7ms、立即 listen
203.6→187.4、std_net_tcp 233.9→217.4、hello 不变。
普查仍 1942/1942。详见 RESULT-WASM-UNIT32.md。单元 33
性能再优化：复测基线时发现 unit31 peephole 解码器把
memory.fill(fc11) 读成双操作数，错位后死码过滤删函数体
剩余部分（mem20/loop_mem rc=0 无输出，普查语料无 memset
未暴露），已修 fc 子码元数与转发 memmove 误发
table.init，加回归钉。分支条件取反（整数 cmp 取反
opcode、br/br_null 省 eqz，float 因 NaN 保留）+ eqz 对
消去；alloc dst=0 后移、release 删冗余 size 回写与独立
零检查（范围检查蕴含）。ABAB 累计 fib28 0.964x、
alloc500k 0.967x、loop/mem 持平；loop 旋转定价 1.003x
不实施。普查仍 1942/1942，test_wasm 68/68。
详见 RESULT-WASM-UNIT33.md。单元 34 体积再优化：
peephole 删 return 紧贴函数 end（477 站）与 br 0 紧贴
block/if end（构造栈判 loop 回边保留，248 站不动），
const;const;binop/cmp 折叠（28 站，无 div/rem）；heap
magic 0x5a17f00d（sleb 5B）换 -8191（sleb 2B），每
alloc/release 站 -3B（tag 区分度下降已披露：header 字
恰为 -8191 且 size 亦过校验的 stale/interior release
会漏过，与任何固定 tag 同类；free 覆盖 link 永不等于
它，双重释放仍必抓）。语料抽样 125040→123216B
（-1.5%）、中位 490→483B，examples -0.7%。普查仍
1942/1942，test_wasm 69/69。详见 RESULT-WASM-UNIT34.md。
单元 35 启动再优化：分段复测 node 空 85.4ms、hello
85.1（宿主噪声内 0-3ms）、http2_misc 90.3、quic_misc
90.6；eager A/B 发现误触发——sa_std_println 是 core 名
却命中 net 名模式，只导入 core 名的程序白付 worker
启动+退出 ~15ms（host_text 100.1 vs eager0 85.1）。
eager 判定排除 core envTarget 名后 host_text 84.2ms，
真 net 路径收益保留（std_net_misc 173.7 vs eager0
192.0、tcp 216.1 vs 225.0）。地板仍是 node 本身
~83-85ms；剩余最大宿主片是 net 首 import parse
3.59ms/152KB。普查仍 1942/1942，test_wasm 69/69。
详见 RESULT-WASM-UNIT35.md。单元 36 性能再优化：
审计扩 rel_fresh/call 形状计数（语料 rel_fresh 55/202、
call_leaf_small 157/278）；leaf 内联定价持平（V8 已
内联）不实施。fresh-release 快路径：owning、每 def 皆
非 arena Alloc、单 release 站、同段 alloc 在前、无别名/
逃逸使用的寄存器，free-list 空时跳过 range/magic/size
校验直链 head，非空回落全校验（double-release/coalesce
行为不变）；alloc exact-fit 改 br_if slow-block、folded
size 比较用立即数不预置 tmp。alloc500k ABAB 0.754x，
其余合成例持平；fresh inline 每站约 +26B 已披露。
validated release 校验合并定价反慢 1.07x 不实施。
普查仍 1942/1942，test_wasm 70/70。
详见 RESULT-WASM-UNIT36.md。单元 37 体积再优化：
审计扩 fresh 站分布/magic 体/const0-set 可删性/data
间隙。peephole 删 const 0; local.set/tee（非 param、
无先行引用、不在 loop 内，locals 零初始化；287 站，
含 alloc/release helper prev 初始化）；data 按 kind
对齐打包（vtable/struct 保持 8，byte const 与 text
align 1，aligned 排前、段表按地址排序，全模块单
segment 零间隙）；alloc slow path 删 dst=0 初始化，
bump 条件改测 cur。语料抽样 124540→122229B
（-1.9%）、中位 483→469B，examples -1.5%。普查仍
1942/1942，test_wasm 71/71。详见 RESULT-WASM-UNIT37.md。
单元 38 性能：审计扩 store-load 转发等计数（语料
store_load_fwd 62）；64 位 store-load 转发 IR 重写
alloc500k 0.935x（U64 load 不转发，普查 388/389 暴露
unsigned prim 丢失）。分配器 churn：双 alloc/iter 合成
9.48ms（fresh 回落 validated 地址序 coalesce 与 alloc
split 每轮互拆）；fresh release 改永不 coalesce（空表
inline、非空 $release_fresh 头插），validated release
改全表扫描找物理邻居 coalesce 后头插（free-list 不再
地址序），$alloc call site inline depth-2 exact pop、
helper 内 exact-scan 4。双 alloc 9.48→2.66ms、helper
路径单 alloc 2.90→1.40ms；单点 inline alloc500k
1.097x 回归（布局敏感）与语料抽样体积 +2.7% 已披露。
普查仍 1942/1942，test_wasm 74/74。详见
RESULT-WASM-UNIT38.md。
单元 39 完整度：缺口审计工具 tools/wasm_gap_audit.py
（interp extern 名 1347，宿主提供 521，缺 826 字面名差集
上界）；补 ctsel/ctsel_mask、rdtsc、sys_exit 与 fs 文件面
（sa_std_fs_* 27 + sa_fs_file_* 12，core 持有 fsFiles 注册表，
net send_file 改真发送），缺口 826→787。余大族
sa_std_tls 53 / sa_std_process 50 / sa_fs_metadata 40 /
sa_std_ssh 26 等逐单元推进。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT39.md。
单元 40 完整度续：sa_fs_metadata 族 40 名（fallible
handle/json + 访问器，mode=perm 位、rdev 恒 0、坏句柄回 0，
与 sa_std_fs_metadata 共用 metas 表）与 sa_fs_dir 族 14 名
+ fallible read_dir entries/json（bulk 记录布局镜像 interp，
共用 entries 表），缺口 787→731。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT40.md。
单元 41 完整度续：sa_std_process 族 50 名全清（+相邻
sa_std_pidfd 6 名），真子进程在 bridge worker（node
spawn，exec errno 镜像 interp xerr 语义，raw=waitpid
编码，错误码镜像 fs_err_code）；stream/bidi stdio 以
fs 文件句柄暴露，exec_capture 双流 fmt 句柄，
command_ext 15 变体 cwd/arg0/pgid/setsid/uid/gid 真
生效、groups/chroot 响亮 EPERM 不伪造。interp bidi
stdin 本身坏（写恒 6），wasm 按意图语义实现并披露。
缺口 731→675。普查仍 1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT41.md。

单元 42 完整度续：sa_std_tls 族 53 名全清（+相邻
sa_std_fd_into_raw），真 TLS 在 bridge worker（node
tls/OpenSSL），状态码镜像 interp（-1/-5/-22/-100）。
client config/connect/start_tls 三验证模式（系统根+
附加 CA、insecure、verify_self_signed 手工校验）；
server ctx/accept/mTLS/negotiated/peer-chain JSON
（TLSSocket 服务端 wrap 不握手，accept 走内部 tls
server 代理管道；bridge 连接默认 pause 保原始流）；
shaped profile 解析+preset、JA3/JA4 按 interp hello
形状合成。缺口 675→630。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT42.md。
单元 43 完整度续：sa_std_ssh 族 26 名全清，真 SSH
引擎自研 tools/wasm_ssh_bridge.cjs（bridge worker，
curve25519-sha256、ssh-ed25519 host key、
aes-gcm、bcrypt_pbkdf 自研解加密 keyfile），
状态码/校验顺序镜像 interp。client/sftp/server
三例双路 ok（38/16/45 检查），系统 OpenSSH
client/sftp 对 peer 互通。interp sftp_stat 发
opcode 16 期望 104，43d 曾按 DM 63085 改 17/105，
DM 63125 纠正计数（17 是 RENAME）后回滚 16/104。
缺口 630→604。普查仍 1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT43.md。

单元 44 完整度续：sa_json_writer 族 21 名全清
（+相邻 json_buffer 三件、json_parse/free），
ext 宿主字节级镜像 interp jwriter：sep/pending/
count 状态机、ws 0..6 缩进、esc_unicode UTF-8
校验、str_arr、nonportable nan/inf、f64 最短
往返纯十进制；parse 镜像 json_parse_document
（深度帽 128、dup 键原位替换、i64 溢出落 f64），
write_node/field_node pretty 真写。example 95
检查双路字节等。缺口 604→578。普查仍
1942/1942，test_wasm 76/76。详见
RESULT-WASM-UNIT44.md。

单元 45 完整度续：sa_std_ws 族 17 名全清。
纯面 accept_key/frame_parse/unmask/frame_build
[_unmasked]/supported/status/buffer 入 pure 宿主
（PURE_NAME 路由，只用纯面不起 bridge），字节级
镜像 interp（cap/短帧回 9、null mask 出 unmasked
帧）；client connect/add_ca/send/ping/recv/close
入 net 宿主复用 wsConnect/wsH，码 -22/-5 镜像
interp，recv probe buffer（fam ws_client）+
ping 自动 pong + close 帧 op8，wss 经 bridge
verifyTls 校验（系统根+全局 CA）。ws_frame 39
检查、ws_client 29 检查（对 ws_echo_server）
双路字节等。缺口 578→561。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT45.md。

单元 46 完整度续：sa_std_tui 族 15 名全清。
会话/单元格/diff 渲染/feed + enter/leave/flush/
poll_event 全入 pure 宿主（PURE_NAME 路由扩 tui_），
字节级镜像 interp lib/tui.ml（render ESC[y;xH +
SGR 真彩、cap 不足回 9 不提交、written 含拒 cp、
feed 帽 4096 回 5、enter 非 tty 回 8、poll 解析
CSI/SS3/Alt/SGR 鼠标、超时 kind0/EOF kind4）。
tui 51 检查、tui_event 180 检查双路字节等。
缺口 561→546。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT46.md。

单元 47 完整度续：sa_cookie_jar 族 14 名 + 相邻
cookie 值层 29 名全清。值层 parse/new/访问器/
setter/match/header pairs/last_error 与 jar
store/header/policy/at/evict/save/load/墙钟钩子
全入 pure 宿主（PURE_NAME 路由扩 sa_cookie_），
字节级镜像 interp RFC 6265（cookie-date 解析、
Max-Age 饱和、outcome 0-4、path 长序+seq、
Netscape 文件严格原子 load、错误文案）。
cookie 149 检查、cookie_jar 98 检查双路 ok，
save 文件字节等。缺口 546→503。普查仍
1942/1942，test_wasm 76/76。详见
RESULT-WASM-UNIT47.md。

单元 48 完整度续：sa_ts_node 族 14 名 + 相邻 ts
全族共 34 名全清。本机无 libtree-sitter、node 无
dlopen/FFI，宿主实现 interp 缺库语义（available=0，
创建/parse 路径 sci 序校验+清槽后回 8，句柄面全
回 2，out_len/err 槽不动序镜像），入 pure 宿主
（PURE_NAME 路由扩 sa_ts_）。ts_node 74 检查、
ts_query 47 检查双路 ok。缺口 503→469。普查仍
1942/1942，test_wasm 76/76。真库在场时两路分叉，
已披露。详见 RESULT-WASM-UNIT48.md。

单元 49 完整度续：sa_json_object 族 13 名全清，
入 ext 宿主 unit44 节点注册表。读面 get（子句柄
别名共享）/key_at/get_string/typed getter 与写面
set 族（替换保序、set_node 深克隆）/remove，码
0/1/2/3、校验序、out 清零宽度、负 key_len 空键、
f64 2^63 落 i64 最小均镜像 interp；typed getter
空键 interp 抛 Not_found 崩溃，宿主同抛镜像
（探针双路中止点等）。json_object 130 检查双路
字节等。缺口 469→456。普查仍 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT49.md。

单元 50 完整度续：sa_std_dtls 族 11 名全清。
supported/status_json/buffer/ctx 入 net 宿主；
accept/read/write/close 由 bridge worker 自研
DTLS 1.2 server 引擎（tools/wasm_dtls_bridge.cjs，
node 无 DTLS 栈）：ECDHE P-256+AES-GCM、cookie
交换、Finished 校验、重放 seq 检查、close_notify
不关 fd，语义镜像 lib/dtls.ml。dtls_server 31
检查双路 ok（openssl s_client -dtls1_2 echo）。
缺口 456→445。普查仍 1942/1942，test_wasm
76/76。详见 RESULT-WASM-UNIT50.md。MoonBit core
评估同批收官（RESULT-MOONBIT-EVAL.md）：无代码
借鉴，设计参照已标未来缺口落点。

单元 51 完整度续：sa_mysql 族 30 名全清。conn
（supported/connect/close/ping/info）+ query/result
+ prepare/stmt 入 net 宿主（NET_NAME 扩 sa_mysql_），
wire v10 镜像 interp：native/caching_sha2 auth 与
switch、-101/-102/-103/-104 码、失败 connect 仍
注册句柄、text/binary 行解码（%.17g、u64 回绕）、
multi-result drain、local-infile -1。假服务
examples/mysql_fake_server.mjs 七模式，mysql_conn
67 + mysql_query 74 + mysql_stmt 59 检查双路 ok。
缺口 445→415，test_wasm 76/76。详见
RESULT-WASM-UNIT51.md。

单元 52 完整度续：sa_toml 族 29 名全清。解析+
读面（parse/new/free/last_error/kind/get_*/
array/table 读）+ 写面（set_*/array_push_*/
remove/stringify）入 pure 宿主（PURE_NAME 扩
sa_toml_），TOML v1.0 文档模型镜像 interp：严格
标量校验、重复键/表重定义硬错误带行列、inline
不可扩展、空格 datetime 未校验拼接、set 保序
替换、push aot 规则、stringify 标量/表/aot
序与 float 平记法。toml 249 + toml_write 93
检查双路 ok。缺口 415→386，普查 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT52.md。

```bash
dune build -j 2
./_build/default/test/test_wasm.exe          # 结构测试 76 项
for e in hello fib vtable loop_mem host_text try_release argv_fs release_provenance; do
  ./_build/default/bin/main.exe build-wasm examples/$e.sa -o /tmp/$e.wasm
  node tools/wasm_run.mjs /tmp/$e.wasm       # 均输出 ok/hello 且 rc=0
done
```
单元 53 完整度续：sa_yaml 族 31 名全清。解析+
读面（parse/parse_at/count_documents/free/
last_error/kind/get_*/array/table 读）+ 写面
（new/set_*/array_push_*/remove/stringify/
to_json）入 pure 宿主（PURE_NAME 扩 sa_yaml_），
配置级 YAML 1.2 子集镜像 interp：block/flow、
plain/单/双引号、literal/folded 块标量、多
文档、锚点/别名深拷贝、merge key；tag/复杂
键/tab 缩进/重复键硬错误带行列；负 path_len
回 1、parse_at 负索引回 0 且 err 清、set 保序
替换、stringify plain 安全判定与 float 平记法、
to_json 非有限回 1。yaml 319 + yaml_write 107
检查双路 ok。缺口 386→355，普查 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT53.md。

单元 54 完整度续：sa_pg 族 28 名全清。conn/
auth/exec/result + prepare/bind/execute 入 net
宿主（NET_NAME 扩 sa_pg_），wire v3 镜像
interp：startup kv、clear/md5/SCRAM-SHA-256、
badmech/gss 回 8、auth 错误回 12 不注册句柄、
exec drain 接受集与毒化、copy-out cap 9、
rows_affected tag 尾数、bind 1 基与 %.17g、
stmt_free CloseComplete 毒化 quirk。假服务
examples/pg_fake_server.mjs 八模式，pg_conn 61
+ pg_query 120 + pg_stmt 64 检查双路 ok。
缺口审计 355→326，普查 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT54.md。

单元 55 完整度续：json 余部 25 名全清（json
族清零）。node 面（kind/array_get 别名子/
as_* 共 object getter conv/array_push×6 node
深克隆/string_ptr/len/value_count/stringify
紧凑入 buffer）+ scanner/stream 单 token 扫描
（分隔符 ws/逗号/冒号任意跳、kind 表、slice
解码串/数字原文、partial9/invalid1、字面量
短于词长即 partial、高代理尾 invalid、数字
到尾 partial pos 不进等 quirk 照镜像）入 ext
宿主既有 json 区。json_node 157 + json_scan
211 检查双路 ok。缺口 326→301，普查
1942/1942，test_wasm 76/76。详见
RESULT-WASM-UNIT55.md。

单元 56 完整度续：sa_regex 族 22 名全清。
interp 自研回溯引擎整段移植 pure 宿主
（PURE_NAME 扩 sa_regex_，未用 JS RegExp）：
BRE/ERE/icase/newline cflags、类/POSIX/
锚点/反向引用/词界/区间≤255、2M 步上限，
exec 显式回溯栈（步数计数同 interp）。
quirk 照镜像：POSIX 类名首字母被跳
（[[:digit:]] 失败、[[:ddigit:]] 可用）、
\d literal、叠量词 nullable 步数上限无
匹配、pattern NUL 截断/text NUL 拒。replace
$ 展开（$& $` $' $$ $1-$99 两位优先）、
split 保留捕获组/limit 截断丢尾。regex 740
+ regex_replace 356 检查双路 ok。缺口
301→279，普查 1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT56.md。

单元 57 完整度续：sa_time 族 17 名全清。
全 UTC civil 算术入 ext 宿主（句柄与 fmt
共表，如 interp fmt_buffers；BigInt+i64
回绕，未用 JS Date 本地化）：get_* 8 名
（month 0 基）、set_field 归一（未知 field
不变）、iso（负年 -001）、parse_iso（区
直跟/空格分隔/分数 1-3 位/out 先清零）、
format_utc fmt0-3（p4 pad-before-sign
quirk：年 -1 → "00-1"）、utc_now（填充
字节不动）、buffer×3（缺席 free 回 2）、
cpu_ns（进程 CPU）。finish_std 状态改
core 共享。time 227 + time_format 61 检查
双路 ok。缺口 279→262，普查 1942/1942，
test_wasm 76/76。详见 RESULT-WASM-UNIT57.md。

单元 58 完整度续：sa_std_tls 余部 9 名清。
client/server/shaped × buffer_data/len/
free（probe buffer 三面）单元 42 已实现
但动态拼名注册，缺口审计字面差不可见；
本单元改字面名注册，行为不变。语义镜像
interp probe_buffers：族须匹配，缺席/负
句柄 data 0/len 0/free -22，free(0) 回
0，跨族不消费。tls_buffer 54 检查双路
ok（status_json 活缓冲/跨族/双 free/
零负未知句柄），tls_shaped 对 echo
server 双路 ok。缺口 262→253，普查
1942/1942，test_wasm 76/76。详见
RESULT-WASM-UNIT58.md。

单元 59 完整度续：bytes_buffer 7 名 +
env_xdg 6 名清（两族此前无注册，非
动态拼名误计）。bytes_buffer 入 pure
宿主：缺席句柄 mutator/free 回 2、
len/data 回 0，空缓冲 data 回 0，
append len<=0 空操作（null ptr 亦
0）、null ptr+len>0 回 1，append_byte
取低 8 位。env_xdg 入 core env 区
（与 set/remove 同 process.env），
结果为 fmt 句柄：非空 XDG 原样，
空/未设回退 $HOME+子目录（HOME
未设回 0、HOME="" 拼 "/"+子目录、
尾斜杠不双拼），dirs 回退 interp
默认。bytes_buffer 68 + env_xdg 153
检查双路 ok。缺口 253→240，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT59.md。

单元 60 完整度续：fs_watch 6 名 +
std_fd 6 名清。fs_watch 入 ext
宿主：interp/asm 无 watcher 后端，
create 清零 out 句柄、全入口回 8、
其余 out 参不动，照镜像。std_fd
入 net 宿主 into_raw 旁，into_raw
扩 fs/udp 句柄；wasm raw 值=句柄
本身（interp OS fd），裸 fd 对真
fd 表校验/包裹，dup 别名共享
entry+refcount，is_terminal 只认
fs 句柄（未知回 2 且 out 不动）。
fs_watch 23 + std_fd 58 检查双路
ok。缺口 240→228，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT60.md。

单元 61 完整度续：str_utf8 6 名 +
string_index 5 名清。str_utf8 入
pure 宿主：严格标量解码镜像
interp utf8_scalar_at（未用
TextDecoder，过长/代理/>U+10FFFF
拒），lossy 宽镜像
utf8_lossy_width（次字节违规仍耗
满期望宽）；len<=0 读空（null
亦然），invalid count 回 0、
validate 回 1、char_at/range 回 3
且 out 先清零、at_byte invalid
回 1 越界回 3、lossy 越界回 1。
string_index 入 pure 宿主：字节
搜索镜像 str_index_of_impl（空
needle 回 min(from,len)、负 from
空 needle 回自身非空回 -1、fold
仅 ASCII），rel/byte 相对 from 且
from>hlen 先检，byte 取低 8 位，
stat 恒 0。str_utf8 1257 +
string_index 3095 检查双路 ok。
缺口 228→217，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT61.md。

单元 62 完整度续：ecdsa_p256 4 名 +
fs_remove 4 名 + term_epoll 4 名清。
ecdsa 入 pure 宿主：RFC6979 确定性
签名 BigInt EC 复刻（无 low-s），
off-curve pk verify 回 1、r/s 零或
>=n valid 0，SPKI DER 镜像 interp
der reader 与压缩点解压。fs_remove
入 ext 宿主：手工 rm_tree 镜像
lstat 递归（链接只删链接、dir_all
对文件 unlink），len<=0 空路径回 3。
term_epoll 入 net 宿主（不进
NET_NAME 免 eager spawn）：select
语义 bit1 读 bit4 写、add 重复 11、
mod/del 缺席 3、坏 ep/target 2、
注册 fd 关闭 wait 回 0 就绪，负
timeout 封顶 BLOCK_CAP_MS，句柄
撞号 resolve 先查表后 std。
ecdsa_p256 234 + fs_remove 24 +
term_epoll 57 检查双路 ok。
缺口 217→205，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT62.md。

单元 63 完整度续：env_buffer 3 名 +
io_buffer 3 名 + io_read 3 名清。
env/io buffer 入 core 宿主，与
fmt_buffer/env_xdg 同 handles 表
（interp fmt_buffers）：缺席 data/
len 回 0、free 恒 0、空句柄 data
非空、跨族同表。io_read 入 core：
stdin handle 1 专属，他句柄回 2
out 不动；read 单读错误/EOF n=0，
read_exact 不足回 6 不拷贝，
read_line 逐字节含换行、maxb
截断、句柄入 fmt 表；负 cap/len
抛错镜像 interp。env_buffer 32 +
io_buffer 29 + io_read 49 检查双路
ok。缺口 205→196，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT63.md。

单元 64 完整度续：pty_winsize 3 名 +
string_from 3 名清。pty_winsize 入
ext 宿主：双 out 先验 null→1 不置
零，宿主暂无 pty 表全句柄缺席→2；
get/set 为 interp C stub 名（直呼
unknown extern），宿主按 stub fd
语义 packed/-EBADF/-ENOTTY。
string_from 入 ext fmt 表：
char_code 低字节 raw、code_point
越界/代理→U+FFFD、from_bytes
len<=0 空句柄 null+len>0→0。
pty_winsize 13 + string_from 56
检查双路 ok。缺口 196→190，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT64.md。

单元 65 完整度续：2 名小族四合并
aes_gcm 2 + assert_eq 2 +
ecdsa_signature 2 + ed25519_public
2 清。aes_gcm 入 pure（node
AES-128/256-GCM，tag 尾随，检查
序镜像 interp，tag 不符→4）；
assert_eq 入 core（不等镜像
Panic_exn 全形：stderr PANIC +
退出 128+(code&0x7f)，_at 位置参
忽略）；ecdsa_signature 入 pure
（DER↔raw，镜像 ecdsa_der_int
严格形）；ed25519_public 入 pure
（seed→pk node PKCS8/SPKI 派生，
from_spki 镜像 der reader）。
aes_gcm 112 + assert_eq 7+失败形 +
ecdsa_signature 500 +
ed25519_public 209 检查双路 ok。
缺口 190→182，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT65.md。

单元 66 完整度续：crypto 四合
hmac_sha1 2 + hmac_sha256 2 +
rsa_pkcs1 2 + x509_subject 2 清。
hmac 入 pure（node createHmac，
raw/hex，len<=0 读空，hex 先存
out_len 后 cap→9）；rsa_pkcs1 入
pure（hash_alg 0/1/2 DigestInfo，
SPKI/PKCS#1 公钥、PKCS#8/PKCS#1
私钥自动识别，k>512 或过小→1，
slen!=k/s>=n→0 valid 0，BigInt
modexp）；x509_subject 入 pure
（subject 全 TLV、CN 值内容，
无 CN→3，CN tag 限
UTF8/Printable/IA5/Teletex）。
hmac_sha1 221 + hmac_sha256 341 +
rsa_pkcs1 328 + x509_subject 185
检查双路 ok。缺口 182→174，
普查 1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT66.md。

单元 67 完整度续：keyring 四合
available 2 + set 2 + get 2 +
remove 2 清（每族含 interp C
stub *_c 名，宿主 SA 形投影，
同 unit64a 先例）。后端骑
bridge worker 常驻 python3
ctypes helper dlopen libsecret-1
（SA_KEYRING_LIB 覆盖、schema
org.sa.std.Keyring 同 interp；
python3 缺失时缺库语义
available=0/8）。检查序镜像
interp：set key/secret null 或
key_len 0→1 探库前、缺库→8、
null collection 非零长→5、
col_len 0 为 default、负长读
空；get out_len 先清零、状态
透传 3/6/8、out_len 存后
cap→9（无符号）、out null→1；
remove key null/len 0→1、状态
透传 0/3/6/8。available 2 +
set 14 + get 34 + remove 11
检查假 libsecret/缺库双环境
双路 ok。缺口 174→166，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT67.md。

单元 68 完整度续：env_current
四合 current_dir/current_exe 2
+ fmt_f64_into/shortest_into 2
+ create_dir/create_dir_mode 2
+ make_dir/make_dir_mode 2 清。
current_dir/exe 失败回空句柄
（exe 指宿主映像，形同值异）；
fmt 精确 half-even 镜像 Printf
"%.*f"（abs prec、-nan）与
f64_shortest_text，句柄形同切
（原 toFixed/String 分叉已修）；
create 单级 mkdir 已存→6、
缺父→3；make mkdir_p 逐级
EEXIST 吞、文件前缀下一级
ENOTDIR→6、空路径回 0。
env_current 10 + fmt_f64 133 +
fs_create 21 + fs_make 23 检查
双路 ok。缺口 166→158，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT68.md。

单元 69 完整度续：fs_read 四合
read_file_base64/view 2 +
set_permissions/times_ms 2 +
idmap_set/set_u64 2 +
idmap_get/get_u64 2 清，另
idmap 同族 new/free/has/len/
remove/clear 6 名一并清（全族
此前无注册）。fs_read 上限
maxb 截断读（截断成功、
maxb<0 open 后回 6）；fs_set
chmod/utimes 跟随 symlink，
times 双 0 设当前时间（interp
NULL 语义）、负时间 Date 形；
idmap handle 0→1/缺席→3、
get 截断→9 存全长、get_u64
非 8 字节→1。fs_read 80 +
fs_set 47 + idmap_set 24 +
idmap_get 80 检查双路 ok。
缺口 158→144，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT69.md。

单元 70 完整度续：str_trim 四合
ascii_start_index/end_len 2 +
last_index_of/last_byte 2 +
pad_start/pad_end 2 +
to_lower/to_upper_ascii 2 清。
str_trim/string_last 入 pure，
string_pad/string_to 回 fmt
句柄入 ext（string_from 先例）。
ws 恰 space+\t\n\r\v\f，
end_len 为去尾后长度；
last 空针回 min(from,len)
（负 from 回自身），last_byte
from 为 end-exclusive 界；
pad target<=len/plen==0/plen<0
回 s，fill 平铺截断；
to 仅 ASCII 折叠。str_trim 238 +
string_last 498 + string_pad 358 +
string_to 242 检查双路 ok。
缺口 144→136，普查
1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT70.md。

单元 71 完整度续：io 四合
write/write_all 2 +
writev_all/pairs 2 +
mem_copy/nonoverlapping 2 +
thread_local supported/slot 2 清。
四族全入 core（io_read 旁）。
io_write h 1/2 stdout、3 stderr，
h 外回 2 out 不动，数据先读；
writev_all 段表 stride>=16、
h=1 读后丢弃，pairs 钳位切片
故障回 6 已写保留；mem_copy
快照拷贝重叠 memmove 形、
dst null 静默丢弃；thread_local
supported null 回 -22 存 u32 1、
slot 每 key 8 字节零 cell 持久。
io_write 25 + io_writev 22 +
mem_copy 18 + thread_local 20
检查双路 ok。缺口 136→128，
普查 1942/1942，test_wasm 76/76。
详见 RESULT-WASM-UNIT71.md。


单元 72 完整度续：pty 四合
pty_ioctl int/ptr_int 2 +
term_raw enter/leave 2 +
term_winsize 1 + pty_close 1
（1 名族自选）清。全入 ext。
ioctl 为 interp C stub 名
（直呼 unknown extern），
宿主 fd 投影：坏 fd -9、
std tty 0、非 tty -25；
term_raw out 先验先置零、
std 句柄非 tty 回 8、缺席
回 2、tty 注册 session；
term_winsize out 先验先置零、
tty 时 LINES/COLUMNS 环境
rows/cols u16、非 tty 回 8；
pty_close 无 pty 表全回 2。
pty_ioctl 8 wasm +
term_raw 17 + term_winsize 12
+ pty_close 6 检查双路 ok
（ioctl interp 路 unknown
extern）。缺口 128→122，
普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT72.md。

单元 73 crypto 八合
（sha1/sha256/sha384/
sha512/md5/hmac_sha512/
hkdf_sha256/
pbkdf2_hmac_sha256）清。
全入 pure：digestRaw
(data,len,out) out null
先验回 1、len<=0 读空；
hmac_sha512 复用 hmacRaw；
hkdf/pbkdf2 手工
HMAC-SHA256 循环镜像
interp（空 salt 32 零、
out_len 上限 8160、
iterations<1 回 1）。
sha1_sha256 382 +
sha384_sha512 802 +
md5_hmac_sha512 661 +
hkdf_pbkdf2 541 检查
双路 ok。缺口 122→114，
普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT73.md。

单元 74 env 八合一
（env_get/env_home_dir/
env_temp_dir/
env_set_current_dir/
env_argc/env_args_json/
env_vars_json/
env_join_paths_json）清，
env 余 split_paths_json。
全入 core，process.env 与
set/remove 同状态：get
缺席/坏键回 0、空值
len-0 句柄；temp pick 链
TMPDIR>TMP>TEMP>/tmp；
chdir 失败回 3；argc/args
读 /proc/self/cmdline
（文本指宿主映像，只验
形）；vars JSON kv 数组
（顺序宿主定义）；join
移植 parse_json_string_
array（尾随文本/尾逗号
quirk 照镜像）。env_get
28 + env_temp 42 +
env_args 7 + env_vars 42
检查双路 ok。缺口
114→106，普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT74.md。
单元 75 fs 八合（mkdir_p/
rename/symlink/hard_link/
copy_file/write_file_
base64/mkfifo/chown）清，
fs 余 chroot/fchown/
lchown。全入 ext，镜像
interp Unix.*+fs_err_
code：mkdir_p walk
EEXIST 逐级吞；悬空
symlink 建成 exists 回
3；硬链目录 EPERM→4；
copy 读 cap 256MiB 后
trunc 写（同路径安全、
目录源→6）；write_b64
严格解码先行（"AB=C"
quirk 照镜像，非法→6
不建文件）；mkfifo 经
python3 ctypes libc
（node 无 mkfifoSync，
缺 python3→6）；chown
缺席 uid/gid→-1。
fs_mkdir_rename 21 +
fs_link 24 + fs_copy 31
+ fs_fifo_chown 20 检查
双路 ok。缺口 106→98，
普查 1942/1942，
test_wasm 76/76。
详见 RESULT-WASM-UNIT75.md。
单元 76 fmt 八合（fmt
i64/u64/bool/bytes_into、
buffer_write_to 五名 +
parse_float/str_is_ascii/
str_eq_ignore_ascii_case）
清，fmt 族清零。into 五名
入 ext：i64/u64 base16 皆
%Lx、i64 其他 base 有符号
十进制、u64 无符号；尾部
全长先存、min(cap,slen)
拷、cap<=0/null out 不拷。
bytes_into 镜像 interp
arg-shift bug（slen 写 cap
位指针、不拷、out/lenp
忽略，ASM 为正确语义，
待 bear 修 interp）。附带
修 handle 形 fmt_i64
base16/8 为 %Lx/%Lo。
write_to 缺席→2、wh1/2
写 stdout/stderr、余→2
（ext 无 net 表披露）。
parse_float 入 pure 镜像
float_of_string(trim)：
全域去下划线、hex float
BigInt 精确半偶舍入、
失败→0.0。fmt_int_into
66 + fmt_bool_bytes_into
30 + fmt_write_to 16 +
parse_float 40 检查双路
ok。缺口 98→90，普查
1942/1942，test_wasm
76/76。详见
RESULT-WASM-UNIT76.md。
剩余 90 名全 1 名族：
b64dec/simd、base64url
decode/encode、bcrypt
hash/verify、crypto
random_bytes/timing_safe_
equal、deno atob/btoa/
random_uuid、ed25519
seed_from_pkcs8/sign/
verify、env_split_paths_
json、esc_html、fd
close/read/write、fs
chroot/fchown/lchown、
growvec 九名、
hexdec/simd、host_is_bun、
idset 七名、if_nametoindex/
ifaddrs_json、io close/
flush/stderr/stdin/stdout、
last_errno、mfind u32/u8、
monotonic_ns、num
add/mul/sub_checked、
pem_decode、
pty kill/pid/poll/pts_
number/read/resize/spawn/
try_wait/write、rsa
generate_keypair/jwk_to_
spki/oaep_sha256_decrypt/
spki_to_jwk、std_read/
url_parse、string
code_point_at/
concat/ends_with/repeat/
replace/starts_with、task
monitor/net_wait、test
debug_i64/fallible_i32_
value、thread as/into_
pthread_t/current_id/
raw_pthread_join/yield_
now、unicode_normalize、
x509 public_key/spki/
validity。
单元 77 growvec 八合
（new/len/push/data_ptr/
extend_from_slice/
capacity/is_empty/free，
留 reserved）清。入
ext：32 字节头 {data,
len,cap,rsv} 落 wasm
内存，预留页取整 4096
下限，max=0 默认
1048576。披露 interp
bug 两处（请 bear 修，
宿主镜像）：new 溢出
阈值 63 位截断使
elem_size=1 恒 panic
1216；extend 阈值
-1-add_len 使 add_len>0
恒 panic 1216、拷贝
路径不可达。push 宽
1/2/4/余 u64、恰满
panic 1215；free no-op
泄漏（use-after-free
披露）。growvec_new 22
+ push 17 + extend 8 +
free 5 检查双路 ok，
panic 四例双路 stderr/
rc 逐字等。缺口 90→82，
普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT77.md。
剩余 74 名全 1 名族（见
RESULT-WASM-UNIT78.md）。

单元 78 fd+io 八合
（fd_read/write/close +
io stdin/stdout/stderr/
close/flush）清。全入
core。io 三句柄常量
1/2/3；io_close 1..3 回
0 余回 2 不真关；flush
恒 0。fd 族原始 OS fd
单次读写回字节数/-1
记 last errno（仅 fd 族
已接，fs 族待读名单元
补）；cap/len<0 回 -1
errno22；len0 写坏 fd
回 0、null 读 buf 静默
丢弃回 n、null 写 buf
回 -1，皆探针实证镜像。
披露 into_raw 句柄号非
OS fd。io_stdin_stdout 4
+ io_stderr_close 8 +
io_flush_fd_close 7 +
fd_read_write 18 检查
双路 ok。缺口 82→74，
普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT78.md。

单元 79 encoding 八合
（b64dec/simd、hexdec/
simd、base64url
encode/decode、esc_html、
pem_decode）清。全入
pure。b64dec 遇非字母表
即停、部分组 2→1/3→2
字节、null out 只回计数、
坏 data 指针 throw 镜像；
hexdec try 形 null 先回
0、成对停于无效 nibble；
base64url 无填充、decode
剥尾 '='、len%4=1 回 1
out_len 不动、坏组前
前缀已写；esc_html 五
实体；pem 标记缺失回 3、
跳 ':' 头行、严格组
解码含 "AB=C" quirk。
b64dec 39 + hexdec 28 +
base64url 77 +
esc_html_pem 83 检查
双路 ok。缺口 74→66，
普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT79.md。

单元 80 idset+growvec
八合（idset new/free/
add/has/remove/len/clear
+ growvec_reserved）清，
growvec 族补齐。全入
ext。句柄 0→1、缺席
→3（has/len out 不动）；
key 原始 u64，重复 add
成功，remove 缺席 key
→3，clear 清空留句柄；
reserved 读头 rsv 页
取整预留字节。句柄共享
宿主计数器，跨族数值
可撞（沿披露）。
idset_new 9 + idset_add
19 + idset_remove 20 +
idset_len 15 检查双路
ok。缺口 66→58，普查
1942/1942，test_wasm
76/76。详见
RESULT-WASM-UNIT80.md。

单元 81 string+env 八合
（string concat/
starts_with/ends_with/
repeat/replace/
code_point_at +
env_split_paths_json +
last_errno）清。
concat/repeat/replace 入
ext fmt 句柄，starts/
ends/code_point_at 入
pure，env_split/
last_errno 入 core。
len<=0 读空、null/bad
len>0 回 0（split 抛错
镜像）；replace 空
needle 前插/逐字节
环绕 quirk 照镜像；
code_point_at 原始字节
非解码码点；split 保
空段；fs 失败记 errno
接线 core/ext/net 三处
照 interp fs_err_code。
string_concat_starts 47
+ string_ends_repeat 33
+ string_replace_code 58
+ env_split_errno 112
检查双路 ok。缺口
58→50，普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT81.md。

单元 82 ed25519+crypto+
deno 八合（ed25519
seed_from_pkcs8/sign/
verify + crypto
random_bytes/
timing_safe_equal + deno
atob/btoa/random_uuid）
清。ed25519/crypto 入
pure，deno 入 ext fmt
句柄。sign node RFC8032
字节等；verify BigInt
全镜像 interp 方程
（解码 None→1、S>=L→
valid0）；seed der
reader 形；random len0
null→0、负长→6；atob
严格四组、'=' 组位
quirk 照镜像、无效回
0，btoa/atob null
len>0 崩溃镜像；uuid
v4 形；timing 双负长
空读算等。
ed25519_sign_verify 159
+ ed25519_seed_random
146 + deno_btoa_atob 74
+ deno_uuid_timing 99
检查双路 ok。缺口
50→42，普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT82.md。

单元 83 thread+num_checked
八合（thread as/current/
into/raw_join/yield +
num add/sub/mul_checked）
清。thread 入 ext，
num_checked 入 core。
current_id 宿主 pid 形同
interp getpid；as/into
存句柄本身、0 回 2、
null out 崩溃镜像；
raw_join out 先存 0、
未知回 2、已知存 u32
结果消费，spawn 记录
entry 结果同族接线；
num_checked 精确范围
校验，溢出 Panic 9001
stderr 逐字等 exit 169。
thread_current_yield 5 +
thread_as_into 12 +
thread_raw_join 14 +
num_checked 17 检查双路
ok。缺口 42→34，普查
1942/1942，test_wasm
76/76。详见
RESULT-WASM-UNIT83.md。

单元 84 rsa+x509+unicode
八合（rsa generate/
jwk_to_spki/oaep/spki_to_
jwk + x509 public_key/
spki/validity + unicode_
normalize）清。全入 pure
宿主，cert parts 泛化。
jwk 无填充 base64url、
'=' 无效；oaep 手工
MGF1-SHA256，解析后失败
全回 4；generate even
1024..4096 node keygen
SPKI+PKCS#8；public_key
algo 1/2/3/4 先存后 cap
回 9；validity UTCTime
yy 枢轴、ss60 可；
normalize len≤0 回 0 先
于 form 校验，严格
UTF-8，Panic 1402 镜像
rc250（node Unicode 版本
分叉披露）。rsa_jwk_spki
38 + rsa_oaep_generate 44
+ x509_spki_public 35 +
x509_validity_unicode 40
检查双路 ok。缺口
34→26，普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT84.md。

单元 85 pty 八合
（spawn/read/write/poll/
resize/pid/kill/try_wait，
留 pts_number）清。
全入 ext 宿主，真 pty
在桥接 worker 的
python3 helper（openpty
+fork/setsid/TIOCSCTTY/
execvpe；无 python3
spawn 回 6 披露）；
句柄 1 起不复用，
winsize/close 改接真表。
spawn out 先清零后验
file/argv 条目，exec
失败子进程 127；
read EIO/EINTR→0/n=0，
write 部分计数存后
回 6；poll events
1 可读/2 hangup；
try_wait 信号 128+sig、
已 reap→6。阻塞桥接
rpc 上限 120s 披露。
pty_spawn_pid 29 +
pty_read_write 30+循环 +
pty_poll_resize 24 +
pty_kill_try_wait 22
检查双路 ok。缺口
26→18，普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT85.md。
单元 86 bcrypt+fs+if
八合（bcrypt hash/
verify、fs chroot/
fchown/lchown、if
nametoindex/ifaddrs_json、
monotonic_ns）清。
bcrypt 入 pure，
EksBlowfish 全移植
interp Bcrypt（$2x$
符号扩展、pw NUL 截断、
不可处理 hash 回 0
match 0）；fs 三名入
ext，lchown 镜像 interp
共享 chown 臂跟随
symlink，chroot 经
python3 子进程尝试
（回码镜像、宿主根不
变分叉披露）；if 两名
与 monotonic_ns 为
interp C stub 名，宿主
SA 形投影（ifindex 读
sysfs、ifaddrs fmt 句柄
JSON 同 C schema、
CLOCK_MONOTONIC ns）。
bcrypt 62 + chroot/
fchown 19 + lchown 14
检查双路 ok，
nametoindex 6 +
ifaddrs/monotonic 10
检查 wasm ok。缺口
18→10，普查 1942/1942，
test_wasm 76/76。详见
RESULT-WASM-UNIT86.md。

单元 87（十合清零）：
host_is_bun、mfind_u8/
u32、pty_pts_number、
std_read、std_url_parse、
task_monitor、
task_net_wait、
test_debug_i64、
test_fallible_i32_value
十名清，宿主缺口
10→0（审计 1347/1347）。
host_is_bun/test 两名入
core（bun 恒 0、debug
sink 最新 16 条故障吞、
fallible [0,原值]）；
mfind 两名与 url_parse
入 pure（memfind 未找到
回 hay 长/cnt、null hay
回原参；url 全移植
interp userinfo/括号/
端口/copy_out 截断序）；
pty_pts/std_read/task
两名入 ext（pts 为 C
stub 投影坏 fd -9 有效
fd -25；std_read out 先
清零、null buf 读后丢
弃回 0；monitor 给 cap1
chan 预载 (handle,0)、
net_wait interest 校验
回 1/2）。探针双路 ok
（pts wasm ok）。普查
1942/1942，test_wasm
76/76。详见
RESULT-WASM-UNIT87.md。

## unit88 性能轮

启动/体积/热路径对
bear asm 与 sunny-js
同案测量（tools/
wasm_cross_bench.py）：
wasm 体积百字节级
（asm bin 23KB、js
442KB），in-process
热路径与 asm 同档或
胜，进程级卡 Liftoff
tier-up 前；启动
node 地板 85-88ms，
完整度轮后 pure/ext/
net 首导入各约
11ms。优化三节：
宿主自启用 V8
compile cache
（WASM_COMPILE_
CACHE=0 可关，pure/
ext 程序省约
4-5ms）；ext 462
方法五 chunk 懒代理
（首呼只建所属
chunk，env_get
105.5→99.0ms）；
发射器内联 ≤8 inst
单调用点 leaf 函数
（call20m 进程 net
81.9→37.7ms，语料
样本 +0.43%，
examples 不变）。
契约项仍等裁决。
详见
RESULT-WASM-UNIT88.md。

## unit89 leaf inline 预算

多点 leaf inline
预算阶梯定价
（tools/wasm_inline_
pricing.py，env 旋钮
SA_WASM_INLINE_*）：
小叶多点免费
（8inst/8点 examples
不变、样本略缩），
大叶单点便宜
（24inst/1点
examples -9B、样本
+2.6% med 492→495），
9-24inst 多点样本
+10%+ 不取，16inst
不限 examples 2.15x。
落地双档默认
(8,8)+(24,1)：
multi4 进程 net
75.7→16-28ms，
leaf13 76→~47ms，
in-process 平
（收益在 Liftoff）。
契约项仍等裁决。
详见
RESULT-WASM-UNIT89.md。

## unit90 net bridge

rpc 唤醒 postMessage
替 1ms 轮询：rpc_noop
1.22→0.15ms，pingpong64
4.5→0.15ms。SAB 二进制
旁路（data >8KiB 原始
字节，host 仍 base64）：
512K write+read
11-15→2.8-3.1ms，bulk
1MiB →66-72MBps。
启动地板：worker
isolate boot 73ms
（requires 免费），
eager spawn 已重叠
net import；再提前
只省 ~2-3ms 不取。
契约项仍等裁决。
详见
RESULT-WASM-UNIT90.md。

## unit91 call 边定价/去虚化

定价（20M iter，
进程内/进程级净
ns/iter）：裸环
0.54/1.78，leaf 直呼
0.61/3.70，indirect
5.44/6.81（派发本身
~4.8ns 主导），
host import 14.2/15.1，
args8 0.72/7.81。
单态 guard 去虚化：
address-taken 候选
（每点 ≤2，
SA_WASM_DEVIRT_MAX）
fn==索引直呼/内联
直行 leaf 体、否则原
call_indirect 兜底。
indirect 进程内
108.9→32.4ms（0.30x，
guard+else 的 TF 地板
~1.6ns/iter），进程级
净 136→~85-98ms。
体积样本 +0.71%
中位不变。契约项仍
等裁决。详见
RESULT-WASM-UNIT91.md。

## unit92 热路径定价轮2

定价（进程内/进程级净
ns/iter）：alloc+release
2.75/4.63，byte/word/
store 环 0.71-0.75，
guard 双候选 2.10，
divmod 1.54/9.47。
两异常修复：(1) bump
grow 只补足所需页致
V8 逐页拷贝二次，
改几何倍增
delta=max(needed,
当前页)封顶 65536；
alloc_keep 213.6→
49.4ns/iter（0.23x）。
(2) 环内 if/else 菱形
join 未 claim 全区回退
dispatch，emit_range
加 join 闭包外层
block；cfg_loop
2.33→0.56ns/iter
（0.24x）。体积样本
130339→132152B
（+1.39%，中位 495
不变；grow +38B/
alloc 体）。契约项仍
等裁决。详见
RESULT-WASM-UNIT92.md。

## unit93 发射编译速度

定价：启动地板 ~15.8ms；
语料样本 build 中位
17.3ms、emit 中位 0.5ms，
典型 demo 由启动+load
主导；大 import 文件是
热点（string_index build
372.7ms、963_stringbuf
435.7ms 几乎全 load）。
93b load 路径：
check_forbidden 单遍无
分配扫描（329→36ms）、
resolve_import 惰性搜索；
963 build 435.7→126.8ms，
语料样本 build 总和 -10%。
93c emit 分析：不动点
早退、returns_owning
dirty-skip、site_count/
indirect 共享 reg_prim
缓存；string_index emit
~199→114ms、build
329.7→249.8ms。发射字节
哈希对拍全程不变，普查
1942/1942，test_wasm
76/76，缺口 0。剩余
analyses/expand/peephole
转 unit94。契约项仍等
裁决。详见
RESULT-WASM-UNIT93.md。

## unit94 发射热点 analyses/expand/peephole

定价（string_index，
code ~85ms）：expand
19.8 几乎全 rewrite_
copies 19.1；analyses
23.3（owning 10.1 /
collect 5.5 / prims 3.9
/ defscan 3.6）；
peephole 18.0（decode
13.5）。94b rewrite_
copies 的 reg_prim /
owning 改 lazy，code
85→~74。94c peephole
平行数组解码+死码原地
压缩+verbatim 合并+
恒等返回，peephole
18→~8.5。94d owning
预分类、escaped 前沿
淘汰、defscan 融合、
usage_tys 静态预计算，
code ~68ms。发射字节
哈希全程不变，普查
1942/1942，test_wasm
76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT94.md。

## unit95 load flatten 与 verify

定价：string_index
load 74（classify
50/15892 行）+ verify
35（process ~30）；
963 load 106
（check_forbidden 37 /
collect_macros 23-28 /
collect_file 30）。
95b classify 热路径：
emit_lines 预计算 t
去双 strip+trim、
starts_word/starts_
with/split_ws/trim
免分配、fold_defs
惰性 Buffer，classify
50→30、load 74→51。
95c check_forbidden
无分配重写、collect_
macros/defs 首字符
快路径、read 融合、
collect_file fold，
963 load 91→85。
95d referee rows
IntMap→稠密数组，
verify 35→16（963
小函数 2.3→3.8 披露）。
examples check 总和
3713→3275ms，963
build 128→108ms。
发射字节哈希全程
不变，普查 1942/1942，
test_wasm 76/76，
缺口 0。契约项仍等
裁决。详见
RESULT-WASM-UNIT95.md。

## unit96 emit code 热点

96a 定价：code 471
（423 输入聚合 ms）
= peephole 154
（decode 102）+
analyses 121 + whole
86（失败 34 次，
即真实发射）；
code 外 site_count
88、returns_owning
33。owning 全局
2619 次 67ms；
site_count 阈值
从未提前达成，
早退无收益。
96b site_count 单
扫描，无 Release
函数跳 owning/fresh，
88→62。
96c owning_regs_of
融合扫描去 body
列表，owning 总耗时
57→35。
96d peephole decode
单字节 LEB 快路径+
skip_leb+数组预
尺寸，decode
101→79。
96e infer_reg_prims
单 pass（first-set-
wins 证明），prims
18→11。
96f uleb/sleb 小值
快路径，code
434→424。
总账 code 471→424、
site_count 88→49。
发射字节哈希全程
不变，普查 1942/1942，
test_wasm 76/76，
缺口 0。契约项仍等
裁决。详见
RESULT-WASM-UNIT96.md。

## unit97 load 编译速度

97a 定价（423 输入
3 次中位聚合）：
load 550 = emit 256
（classify 223）+
collect_file 167
（read_io 65/split
28/import_scan 10/
resolve 7）+
check_forbidden 78 +
collect_macros 36。
97b classify：
first_word 扫描、
parse_value cast
检查免 split_ws、
lhs 单名快路径，
string_index check
81.8→77.5ms。
97c check_forbidden
融合 strip_comment
（双引号状态保历史
esc 语义）+ brace
早退，normalize
快路径，env/cwd
缓存。
97d read_file_lines
Unix 直读；startup
14.6ms/进程为 24MB
二进制 page-in 界，
release/strip 无
收益披露。
发射字节哈希全程
不变，普查 1942/1942，
test_wasm 76/76，
缺口 0。契约项仍等
裁决。详见
RESULT-WASM-UNIT97.md。

## unit98 运行时热点（host extern 面）

定价（tools/wasm_runtime_bench.py，5M-iter 环 process
net）：extern_call=11845 是真面；平凡 getter +13ns
（JS 边界地板），纯扫描 +340–712ns/iter，fmt_into
+885。根因 env Proxy 懒分发 wrapper 每次调用重跑
PURE_NAME/NET_NAME 正则。98b wrapper 自缓存解析
函数；98c memU8/memDV 按 buffer 身份缓存视图 +
memView 零拷贝（只读即时消费者）；98d pure 热族
suSpan 直读偏移环 + fmt 数字直写。98e 发射器内建
纯 extern（host_is_bun/io_*/str_is_ascii/starts/
ends/eq_ignore/mfind_u8/fmt_i64_into/u64_into，精确
签名匹配，SA_WASM_INTRINSICS=0 可关）：is_ascii16
343→13.6、starts 530→9.0、eq_ignore 570→38.1、
mfind64 714→61.7、fmt_into 887→39.5 ns/iter；
examples 体积 +0.25%。num_checked 内建等 panic
路径裁决。普查 1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见 RESULT-WASM-UNIT98.md。

## unit99 num_checked 内建

Muse 裁决新宿主名保留 9001：sa_num_add/sub/
mul_checked 精确签名内建为 defined 体（符号位/
除法回验溢出检查，非溢出零宿主调用），溢出 call
新宿主名 sa_panic_arithmetic_overflow（stderr
`PANIC: code=9001 arithmetic overflow` + exit 169，
逐字等 interp）；模块自带同名定义/异形声明回退
宿主 import。ns/iter add 41.5→3.8、sub 40.5→3.5、
mul 40.7→5.7；examples +95B，语料样本不变。
普查 1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见 RESULT-WASM-UNIT99.md。

## unit100 启动地板

定价（tools/wasm_startup_floor.py）：node 本体
~85ms 是地板（builtin 首导入 ~0，jitless 更差），
hello core 开销 ~6ms；首导入 pure/ext/net 各
+16~19ms，真大头是 make*Env 首呼编译整函数体
~10.5-12.5ms（V8 懒编译，compile cache 不覆盖
内层函数，同文件 chunk 化无效）。三宿主文件
family 段提为顶层 chunk 函数 + 懒代理按名编译
（pure 15 族/305 键、net 11 族/520 键、ext
5 chunk 直达索引/462 键，键集逐字相等）；
bridge eager spawn 收窄到冷启动可 rpc 名
（net-local 不再白付 ~33ms worker，pty/keyring
新增 eager，WASM_NET_EAGER=1 恢复旧行为）。
pure_probe 109→95、ext_probe 108→93、
net_probe eager 143→97ms。剩余地板 node 本体
不可压。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT100.md。

## unit101 编译速度

定价（tools/wasm_compile_pricing.py）：423 输入
聚合 startup 14.5ms/进程占 check 墙钟 ~82%，
in-process load 556ms（classify 244 最大），
emit 571ms 集中 string_index。优化：驱动默认
Gc minor_heap_size 1M words（OCAMLRUNPARAM
优先，963 check -8%、si_build -10%）；
parse_call_args 单遍切分、op 分支索引找
as/to 尾、parse_value_atom 整数单扫描
（si_check -2%）；collect_macros/defs 恒等
快路径（si_check 再 -2.4%）。classify_body
分项计时入 SA_PROFILE。启动地板为 24MB
二进制模块初始化绑定（hello 1.1 vs sa help
16.7ms），瘦身试形接续。examples 180 发射
哈希不变。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT101.md。

## unit102 二进制瘦身定价试形

full sa 24.2MB：.data 8.69MB（frametable
5.97MB，Emit_asm 占 4.48MB）/ .rela.dyn
5.05MB / .text 4.74MB；emit_asm.o 21MB、
interp.o 3.77MB。strip 只减体积不减启动。
ocamlopt 按引用链接 sci.cmxa，瘦身形只需
加 executable stanza：slim_check 2.33MB
help 2.9ms，slim_wasm 2.99MB help 3.1ms、
si_build 160→141ms，发射逐字节同。
是否落地新二进制等 Muse 裁决。详见
RESULT-WASM-UNIT102.md。

## unit103 双瘦身命令落地

Muse DM 67257 裁决：bin/sa_check（check 面）
+ bin/sa_wasm（check+build-wasm 面）落地，
共享 bin/cli_common.ml（GC/--json/--fn-size-*/
SA_PROFILE/退出码与 main.ml 对齐，不引用
Interp/Emit_asm 防回链），full sa 不动。
体积 sa_check 2,375,392B（-90.2%）、sa_wasm
3,036,944B（-87.5%）；help 16.3→2.7ms，
si_check 75.0→60.4，963 check 96.7→83.1，
si_build 158.2→143.0，963 build 100.0→86.9。
examples 180 check 输出与发射逐字节全同
0 diff。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT103.md。

## unit104 运行时性能（纯扫描族内建 + SWAR）

定价：unit98e/99 后剩余宿主纯族 JS 字节环
200–1142ns/iter（utf8/index/last/trim）。
104b index/last/trim 八名内建，104c str_utf8
六名内建（严格标量解码镜像 suScalar），
104d is_ascii/starts/ends/eq_ignore SWAR
字环 + utf8 ASCII 字跳，104e mfind/index/
index_byte/last_byte SWAR memchr 候选跳字
（fold 双广播）。代表数 ns/iter：
index_of64 896→15.9、index_of_fold64
873→22.7、utf8_validate64 984→9.9、
utf8_count64 1142→14.4、is_ascii256
148.7→22.4、eq_ignore64 136→29.7、
mfind_u8_256 250.6→44.1、trim 203/217→
8.9/9.9；last_index_of64 10.0→16.7 披露。
examples 原 180 +1.09% 体积。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT104.md。

## unit105 运行时下一热点（mem/encoding/timing 内建）

定价：sha256_64 2809、parse+fmt_f64 2040、
esc_html64 1796、base64url_enc48 1616、
b64dec60 1311、hexdec64 644、timing_safe64
617、mfind_u32 387、fmt_bool 338、mem_copy
237 ns/iter。105b mem_copy 对 + fmt_bool_into
内建（237→16、338→10.5）；105c b64dec/
hexdec/esc_html/base64url 内建（1311→283、
644→235、1796→219、1616→157，out 容纳上界
单遍写、否则精确两遍）；105d timing_safe_
equal + mfind_u32 内建（617→11.2、387→9.8）。
sha256 内建试形 31KB 体仅 1.5x，撤回不落地；
fmt_f64 精确格式化未做。探针内建 vs 宿主
逐字节同。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT105.md。

## unit106 编译速度（第三轮）

定价：启动已非地板（瘦身聚合 1.8ms/进程）；
si_build 瘦身 141.5 = load 49.2 + verify
17.4 + wasm code 60.3 + site_count 10.4；
963_check 瘦身 82.1 = collect_file 33.0 +
forbidden 25.8 + macros 12.3 + collect_read
11.5。106b per-function reg 表按 inst 数
预尺寸（owning_scan 10.0 为主，64 桶
rehash）；106c referee collect/labels 等
预尺寸 + const_index 模块缓存（verify
17.4→13.9）；106d collect_file 反向累加器
+ read_split memchr + check_forbidden
while 循环；106e find_assignment 快路径
（4.3→2.5）。交错 A/B 累计：si_build
143.2→122.4、963_build 85.4→73.0（均
-14.5%）、si_check 59.8→56.7。examples
186 发射哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT106.md。

## unit107 剩余热点继续优化

定价：si_build load 49.4（assign_call
14.5）、code 54.7（analyses 18.4、whole
17.0、peephole 9.7）；963_check
check_forbidden 22.8、collect_macros
12.5；运行时 b64dec60 279、hexdec64
230、esc_html64 200 ns/iter。107b
parse_call_rhs 单遍扫描（assign_call
14.7→12.8ms）；107c fresh_regs_of 状态表
（fresh 5.0→4.1ms）；107d hexdec SWAR
字环 + esc_html 干净字直拷（230→53.7、
200→49.0 ns/iter，探针内建 vs 宿主
sha256 同）。试形撤回：check_forbidden
尾递归、collect_macros 单遍、peep_decode
内联均无收益。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT107.md。

## unit108 编译速度：963 forbidden 专项

定价：963_check check_forbidden 23.1ms
（49767 行、skip 17%、scan 2.07MB，
11.2ns/字节；si 15.3、examples 聚合
15.1ns/字节），触发字节行 <1%。108b
干净段快速环（类表+unsafe_get，引号/
反斜杠落回原双引号状态机）：963 阶段
23.1→7.3ms、si 6.5→1.5、聚合
32.7→9.2；1747 例差分 0 diff。108c
collect_macros（4725 宏/32608 body 行）
opener span 直解 + bracket 判定免 trim +
list 直走：阶段 ~13.5→~10.3ms，29 例
宏探针 0 diff。交错 A/B 963_check
72.9→53.3ms。examples186 发射哈希不变
（703,075B）。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT108.md。

## unit109 编译速度：剩余热点定价

定价（阶段中位9）：963_check 墙 65.6ms，
collect_file 29.1（read_split 16.8 最大
单项）、collect_macros 9.3、
check_forbidden 7.5；si_check 墙 65.4，
classify 32.4；si_build 墙 127.2，code
47.8（analyses 15.3/whole 12.7/peephole
9.4）、verify 12.1、site_count 8.1。
109b read_split 尾递归状态传递：阶段
15.3→14.5ms，墙钟噪声内。试形撤回：
parse_value ident 快速路无收益；
site_count 早退评估无用（si 10/10 全
需）。剩余为弥散 OCaml 地板，无单点
大头。examples186 发射哈希不变
（703,075B）。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT109.md。

## unit110 运行时性能：base64 SWAR

定价（中位11）：base64url_dec64 458、
b64dec60 285、base64url_enc48 154
ns/iter；宿主地板 md5/sha256/sha1
2672-2887、parse_float+fmt_f64 2000；
string_repeat/concat 1963-2997 但返回
宿主 handle，内建需改契约不做。110b
b64dec/base64url_decode SWAR 字环
（8字→6B，掩码范围判定+精确等值掩码+
折叠字母值+打包，256值×8位穷举验证，
无效字落回标量精确停/坏组前缀）：
285→153、458→212。110c
base64url_encode SWAR（6B→8字，值打包+
无分支字符映射，字载入越尾仅内存内）：
154→118。探针扩长例内建 vs 宿主逐字节
同。examples186 发射 703,075→716,631B
（SWAR 体+探针，披露）。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT110.md。

## unit111 体积优化

定价（examples186 总 716,631B，gzip9
219,177）：code 84.3%、data 7.5%、import
5.6%（名占 36,315B）。契约项名缩短定价约
省 30,513B（4.3%），未实施等裁决。111b
内建别名去重：b64dec/hexdec 的 _simd 变体
与基名同体双发，双名同形只发一体，
-9,539B。111c data 零串切段（首尾裁剪+
内部长零串切段），-1,557B。累计
716,631→705,535B（-1.55%）；gzip 收益小
（219,177→219,071，披露）。普查
1942/1942，test_wasm 76/76，缺口 0。详见
RESULT-WASM-UNIT111.md。

## unit112 编译速度

定价（中位15）：963_check read_split
14.6/collect_macros 9.2/forbidden 7.3；
si classify 30.6（body 16.4/assign_call
11.8/find_assign 4.0）；si_build code 48.4
（analyses 15.8/whole 12.9/peephole 9.3）、
verify 12.6、site_count 8.1ms。112b
analyses 哈希单查找（collect_regs/infer
set/use_counts 计数格）。112c
find_assignment span 化单拷贝，29 例探针
0 diff，si_build A/B 115.9→113.1。112d
collect_macros/collect_defs 尾递归，10 例
探针 0 diff。peephole decode 试形无收益
撤回。examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT112.md。

## unit113 编译速度

定价（plain 墙中位21）：963_check 52.0、
si_check 53.0、si_build 116.6、963_build
55.0ms；阶段 si classify 29.6（body 15.9/
assign_call 11.6）、si_build code 47.8
（analyses 15.7/whole 15.6/peephole 9.1）、
verify 14.4、site_count 7.7。113b
parse_value 纯 ident 快路免 cast 扫描，
22 例探针 0 diff。113c parse_call_args
单扫描融合去 index_opt 预扫描，34 例探针
0 diff。113d emit_function owning/escaped/
fresh 三扫描融合一趟，code 49.2→46.6、
owning 10.1→6.8ms；site_count 同融合反慢
撤回披露。GC 试形不一致不落地。剩余弥散
地板；read_split span 与寄存器 intern 两
大重构定价报 Muse 未擅动。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT113.md。

## unit114 寄存器名 intern

定价 si_build plain 墙 115.5ms，analyses
15.5（owning 6.8）、owning_scan 9.0、
whole 14.1。每函数 intern（名→int id，
缓存跨 returns_owning/site_count/
rewrite/emit），分析表与 fctx 表全改
id 数组（prims option、owning/escaped/
fresh/fallible/defined bool、uses int、
local/status int）；owning 候选序改
intern 序（最小不动点，16 趟上限
caveat 同 106b）。交错 A/B si_build
plain 墙中位31 120.4→113.3ms，analyses
15.6→10.3、owning 6.9→4.1、whole
14.1→11.2；代价 returns_owning
4.7→6.5（intern 建表）、uses 1.4→2.8
披露。examples186 705,535B 哈希不变，
dump-ir/报错探针逐字同。普查
1942/1942，test_wasm 76/76，缺口 0。
read_split span 与契约项仍等裁决。
详见 RESULT-WASM-UNIT114.md。

## unit115 read_split span

定价 963_check 墙 52.2ms，read_split
14.5（49,794 行/2.18MB，墙 28%）、
collect_file 26.0、import_scan 3.4；
si read_split 2.1，classify 主导。
line 改 src+off+len span，read_split
免 String.sub（profile 14.5→6.7ms）；
forbidden/macros（宏体 span 行列）/
defs/import/target 原地扫描，emit
trimmed_text 一次 sub，instruction
raw_src/off/len 按需物化。无界
memchr 试形（扫过行尾）637ms 撤回
披露。交错 A/B 中位31：963_check
52.9→51.1、si_build 111.9→111.1ms，
收益被记录变宽/内容保活抵消部分，
披露。探针 16 例逐字同，examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见 RESULT-WASM-UNIT115.md。

## unit116 classify 热点

定价 si_check 墙 52.3ms，classify
31.4ms/15,892 行（profile 口径）：body
12.7（assign_call 8.3、assign_op 3.1、
direct 1.3）、find_assign 4.3、fold
1.0，余约 13ms 多为 profile 每行 4 次
gettimeofday 膨胀。落地：classify_line_go
首字分派（si -1.3%）、assign/call 微
门控、find_assignment 辅助顶层化去
闭包+ref（vs 前节 -1.9%）、parse_call_args
状态传递扫描（-0.3%）。累计交错 A/B
中位21 si_check 约 -3.4%（含噪声
披露）。探针 dump-ir/报错逐字同，
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT116.md。

## unit117 自选热点

定价（本机重启后绝对值约 1.85 倍，相对占比
为准）：963_check collect_macros 15.6 +
check_forbidden 13.4ms（墙 31%）；si_build
code 91.3（analyses 23.1）、verify 28.3、
returns_owning 11.5、site_count 10.2。
落地：collect_macros 表预尺寸 1024 + opener
状态扫描 + bracket_led 首字快路（阶段
16.7→16.0ms）；owning_fresh_of id 线程化
（owning_scan 16.0→14.0）；defs 平行数组 +
site_count ref 计数。累计 si_build 墙 A/B
中位21 -5.9%。check_forbidden 全状态传递
试形变慢（13.5→21.8ms）撤回披露。探针
宏 22 例逐字同，examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT117.md。

## unit118 自选热点

定价（绝对值仍约 1.85 倍，占比为准）：
si_build code 86.0（whole 29.0/analyses
22.6/peephole 17.3/owning_scan 13.1）、
classify 48.8、verify 28.3、returns_owning
11.4；963_check collect_file 38.7。落地：
collect+uses+defined+has_* 三遍扫描融合
一遍（analyses 22.7→18.7ms，si_build 墙
-1.9%）；uses_rdtsc 并入 compute_reachable
扫描（layout 5.0→4.7ms）。试形撤回披露：
peep_decode 类别表+状态传递 decode
11.9→15.2ms 变慢；owning_fresh_of src
双哈希线程化持平。examples186 705,535B
哈希不变。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT118.md。

## unit119 自选热点

定价（绝对值仍约 1.85 倍，占比为准）：
si_build code 84.0、classify 49.0、verify
28.7、returns_owning 11.5。口径更正：
fn_phases expand = expand_inline +
rewrite_copies 双计，真 expand_inline
1.5ms、rewrite_copies 10.4ms，expand
站点 si/963 均为 0（counts 新增
expand_fns/sites/callee_insts）。落地：
无站点恒等快路跳 concat_map；released
并入 use_counts 一遍 + 未变跳 rev +
候选 id 算一次；returns_owning callee
表懒建（si -0.5%/963 -2.0% A/B，噪声
披露）。试形撤回：Array.sub+to_list
替 List.init +1.6%；insts lay 共享缓存
+1.4%/+2.4%。examples186 705,535B
哈希不变，探针逐字同。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT119.md。

## unit120 自选热点

定价（绝对值仍约 1.85 倍，占比为准）：
si_build code 80.8（peephole 22.6 其中
peep_decode 17.7）、classify 49.1、verify
28.5。落地：peephole operands int64 装箱
数组改 int 数组（超 (-2^62,2^62) 的 i64
常数 min_int 哨兵+旁表，压缩重映射，
const_fold 查表）+ decode 四数组 scratch
跨轮复用，peep_decode 17.7→2.7ms、
si_build A/B -7.2%；site_count 复用
compute_returns_owning 的 owning 数组
（无 callee 后证成时精确），owning_calls
30→20、si_build A/B 再 -1.7%~-5.0%。
examples186 705,535B 哈希不变，大常数
探针逐字节同。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT120.md。

## unit121 自选热点

定价（绝对值仍约 1.85 倍，占比为准；121c
时本机速度恢复）：si classify 50.1
（assign_call 22.5）、963 collect_file
40.8（macros 16.7、forbidden 14.0、
read_split 13.9）、si_build code 72.0。
落地：parse_call_args 单次 rev 构建、
classify_assignment 无逗号 lhs 跳过单元素
表、check_forbidden 类表 Bytes+Char.code
改 int 数组 + fb_ident 布尔表，A/B
963_check -3.6%、si_check -2.2%（前两项
单独平坦噪声）；op 参数 split_top_level+
map trim 改 ca_scan 预 trim + arity 直接
匹配，A/B 噪声级披露。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT121.md。

## unit122 自选热点

定价（本机速度恢复）：si classify 31.0
（assign_call 13.4）、963 collect_file
24.0（macros 10.3、read_split 7.4、
forbidden 6.0）、si_build code 33.8。
落地：fold_defs 首字符门（def_first 表，
非候选 token 跳 substring+hash，发射逐字
同）+ collect_macros bracket_led 门 +
dup 正文 span 比较，A/B 963_check -2.2%、
si 噪声翻转披露；parse_call_args 无
引号/括号逗号 memchr 分割 + 参数前缀
首字符分发，累计 A/B si_check -2.6%、
963_check -3.3%。examples186 705,535B
哈希不变。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT122.md。

## unit123 自选热点

定价：si classify 31.4（assign_call
18.3 最大单项）、963 collect_file 23.8
（macros 9.8、read_split 7.3、forbidden
6.0）。落地：parse_call_rhs 无引号括号
memchr 跳转（esc 怪癖保留，探针逐字同），
A/B 噪声翻转披露；collect_macros 无
opener 恒等返回 + call 分支前置，累计
墙平坦披露。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT123.md。

## unit124 自选热点

定价：si assign_call 16.1 最大单项、963
collect_macros 8.4/read_split 7.3/forbidden
6.1。落地：parse_call_args span 版（免
args_text 拷贝）+ callee span-trim，si_check
A/B -2.2% 方向一致；materialize 无 marker
恒等 + collect_macros 数组原地压实，
963_check 方向一致、累计 963_build -1.8%。
探针逐字同。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT124.md。

## unit125 自选热点

定价：si assign_call 11.4 最大单项、963
collect_macros 9.0/read_split 7.0/forbidden
6.0。落地：call args memchr 快路径
split+build 融合 + rhs 无引号时免 args
presence 扫描，si_build A/B -1.0%；
collect_macros bracket 检查融合
bracket_kind 单次扫描，阶段约 9.0→8.6ms、
墙噪声内披露。探针逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT125.md。

## unit126 自选热点

定价：si assign_call 14.4 最大单项、963
collect_macros 8.5/read_split 6.6/forbidden
6.0。落地：前缀操作数 sub+trim 双拷贝改
trim_span_sub 单拷贝 + parse_call_rhs 已知
indirect 免重扫，墙噪声平坦披露；
collect_macros 数组压实改列表行走免
Array.of_list，963_check 累计 -0.7% 噪声级。
探针逐字同。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT126.md。

## unit127 自选热点

定价：si assign_call 7.2/assign_op 5.7、963
collect_macros 9.0/read_split 6.3/forbidden
6.0/import_scan 3.4。落地：is_import_line
span 检查免 @ 行 trimmed_text 物化 +
classify rest_of/前缀 trim_span_sub 单
拷贝，963_check A/B -1.0% 噪声披露；
assign_op 内联提前分发（op 名与特殊
关键字不交叠），profile assign_op
5.7→2.7ms、墙噪声披露。探针逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT127.md。

## unit128 自选热点

定价：si assign_call 11.0、963
collect_macros 9.4/read_split 7.4/forbidden
6.2。落地：const 首字符门免操作数
Hashtbl.mem 哈希 + build_one ident 快
路径，si_build A/B -1.3% 噪声披露；
classify first_word 改 rhs span 分发免
每赋值行拷贝、特殊形跳 op 哈希，累计
si_check -1.4% 噪声披露。探针逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT128.md。

## unit129 自选热点

定价：si classify 25.9（assign_call 9.9、
direct 4.2）、963 collect_macros 9.2/
read_split 7.4/forbidden 6.3。落地：
classify_direct 首词改 span 分发免每
direct 行拷贝（128c 的 direct 侧），A/B
噪声披露；主 ctx 表预尺寸到 sa_std
规模（macros 8192/defs 2048/sig 2048，
旧 1024/64/64 反复 rehash），963_check
累计 A/B -3.2%。探针逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT129.md。

## unit130 自选热点

定价：si assign_call 12.8、963
collect_macros 7.7/read_split 7.1/
forbidden 6.2/import_scan 3.3。落地：
call 实参改 span 构建免 ca_part 拷贝 +
&/^/* 二次 trim 拷贝；collect import/
macros 首字符门免逐行函数调用。A/B
收益在噪声内披露（拷贝/调用消除为
结构性收益）。探针逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT130.md。

## unit131 自选热点

定价：si classify direct 6.8、code
whole 13.7（emit 本体）。落地：
classify_direct 首词 (长度,首字符)
kind 分发免 fw_eq 长链；emit_segment
每指令 dst/use count 单算免重复
字符串哈希。A/B 收益在噪声内披露
（调用/哈希消除为结构性收益）。
探针 23 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍
等裁决。详见 RESULT-WASM-UNIT131.md。

## unit132 自选热点

定价：si classify body 17.1
（assign_call 7.7、direct 7.0）、
963 collect_macros 8.0/read_split
7.1。落地：classify_assignment/
direct 每行闭包消除（fw_eq/
fw_starts 改顶层 span helper，
first_word 缓存/rest_of/one_dst
内联）。A/B si_check 新快
1.0-4.0% 两序方向一致（噪声
披露）。collect_macros 列表形与
site_count 数组计数试形平坦
撤回。探针 42 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT132.md。

## unit133 自选热点

定价：si assign_call 12.4、963
collect_macros 7.9/read_split 6.4/
forbidden 6.3。落地：parse_call_rhs
括号匹配跟踪 nested，args 解析免
present('(') 重扫；collect_macros
首 opener 只定位一次免前缀重查
（无 opener 仍 identity）。A/B
963_check 累计 -1.5%/反序 +0.1%
（噪声披露）。探针 30 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT133.md。

## unit134 自选热点

定价：si classify 25.9（assign_call
9.8、direct 4.6）、963 collect_macros
8.1/read_split 6.5/forbidden 6.3。
落地：starts_word 去 ref + emit_lines
[REP/[IF/EXPAND 首字符门；
check_forbidden 状态改共享可复用
记录（原每行 ~12 ref + bad 闭包）。
累计 A/B 963_check -0.9%、si_check
-2.7%（噪声披露）。探针 33 例逐字
同。examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT134.md。

## unit135 自选热点

定价：si classify 28.1（assign_call
10.9、find_assign 6.3）、963
collect_macros 8.0/read_split 6.6/
forbidden 6.1。落地：check_forbidden
去每行三闭包 + ident run j/k ref
（顶层 fb_is_ws/fb_ident_end + 类表）；
parse_call_args_span 闭包提升顶层
ca_build_one_span 等。A/B 漂移噪声
披露（si_build -1.6%）。探针 42 例
逐字同。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT135.md。

## unit136 自选热点

定价：si classify 27.0（assign_call
10.8、find_assign 5.9）、963
collect_macros 8.1/read_split 7.0/
forbidden 7.1。落地：Util.trim/
starts_with/ends_with/is_ident/
first_word 每调用闭包+ref 消除（助手
提升顶层）；classify_assignment 特殊
关键字首字符门 + fw_len 提升。累计
A/B si_check -6.0%/反序基线慢 2.4%
方向一致（si_build +0.5% 噪声披露）。
探针 20 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍
等裁决。详见 RESULT-WASM-UNIT136.md。

## unit137 自选热点

定价：si classify 27.3（assign_call
10.6、direct 5.4）、963 collect_macros
7.9/forbidden 7.0/read_split 6.5。
落地：flattener 剩余闭包提升顶层——
trim_span_sub（tss_lo/tss_hi）、
parse_call_rhs（pcr_scan/pcr_jump +
start 改 ca_skip_ws）、assign_op
（op_rest_clean/op_rskip、eval 内联、
arg_text 空判去 trim 拷贝）、
collect_macros（cm_*，maybe_bracket
每行闭包调用消除）。累计 A/B 方向多
不一致，收益在噪声内披露（闭包/拷贝
消除为结构性收益）。探针 41 例逐字
同。examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT137.md。

## unit138 自选热点

定价：si classify 23.1（assign_call
6.6、assign_op 6.5、direct 1.4）、963
collect_file 20.8（forbidden 7.0、
macros 6.6、read_split 6.4）。落地：
flattener 剩余每行闭包/ref 提升顶层——
fw_eq_span/fw_starts_span eq 扫描
（fw_eq_from）、classify_direct 首词
扫描（fw_start_scan/fw_len_scan）、
parse_value cast 扫描（pv_skip_sep/
pv_take_tok）、parse_base_offset
（pbo_ident_end/pbo_skip_blank）、
split_as_type/ordering（sat_*/sos_go）、
find_matching_paren 状态传递
（fmp_scan）。累计 A/B si_check -0.9%/
反序 0.0%、963_check -0.8%/反序基线
慢 1.7%、963_build -2.1%（噪声披露）。
探针 18 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍
等裁决。详见 RESULT-WASM-UNIT138.md。

## unit139 自选热点

定价：si classify 26.2（assign_call
13.5、assign_op 2.6、direct 1.4）、963
collect_file 21.0（forbidden 7.2、
macros 6.9、read_split 6.5）。落地：
starts_word 三闭包提升顶层（sw_skip/
sw_eq/sw_rest_ws，26 调用点）、
bracket_kind 三闭包（bk_skip/bk_eq/
bk_rest_ws）、parse_macro_opener 约十
闭包（pmo_*，4725 openers）、
first_non_ws 去 ref（fnw_scan）。累计
A/B 963_check -7.7%/反序基线慢 7.4%、
963_build -8.7%/反序基线慢 5.9%，
si 噪声披露。探针 20 例逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT139.md。

## unit140 自选热点

定价：si classify 25.2（assign_call
6.8）、963 collect_file 21.9
（read_split 7.3、forbidden 7.0、
macros 4.0、import_scan 2.4）。落地：
trim_text/trimmed_text 顶层扫描
（tt_lo/tt_hi/tt_cut，去每行 2-3 ref +
scan 闭包）、is_import_line 与
target_marker_of 改 tt_lo 去每行 ref。
140b A/B si_check -3.1%/963_check
-1.6% 方向一致；累计方向不一致噪声
披露。探针 27 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍
等裁决。详见 RESULT-WASM-UNIT140.md。

## unit141 自选热点

定价：si classify 24.7（assign_call
12.3）、963 collect_file 21.7
（read_split 7.2、forbidden 7.0、
macros 3.9、import_scan 2.6）。落地：
数值操作数扫描状态传递（pit_scan/
iip_scan/pva_scan，去每数值操作数
3 ref + go 闭包）、fold_defs 状态
传递 fd_scan（去每行 4 ref + emit_upto
闭包）、decode_string_literal/
decode_escape_bytes 尾扫描 dsl_scan/
deb_scan。累计 A/B 963_check -3.2%/
反序基线慢 2.5% 方向一致、si_build
-1.4%、963_build -2.8%，si_check
噪声披露。探针 34 例逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT141.md。

## unit142 自选热点

定价：si classify 26.1（assign_op 8.8、
assign_call 7.1）、963 collect_file 21.0
（forbidden 7.1、read_split 6.4、
macros 3.9、import_scan 2.6）。落地：
util 分割扫描状态传递（sw_loop/soc_loop/
stl_loop，去每调用 2-5 ref）、
split_once_outside_quotes/strip_comment
状态传递 soq_loop/sc_loop、contains
ct_go/ct_eq、list 遍历 *_loop 顶层。
累计 A/B 方向不一致噪声披露（si_check
-2.1%/反序基线快 1.3%）。探针 28 例
逐字同。examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT142.md。

## unit143 自选热点

定价：si classify 24.4（assign_call
12.0）、963 collect_file 21.7
（read_split 7.3、forbidden 7.0、
macros 3.8、import_scan 2.6）。落地：
trimmed_text 的 tt_cut plain-run 跳过
（tt_plain/tt_skip_plain，非 /、引号、
反斜杠字节整段一扫）、check_forbidden
clean 段 class0/数字 run-skip
（fb_skip_other/fb_digit_end）。累计
A/B 963_check -6.1%/反序基线慢 1.1%
方向一致、si_check -2.3%、si_build
-1.7%。探针 30 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT143.md。

## unit144 自选热点

定价：si classify 25.0（assign_call
12.3 最大单项）、963 collect_file
20.6（read_split 6.4、forbidden 6.8、
macros 3.9、import_scan 2.6）。落地：
parse_call_rhs 赋值路径免 trim
（pretrimmed）、callee span 原地 ident
校验、nested has_paren 免重扫；
collect_file/collect_macros 融合缩进门
（首个非 ws 字节 '@'/'[' 才进）。
A/B si_check -1.5%/-1.0%、si_build
-2.2%，963 方向不一致噪声披露。探针
38 例逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT144.md。

## unit145 自选热点

定价：si classify 28.4（assign_call
15.5 最大单项）、963 collect_file
14.4（read_split 7.6、forbidden 7.0、
macros 4.5）。落地：ca_scan 与 arg
build 融合（ca_scan_build，嵌套/引号
args 原地 span build；定价例无此形态，
平坦披露）；int 操作数 span 快路径
（int_span_value，call 参免 sub+
parse_value 全程，parse_value 内覆盖
op 路径；cast/float/text fallthrough）。
累计 A/B si_check -3.0%/反序基线慢
3.2% 方向一致、si_build -2.6%、
963_check -2.0%。探针 47 例逐字同。
examples186 705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，缺口 0。
契约项仍等裁决。详见
RESULT-WASM-UNIT145.md。

## unit146 自选热点

定价：si classify 24.9（assign_call
12.3 最大单项）、963 collect_file
12.7（forbidden 6.9、read_split 6.6、
macros 4.3）、materialize 6.1。
落地：target_marker_of span 化 +
首字节门（原每 '@'/'/' 行 trim
拷贝）；materialize 单 segment
walk（原双 marker 测试 + cons/rev
全拷贝，末段共享 cons）；read
split 扫描直喂 collect walk（原
raw list cons+rev 后再 walk）。
累计 A/B 963_check -6.3%/反序基线
慢 6.9% 方向一致，si 方向不一致
噪声披露。探针 48 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT146.md。

## unit147 自选热点

定价（本机重启后偏慢，墙钟约为
unit146 两倍）：si classify 45.4
（assign_call 24.4 最大单项）、963
collect_macros 19.6（4725 宏）、
check_forbidden 14.0。落地：
collect_macros 逐行门融合
cm_bracket_kind（原 cm_maybe_bracket
扫缩进判 '[' 后 bracket_kind 再扫
一遍，三层调用/行）；fold_defs
fd_scan plain-run 跳过 + token 字节
表（原逐字节递归、跨模块
is_ident_char/字节）。累计 A/B 本机
漂移 ±2% 盖过收益，方向不一致，
结构性消除披露。探针 47 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT147.md。

## unit148 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 43.2
（assign_call 22.4 最大单项）、963
collect_macros 18.7、check_forbidden
14.1。collect_macros 段共享试形
实测更慢撤回（阶段 18.6→22.5ms，
cons+rev 尾循环胜递归拷贝）。
落地：check_forbidden 全机
（quote 后）串内/串外 run-skip
（963_check -2.7%/反序基线慢
1.1%）；ca_scan/ca_scan_build
plain-run 跳过（累计 963_check
-3.1%/反序平坦，si 方向不一致
漂移披露）。探针 53 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT148.md。

## unit149 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 42.6
（assign_call 21.8 最大单项）、963
collect_macros 18.6、check_forbidden
13.9。落地：宏 body 懒反转
（mbody_rev 存储、展开 memo，
未展开宏不付 List.rev）+ 三扫描点
首字节内联门（阶段平坦披露）；
fmp_scan/pcr_scan plain-run 跳过
（累计 A/B 本机漂移盖过收益，
方向不一致披露）。探针 31 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT149.md。

## unit150 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 44.9
（assign_call 23.8 最大单项）、963
collect_macros 22.8、check_forbidden
14.5。落地：classify_assignment
冗余 trim 消除（find_assignment
已 trim）+ is_call/is_indirect 一次
计算复用 + parse_call_rhs 引号
扫描界定（A/B 本机漂移 ±7% 盖过
收益，结构性消除披露）；emit_lines
Array.length 预算计数 + site_count
fresh 门控（无 owning release 免
segments/fresh 构建；累计 si_check
-0.4%/反序基线慢 1.0% 方向一致）。
探针 38 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT150.md。

## unit151 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 43.1
（assign_call 22.1 最大单项）、963
collect_macros 19.2、check_forbidden
14.1。落地：emit fallible 传播
事件记录（种子存在门，无种子免
id_of/事件记录；有种子事件序重放
轮次，标记序列与原 4 趟 fixpoint
逐字等价；A/B 漂移同量级披露）；
collect_macros 保留段 (cell,len)
记录装配（前缀不拷贝、kept 只复制
一次、末尾后缀段共享；累计 A/B
本机漂移盖过收益披露）。探针 18 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT151.md。

## unit152 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 42.9
（assign_call 22.2 最大单项）、963
collect_macros 24.4、check_forbidden
15.0、si_build rewrite_copies 7.7。
落地：use_counts 顶层化 +
rewrite_copies copy/dead 内联 match
+ find 顶层化 rc_find（原每 inst
每 pass option+tuple 分配、每 copy
候选 find 闭包；si_build -2.2%/
反序基线慢 0.2% 方向一致）；
check_forbidden 自首个非 ws 字节
扫描 + 链式 ident_end 缓存复用
（原每链节 fb_ident_end 两次；
累计 A/B 本机漂移盖过收益披露）。
探针 31 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT152.md。

## unit153 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 42.4
（assign_call 21.8 最大单项）、963
collect_macros 23.4、check_forbidden
14.1、si_build analyses 16.2、
owning_scan 8.1、collect 5.1、
prims 2.5。落地：infer_reg_prims
set/get/value_t 与 usage/arg-float
走顶层化 + usage call 参并行走
params（原每参 List.length+List.nth）
+ 单趟循环残留去除 +
collect_uses_defined 双列表免
tuple/rev/双 map（A/B 方向不一致
漂移披露）；def_owning 内联进两处
owning classify + call_result_owning
按扫描 memo（原每 call 指令 sig_of
哈希查找）+ fresh 段戳数组免
alloc list/List.mem（累计 si_build
-0.2%/反序基线慢 1.7% 方向一致、
si_check -3.1%、963_check -1.4%）。
探针 35 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT153.md。

## unit154 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 43.3
（assign_call 22.4 最大单项）、963
collect_macros 23.4、check_forbidden
14.0、si_build whole 22.7、analyses
15.7、expand 9.1、site_count 6.4、
layout 4.5、indirect_types 4.1。
落地：site_count 数组区间直数
alloc/release、仅有 Release 才建
insts list + indirect_types 先门控
Call_indirect、无则免 insts list 与
reg_prim 推断（A/B 方向不一致漂移
披露）；has_table 的 call_indirect
判定并入 compute_reachable 扫描 +
sig_of/sites/set/reach/func_index/
const_addr 预尺寸（累计 si_build
-1.6%/反序基线慢 1.2% 方向一致、
963_build -0.5%）。探针 20 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT154.md。

## unit155 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 41.9
（assign_call 21.5 最大单项）、963
collect_macros 24.6、check_forbidden
14.2、si_build whole 21.6、analyses
16.1、expand 12.3、rewrite_copies
10.9、returns_owning 8.8、peephole
8.3。落地：compute_returns_owning
永不可证门控（Void/float/坏 return
形至多评估一次 owning，unreachable
或无 release 完全跳过；si_build
-3.5%/反序基线慢 2.1% 方向一致）；
collect_uses_defined/intern_ensure
闭包顶层化（累计 si_build -2.6%/
反序基线慢 2.4% 方向一致）。探针
15 例逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT155.md。

## unit156 自选热点

定价（本机仍偏慢，墙钟约为
unit146 两倍）：si classify 41.1
（assign_call 21.0 最大单项）、963
collect_macros 23.2、check_forbidden
13.8、si_build whole 22.2、analyses
18.6、returns_owning 9.1、expand
8.7、peephole 8.0、rewrite_copies
7.5、owning_scan 7.1。落地：
intern_ensure 门控（无 inline 展开
时跳过 rewrite_copies 每函数全量
重走；si_build -2.3%/反序基线慢
3.6% 方向一致；首版元组求值序
bug 被 hash 探针抓住已修）；
owning/escaped/fresh 四扫描闭包
顶层化（累计 si_build -2.1%/反序
基线慢 1.8% 方向一致）。探针
18 例逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT156.md。

## unit157 自选热点

定价（本机速度恢复，约为
unit147–156 两倍）：si classify
23.7（assign_call 11.2 最大单项）、
963 collect_macros 12.0（4725 宏）、
collect_file 11.0、check_forbidden
7.2、si_build whole 10.4、analyses
9.0、returns_owning 4.5、peephole
4.3。落地：已证缺席的注册表写入
replace 改 add（宏/const/sig/seen/
visiting/hygiene 免二次哈希；#def
同值重定义保留旧值；漂移盖过
收益，结构性消除披露）；
infer_reg_prims 三趟 walk 顶层化
+ owning deps all 顶层化（累计
si_build -2.5%/反序基线慢 0.7%
方向一致）。探针 23 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT157.md。

## unit158 自选热点

定价：si assign_call 12.2 最大单项、
963 collect_macros 12.2、
check_forbidden 7.2、si_build whole
10.7、analyses 9.8、returns_owning
4.5、peephole 4.5。落地：
emit_range/unit 形成 targets 全表
扫描改 target_info 预计算
（src_min/max/降序源表，join 闭包
增量扫描，unit_of_seg 区间填充；
963_build -2.9%/反序新快 1.2%，
si whole 未动、扫描非瓶颈披露）；
compute_returns_owning 轮次状态
改 defined 索引数组（累计 si_build
+0.5%/反序基线慢 2.7% 方向一致、
963_build -2.5%）。探针 26 例逐字
同。examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT158.md。

## unit159 自选热点

定价：si assign_call 12.4 最大单项、
963 collect_macros 11.8、
check_forbidden 7.1、si_build whole
10.2、analyses 8.7、peephole 4.7。
落地：whole 试发前置（成功跳过
units 形成 dry-run + unit_of_seg
填充，no_dispatch 下 dispatch 转移
先 raise 不读 unit_of_seg，失败路径
原样；si_build -1.2%/反序基线慢
2.1% 方向一致，963_build +1.7%
漂移披露）；inline_set 首字门 +
is_label_line span 化（累计 si_build
+0.8%/反序基线慢 2.4% 方向不一致、
si_check -2.4%，漂移披露）。探针
34 例逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT159.md。

## unit160 自选热点

定价：si classify 18.8（assign_call
6.0、process 9.3 referee）、963
collect_macros 12.5、si_build whole
10.3、analyses 9.1、peephole 4.3。
落地：branch_targets cons 累积
（rev 后与 concat_map 同序含重复）
+ fallible 种子测试并入事件收集
单趟（si_build +1.7%/反序基线慢
0.6% 方向不一致，漂移披露）；
peephole mid 三趟扫描（local
分类/innermost/const0）融合单趟
+ 数组构造栈（累计 si_build
-0.6%/反序基线慢 0.1% 方向一致）。
探针 42 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT160.md。

## unit161 自选热点

定价：963 collect_macros 12.0、
collect_file 11.2、check_forbidden
7.3；si classify 18.5（assign_call
5.9、process 9.3 referee）；si_build
whole 10.4、analyses 8.9。
落地：宏展开缓存（msorted/mlhs_pct
首展填充，原每调用点重排参数+
重算 body lhs）+ collect_file
首字节门（963_check +0.3%/反序
基线快 0.3% 方向不一致，漂移
披露）；rewrite_store_load 顶层
状态传递（无转发返回原 list）+
segment split 顶层 walk（累计
si_build +2.4%/反序基线慢 1.0%
方向不一致，漂移披露）。探针
59 例逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT161.md。

## unit162 自选热点

定价：963 collect_macros 12.2、
collect_file 11.9、check_forbidden
7.2；si classify 18.7（assign_call
6.1、process 9.3 referee）；si_build
whole 10.6、analyses 9.3。
落地：tt_lo/tt_hi/bk_skip/
bk_rest_ws 改 ws 字节表+unsafe 读
（963_check -2.3%、si_check -4.4%、
si_build -3.8%，反序基线慢方向
一致，963_build 平）；emit_function
locals/status/RLE runs 单趟融合 +
reg_prim.(id) 直读免 prim_of_reg
字符串哈希（累计 si_build -1.7%、
963_build -4.8%、963_check -2.6%，
反序基线慢方向一致）。探针 72 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT162.md。

## unit163 自选热点

定价：963 collect_macros 11.9、
collect_file 11.6、check_forbidden
7.1；si classify 18.6（assign_call
6.0、process 9.5 referee）；si_build
whole 9.9、analyses 9.2。
落地：flattener 剩余逐字节扫描
表化——ca_skip_ws/rev 改 ws_tab、
ca_ident_rest 改 fb_ident、
cm_maybe/walk_line 首字节改
cm_tab/imp_tab、cm_bracket_kind
首字节与 check_forbidden 缩进
改 ws_tab（si_build -3.2%、
963_build -2.0%，反序基线慢方向
一致，963_check 漂移披露）；
find_assignment fa_* 辅助面
ws_tab/fb_ident/fb_class+unsafe
（累计 si_check -4.8%、si_build
-1.5%，反序基线慢方向一致，
963_build 平漂移披露）。探针
94 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT163.md。

## unit164 自选热点

定价：963 collect_macros 12.5、
collect_file 11.7、check_forbidden
6.8；si classify 17.6（assign_call
5.4、process 9.5 referee）；si_build
whole 10.0、analyses 9.1。
落地：flattener 剩余 ws/sep/ident
逐字节扫描表化——sw_skip/
sw_rest_ws/fnw_scan/pmo_*/tss_lo/
tss_hi 改 ws_tab、pmo sep/pv sep
改字节表（963_check -5.3%、
963_build -1.7%，反序基线慢方向
一致，si 漂移披露）；is_ident_fast
替换 19 处 Util.is_ident，
eval_def_expr/fd_scan/pbo/callee/
label/op 首字/subst/rename 改
fb_class/fb_ident/fb_ident_end
（累计 963_build -5.8%、
963_check -3.7%、si_build -1.8%，
反序基线慢方向一致，si_check 平
漂移披露）。探针 119 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT164.md。

## unit165 自选热点

定价：963 collect_file 11.8、
collect_macros 11.7、check_forbidden
6.9；si classify 17.3（assign_call
5.3、process 9.2 referee）；si_build
whole 9.9、analyses 9.2。
落地：flattener 逐行门控——
tm_tab/def_tab 首字节门表
（materialize/collect_defs）、
is_label_line 尾字节门、
classify_direct !/^/?/panic 前缀
字节检、emit_lines 未匹配括号
'[' 门（A/B 漂移披露，结构性
消除）；load/take 清洁 span as/to
分割免 split_ws+concat、rhs
&mut/&/*/^/? 前缀字节检（累计
963_check -1.9%、si_check -2.4%、
963_build -0.6%，反序基线慢方向
一致，si_build 平）。探针 165 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项
仍等裁决。详见
RESULT-WASM-UNIT165.md。

## unit166 自选热点

定价：963 collect_macros 12.3、
collect_file 11.2、check_forbidden
6.9；si classify 17.0（assign_call
5.0、process 9.5 referee）；si_build
whole 9.8、analyses 9.2。
落地：parse_header/parse_param
span 化——soq_index/ph_open_scan
索引扫描、头部 trim_span_sub、
参数 ca_scan+顶层 ph_params 走、
@test 首 token span、'@' 首字节门
（si_check -4.2% 方向一致，余漂移
披露）；classify_direct br/br_null
span 化、panic/transfer/memcpy/
memset/wipe/va parts 改 ca_scan、
字节检与冗余 trim 去除（累计
A/B 漂移披露，结构性消除）。
探针 208 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT166.md。

## unit167 自选热点

定价：963 collect_macros 11.5、
collect_file 11.1、check_forbidden
6.8；si classify 22.3（assign_call
10.1 profile 膨胀、process 9.3
referee）；si_build whole 9.7、
analyses 8.8。落地：util 字节表
扫描——trim ws 表、fw sep 表、
ident start/char 表、prefix/suffix/
contains/split/soq/stl/sc unsafe 读
（集逐字同，漂移披露）；collect_defs
段共享装配（去预扫+cons/rev 全表
复制，无 #def 恒等共享）+ fd_scan
unsafe（累计漂移披露，结构性
消除）。探针 232 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT167.md。

## unit168 自选热点

定价：963 collect_file 11.6、
collect_macros 11.6、check_forbidden
6.5；si classify 22.8（assign_call
10.5 profile 膨胀、process 9.5
referee）；si_build whole 10.1、
analyses 9.0。落地：trim_gate 端
字节门替换 parse_value/atom/
base_offset/is_int_pattern 的
Util.trim + decode_string_literal
无转义快路径（漂移披露）；
build_layout sig_of 单查、extern/
defined 单趟 partition、
is_intrinsic_sig 名字门控、
register_type 计数器（累计
si_build -2.1%/963_build -1.3%
方向一致，check 平漂移披露）。
探针 252 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT168.md。

## unit169 自选热点

定价：963 collect_macros 11.9、
collect_file 11.8、check_forbidden
6.6；si classify 22.7（assign_call
10.6 profile 膨胀、process 11.1
referee）；si_build whole 9.7、
analyses 8.7。落地：宏
subst_params_sorted plain-run +
span 匹配、hygiene_rename 第二趟
顶层 plain-run（漂移披露）；
cm_assemble/collect_regs 顶层
状态化（累计 963_check -3.7%/
si_check -4.2%/963_build -3.4%
方向一致，si_build 漂移披露）。
探针 264 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT169.md。

## unit170 自选热点

定价：963 collect_macros 11.1、
collect_file 10.6、check_forbidden
6.5；si classify 22.6（assign_call
10.7 profile 膨胀、process 9.1
referee）；si_build whole 10.0、
analyses 8.8。落地：ca 存在性
单趟字节扫描 + ca/fmp/pcr scan
unsafe 读（si_build -1.2%/
963_build -0.8% 方向一致，check
漂移披露）；check_forbidden 全机
unsafe 读（累计漂移披露）。
探针 280 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT170.md。

## unit171 自选热点

定价：963 collect_file 11.6、
collect_macros 11.1、check_forbidden
6.7；si classify 22.1（assign_call
10.5 profile 膨胀、process 9.2
referee）；si_build whole 9.8、
analyses 8.8。落地：line fnw
缩进偏移缓存（import 门/bracket
kind/first_non_ws/trim_text 共用，
漂移披露）；returns_owning 预扫
融合 + callees stamp 去重（累计
963_check -1.5%，余漂移披露）。
探针 300 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT171.md。

## unit172 自选热点

定价：963 collect_file 11.4、
collect_macros 11.2、check_forbidden
6.7；si classify 24.7（assign_call
12.7 profile 膨胀、process 9.7
referee）；si_build whole 10.0、
analyses 8.6。落地：owning/
owning_fresh 候选与 escaped 清除
改 seen/escaped id 列表（免每函数
Array.iteri 全 intern 表，漂移
披露）；escaped_regs_of 返回 id
列表 + fresh 段扫描顶层化（累计
漂移披露）。探针 310 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT172.md。

## unit173 自选热点

定价：963 collect_file 11.1、
collect_macros 10.7、check_forbidden
6.8；si classify 24.0（assign_call
11.7、process 9.9 referee）；
si_build whole 10.6、analyses 7.7。
落地：collect @行 import 检查融合
（line_fnw 缓存原地 span 检，免
is_import_line 重扫，漂移披露）；
site_count/indirect_types 走查
顶层化（sc_cand_walk/sc_seg_walk/
sc_count_fresh/it_register_walk，
累计漂移披露）。探针 332 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT173.md。

## unit174 自选热点

定价：963 collect_file 12.5、
collect_macros 11.4、check_forbidden
6.4；si classify 25.3（assign_call
13.0 profile 膨胀、process 10.3
referee）；si_build whole 10.7、
analyses 7.7。落地：op 路径 rest
span 化（ca_scan 直扫 rhs arg span，
免 rest+arg_text 双拷贝）；load/take
rest span 化（btext 唯一拷贝）。
累计漂移披露。探针 352 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT174.md。

## unit175 自选热点

定价（机器约 2× 慢，相对值）：
963 collect_file 21.2、collect_macros
20.2；si assign_call 10.0、assign_op
3.2；si_build whole 22.7、analyses
16.2。落地：op 操作数 span 化
（ca_scan_spans + value_of_span，
trap 序保留，漂移披露）；emit
owning/escaped/fresh 闭包顶层化
（mark_params/ow_candidates/
clear_ids/alias_pass，owning_fresh
复用 fr_segs_walk，累计 si_build
-2.5% 方向一致）。探针 380 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT175.md。

## unit176 自选热点

定价（机器约 2× 慢，相对值）：
963 collect_file 22.0、collect_macros
21.7；si assign_call 10.3；si_build
whole 23.4、analyses 16.7、
returns_owning 13.4。落地：
compute_returns_owning 闭包面顶层化
（ro_scan/ro_dirty/ro_callees_walk/
ro_insts_slice/ro_prescan_scan，
prescan 双旗早停，漂移披露）；
emit_function fallible 事件面顶层化
（fb_event_walk/fb_resolve/fb_replay/
fb_rounds，事件序/重放序逐字同）。
探针 391 例逐字同。examples186
705,535B 哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。契约项仍等
裁决。详见 RESULT-WASM-UNIT176.md。

## unit177 自选热点

定价（机器约 2× 慢，相对值）：
963 collect_file 21.0、collect_macros
20.4；si assign_call 10.1；si_build
whole 23.5、verify 33.0、analyses
16.3、returns_owning 13.6。落地：
referee verify 闭包顶层化
（do_call/precheck zip 走查去每参
List.nth/List.length、collect_reg_names
顶层状态走查、verify_func 前置面
顶层化、block_of_idx 二分，漂移
披露）；emit 残余闭包顶层化
（ow_fix_pass 双 fixpoint、dv_*
devirt 走查、release_inline_any、
runs/targets/unit_of_seg 填充、
cud/ie params，累计 si_build -0.9%
方向一致）。探针 421 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT177.md。

## unit178 自选热点

定价（机器更慢，相对值）：
963 collect_macros 27.9、collect_file
25.7；si assign_call 14.4；si_build
whole 25.9、analyses 21.5、owning
11.9、site_count 6.9。落地：
rewrite_copies pass 顶层化
（rc_pass_walk）+ expand exists
顶层化（ei_exists，漂移披露）；
site_count fold 顶层化
（sc_site_walk/sc_count_range）+
type 注册走查顶层化
（ty_register_walk，去列表追加，
累计漂移披露）。探针 441 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT178.md。

## unit179 自选热点

定价：963 collect_file 22.4、
collect_macros 20.4；si assign_call
10.5；si_build whole 21.6、analyses
18.9、owning 10.7、site_count 6.2。
落地：collect_texts ct_* 顶层走查 +
intern_add_regs 递归 + leaf 形扫描
顶层化（lso_*/lsl_scan）+
inline_candidates sites 走查顶层化
（si_build -5.5%/963_build -11.5%
方向一致，漂移披露）；expand_inline_calls
闭包顶层化（ei_*，累计 si_build
-3.6% 方向一致）。探针 453 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT179.md。

## unit180 自选热点

定价：963 collect_file 21.7、
collect_macros 20.0；si assign_call
10.5；si_build whole 21.6、analyses
17.2、peephole 8.2、verify 28.9。
落地：peephole_once mid/emit 闭包
顶层化（pe_state/pe_flush/pe_verbatim/
pe_emit_local/pe_const_fold/pe_runs，
decode 不动 unit118 已证更慢，
漂移披露）；referee 残余闭包顶层化
（leak/early/unlock/indirect/join/
const/regions/leaders/succ/chain/heap/
propagate/verify_sigs，累计 si_build
-0.5% 方向一致）。探针 479 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。详见
RESULT-WASM-UNIT180.md。

## unit181 自选热点

定价：963 collect_file 21.5、
collect_macros 20.1；si assign_call
10.4；si_build whole 21.4、analyses
16.9、peephole 8.6、verify 28.5。
落地：Call 参数 emit_call_args/
emit_args_wty 顶层 zip 走查（去每参
List.length/nth，漂移披露）；
consumer-slot args_has_reg/
emit_call_args_slot/args_slot_float/
emit_args_wty_slot 顶层化（累计漂移
披露，结构性消除）。探针 501 例
逐字同。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT181.md。

## unit182 自选热点

定价：963 collect_file 12.7、
collect_macros 10.9；si assign_call
5.4；si_build whole 9.6、analyses
9.3、peephole 4.6。落地：devirt
guard-hit dvi_params 顶层 zip
（去 args_get 闭包+每参 List.nth，
噪声披露）；target_info ti_fill +
emit_range er_fwds/er_fwd_check/
er_max/er_join_scan/er_wrap 顶层化
（累计 si_build -1.0% 方向一致，
check 漂移披露）。探针 515 例
逐字同。examples186 705,535B 哈希
不变。普查 1942/1942，test_wasm
76/76，缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT182.md。

## unit183 自选热点

定价：963 collect_file 12.1、
collect_macros 10.6；si assign_call
5.2；si_build whole 9.3、analyses
8.9、peephole 4.4、layout 2.2。
落地：inline_candidates/
compute_reachable/build_layout 残余
闭包顶层化（ic_candidates_walk、
cr_roots/vtable、bl_* layout walks，
func_index 三段填免 append，漂移
披露）；emit_wasm 模块装配闭包
顶层化（em_indirect/types/imports/
func_section/exports/element/code/
data segs/merge/split walks，累计
漂移披露，结构性消除）。探针 537 例
逐字同，SA_WASM_AUDIT 逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT183.md。

## unit184 自选热点

定价：963 collect_file 12.6、
collect_macros 12.0；si assign_call
5.4；si_build whole 9.9、analyses
9.6、peephole 4.6、verify 16.9。
落地：emit_segment 闭包顶层化
（eseg_* walks，si_build -4.4%
方向一致）；emit_function
form_units/emit_unit/dispatch
顶层化（ef_* walks，seg_last 去
List.rev，helper_ctx hc_*，累计
漂移披露，结构性消除）。探针 559 例
逐字同，SA_WASM_AUDIT 逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT184.md。

## unit185 自选热点

定价：963 collect_file 12.6、
collect_macros 11.8；si assign_call
5.2；si_build whole 10.4、analyses
8.8、peephole 4.6、verify 16.7。
落地：flattener hygiene/normalize/
sidecar 闭包顶层化（hr_*/np_*
walks，963_check -2.3%）；emit
params/vtable/indirect 走查顶层化
（pw_*/cb_*/it_* walks）+ List.init
切片复用 ro_insts_slice，累计漂移
披露，结构性消除。探针 573 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。
契约项仍等裁决。
详见 RESULT-WASM-UNIT185.md。

## unit186 自选热点

定价：963 collect_file 12.0、
collect_macros 10.9；si assign_call
5.3；si_build whole 9.2、analyses
9.7、peephole 4.4、verify 14.3。
落地：collect walk/read-scan
顶层化（cf_walk_line/rf_scan/
read_collect_lines，963_check
-1.2% 方向一致）；emit_lines
宏展开闭包顶层化（me_* walks，
累计漂移披露，结构性消除）。
探针 590 例逐字同。examples186
705,535B 哈希不变。普查
1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT186.md。

## unit187 自选热点

定价：963 collect_file 11.4、
collect_macros 11.2、materialize
1.1；si assign_call 5.1；si_build
verify 14.7、analyses 9.7、
peephole 4.6。落地：import 解析
闭包顶层化（ri_*/pip_scan）；
materialize walk/close +
eval_def_expr 解析闭包顶层化
（mt_walk/mt_close、de_* 状态
记录，累计漂移披露，结构性
消除）。探针 617 例逐字同。
examples186 705,535B 哈希不变。
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项仍等裁决。
详见 RESULT-WASM-UNIT187.md。

## unit188 自选热点

定价：963 collect_file 12.2、
collect_macros 11.3、
check_forbidden 6.5；si
assign_call 5.2；si_build
verify 14.9、analyses 9.7、
peephole 4.6。落地：flattener
#loc/@const/parse_string 闭包
顶层化（loc_find_colon/
const_decode_hex/fl_sigs_walk/
ps_scan/ps_expand，963_check
-3.0%）；emit 闭包面顶层化
（pw_*/sig_fname_*/sig_filter_*、
ei_guard/cd_find/cri_*/ap_args/
clear_ids/rc_pass/ti_back_scan/
peep_fix，累计 963_build -1.8%、
si 漂移披露）。探针 637 例
逐字同。examples186 705,535B
哈希不变。普查 1942/1942，
test_wasm 76/76，缺口 0。
契约项仍等裁决。
详见 RESULT-WASM-UNIT188.md。

## unit189 自选热点

定价：si classify 24.1
（assign_call 5.2）；si_build
verify 14.9、analyses 9.5、
peephole 4.5；963
collect_file 11.5、
collect_macros 11.1、
check_forbidden 6.5。落地：
emit audit_loops/audit_copies
闭包顶层化（al_*/ac_* 状态
记录，si_build -1.8%）；
audit_perf 全面顶层化
（apf_* 状态记录，27 计数器
refs 与 operand/select/leaf/
段走查闭包消除，未读 allocs
删除，ap_args 移除；仅
SA_WASM_AUDIT 档，audit 增量
si_build -1.2%）+ flattener
vtable/struct const 走查与
subst_params_map 名字收集
顶层化（vt_slots_walk/
st_fields_walk/sp_names_walk，
累计漂移披露）。探针 661 例
逐字同，SA_WASM_AUDIT 对拍
661 例计数器逐字同。
examples186 705,535B 哈希
不变。普查 1942/1942，
test_wasm 76/76，缺口 0。
契约项仍等裁决。
详见 RESULT-WASM-UNIT189.md。

## unit190 自选热点

定价：963 collect_file 11.0、
collect_macros 10.6、
check_forbidden 6.5；si
classify 21.9（assign_call
4.9）；si_build verify 14.1、
analyses 9.4、peephole 4.4。
落地：flattener 残余闭包
顶层化（env_nonempty、
parse_ty_opt×5、[REP] rep_*
走查去 identity map、宏
内建 mb_* 五闭包顶层化，
漂移披露）；syntax
wh_params/mi_sigs/mi_consts/
fr_next 走查、layout
lay/pf/rt/rj 走查、emit
bl_const_rank_cmp +
ei_esc_special_one 顶层化
（累计漂移披露，方向不
一致）。探针 683 例逐字同，
layout 命令对拍 8 例逐字同。
examples186 705,535B 哈希
不变。普查 1942/1942，
test_wasm 76/76，缺口 0。
契约项仍等裁决。
详见 RESULT-WASM-UNIT190.md。

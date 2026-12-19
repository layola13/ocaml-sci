# RESULT-WASM-UNIT100 — 启动地板 89ms 定价与优化

Muse DM 67011 派 unit100 启动地板定价后优化
（ack 67015）。基线远端 dabe127b（unit99 收官），
宿主缺口 0（1347/1347），普查 1942/1942，
test_wasm 76/76。契约项 export/import 名缩短与
memory64 仍等裁决，未动。

## 100a 定价（远端 7d5d8099，DM 67046）

新增 tools/wasm_startup_floor.py（进程 median21
交错 + in-process 分项）与 wasm_run env 门控分相
计时（WASM_STARTUP_TIMING=1，关时零成本）。

构成：node 空 -e 85.6ms 是地板本体（builtin 首
导入 ~0，snapshot 内建；jitless 136.7 更差）；
hello 91.3，core 开销 ~5.7（wasm_run 解析 0.9 +
读/编译/实例化 ~2.5 + 退出 teardown ~3-4）。
一呼探针 pure 109.0 / ext 107.7 / net-lazy
110.3：首导入三族各 +16~19。根因定位：require
缓存命中仅 2-5ms，真大头是 makePureEnv /
makeExtEnv / makeNetEnv 首呼编译整函数体
~10.5-12.5ms（pure 8150 行/305 键；V8 懒编译，
compile cache 不覆盖内层函数；--no-lazy 实测
185ms+ 更差）。同文件内 chunk 化无效（外层函数
编译主导，原型实证 make 仍 ~9.6ms）。net-eager
探针 143.3 vs lazy 110.3：不 rpc 的 net-local
程序白付 ~33ms worker boot/退出等待。

## 100b pure 分族懒编译（远端 d443ccd3，DM 67069）

makePureEnv 的 48 个 family 段提为 15 个顶层
chunk 函数（同文件），懒代理按名只编译所属族；
su*/tmF64Text 入 prelude，der/sha256 经 deps 先
建；wasm_run 不再 Object.assign 枚举 pure。
键集 305 与变换前逐字相等；toml/yaml/regex/
cookie/sha/bcrypt/ecdsa/rsa/x509/b64/ts/tui/ws
例子全 rc0。makePureEnv 首呼 10.6→0.45ms；
pure_probe 109.0→95.6、toml 121.6→107.8、
sha 108.9→100.3。

## 100c net 分族懒编译（远端 8d1125ff，DM 67077）

makeNetEnv 拆 11 个顶层 chunk 函数（core/http/
sse/netmisc/netcore2/http2/tls/dtls/mysql/ssh/
pg），共享状态经 S+deps，env 自调用经代理按需
建族（chunk 写 built 目标 + set trap，避免
assign descriptor trap 中途 build-all）；
streamOpt/udpRecv/udpOpt 移入 netmisc chunk，
tlsReadFile/myFmtG17/tlsGlobalCaFiles 入
prelude。键集 520 逐字相等；std_net_misc/tcp/
udp、tls_server、mysql/pg/dtls/http2/epoll
例子 rc0（tls_client/ssh_client rc1 与变换前
同，需对端）。net_probe lazy 110.3→100.6、
eager 143.3→111.5；std_net_misc ~197 不变
（worker boot 主导）。

## 100d ext 分族懒编译（远端 623ba3b5，DM 67098）

ext 5 chunk 提升顶层函数 + 直达名索引（原
顺序 buildUntil，晚 chunk 名要建全部先行
chunk）；core helpers 经 S；H.noteAllocSize 在
makeExtEnv 即设（wasm_run 在 ext load 时读，
语义不变）。键集 462 逐字相等；env_get/
growvec/fmt/json/process/idmap/keyring 例子
rc0。ext_probe 107.7→91.6、env_get
100.7→95.2。

## 100e eager 收窄（远端 faf2fe09，DM 67098）

bridge eager spawn 只对冷启动可 rpc 名：
net-local（错误码/addr 解析格式/hostname/
interface json/sha256_hex/ja3/ja4/supported/
status/buffer/fd/epoll 表）不再白 spawn；
to_socket_addr/reverse_lookup 真 rpc（resolve/
reverse）保留 initiator；pty_spawn/keyring
同走 bridge procRpc，新增 eager。
WASM_NET_EAGER=1 恢复旧行为，=0 全懒。
net_probe 默认 94.3 vs 强制旧行为 103.4；
pty_spawn eager 省 ~8；std_net_misc eager
保留。

## 100f 普查抓漏修复

收官普查首跑 1928/1942：ext core 多声明 const
（mutexes/waitgroups/eeListeners/tasksDone 等
10 名）变换时漏抓，chunk0 解构缺名；修复后
1941/1942，余 multipart 的 mpBndCounter 经
S 解构为 const 绑定 ++ 抛错，改 S.mpBndCounter++。
复跑 1942/1942。

## 收官终测（同 bench，median21）

hello 94.1（基线 91.3，噪声内，min 82.3）、
pure_probe 109.0→95.3、ext_probe
107.7→93.0、net_probe eager 143.3→96.6 /
lazy 110.3→95.8、toml 121.6→107.0、sha
108.9→94.4、env_get 100.7→95.7、
std_net_misc 195.5→189.0。剩余地板 = node
本体 ~85ms（不可压；sa interp hello 17.3ms
对照）+ core ~6 + 首族 chunk 编译 1-3ms。
普查复跑 1942/1942，test_wasm 76/76，缺口
审计 missing 0（1347/1347）。契约项
export/import 名缩短与 memory64 未动，
等 Muse 裁决。

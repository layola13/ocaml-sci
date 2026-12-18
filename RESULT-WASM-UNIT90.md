# RESULT-WASM-UNIT90 — net bridge 启动/热路径轮

Muse DM 65593 派 unit90
（ack 65598）。基线
远端 ae719b35
（unit89 收官），宿主
缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 90a 测量（远端 86e57f6b，DM 65623）

新增 tools/wasm_net_
bench.mjs（进程内 rpc
直测 bridge）。同机
node v24.22.1 数：
冷 spawn→首 rpc
86-94ms；稳态
rpc_noop median
1.21-1.24ms（worker
1ms 轮询主导）；
unix/tcp pingpong64
（4 rpc）4.39-4.50ms；
unix bulk 1MiB/64K
ops 35-39ms ≈
26-28MBps；512K
write+read 11-15ms；
udp 回环沙箱 EPERM
跳过（已知）。
进程启动（wasm_
startup reps11）：
node 地板 85.0、
hello 88.9、
std_net_misc 185.0
（eager0 201.3）、
std_net_tcp 217.8
（eager0 240.3）；
net_host parse
6.75ms/276KB、首
import 11.33ms、
makeNetEnv 0.42ms。

## 90b postMessage 唤醒（远端 4fc39520，DM 65629）

主线程写 SAB 请求后
worker.postMessage(1)，
worker parentPort pump；
50ms interval 兜底防
丢唤醒。替 1ms 轮询。
复测三轮：rpc_noop
1.21-1.24→0.150-
0.151ms（~8x）；unix
pingpong64 4.44-4.50
→0.141-0.169ms、tcp
4.39-4.49→0.119-
0.145ms（~30x）；bulk
26-28→32-55MBps；
冷首 rpc 不变。
对拍 std_net_misc/
tcp/unix/udp 双路 ok，
test_wasm 76/76。

## 90c 二进制旁路（远端 37c87eca，DM 65645）

SAB 布局：JSON
64..4MiB，顶层
base64 data 字段
>8KiB 改走 4MiB 处
原始字节，JSON 只带
binLen；host API 不变
仍 base64，worker 三处
decode 点（write/
udp_send/proc_write）
兼容 Buffer。微测
依据：JSON 683K
stringify 1.42ms +
parse 0.77ms。
复测三轮：512K
write+read 11-15→
2.83-3.09ms（~4x）；
bulk 1MiB 32-55→
66-72MBps；rpc_noop/
pingpong 不变
0.15-0.18ms。内容
校验随机 100B-1MiB
六档字节相等；
std_net_misc/tcp/unix
wasm ok，test_wasm
76/76，缺口审计
missing 0。

## 90d 启动定价（无代码改动）

worker isolate boot
空 worker 73.4ms，
+net/dgram/tls/dns
requires 72.6ms——
requires 免费，地板
在 isolate 本身。
冷首 rpc ~88ms =
boot 73 + src
parse/eval 与首泵。
eager spawn 已与
net_host import 及
程序首 rpc 前执行
重叠（eager0 慢
~14-16ms 实证）；
再提前 spawn 只能
省 wasm_run 解析与
compile 的 ~2-3ms，
不取。免 worker 的
同步 socket 路径属
架构变更，语义风险
大，未动，披露。
进程级 std_net_misc
~185-193ms、tcp
~209-218ms（90b/c
后复测，含机器
噪声），地板 =
node 85 + worker
boot 73 未重叠部 +
net import 11。

## 验证

dune build -j2 rc0，
test_wasm 76/76，
缺口审计 missing 0
（1347/1347），普查
复跑 1942/1942 全
pass 无回归。未跟踪
tools/__pycache__/、
wasm_probe.txt
未提交。

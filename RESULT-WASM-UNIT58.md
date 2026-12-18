# RESULT-WASM-UNIT58 — 完整度续：tls 余部

Muse DM 63952 派单 unit58 sa_std_tls
余部 9 名（完整度优先续）。基线头
251de8fa，普查 1942/1942，test_wasm
76/76，宿主缺口 262 名。tls 余部 9 名
清，缺口审计 262→253。

## 实情：已实现、审计不可见

9 名为 client/server/shaped ×
buffer_data/len/free（probe buffer
三面）。单元 42 已实现（tlsBufferTrio
动态拼名注册），但缺口审计是字面差，
动态名看不见，故一直计入缺口。本单元
改字面名注册（tlsBufferData/Len/Free
三 maker + 三处字面键），行为不变；
同时补齐此前未对拍的语义面。

语义镜像 interp probe_buffers 派发：
句柄带族标（tls_client/tls_server/
tls_shaped），族须匹配；缺席/负句柄
data 回 0（null_ptr）、len 回 0、
free 回 -22；free(0) 回 0；跨族
data/len/free 均 miss 且不消费原缓冲；
free 后 len/data 回 0、双 free 回 -22。
生产者：client/server status_json、
server/shaped negotiated_json 与
peer_cert_chain_json（单元 42 已入）。

## 58a 字面名 + 对拍（远端 fd3f5625，DM 63958）

examples/tls_buffer.sa 新增 54 检查
双路 ok：client/server status_json
活缓冲（长 90/88、首尾字节 '{'/'}'）、
跨族读/free 不消费、双 free、零/负
（-1）/未知（999999）句柄三族
data 0/len 0/free 0 或 -22。
tls_shaped.sa 对 echo server 双路 ok
（shaped 活缓冲 negotiated_json 路径，
无 status 生产者）。缺口 262→253，
sa_std_tls 族清零。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。
普查复跑 1942/1942 全 pass，无回归。
契约项未动。披露：句柄 core probe
共计数（跨家族可能数值碰撞，族标
校验使误读回 miss，沿既有口径）、
返回 ptr 为 hostAlloc 新分配（interp
intern 缓存，内容/长度等）、句柄
>2^53 时 Number 转换精度（interp
Int64.to_int 截断，实际句柄为小计数
不触发）。未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 下一单元建议

bytes_buffer 7 + env_xdg 6 合并
（缺口 253→240），或 fs_watch 6 /
std_fd 6 / str_utf8 6 等小族。

# RESULT-WASM-UNIT63 — 完整度续：env_buffer + io_buffer + io_read

Muse DM 64165 派单 unit63
env_buffer 3 名 + io_buffer 3 名 +
io_read 3 名（完整度优先续）。
基线头 1cce1c26，普查 1942/1942，
test_wasm 76/76，宿主缺口 205 名。
三族 9 名清，缺口审计 205→196。
先查动态拼名：三族宿主此前无任何
注册（非单元 58 式误计），本单元
新实现；env_buffer 与单元 59
env_xdg 同 fmt 句柄表。

## 63a env_buffer（远端 74d1ee18，DM 64182）

data/len/free 入 core 宿主
（tools/wasm_run.mjs），与
fmt_buffer_*/env_xdg 同 handles 表
（interp fmt_buffers）：缺席句柄
data/len 回 0、free 恒 0（含 0/
负/双 free，interp Hashtbl.remove
无操作），空串句柄 data 非空
（interp intern_text），跨族读/
free 同表可观察。返回 ptr 为
hostAlloc 新分配（interp intern
缓存，内容/长度等）。
examples/env_buffer.sa 32 检查
双路 ok（env_xdg 句柄读字节 +
跨族读/free + 空句柄 + 缺席/
0/负）。缺口 205→202。

## 63b io_buffer（远端 d670ad30，DM 64185）

data/len/free 入 core 宿主，与
env_buffer 同表同回码。
examples/io_buffer.sa 29 检查
双路 ok（fmt_bytes 句柄读字节 +
跨族读/free + 空句柄 + 缺席/
0/负）。缺口 202→199。

## 63c io_read（远端 b1a38f01，DM 64189）

read/read_exact/read_line 入 core
宿主，stdin handle 1 专属，他
句柄回 2 且 out 不动。read 单次
读至多 cap，错误/EOF n=0，n 存
可选 out，h=1 恒回 0；read_exact
循环至 len，EOF/错误先至回 6 且
不拷贝（partial 丢弃）；read_line
逐字节至换行（含）、EOF 或 maxb，
结果为 fmt 表原始字节句柄存 out。
负 cap/len 抛错穿透（interp
Bytes/Buffer.create
Invalid_argument，崩溃镜像）。
阻塞 stdin 读无上限，同 interp。
examples/io_read.sa 49 检查双路
ok（stdin fixture "ab\ncdef\nghij"
两路同喂：坏句柄 sentinel 不动、
read/read_line/read_exact 序、
maxb 截断、partial exact 回 6
buf 不变、EOF 三入口、零尺寸）。
缺口 199→196，三族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass 无回归。契约项未动。
披露：句柄 core 本地计数（跨家族
可能数值碰撞，fmt 表内同 interp
一表）；buffer data 返回 ptr
hostAlloc 新分配（interp intern
缓存）；io_read 写越界以 wasm 内存
界为准（interp 块界更严）；read
out 参缺省（3 参声明）不存，
同 interp arg 可选。未跟踪
tools/__pycache__/、wasm_probe.txt
未提交。

下一单元建议：pty_winsize 3 +
string_from 3 合并（196→190），
或 aes_gcm/assert_eq/
ecdsa_signature/ed25519_public
等 2 名小族合并。

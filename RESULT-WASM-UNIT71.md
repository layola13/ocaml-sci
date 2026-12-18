# RESULT-WASM-UNIT71 — 完整度续：io 四合

Muse DM 64709 派单 unit71
io_write 2 名 + io_writev 2 名 +
mem_copy 2 名 + thread_local 2 名
（完整度优先续）。
基线头 44b7ea57，普查 1942/1942，
test_wasm 76/76，宿主缺口 136 名。
四族 8 名清，缺口审计 136→128。
先查动态拼名：四族宿主此前无
注册，非单元 58 式误计。无 *_c
stub 名，皆 dispatch 名。四族
全入 core 宿主（wasm_run.mjs，
io_read 旁），无路由前缀变更。

## 71a io_write（远端 1ec207e7，DM 64728）

sa_io_write/write_all 入 core：
h 1/2 写 stdout、3 写 stderr
（interp h=1 走 Unix.write stdout
吞错，照镜像；h=2/3 走
stdout_cb/stderr_cb）。数据先读
后查 h：len<=0 读空（null ptr
可），null/坏 ptr len>0 抛
（崩溃镜像，wasm 内存界）；
h 外 1..3 回 2、out 不动、
无输出。write 存 signed len
（i63）至 out，write_all 无 out；
有效 h 恒回 0（sink 错误吞）。
examples/io_write.sa 25 检查
双路 stdout/stderr/退出码逐字等
（h 0/4/99/-1、len 0/-5、截断）。
缺口 136→134。

## 71b io_writev（远端 69984e18，DM 64734）

sa_io_writev_all/pairs 入 core。
all：段表 {ptr,len}，stride>=16，
h 外 1..3 或 stride<16 回 2
（先于读段）；段序写 stdout/
stderr，h=1 读后丢弃（interp
无 h=1 臂）；段 len<=0 空段。
pairs：{lo,hi} 钳位
lo=max(0,lo)、hi=min(base_len,hi)
切片写，h=1 丢弃；h 外回 6，
base 先读，任一读故障回 6
且已写切片保留。null base/
pairs/段 ptr 显式抛/回 6 镜像
interp（wasm 内存界内原本
不抛，探针实证后补）。
examples/io_writev.sa 22 检查
双路 stdout/stderr/退出码逐字等
（stride 15/24、count 0/负、
钳位五形、null 三形）。
缺口 134→132。

## 71c mem_copy（远端 bdced9d0，DM 64740）

sa_mem_copy/copy_nonoverlapping
入 core：快照拷贝（interp 先读
全 src 再写，两名重叠皆
memmove 形）。count i63，
count<=0 空操作（null ptr 可）；
src null count>0 抛（崩溃镜像）；
dst null 静默丢弃照 interp
mem_copy_in。interp 指针 overlay
元数据 wasm 无对应，原始字节
为可观察态——披露。
examples/mem_copy.sa 18 检查
双路 ok（双向重叠、自拷贝、
null 三形、部分拷贝）。
缺口 132→130。

## 71d thread_local（远端 677520f1，DM 64743）

sa_thread_local_supported/slot
入 core：supported null out 回
-22，否则存 u32 1 回 0（高字节
不动）；slot(key) 每 key 8 字节
零 cell、同 key 同 ptr、异 key
异 ptr、内容持久（hostAlloc
泄漏同 interp block）。
examples/thread_local.sa 20 检查
双路 ok（key 0/1/2/-1、字节存）。
缺口 130→128，四族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m43s）无回归。契约项未动。披露：
坏 ptr 崩溃以 wasm 内存界为准
（null 形已显式镜像，见 71a/b）；
mem_copy overlay 元数据无对应
（见 71c）；句柄宿主本地计数、
buffer data hostAlloc 新分配
既有口径延续。剩余缺口 128 名：
2 名族 2 个（pty_ioctl/
term_raw）+ 1 名族 124。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

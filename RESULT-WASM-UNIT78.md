# RESULT-WASM-UNIT78 — 完整度续：fd+io 八合

Muse DM 65016 预派 unit78
八合 82→74 自选族报清单
（DM 65032 报清单）。基线
头 5fc8b8d1，普查
1942/1942，test_wasm
76/76，宿主缺口 82 名。
自选 fd+io 八名：
sa_fd_read/sa_fd_write/
sa_fd_close + sa_io_stdin/
sa_io_stdout/sa_io_stderr/
sa_io_close/sa_io_flush。
8 名清，缺口审计 82→74。
先查动态拼名：八名宿主
此前无注册（ext 里
fd_read/fd_close 是 WASI
形裸名桩，非本族），非
单元 58 式误计，本单元
新实现。全入 core
（io_read/io_write 旁）。

## 78a io_stdin+io_stdout（远端 893e4862，DM 65036）

interp 常量 1/2，与
io_read/io_write 检查的
句柄空间一致。
examples/io_stdin_stdout.sa
4 检查双路 stdout/stderr/
rc 逐字等。缺口 82→80。

## 78b io_stderr+io_close（远端 ce5ab373，DM 65037）

stderr 常量 3；close
句柄 1..3 回 0、余
（含 0/4/负）回 2，
不真关流（关后写
stderr 仍通，双路同形）。
examples/io_stderr_close.sa
8 检查双路逐字等。
缺口 80→78。

## 78c io_flush+fd_close（远端 34e4aed0，DM 65039）

flush 恒 0、参数忽略。
fd_close 原始 OS fd 语义
（interp Unix.close）：成功
0，失败 -1 并记 raw
errno 入 core lastErrno
（interp last_errno_state
镜像：0 起、成功不清；
仅 fd 族已接，interp 亦
记 sa_fs_* 失败，待
last-errno 读名单元补接
fs 族）。披露：into_raw
给的宿主句柄号不是 OS
fd（std_fd 口径），拿它
调 fd_close 关的是同号
OS fd。examples/
io_flush_fd_close.sa 7 检查
双路逐字等（坏 fd -1、
关 stderr 0、二关 -1）。
缺口 78→76。注：注释
字面量曾误清 last-errno
读名缺口格（单元 64
教训），已改写避开。

## 78d fd_read+fd_write（远端 bcc24db6，DM 65042）

原始 OS fd 单次
Unix.read/Unix.write：
回字节数，失败 -1 记
errno；cap/len<0 回 -1
errno 22；cap=0 不读回 0
（坏 fd 亦然）。探针实证
两 quirk 照镜像：len=0
写坏 fd 回 0（node
writeSync 会抛 EBADF，
宿主短路）；null 读 buf
静默丢弃数据回 n
（interp mem_copy_in，
输入已消费），null 写
buf 回 -1（bytes_of_ptr
故障被外层 handler 吞）。
examples/fd_read_write.sa
18 检查双路逐字等
（stdin 喂 "hello\nworld"
分段读/EOF、写 fd1/fd2、
坏 fd、负 cap/len、null
buf）。缺口 76→74，八名
清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。
契约项未动。未跟踪
tools/__pycache__/、
wasm_probe.txt 未提交。

剩余 74 名全 1 名族：
b64dec/simd、base64url
decode/encode、bcrypt
hash/verify、crypto
random/timing、deno
atob/btoa/random、ed25519
seed/sign/verify、env_split、
esc_html、fs
chroot/fchown/lchown、
growvec reserved、hexdec/
simd、host_is、idset 七名、
if_nametoindex/ifaddrs、
last_errno、mfind u32/u8、
monotonic_ns、num
add/mul/sub、pem_decode、
pty 九名、rsa 四名、
std_read/url、string 六名、
task monitor/net、test
debug/fallible、thread
五名、unicode_normalize、
x509 三名。

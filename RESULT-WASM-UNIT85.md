# RESULT-WASM-UNIT85 — 完整度续：pty 八合

Muse DM 65287 派 unit85
八合 26→18 自选报清单
（ack 65290 报 pty 八名，
留 pts_number）。基线
远端 9b6ef3b1，普查
1942/1942，test_wasm
76/76，宿主缺口 26 名。
八名清，缺口审计
26→18。先查动态拼名：
八名宿主此前无注册，
非单元 58 式误计，本
单元新实现。全入 ext
宿主；node 无 pty API，
真 pty 在桥接 worker 的
python3 helper（os.openpty
+ fork/setsid/TIOCSCTTY/
execvpe 镜像 interp
pty_spawn；无 python3 时
spawn 回 6，披露）。
句柄 1 起永不复用；
winsize/close 既有两名
改接真表。阻塞读/poll
负 timeout 同 interp，
桥接 rpc 上限 120s
（interp 无限，披露）。

## 85a spawn+pid（远端 8f7cd863，DM 65312）

out null→1（不动），
out 先清零后 file/argv
null 或 len<=0→1；argv
条目先全验（null 指针/
负长→1，表不可读→1）；
cols/rows u16 掩码；
openpty/fork 失败→6；
exec 失败子进程 127 而
spawn 仍 0。pid out
null→1、i32 先清零、
缺席→2、值进程定义
形同。winsize outs 不
清零、缺席→2 不动；
close 缺席→2、 present
移除关 master→0。
examples/pty_spawn_pid.sa
29 检查双路 ok，
pty_close/pty_winsize/
keyring_available 回归
wasm ok。缺口 26→24。

## 85b read+write（远端 3c76e910，DM 65314）

out null→1、out u64 先
清零、buf null→1（先于
句柄）、缺席→2；read
cap<=0→0、单次读 cap
65536、EIO/EINTR→0 且
n=0、余 io→6；write
len<0→6、len0→0、循环
写满、部分计数失败也
存后回 6。examples/
pty_read_write.sa 30 静态
检查+读循环双路 ok
（cat 回显 ab\r\nab\r\n
逐字节、/bin/true EOF
读 0/n=0）。缺口
24→22。

## 85c poll+resize（远端 f714d78e，DM 65317）

poll out null→1、out
u32 先清零、缺席→2、
timeout i32 符号扩展、
events 1 可读/2
hangup|err、EINTR→0 零
事件、余 io→6；resize
缺席→2、cols/rows u16
掩码、ioctl 失败→6。
examples/pty_poll_
resize.sa 24 检查双路
ok（闲 poll 0、写后
可读位、resize 100x40
与掩码 25x24 winsize
回读、/bin/true hangup
位）。缺口 22→20。

## 85d kill+try_wait（远端 8aec2411，DM 65319）

kill 缺席→2、sig u32
掩码、失败→6；
try_wait 任一 out
null→1、done u32/code
i32 先清零、缺席→2、
运行中 0/done=0、退出
code、信号 128+sig、
stopped 原始 status、
已 reap 再 wait→6。
examples/pty_kill_try_
wait.sa 22 检查双路 ok
（kill 0、坏 sig
9999→6、SIGTERM 143、
SIGKILL 137）。缺口
20→18，八名清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 18 名（全 1 名族）

bcrypt_hash/verify、
fs_chroot/fchown/lchown、
host_is_bun、
if_nametoindex、
ifaddrs_json、mfind_u32/
u8、monotonic_ns、
pty_pts_number、std_read、
std_url_parse、
task_monitor/net_wait、
test_debug_i64/
fallible_i32_value
（均 sa_ 前缀）。

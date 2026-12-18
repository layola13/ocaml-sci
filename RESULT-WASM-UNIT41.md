# RESULT-WASM-UNIT41 — 完整度续：process 族

Muse 派单 unit41 process 族（DM 62856，完整度优先续）。
基线头 8e527c7f，普查 1942/1942，test_wasm 76/76，
宿主缺口 731 名。真子进程由 bridge worker 持有（node
spawn，主线程 Atomics.wait rpc，同 net 桥）；exec 失败在
spawn 返回前以 errno 暴露，镜像 interp xerr 管道语义。
错误码镜像 fs_err_code（ENOENT=3、EACCES/EPERM=4、
EINVAL=1、EBADF=2、ENOMEM=5、其余 6，含 ESRCH=6），
out 参数先清零处与 interp 一致，raw 状态为 waitpid 编码
（exit<<8 | signal），exit code 派生镜像
proc_exit_code_of_raw。argv 为 {ptr,len} 16B 步长数组。

## 41a 核心 26 名（远端 2b39e0bb，DM 62891）

run/run_cwd（mode1 管道+阻塞 wait）、spawn/spawn_cwd
（inherit）、child_id、wait/wait_raw、try_wait/
try_wait_raw（ready u32）、kill（ESRCH 吞+wait）、
send_signal、send_process_group_signal、kill_process_group
（pgid<0 回 2）、exit_status_code/signal/core_dumped/
stopped_signal/continued（纯函数镜像）、read_stdout/
read_stderr（无管道回 2）、close（pidfd 优先）、abort
（退出码 134，镜像 Panic_exn 134）、id/parent_id/
user_id/group_id。examples/process.sa interp/wasm 双 ok
（run echo 读回 8B、sh exit42 raw=10752、sleep try 未
就绪→kill raw=9、missing=3 且 out 清零、坏句柄=2）。
缺口 731→705。

## 41b stream/bidi/capture/pidfd 15 名（远端 b7e145ab，DM 62899）

spawn_stream(+cwd)/spawn_bidi(+cwd) 子 stdio 以 fs 文件
句柄暴露（fsFiles 条目 {proc:{wid,which}}，
sa_std_fs_file_read/write 与 sa_fs_file_close 关 stdin
走 proc rpc；seek/sync/truncate/read_at 等对管道回 6，
镜像 ESPIPE 类）。exec_capture(+cwd) raw code + 双流
fmt 句柄（Buffer 保字节）。exec_command_ext 全选项
（cwd/arg0/pgid/setsid/uid/gid/groups/chroot）返回 exit
code 本身、错误回 fs_err_code。pidfd/into_pidfd +
相邻 sa_std_pidfd 族 6 名（kill/send_signal/wait/
wait_raw/try_wait/try_wait_raw）一并补。
examples/process_stream.sa 双 ok。缺口 705→690。

缺陷披露（interp 本身）：bidi stdin 坏——
proc_spawn_common 子进程 stdin dup 的是管道写端 in_w，
父进程 pp_in 指向已被父进程关闭的 in_w；interp 写
stdin 恒 6，cat 读 stdin EBADF 退出。wasm 按意图语义
真双向实现，example 双路容忍并注明；interp 修复不在
本单元范围，已报 Muse 裁。

## 41c command_ext 变体 15 名（远端 e5a6bc33，DM 62909）

run/spawn/spawn_stream × base/pidfd/uid_gid/groups/
chroot，参数布局镜像 interp need 索引，统一
commandExt 路径。cwd/arg0/pgid/setsid/uid/gid 真生效
（node spawn argv0/detached/uid/gid）；pgid 记录镜像
interp（pgid=0 记 pid 并 setsid；setsid 单独不记
pp_pgid，组操作回 2；pgid 非零仅记录不 setpgid，
与 interp 一致）。groups/chroot 无 node API，响亮
EPERM=4 不伪造（interp root 下成功，example 双路
容忍注明）。examples/process_ext.sa 双 ok（cwd+exit5、
arg0=myname 读回、pgid=0 组 kill raw=9、pidfd 预建、
uid/gid=0）。process 族 50 名全清。缺口 690→675。

## 披露的语义差

- worker 持续排空子 stdout/stderr 入缓冲；interp run
  不排空，子输出 >64K 时 interp 死锁，wasm 不复刻。
- core-dump 位与 stopped 状态 node 不可观测：
  exit_status_core_dumped 对真信号恒 0（纯函数本身
  镜像，入参带 0x80 时回 1）、stopped 恒 -1。
- wait/read 阻塞上限沿 net 桥 120s（WASM_NET_TIMEOUT_MS），
  interp 无限；超限回 6。
- argv/cwd/arg0 按 utf8 解码，非 utf8 路径不保真。
- env 以调用时 process.env 快照传 worker，镜像
  execvpe environment()。
- abort 以退出码 134 呈现，无 SIGABRT 信号语义。

## 收官验证

- dune build -j2 rc0，test_wasm 76/76。
- 普查复跑 **1942/1942 全 pass**（3m42s），无回归。
- 契约项（export/import 名、memory64）未动。

## 剩余缺口（675 名，逐单元推进）

sa_std_tls 53、sa_std_ssh 26、sa_json_writer 21、
sa_std_ws 17、sa_std_tui 15、sa_cookie_jar 14、
sa_ts_node 14、sa_json_object 13、sa_std_dtls 11 等；
宿主残项 raw_socket 权限码、from_raw_fd 无真 socket、
QUIC 缺库语义、阻塞 120s 上限仍在。建议下一单元
续完整度 tls 53。

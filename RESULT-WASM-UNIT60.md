# RESULT-WASM-UNIT60 — 完整度续：fs_watch + std_fd

Muse DM 64026 派单 unit60
fs_watch 6 名 + std_fd 6 名
（完整度优先续）。基线头 d2c084ae，
普查 1942/1942，test_wasm 76/76，
宿主缺口 240 名。两族 12 名清，
缺口审计 240→228。

## 60a fs_watch（远端 ea2cf101，DM 64047）

create/add/remove/poll/next/close
入 ext 宿主。interp/asm 无 watcher
后端：create 清零 out 句柄、全入口
回 8（unsupported）、其余 out 参
不动。照镜像，不做真 inotify
（会与两后端分叉）。
examples/fs_watch.sa 23 检查
双路 ok。缺口 240→234。
（本地 8085a25 曾误用 git push
推送失败，收尾段以 Git Data API
补推，readback 确认。）

## 60b std_fd（远端 835b5bb0，DM 64050）

dup/as_raw/from_raw/dup_raw/
close_raw/is_terminal 入 net 宿主
into_raw 旁；into_raw 扩 fs/udp
句柄（interp net_fd_of_handle
含 fs_files/net_streams/listeners/
udps）。wasm raw 值=句柄本身，
entry 停 rawFds/rawFiles 待
from_raw/close_raw/upgrade；
interp raw 值=OS fd，raw 数字
本就不跨后端等值，检查只断言
状态/out 形状/往返。裸 OS fd
仍对真 fd 表：dup_raw fstat
校验失败回 6、from_raw 无条件
包裹（interp 同）、close_raw
负回 1 其余回 0。dup 别名共享
entry+refcount（node 无 dup；
ext sa_fs_file_close 同步
refcount，共享 pos 如 interp
dup 共享 offset）。is_terminal
只认 fs 句柄（net/未知回 2 且
out 不动，如 interp），tty 用
node:tty isatty。examples/
std_fd.sa 58 检查双路 ok
（真文件 dup 存活、into/from
往返、dup_raw/close_raw、
dup_raw(1) stdout、零负未知）。
缺口 234→228，std_fd 族清零。

披露：proc pidfd/proc 句柄在
ext 宿主，net 侧不可见，
std_fd 对其回未知句柄 2
（interp 有 pidfd 分支）；
裸 from_raw entry 关闭不
closeSync（wasm raw 数字是
句柄，防误关同号真 fd）；
裸 close_raw 未跟踪 fd 不真关
（interp Unix.close 忽略错误
回 0，状态同）；dup_raw 裸 fd
新 entry pos=0（interp dup
共享 offset，已有 entry 别名
时共享 pos）。

## 收官验证

dune build -j2 rc0，test_wasm
76/76。普查复跑 1942/1942 全 pass，
无回归。契约项未动。未跟踪
tools/__pycache__/、wasm_probe.txt
未提交。

## 下一单元建议

str_utf8 6 + string_index 5 合并
（缺口 228→217），或 ecdsa_p256 4
+ fs_remove 4 + term_epoll 4
小族合并；env_buffer 3 +
io_buffer 3 亦可并入。

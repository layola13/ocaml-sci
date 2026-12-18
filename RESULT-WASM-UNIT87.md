# RESULT-WASM-UNIT87 — 完整度收官：十合清零

Muse DM 65377 派 unit87
十合清零 10→0（ack
65386）。基线远端
71669e7d，普查
1942/1942，test_wasm
76/76，宿主缺口 10 名。
十名清，缺口审计
10→0（interp extern
1347 名，宿主字面提供
1347）。先查动态拼名：
十名宿主此前无注册，
非单元 58 式误计，本
单元新实现。pty_pts_
number 为 interp C stub
名（非 dispatch 臂，
直呼 unknown extern
实证），宿主 SA 形
投影披露。

## 87a host_is_bun+mfind_u8（远端 9a5a8413，DM 65396）

host_is_bun 入 core
恒 0 照 interp。
mfind_u8 入 pure
（PURE_NAME 扩）镜像
interp：hay 先读、
null/坏 hay ptr hlen>0
回 hlen 原值、空
needle 回 0、needle
长于 hay 或 null
needle 回 hay 长、负
needle 长读空回 0、
未找到回 hay 长。
examples/host_mfind_u8
.sa 13 检查双路 ok。
缺口 10→8。

## 87b mfind_u32+pty_pts_number（远端 9a7b283b，DM 65399）

mfind_u32 入 pure：
LE u32 词、needle u32
掩码、未找到回 cnt、
cnt<=0 回 cnt（负
同）、null ptr cnt>0
回 cnt、坏 ptr 回 cnt
原值；examples/
mfind_u32.sa 8 检查
双路 ok。pty_pts_
number 入 ext 投影：
坏 fd -EBADF 9、有效
fd -ENOTTY 25（node
无 ioctl、ptmx master
fd 不可辨，桥接 pty
master 不暴露 fd，
披露）；examples/
pty_pts_number.sa 4
检查 wasm ok。缺口
8→6。

## 87c std_read+std_url_parse（远端 ea7de209，DM 65408）

std_read 入 ext 镜像
interp：out 先清零
（null out 崩溃镜像）、
缺席句柄 2、cap<=0
不读回 0、读错
fs_err_code、null buf
读后丢弃数据回 0
out=n 位置已进
（interp mem_copy_in
null no-op，探针实证
修正）；examples/
std_read.sa 24 检查
双路 ok（fixture /tmp
文件）。std_url_parse
入 pure 全移植：首个
:// 分 scheme、path
首个 /（缺省 /）、首个
@ 去 userinfo、括号
host junk 忽略除 :
端口段、末 : 端口
（+ 前缀/下划线忽略/
溢出无效）、默认
443 https/wss 余 80、
copy_out scheme/host/
path 序截断 9 len 留
0 后续不动、null out
跳拷贝仍存 len、port
u32 最后；examples/
std_url_parse.sa 64
检查双路 ok。缺口
6→4。

## 87d task_monitor+task_net_wait（远端 b0f379d1，DM 65416）

入 ext task 族旁镜像
interp：monitor 对已
完成 task 给 cap1 chan
预载 (handle,0) 回 0
（chan_recv/cap 对
拍）、缺席回 2 out
清零、重复 monitor 仍
0；net_wait out_ready
u32 先清零、interest
0 或 1|2|4 外位回 1、
余回 2，null out 崩溃
镜像。examples/task_
monitor_net_wait.sa 19
检查双路 ok。dune/
ocaml 中途消失 apt
缓存 deb 恢复
3.14.0/4.14.1。缺口
4→2。

## 87e test_debug_i64+test_fallible_i32_value（远端 f42ba18a，DM 65419）

入 core：debug sink
镜像 interp（最新 16
条 (name,value)、故障
吞、void；null 名/空
名/20 条探针），
fallible 回 [0, 原值]
（42/-7/0 对拍）。
examples/test_debug_
fallible.sa 6 检查双路
ok。缺口 2→0。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。缺口审计
missing 0。契约项
（export/import 名
缩短、memory64）未动，
等 Muse 裁决。未跟踪
tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 0 名

宿主缺口清零：
interp 1347 名 extern
宿主字面全提供。

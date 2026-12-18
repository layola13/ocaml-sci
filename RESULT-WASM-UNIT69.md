# RESULT-WASM-UNIT69 — 完整度续：fs_read 四合

Muse DM 64571 派单 unit69
fs_read 2 名 + fs_set 2 名 +
idmap_get 2 名 + idmap_set 2 名
（完整度优先续）。
基线头 11d51179，普查 1942/1942，
test_wasm 76/76，宿主缺口 158 名。
四族 8 名清，另 idmap 同族
1 名项 6 名（new/free/has/len/
remove/clear）一并清——全族此前
无任何注册，get/set 无 new
不可用。缺口审计 158→144。
先查动态拼名：四族宿主此前无
注册，非单元 58 式误计。
无 *_c stub 名，皆 dispatch 名。

## 69a fs_read（远端 6e518663，DM 64587）

sa_fs_read_file_base64/
read_file_view 入 ext fs 区：
interp open O_RDONLY 后
fs_read_all_fd 上限 maxb 截断
读（截断成功、maxb<=0 不读
但先 open、maxb<0 open 后
长度检回 6）；len<=0 空路径
→3，null+len>0→6。base64 回
fallible [status, fmt 句柄]；
view 先清双 out，成功存
hostAlloc ptr（interp intern
缓存，披露）+内容长度。
examples/fs_read.sa 80 检查
双路 ok（hello/bin/empty/dir/
missing × maxb 100/5/11/0/-1、
空路径、null）。缺口 158→156。

## 69b fs_set（远端 88b155d9，DM 64605）

sa_fs_set_permissions/
set_times_ms 入 ext fs 区：
interp Unix.chmod/utimes 跟随
symlink，fs_err_code；len<=0
空路径→3，null+len>0→6；
mode 按内核掩 0o7777。times
用 Date 对象（node 数值负秒
变 now，interp 设纪元前）；
双 0 为 interp Unix.utimes
NULL 语义设当前时间非纪元，
已镜像。examples/fs_set.sa
47 检查双路 ok（mode 600/
755/类型位/负 mode→7777、
symlink 跟随、目录、times
精确 ms/负时间/双 0、缺失/
空/null）。缺口 156→154。

## 69c idmap_set（远端 e41075bf，DM 64611）

sa_idmap_set/set_u64 入 ext
（自有表，句柄走宿主共享
计数器，同 interp next_handle
共享口径）：handle 0→1、
缺席→3、字节串 copy-in
（len<=0 存空）、_u64 同表
8 字节 LE。附带 new/free。
examples/idmap_set.sa 24 检查
双路 ok。缺口 154→150。

## 69d idmap_get（远端 c9e0c175，DM 64612）

sa_idmap_get/get_u64 入 ext：
handle 0→1、缺席→3 且 out
不动；缺席 key→3（get 清
out_len）；get 存全长、拷贝
min(cap,vlen)、cap<vlen→9、
null buf 静默不拷；get_u64
非 8 字节值→1。附带 has/
len/remove/clear。idmap 全族
10 名清零。examples/
idmap_get.sa 80 检查双路 ok
（cap 16/3/2/0/-1、空值、
缺席、null buf、u64 LE、
has/len/remove/clear）。
缺口 150→144。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m39s）无回归。契约项
未动。披露：view ptr hostAlloc
新分配（interp intern 缓存，
内容/长度等）；idmap 句柄宿主
本地计数（跨家族可能数值
碰撞）；idmap_set null value
ptr+len>0 interp 崩溃，宿主
读 wasm 内存界（既有口径）；
句柄/ptr 既有口径延续。
剩余缺口 144 名：2 名族 10 个
（io_write/io_writev/mem_copy/
pty_ioctl/str_trim/string_last/
string_pad/string_to/term_raw/
thread_local）+ 1 名族 124。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

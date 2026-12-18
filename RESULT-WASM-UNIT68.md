# RESULT-WASM-UNIT68 — 完整度续：env_current 四合

Muse DM 64516 派单 unit68
env_current 2 名 + fmt_f64 2 名 +
fs_create 2 名 + fs_make 2 名
（完整度优先续）。
基线头 8ffd7ad0，普查 1942/1942，
test_wasm 76/76，宿主缺口 166 名。
四族 8 名清，缺口审计 166→158。
先查动态拼名：四族宿主此前无
任何注册（fmt_f64 句柄形在场、
*_into 两名确缺），非单元 58 式
误计，本单元新实现。无 *_c
stub 名，四族皆 dispatch 名。

## 68a env_current（远端 3f41017a，DM 64543）

sa_env_current_dir/current_exe
入 core 宿主：getcwd / readlink
/proc/self/exe，失败回空句柄
不回 0，句柄同 fmt 表
（env_buffer_len 跨读等）。
current_exe 指宿主进程映像
（wasm 侧 node、interp 侧
interp 二进制），形同值异，
探针只验形（非空、首字节
'/'）；cwd 文本双路逐字等。
examples/env_current.sa
10 检查双路 ok。缺口 166→164。

## 68b fmt_f64（远端 6cc6b13d，DM 64551）

sa_fmt_f64_into/
sa_fmt_f64_shortest_into 入 ext
宿主。精确十进制 half-even
舍入（BigInt 真二进制值展开）
镜像 interp Printf "%.*f"：
prec 取 abs（-1→1 位、-2→2 位）、
2.5 prec0→"2"、0.125 prec2→
"0.12"、nan 保符号位（0/0→
"-nan"）、prec 30 全展开。
shortest 镜像 f64_shortest_text：
1..17 位 %.*e 精确 half-even
搜索 roundtrip、指数阈值
-4/16、整数加 ".0"、-0→"-0.0"、
nan 去符号。*_into 先存全长、
拷贝 min(cap,slen)（cap 63 位
截断，cap<=0/null out 不拷贝）、
恒回 0；null/OOB lenp、OOB out
抛错镜像 interp raise。
顺带句柄形 sa_fmt_f64/
sa_fmt_f64_shortest 切同一文本
函数：原 toFixed/String 在
half-even tie、nan/inf、-0、
prec 符号、shortest 指数阈值
上与 interp 分叉，已修正。
examples/fmt_f64.sa 133 检查
双路 ok。缺口 164→162。

## 68c fs_create（远端 f9f676a6，DM 64553）

sa_fs_create_dir/create_dir_mode
入 ext fs 区：单级 mkdir
（0o777/mode 参、umask 生效、
mode 按内核掩 0o7777——node
负 mode 直接抛 RangeError，
故先掩），已存（目录/文件）→6、
缺父→3、文件父 ENOTDIR→6、
len<=0 空路径→3、null+len>0→6。
examples/fs_create.sa 21 检查
双路 ok（预置树每路重建，
mode700/0/777&~umask 经
metadata 验，umask 007）。
缺口 162→160。

## 68d fs_make（远端 07061b84，DM 64555）

sa_fs_make_dir/make_dir_mode 入
ext fs 区：fs_mkdir_p 逐级
walk（'/' 切分跳 ""/"."，
".." 照试、EEXIST 吞；每级
mkdir mode、EEXIST 吞——文件
前缀过、下一级 ENOTDIR→6），
空路径/"."/"/" 无操作回 0，
null+len>0→6，mode 每级生效。
examples/fs_make.sa 23 检查
双路 ok。缺口 160→158，
四族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass 无回归。契约项未动。
披露：current_exe 宿主映像
路径与 interp 不同（形同）；
fmt prec 极大时与 interp 同为
巨串分配（无人工上限）；
句柄/ptr 既有口径延续。
剩余缺口 158 名：2 名族 14 个
（fs_read/fs_set/idmap_get/
idmap_set/io_write/io_writev/
mem_copy/pty_ioctl/str_trim/
string_last/string_pad/
string_to/term_raw/
thread_local）+ 1 名族 130。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

# RESULT-WASM-UNIT59 — 完整度续：bytes_buffer + env_xdg

Muse DM 63991 派单 unit59
bytes_buffer 7 名 + env_xdg 6 名
（完整度优先续）。基线头 0759dac2，
普查 1942/1942，test_wasm 76/76，
宿主缺口 253 名。两族 13 名清，
缺口审计 253→240。先查动态拼名：
两族宿主此前无任何注册（非单元 58
式误计），本单元新实现。

## 59a bytes_buffer（远端 49d959f5，DM 63998）

new/append/append_byte/data/len/
clear/free 入 pure 宿主（PURE_NAME
扩 sa_bytes_buffer_）。语义镜像
interp bytes_buffers：缺席句柄
append/append_byte/clear/free 回 2，
len 回 0，data 回 0（null_ptr）；
空缓冲 data 亦回 0；append len<=0
空操作回 0（null ptr 亦然，interp
bytes_of_ptr），len>0 且 ptr 为 null
或越界回 1 且内容不变；append_byte
取低 8 位（321→'A'，-1→255）。
examples/bytes_buffer.sa 68 检查
双路 ok（双缓冲独立、clear 后复用、
free 后全表面、零/负/未知句柄）。
缺口 253→246。

## 59b env_xdg（远端 abfb8296，DM 64000）

data/config/state/cache home dir +
data/config dirs 入 core env 区（与
sa_env_set_var/remove_var 同
process.env 单源）。结果为 fmt 句柄，
fmt_buffer_data/len/free 读（同
interp fmt_buffers 表；sa_env_buffer_*
三名仍在缺口，属后续小族）。语义
镜像 env_xdg_home/env_xdg_dirs：
非空 XDG 变量原样返回；空/未设
回退 $HOME+子目录（.local/share、
.config、.local/state、.cache），
HOME 未设回 0，HOME="" 拼
"/"+子目录，HOME 尾斜杠不双拼；
dirs 空/未设回退 interp 默认
（/usr/local/share/:/usr/share/、
/etc/xdg）。examples/env_xdg.sa
153 检查双路 ok（程序内设/清变量
六场景：全设原样、空回退、尾斜杠、
HOME 空、HOME 未设、XDG 无 HOME
胜出；外层敌意环境下亦双 ok）。
缺口 246→240。

## 收官验证

dune build -j2 rc0，test_wasm
76/76。普查复跑 1942/1942 全 pass（3m48s），无回归。
契约项未动。披露：bytes_buffer
句柄 pure 本地计数（interp 与
fs_next 共计数起 1000000，跨家族
可能数值碰撞，沿 toml/yaml/regex
口径）、data 返回 ptr 为 hostAlloc
新分配（interp intern 缓存，内容/
长度等）、append 越界读以 wasm
内存界为准（interp 块界更严）；
env 值经 JS 字符串（非 UTF-8 环境
字节不往返）、env 状态为
process.env（interp env_overrides，
查找可观察行为同）。dune/ocaml
中途不在 PATH，apt 缓存 deb 恢复
3.14.0/4.14.1。未跟踪
tools/__pycache__/、wasm_probe.txt
未提交。

## 下一单元建议

fs_watch 6 + std_fd 6 合并
（缺口 240→228），或 str_utf8 6 /
string_index 5 等小族；env_buffer 3
+ io_buffer 3 亦可与小族合并。

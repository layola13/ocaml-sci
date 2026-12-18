# RESULT-WASM-UNIT70 — 完整度续：str_trim 四合

Muse DM 64630 派单 unit70
str_trim 2 名 + string_last 2 名 +
string_pad 2 名 + string_to 2 名
（完整度优先续）。
基线头 9196b617，普查 1942/1942，
test_wasm 76/76，宿主缺口 144 名。
四族 8 名清，缺口审计 144→136。
先查动态拼名：四族宿主此前无
注册（string_index/str_utf8 既有
注册不含本四族），非单元 58 式
误计。无 *_c stub 名，皆
dispatch 名。落点：str_trim/
string_last 入 pure 宿主；
string_pad/string_to 回 fmt_new
句柄，句柄表在 ext，入 ext
同 string_from（unit64b）先例，
非 pure——披露。

## 70a str_trim（远端 736eedd2，DM 64663）

sa_str_trim_ascii_start_index/
end_len 入 pure（PURE_NAME 扩
sa_str_trim_）：ws 恰 space 与
\t\n\r\v\f（interp is_ascii_ws，
NBSP/0x85 等高字节不剪）；
start_index 数前导 ws 字节，
end_len 为去尾 ws 后长度
（非计数）。len<=0 读空双回 0；
null/坏 ptr len>0 双回 0
（interp catch-all，与空串/
全 ws start 不可分）。
examples/str_trim.sa 238 检查
双路 ok（六 ws 全形、截断 len、
负 len、null ptr 四形）。
缺口 144→142。

## 70b string_last（远端 c9c42094，DM 64673）

sa_string_last_index_of/last_byte
入 pure（PURE_NAME 扩
sa_string_last_，字节比对不用
JS lastIndexOf）：last_index_of
镜像 str_last_index_of_impl——
start=min(from,hay_len)，空针
回 start（负 from 回自身），
针长于 hay 回 -1，自
min(start,hay_len-needle_len)
向下扫，负 from 非空针回 -1。
last_byte 的 from 为
end-exclusive 界 min(from,len)，
自界-1 向下扫，byte 掩低
8 位。null/坏 ptr len>0 回 -1，
len<=0 读空。
examples/string_last.sa 498 检查
双路 ok（重叠针、空针/空 hay、
from 九形、byte 掩码含 -1、
null ptr）。缺口 142→140。

## 70c string_pad（远端 7234a7b8，DM 64681）

sa_string_pad_start/pad_end 入
ext：target<=len(s) 或 plen==0
回 s 拷贝句柄；plen<0 读空
pad，tile_pad 无 fill 亦回 s；
fill 平铺 pad 字节截断至精确
fill 长度（target-len）。
len/plen<=0 读空（null ptr 亦
可）；null/坏 ptr len>0 回 0，
先读 s 后读 pad。target i63。
examples/string_pad.sa 358 检查
双路 ok（句柄 len+字节和+
首中尾字节；plen 截断/负、
target 负、null 四形）。
缺口 140→138。

## 70d string_to（远端 3c2e26c0，DM 64692）

sa_string_to_lower_ascii/
to_upper_ascii 入 ext：仅 ASCII
字母折叠（A-Z/a-z），其余字节
不变（无 locale/Unicode）；
len<=0 空句柄（null ptr 亦可），
null/坏 ptr len>0 回 0。
examples/string_to.sa 242 检查
双路 ok（含 0-127 全字节串、
高字节、截断 len、负 len、
null 两形）。缺口 138→136，
四族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m42s）无回归。契约项未动。披露：
string_pad/string_to 落 ext
（fmt 句柄表所在，见上）；
句柄宿主本地计数（跨家族
可能数值碰撞）、buffer data
hostAlloc 新分配（interp intern
缓存，内容/长度等）既有口径
延续；探针 fn-size 警告
（case 函数 >2000 指令，
<5000 上限）双路同形。
剩余缺口 136 名：2 名族 6 个
（io_write/io_writev/mem_copy/
pty_ioctl/term_raw/
thread_local）+ 1 名族 124。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

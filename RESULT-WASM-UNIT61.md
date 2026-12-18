# RESULT-WASM-UNIT61 — 完整度续：str_utf8 + string_index

Muse DM 64068 派单 unit61
str_utf8 6 名 + string_index 5 名
（完整度优先续）。基线头 04d9ced4，
普查 1942/1942，test_wasm 76/76，
宿主缺口 228 名。两族 11 名清，
缺口审计 228→217。先查动态拼名：
两族宿主此前无任何注册（非单元 58
式误计），本单元新实现。

## 61a str_utf8（远端 42cc9b4b，DM 64077）

char_count/validate/char_at/
char_at_byte/lossy_next/
char_range_at 入 pure 宿主
（PURE_NAME 扩 sa_str_utf8_）。
严格标量解码镜像 interp
utf8_scalar_at（未用 TextDecoder）：
引字节仅 C2-DF/E0-EF/F0-F4，
次字节范围拒过长（E0/F0）、代理
（ED）、>U+10FFFF（F4）；lossy 宽
镜像 utf8_lossy_width（期望宽以
续字节现存数封顶，次字节范围违规
仍耗满期望宽：ED A0 80→w3、
E0 80 80→w3、F4 90 80 80→w4，
C0/F5 引字节期望宽 1）。len<=0
读空串（null ptr 亦然，interp
bytes_of_ptr），len>0 null/坏 ptr
按入口回码；invalid 时 count 回 0
（同空串）、validate 回 1、
char_at/range 越界/负索引/目标前
invalid 回 3 且 out 先清零、
at_byte invalid 回 1 / 越界或负
回 3、lossy 越界或负回 1。
examples/str_utf8.sa 1257 检查
双路 ok（17 组字节含过长/代理/
截断/边界标量 U+0080/U+07FF/
U+0800/U+D7FF/U+10FFFF，逐
cidx/bidx 全扫 + 空/负/null
边参，out 预置哨兵验清零）。
缺口 228→222。

## 61b string_index（远端 635e8d48，DM 64080）

stat/index_of/index_of_fold/
index_rel/index_byte 入 pure 宿主
（PURE_NAME 扩 sa_string_index_）。
字节搜索镜像 interp
str_index_of_impl（未用 JS
indexOf）：start=min(from,len)，
空 needle 回 start（负 from 回
自身），needle 长于 hay 或 start
过末位回 -1，负 from 非空 needle
interp 负索引抛错回 -1；fold 仅
ASCII A-Z 双侧。index_rel/
index_byte 回相对 from 位置，
from>hlen（长度参）读前先检回 -1
（坏 ptr 亦然），byte 取低 8 位；
len<=0 读空（null ptr 亦然），
len>0 坏 ptr 回 -1；stat 恒 0。
examples/string_index.sa 3095
检查双路 ok（7 hay × 12 needle
× 8 from 四入口全组合 + byte
7 值 × 8 from + null/负 len
边参；fn-size 仅 warning）。
缺口 222→217，两族清零。

## 收官验证

dune build -j2 rc0，test_wasm
76/76。普查复跑 1942/1942 全
pass（3m51s），无回归。契约项未动。披露：
越界读以 wasm 内存界为准（interp
块界更严，坏 ptr/超长 len 回码
同）；out 参坏 ptr 时 storeU64
抛错穿透（interp mem_store 同为
未捕获抛错，崩溃镜像口径）。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 下一单元建议

ecdsa_p256 4 + fs_remove 4 +
term_epoll 4 小族合并（缺口
217→205），或 env_buffer 3 +
io_buffer 3 + io_read 3 合并；
string_last 2 + string_pad 2 +
string_to 2 + str_trim 2 亦可
与小族合并。

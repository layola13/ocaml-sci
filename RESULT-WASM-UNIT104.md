# RESULT-WASM-UNIT104 — 运行时性能定价优化（纯扫描族内建 + SWAR）

Muse 67318 派 unit104（ack 67329）。基线远端 3598c5bd
（unit103 收官），宿主缺口 0（1347/1347），普查
1942/1942，test_wasm 76/76。契约项 export/import
名缩短与 memory64 仍等裁决，未动。

## 104a 定价（远端 f319a4a0，DM 67359）

新增 tools/wasm_runtime_pricing104.py（2M iter 环，
process net of hello，中位 11 次）：unit98e/99 内建后
剩余宿主纯族仍是 JS 字节环——utf8_count64
1142、utf8_validate64 984、index_rel64 915、
index_of64 896、index_of_fold64 873、
last_index_of64 346、index_byte64 323、
last_byte64 241、trim_end16 217、trim_start16
203 ns/iter；既有内建扫描字节环 is_ascii64
42.7/256 148.7、eq_ignore64 136.0、
mfind_u8_256 250.6、starts_with64 60.1
（约 0.6–1.0ns/B）。计划：index/last/trim 内建、
utf8 内建、扫描 SWAR 字宽化、memchr 候选跳字。

## 104b index/last/trim 八名内建（远端 74268ee3，DM 67380）

string_index_of/of_fold/rel/byte、
string_last_index_of/last_byte、
str_trim_ascii_start_index/end_len 精确签名内建
（SA_WASM_INTRINSICS=0 可关，宿主实现保留），
首字节过滤 + fold 决策外提。语义镜像宿主：空针
min(from,hl)（rel 空针负 from=-1，探针修正）、
负 from 非空针 -1、rel/byte from>suI63(hlen) 预检
-1、坏 span -1（trim 0）、byte 掩码、fold ASCII。
ns/iter：index_of64 896→52.5、index_rel64
915→48.2、index_of_fold64 873→148.1、
index_byte64 323→42.2、last_index_of64
346→10.0、last_byte64 241→11.5、trim_start16
203→12.2、trim_end16 217→10.6。探针
examples/index_intrinsic.sa 23 值内建 vs 宿主
逐值同。

## 104c str_utf8 六名内建（远端 d8054572，DM 67403）

validate/char_count/char_at/char_at_byte/
lossy_next/char_range_at，严格标量解码镜像宿主
suScalar（过长/代理/超界拒绝、lossy 宽度、out
先清零序；坏 out 宿主抛错处 wasm trap，披露）。
ns/iter：utf8_validate64 984→69.4、
utf8_count64 1142→70.7。探针
examples/utf8_intrinsic.sa 33 值逐值同。

## 104d SWAR 字宽化（远端 abac31a7，DM 67407）

is_ascii/starts_with/ends_with 字环+尾字节；
eq_ignore SWAR fold（掩码加防跨字节进位、高位
字节不折）；utf8 validate/count 全 ASCII 字跳。
ns/iter：is_ascii64 42.8→7.4、is_ascii256
148.7→18.5、eq_ignore64 136→23.9、
starts_with64 60.1→7.7、utf8_validate64
69.4→9.9、utf8_count64 70.7→21.1。探针
examples/fold_swar.sa 8 值（@/[/\{/0xC1/A/Z
边界字节）逐值同。

## 104e SWAR memchr 候选跳字（远端 9a03a2d7，DM 67445）

mfind_u8/index_of/of_fold/rel/last_index_of
首字节候选（fold 双广播 lower/upper）、
index_byte 前向、last_byte 反向字环。
ns/iter：index_of64 52.5→15.9、index_of_fold64
148.1→22.7、index_rel64 48.2→25.3、
index_byte64 42.2→12.7、mfind_u8_256
250.6→44.1、last_byte64 11.5→3.5；
last_index_of64 10.0→16.7（命中近尾字环 setup
开销，披露）。候选命中 br 深度 bug 探针期修正
（br 1 是 loop continue，应 br 2 跳出 block）。

## 收官

test_wasm 76/76，缺口审计 missing 0
（1347/1347），普查复跑 1942/1942 全 pass。
examples 原 180 总体积 653,595→660,726B
（+7,131B/+1.09%，内建体换 import；新增三探针
例另计）。契约项 export/import 名缩短
（~3200B）与 memory64 仍等裁决，未动。

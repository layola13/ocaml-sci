# RESULT-WASM-UNIT91 — 热路径直呼边/间接调用定价与去虚化

Muse DM 66011 派 unit91
（ack 66018），91b
DM 66058、91c DM 66093
中途确认。基线远端
dc289ab8（unit90 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 91a 定价（远端 813c8573，DM 66053）

新增 tools/wasm_call_
bench.py：同骨架 20M
iter 自校验，进程内
（TurboFan）/进程级净
（Liftoff）ns/iter：
base 裸环 0.54/1.78；
leaf_inline 0.61/1.62；
leaf_call（关 inline）
0.61/3.70；big_call
（30inst）3.78/3.39；
args8_call 0.72/7.81；
indirect 5.44/6.81；
indirect_reload
5.75/6.98；indirect_big
5.52/6.18；fallible_call
0.60/4.48；host_import
（sa_host_is_bun）
14.23/15.14。
结论：call_indirect
派发本身 ~4.8ns/iter
主导（indirect_big ≈
indirect，函数体成本
被盖住；语料 demos
call_indirect 1438 处）。
host import 14ns 属
JS 边界、args8 进程级
7.8ns 属 Liftoff 传参，
均无发射器侧廉价解，
披露不取。

## 91b 单态 guard 去虚化（远端 ace9cc11，DM 66089）

address-taken（vtable
slot）defined 函数按
wasm 类型分组作候选
（每点上限 2，
SA_WASM_DEVIRT_MAX
可调/0 关）；call_
indirect 三条发射路径
（主/producer/consumer，
consumer slot 值 spill
tmp_local）统一 guard：
fn==候选索引直呼、
否则原 call_indirect
兜底，trap 语义不变；
fallible 多值 guard
block type 已注册。
复测：indirect 进程内
108.9→32.6ms（5.44→
1.63ns/iter），reload
114.9→32.4，big
110.5→32.6；进程级净
136→~106-113ms。
未到 leaf_call 12ms：
guard 分支直呼未被
TurboFan inline（候选
address-taken）。
体积：examples +30B，
语料样本 +0.87%
中位 495 不变。
探针 examples/devirt_
guard.sa 双候选 guard
链+reload+fallible
indirect（status/payload
load 形，? 表面对
indirect 不通）双路 ok。

## 91c guard 分支内联 leaf 体（远端 d8fa0473，DM 66161）

发射层内联：直行 leaf
（≤24inst、无分支/
浮点；Release 在 leaf
体内为 no-op 已论证）
候选体在 guard 命中
分支展开，__dvi_
共享本地预注册；非
直行候选仍直呼。
inst 变换版打碎结构化
循环（32.6→64.4ms）
已回退不用。
重要修复：91b consumer
spill 用 tmp_local 但
need_tmp 未计 call_
indirect，普查首跑
178 trap（invalid local
index）；91c 修 need_tmp
后普查 1942/1942。
91b 远端单独有此 bug，
d8fa0473 已修。
复测：indirect 进程内
32.4ms（1.62ns/iter，
与 91b 直呼版基本平
——guard+else call_
indirect 的 TF 地板）；
进程级净 84.9-98.3、
reload 93.4-102.6ms
略降。相对 91a 原始：
进程内 0.30x、进程级
~0.65x。
体积：examples 178 例
645168B（扣新增探针
例后较 91b +30B）；
语料样本 130339B
（较 91 前 +0.71%，
中位 495 不变）。

## 验证

dune build -j2 rc0，
test_wasm 76/76，
缺口审计 missing 0
（1347/1347），普查
复跑 1942/1942 全
pass 无回归。未跟踪
tools/__pycache__/、
wasm_probe.txt
未提交。

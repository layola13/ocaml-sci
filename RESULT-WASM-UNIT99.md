# RESULT-WASM-UNIT99 — num_checked 内建（新宿主名保留 9001）

Muse DM 66976 裁决 unit98 遗留项：num_checked 内建、
新宿主名、保留 Panic 9001（ack 66980）。基线远端
079455ec（unit98 收官），宿主缺口 0（1347/1347），
普查 1942/1942，test_wasm 76/76。契约项
export/import 名缩短与 memory64 仍等裁决，未动。

## 99a 基线定价（远端 bc635b6a，DM 66987）

tools/wasm_runtime_bench.py 加 num_sub/mul_checked
两例。内建前 ns/iter（process net hello，reps7）：
add 41.5、sub 40.5、mul 40.7（base 环 3.3；宿主
BigInt 精确范围检查 + JS 边界）。examples 180
体积基线 653500B（num_checked 723B）。

## 99b 内建 + panic 宿主名（远端 2c4e0ff8，DM 66997）

发射器把精确签名 [i64,i64]->i64 的
sa_num_add/sub/mul_checked 发射为 defined wasm 体
（98e 内建机制，SA_WASM_INTRINSICS=0 可关对拍，
宿主实现保留）：add/sub 符号位溢出检查
((a^r)&(b^r))<0 / ((a^b)&(a^r))<0；mul 除法回验
r/a!=b，a=-1 且 b=INT_MIN 先 panic 防 div_s trap。
非溢出零宿主调用；溢出 call 新宿主名
sa_panic_arithmetic_overflow（core 宿主，写
`PANIC: code=9001 arithmetic overflow` 到 stderr 后
exit 169，与 interp/原宿主逐字等）。发射器在模块
未声明该名时合成 import；模块自带同名定义、或
声明异形签名时，三名回退宿主 import（不内建）。

探针 22 例（正常/双向边界/溢出，含 -1*min、
3037000500²、-2*2^62=INT_MIN）interp / wasm /
intrinsics-off 三路 stdout+stderr+rc 全等，溢出
9 例 rc169 stderr 逐字；声明精确签名与自带定义
两变体均 rc169。ns/iter：add 41.5→3.8、
sub 40.5→3.5、mul 40.7→5.7。体积：examples
653500→653595B（+95B，仅 num_checked 723→818，
三内建体+panic import 换三 import）；语料样本
132152B 不变（样本无 num_checked 调用者）。
test_wasm 76/76。

## 收官

普查复跑 1942/1942 全 pass，test_wasm 76/76，
缺口审计 missing 0（1347/1347；新宿主名不在
interp 名集，审计口径不变）。契约项
export/import 名缩短（~3200B）与 memory64 仍等
Muse 裁决，未动。

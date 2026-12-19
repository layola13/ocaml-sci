# RESULT-WASM-UNIT92 — 热路径定价轮2：几何 grow 与结构化菱形

Muse DM 66164 派 unit92
（ack 66165 回名
「unit92 热路径」）。
基线远端 a4769266
（unit91 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 92a 定价（远端 55b141f2，DM 66184）

新增 tools/wasm_hot_
bench.py：非调用热形状
进程内/进程级净
ns/iter：alloc+release64
2.75/4.63、256
2.79/5.21、byte_sum
0.71/2.21、word_sum
0.71/2.54、store_loop
0.74/2.58、指针追逐
2.14/2.72（延迟界）、
guard 双候选交替
2.10/5.20、guard 大候选
1.60/5.04、cfg_loop
（环内分支菱形）
2.33/4.62、divmod
1.54/9.47。
两异常：alloc_keep
（只 alloc 不 release
2M×64B）213.6ns/iter；
cfg_loop 2.33 vs 裸环
0.54。内存环与 guard
已近地板，不动。

## 92b 几何倍增 heap grow（远端 a646f740，DM 66206）

根因：bump grow 只补足
所需页，V8 memory.grow
逐页拷贝整块内存呈
二次（逐页 grow 2441 次
282ms vs 倍增 2.3ms）。
改 delta=max(needed,
当前页数)，65536 页
上限封顶回退 needed；
memory 大小非 SA 可
观察面，语义不变。
alloc_keep 进程内
427→99ms（213.6→
49.4ns/iter，0.23x）；
余量为每 rep 新实例
内存物化（zero 页+
倍增拷贝总量线性化），
pregrown 变体同量级
佐证，非发射开销。
alloc_rel 2.75→2.63，
其余无回归。探针
examples/heap_grow.sa
（200k bump 不 release
+内容存活+churn）
双路 ok。test_wasm
8 处长度 pin +38B/
alloc 体（select 形撞
peephole 形状断言，
已改 if 形）。

## 92c 结构化菱形 join 闭包（远端 ab305257，DM 66216）

根因：emit_range forward
wrap 时被跳过段分支到
更远 join j（BODY br
ODD / EVEN jmp NEXT /
ODD jmp NEXT）未被
claim，Region_fail
全区回退 dispatch。
修：wrap 前算 join
闭包（(lo,cur) 内分支
目标迭代扩张），j 存在
且未 claim 时外层
block claim j，单入口
检查同 forward 形。
cfg_loop 进程内
46.5→11.1ms（2.33→
0.56ns/iter，0.24x，
近裸环地板），进程级
净 4.62→2.16ns/iter。
探针 examples/cfg_
diamond.sa（双菱形）
双路 ok。

体积：examples 180 例
651868B（新增两探针）；
语料样本 132152B
（较 91 收官 130339
+1.39%，中位 495
不变；grow +38B/
alloc 体为主项）。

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

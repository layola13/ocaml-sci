# RESULT-WASM-UNIT89 — 多点 leaf inline 预算放宽定价

Muse DM 65512 派 unit89
（ack 65515）。基线
远端 4005de1f
（unit88 收官），宿主
缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 89a 定价（远端 79652b19，DM 65573）

发射器 inline 预算
env 参数化
（SA_WASM_INLINE_
MAX_INST/SITES/
EXPANDED/INST2/
SITES2，默认当时
仍 8/1），新增
tools/wasm_inline_
pricing.py：examples
177 + 语料样本
every8 243 体积，
热案 call20m /
multi4（5inst 4点）/
leaf13（13inst 1点）/
leaf17x4（17inst
4点）进程 net-of-
hello median11 交错。

体积 examples/sample
（中位 2037/492 起）：
8/1 现行 644047/
126107；8/2、8/4、
8/8 examples 全同，
sample 126064/
126038/126038；
8/16 644405/126038；
8/不限 644928
（+0.14%）/126038。
12/1 644047/128727
（+2.1%）；16/1
644047/129489
（+2.7%）med495。
12/4 645323/139061
（+10.3%）med528；
16/4 645323/139823
（+10.9%）；24/4
645314/141521
（+12.2%）。16/不限
1387818（2.15x）/
140958；16/不限+
expanded≤64
648173/140958；
expanded≤128
656760/140958。
双档 (8,8)+(16,1)
644047/129420
（+2.6%）；(8,8)+
(24,1) 644038（-9）/
129417（+2.6%）
med495，32/48/64
单点档与 24 全同
（集内无 25+ 单点
叶候选）；(8,4)+
(16,2) 644242/
130423（+3.4%）。

热路径进程 net ms：
multi4 8/1=75.7 →
8/4=16.0、8/8=28.1
（内联档 16-28，
档间 tier-up 噪声）；
leaf13 8档≈76 →
16/1=46.8、双档
(8,8)+(24,1)=48.6；
leaf17x4 ≈76 →
24/4=38.6；call20m
各档 31-39 噪声平
（已内联）。

## 89b 落地（远端 aaa15e38，DM 65575）

选档双档落为默认：
tier1 inst≤8 /
sites≤8，tier2
inst≤24 / sites≤1。
安全条件不变（leaf
无 call/alloc/try/
transfer、非
fallible、无 float/
Borrow 参数与返回；
递归/自调用被 leaf
条件排除，多点复制
上限 8 点）。9-24
inst 多点档样本
+10%+ 不取，
leaf17x4 型收益
放弃；env 旋钮保留
可复测。

in-process median21
平：multi4 11.91→
11.58，leaf13
12.22→12.21，
call20m 12.24→
12.20（TurboFan 无
差，收益在 Liftoff
进程级，同 88d）。

## 收官验证

dune build -j2 rc0，
test_wasm 76/76，
缺口审计 missing 0
（1347/1347），普查
复跑 1942/1942
全 pass 无回归。
未跟踪 tools/
__pycache__/、
wasm_probe.txt
未提交。

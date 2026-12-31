# sart 第七轮 线程7/8 编译性能对标 sart vs OCaml vs rattle big2000（2026-12-31）

帮助对象：我自己后端。结论先行：**sart 编译 big2000 量级慢两个数量级**
——拆分等价版 sart **36,669ms** vs OCaml **239ms** vs rattle（.rti 复用）
**54ms**，即约 **153x OCaml / 685x rattle**（同轮交错口径 79x / 204x，
负载差见下）；且原版 big2000 sart **编不了**（fn-size 旗标未接线，
30,235ms 后 abort）。根源是 check 阶段二次方：check 单跑 30,869ms
占全程约 84%，梯度曲线证二次方。未 push，bob/sci 未碰，样本为历史
big2000 + 自写拆分版。

## 口径（muse 同步口径）

- rattle：std 一次预编译，日常 build 传七个 std crate 的 `.rti` 根
  （`rt-refactor-pilot-20261231/pre/{core,os,access,global,heap,alloc,std}.rti`
  + 依赖表 + `--library-crates core,alloc,os,access,heap,global,std
  --unproved`），不传 std 源码根。no-std 只作参考行。
- sart 本体按此口径重编：第六轮 thread5 整链源码原样拷入 `src/`
  （app.rt 126,208 行 + obj_parse/obj_encode 自有 crate 源码），
  七 `.rti` 根重编中位 **1,012ms**（927/1,012/1,215，build_sart.py），
  `bin/sa` 4,604,552B 与 thread5 原 bin 同大小，拆分版 .s sha 与
  thread5 探针逐字同（feca8d76…），即同一编译器。
- OCaml oracle：/tmp/sart-r4t6-ocaml main.exe（与 sart-wt 7d89e3b
  同源口径，第六轮各线程复用件），build-asm 默认姿态。
- big2000：历史样本（rattle-compare-20261227，2000 个小函数 f_i +
  main 逐个调用；SA 790,610B / rt 188,501B，sha 见 work/）。
  **原版 main 有 14,007 条指令 > fn-size guard 5000**：OCaml 须加
  `--fn-size-warn 20000 --fn-size-error 100000` 才编；sart 各链旗标
  未接线（下表），故全程表用等价拆分版 big2000split（f0..f1999 与
  原版逐字同，main 拆 20 个 g 助手 ×100 调用，总量不变；
  gen_split.py，SA 767,829B / rt 189,423B）。
- 墙钟毫秒，交错轮次中位；机器有并行线程负载（load 1 分钟
  0.9–3.2），百毫秒级行噪声约 2x，sart/OCaml 差距远超噪声。
  非 sart 行在负载较低时复跑 7 轮（bench2.py）与同轮中位并列。

## 主表：big2000split 全程编译（中位 ms）

| 编译器 | 产物 | 同轮交错中位 | 低负载复跑中位 | 产物大小 |
|---|---|---|---|---|
| **sart**（r6t5 链，.rti 重编） | .s | **36,669**（5 轮 30,315–45,913） | — | .s 1,725,729B |
| OCaml | .s | 462（5 轮） | **239**（7 轮 226–384） | .s 1,433,990B |
| rattle .rti 复用 | exe | 180（5 轮） | **54**（7 轮 42–71） | exe 121,376B |
| rattle no-std（参考） | exe | 136 | 49 | exe 121,376B（sha 同复用） |

- emit-obj+ld：OCaml 中位 404ms（compile 396 + ld 8，3 轮）；
  sart 单跑 46,743ms + ld 18ms（`--emit-obj out.o` 形参序，
  .o 459,336B，exe 413,632B，运行 rc=0）。
- 正确性：sart/OCaml .s 经 as+ld 运行 rc 均 0，rattle exe rc 0
  （main 校验和不进 exit code，三方只能对 rc；exe 大小
  sart 409,576B / OCaml 344,040B / rattle 121,376B）。
  sart .s 比 OCaml 大 20%（本链无 inline/constprop/dce 默认件，
  builtins batch4-6 在、空档+尾部未拼入，与第六轮口径一致）。

## 原版 big2000（main 14,007 指令）

| 编译器 | 结果 | 中位 ms |
|---|---|---|
| OCaml + fn-size 旗标 | .s 1,631,445B rc0 | 237（复跑 7 轮；首测 233） |
| OCaml 默认 | 拒绝 rc1 | 151（3 轮） |
| rattle .rti 复用 | exe 120,688B rc0 | 93（5 轮 81–107） |
| rattle no-std | exe 同 sha | 58（5 轮） |
| rattle no-std -O3 | exe 63,344B | 117（3 轮） |
| rattle .rti 复用 -O3 | **rc1 缺 core.rtb** | —（pre/ 无 .rtb，复用口径只有 dev 档） |
| **sart 默认** | **fn-size 拒绝后 abort rc=-4** | **30,235（单跑）** |

sart 各链 fn-size 旗标实测（probe2/3.log）：t5/t6 链报
`unknown argument: 20000`；t7 链解析但阈值不生效（32.0s 拒绝
abort）；t8 链把旗标当 batch 单元。拆分版上 t7/t8 链亦 abort
（40.4s/55.7s 无产物无 stderr），t5 40.0s、t6 35.9s 编完——
本轮主测 t5 链是唯一整链 delta 0 且能编完的。

## 慢在哪：check 阶段二次方（梯度曲线）

| N 函数（拆分形） | sart .s | OCaml .s | rattle .rti 复用 |
|---|---|---|---|
| 200 | 312（单跑） | 40 | 20 |
| 500 | 1,873 | 76 | 27 |
| 1000 | 7,298 | 124 | 34 |
| 2000 | 36,669（中位） | 239（复跑中位） | 54（复跑中位） |

sart 每翻倍约 3.9–5.0x = 二次方；OCaml/rattle 近线性。
阶段拆分：sart `check`（flatten+verify）单跑 **30,869ms**，
约占 build-asm 全程 84%，emit 残差约 6s；OCaml check 中位
179ms。下一刀应先剖 referee/verify 的按函数线性扫描
（sigs/名字查找疑似 O(函数数²)），而不是 emit。
小样本对照：第六轮 t6 链 big 样本 strip 23ms vs oracle 41ms
——sart 小单元不慢，慢在函数数规模。

## 剩余 / 未证

1. sart 只测了 r6t5 链（第七轮合并链未在本线程拼装）；
   inline/dataflow/regalloc/float-cache-fork/interp 件拼入后
   须复测，且 fn-size 旗标接线是编原版 big2000 的前置。
2. check 内部未做函数级剖面，二次方归因到 referee/verify
   阶段为止，具体扫描点未定位。
3. rattle .rti 复用 -O3 缺 .rtb 未测；带证明档未测。
4. 负载噪声：百毫秒行约 2x 波动，比例取同轮与复跑两口径
   并列，不冒认单点精确倍率。

复现：`python3 build_sart.py && python3 gen_split.py &&
python3 bench.py && python3 bench2.py`
（bench.py 约 6 分钟，sart 行 30–46s/轮）。
产出：RESULT.md、bench.py、bench2.py、build_sart.py、
gen_split.py、probe.py/probe2.py/probe3.py + probe*.log、
results.json、results2.json、logs/、src/（r6t5 源码原样）、
bin/sa、work/（big2000 原版+拆分版源、b-sart.s、b-ocaml.s）。

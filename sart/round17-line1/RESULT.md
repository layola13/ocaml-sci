# sart 第十七轮 线1/8 整合 round16 线5+线6（2027-01-01）

帮助对象：我自己后端。结论：**round16 线5 float fmt 与
线6 rodata intern 全拼到 round16 线1 全拼基座，单 bin
`work/bin/sa` 12,444,704B（sha256 e1a887e71b7d…，基座
12,665,968B，-221,264B），首拼即成、无冲突。亲测
check/build 541/541、.s 451/454、run 333/341 真差 0、
sla 63/63、t8 6/6、float 深差分 85/88、wasm/c/js
探针全 rc0。** bob/sci 未编译未运行；rattle 只传预编译
.rti 根（std 七 crate cached，build.log 中 rattle-std
命中 0，未传 std 源码根）；全部源码文件 ≤1000 行
（最大 src_sla/51 1000 行，build/bin/logs/diff 生成物
不计）；生成物不进仓。

## 拼入清单（setup.py 锚点全断言可重跑，不改其他线）

| 线 | 并入方式 |
|---|---|
| 线5 float fmt | `src/52/54/55/64/66`→`work/src_sla/`（其余 12 frag 断言与基座逐字节同），`samples/float_fmt.sla`→`samples_sla/`，`deep.py`→`work/deep_sla.py`（oracle 路径深度调整一行） |
| 线6 rodata intern | `work/intern_patch.py` 新文件 + `build.py` 钩子：import、最外层包 `apply_intern`（sla/js/wasm 等 patch 之后）、obj_parse/obj_encode 文本同过；保留基座 .rti 根断言，未引入线6 旧版 STD_SRC 源码根 |

构建：`python3 setup.py && cd work && python3 build.py`
rc0，总 43.9s（app 18.2s，std cached，obj 新编）。
bin -221,264B 与线6 在 round15 基座实测 -221,248B
基本一致（float fmt 增量近零净增）。

## 亲测（work/logs/，oracle=r8t6 OCaml 版，清 SA_*）

| 门 | 基座 r16线1 | 本轮 | 说明 |
|---|---|---|---|
| check 541 | 541/541 | **541/541** | rc/stdout/stderr 全等 |
| build-asm 541 | 541/541 | **541/541** | rc/stderr 全等 |
| .s 逐字节 454 | 451 | **451** | 3 差仍 seq398/676/678（t8 代价），无新增；intern 零语义差佐证 |
| run 341 | 335 真差0 | **333 真差0** | 余8全 oracle 假象：16/17 自崩 -6、226/656/659/661/664 oracle 3s 超时而 sart ok、700 argv0 路径；构成随 load 漂移 |
| sla gate | 62/62 | **63/63** | 49 样本（+float_fmt，含 bad_generic）+14 CLI |
| t8 定向 | 6/6 | **6/6** | null c panic105 rc233、seq25 双边 233 |
| float 深差分 88 | 85（线5） | **85/88** | eq49+both_fail36，余3 oracle_loud 聚合 f64 接受面 |
| wasm 探针 | seq204/387 rc0 | **rc0**（587/1,768B） | sys 两条在全拼+intern bin 复现 |
| c/js 探针 | — | seq475/476/25 build-c rc0、hello build-js rc0（6,789B） | 全量 c/js/wasm 差分未重跑，沿各线口径 |

## 提交/推送

见本目录 RESULT.md 尾部回读段（仓内副本为提交时版）。
增量包 `sart/round17-line1/`：setup.py、intern_patch.py、
deep_sla.py、float_fmt.sla、round16-line5-line6.patch
（对 r16线1 基座 work/ 的统一 diff）、RESULT.md；
另按线7 批1清单删远端 build 生成物 15 文件
（26,348,537B，生成物豁免一批）。

## 尾巴（均为各线既有，无拼装新增）

1. .s 451/454：seq398/676/678 t8 正确性代价，勿报满分。
2. run 余差全 oracle 侧假象，真差 0；数字随 load 漂移。
3. float 余3 oracle_loud（struct/Vec/Option f64 聚合
   接受面）；async 深层 await 14 mine_loud 未修（线5 定界）。
4. emit_c run_diff 余16、emit_js 19+stub26、wasm 余91
   沿线3/4/5 口径，本轮只探针未全量复测；浏览器/stage1/
   整栈 ococ 未证。sa.slim 截断版未重做（基座 -795,760B
   法可套用，发包前须全门复测）。
5. 本地 sart-wt e42f228（round13）与远端 sart 分叉，
   本轮增量嫁接 replay 到远端头推送，本地全量差集
   （converted8–13 等）仍未落仓，canonical 再生另立项。

复现：`cd ~/workspace/bear-ocaml/sart-round17-line1 &&
python3 setup.py && cd work && python3 build.py &&
python3 corpus.py && python3 run_diff.py &&
python3 gate_sla_t2.py && python3 gate_t8.py &&
python3 deep_sla.py float deep-float-r17`

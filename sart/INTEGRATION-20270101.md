# sart 整合拼装线（2027-01-01）

帮助对象：BEAR 自己后端。结论：**r23 线5 perf23、线6 fuzz
fix、线7 差分尾巴 3 修、线8 dedent-store 四线全部拼入
内存修复基座成单 bin `work/bin/sa` 12,245,824B
（sha256 a8273428…，基座 12,605,152B，−359,328），
corpus check 541/541、build rc/stderr 541/541、
.s 417/454 与基座逐项同数；canonical layout3 再生
411 .rt/17 crate/max 933 行（超 1000 行 0 件），冷编
17/17、bin 12,635,072B、hot 与 cold sha 全等。**
隔离目录 `sart-integrate-20270101/`；未推远端、未改
主树与各线原目录；bob/sci 未编译未运行；rattle 只传
预编译 .rti 根；每文件 ≤1000 行（自写最大
canonical/regen.py 999、work/build.py 517）。

## 拼装（基座 = sart-memory-fix-20270101/work 拷贝）

链序：`dedent(parse(perf23(intern(errno(cap(mem(
coalesce(perf21(r22(…))))))))))`，即 perf23 在 intern
之后（其锚点口径）、parse 内；errno 在 intern 内；
dedent 最外层且默认开（`SART_DEDENT=0` 关）。

| 线 | 拼入 | 冲突/不重复 |
|---|---|---|
| 5 perf23 | `work/perf23_patch.py`（211）+ build.py 接线；prof23 插桩不拼 | **6a emit buf 预分配与基座 mem_patch 同址**（mem 已 insts*48+64K），perf23 6a 删除不重复，其余五处锚点全过 |
| 6 fuzz fix | `fix_patch.py`+`fix_patch2.py` 原样跑基座 src_sla，52/55/60 号与线6 修后逐字同（529/941/1000 行） | 58 号基座多 4 行 r22 line2 注释（merge_r22 版），保留基座不覆盖；线2/3 graft 基座已含不重拼 |
| 7 差分尾巴 | src_t3/55、src_t4/28、33 号 frag 逐字替换 + `work/errno_patch.py`（60） | 三 frag 基座 == r22 线1 修前形（cmp 亲测），无冲突 |
| 8 dedent | `work/dedent_patch.py`（149），默认翻开；consts=1385 rewrites=1385、源码省 367,215，C 模板 29 省 31,911（线7 C helper 长大后） | **expand_t 定义由 builtins 移到 util**（C 模板在 canonical sa_ec_*，不依赖 sa_emit；见下），C 站点改 `crate::util::expand_t` |

bin 账：12,605,152 −359,328（dedent 约 −397K +
perf23 约 +21K + 线7 frag 约 +17K，余对齐）。

## 亲测证据

- corpus 541（work/corpus.py，default 口径）：
  check_pass **541/541**（rc/stdout/stderr 全等）、
  build_pass 504、build rc/stderr 541/541、.s
  **417/454**，与基座逐项同（logs_corpus.txt）。
- 定向（probe.py / logs_probe.txt，新 vs 基座 bin）：
  - 线6 swap：新 interp=native=`2 two 1 one 2 1`；
    基座 native=`2 two 1 on 2 49521517098868`
    （截断+垃圾，修复兑现）。
  - 线7 min648：ASM native rc0、C rc0；
    p457 interp rc 12（基座 11，errno 修兑现）。
  - big2000 .s 新=基座逐字节同（1,631,445B，
    sha 9f1ff1e0…），dedent/perf23 输出等价。
- big2000 内存/速度抽测（中位 5 次交错，fork+wait4）：
  check RSS 23.7 vs 基座 23.6MiB、CPU 78 vs 74ms；
  build-asm 34.4 vs 34.4MiB、180 vs 177ms；
  run 23.6 vs 23.6MiB、70 vs 71ms。内存斜率修复
  不回退（RSS 全档与基座同），速度噪声内（本轮
  共享机污染，perf23 增益以线5配对读数为准，
  本抽测不冒认）。注：此处 big2000 全文件口径
  RSS 高于内存线 n2000 截断样本口径，只认相对值。

## canonical layout3 再生

工具拷自 r23 线1 canonical/（regen/split/split3/
items/build），regen 两处 dedent 适配（999 行）：
split_big_str_fn 接受 expand_t callee 并在重组时
保留（tab 编码件重展开）；split_big_consts 的
e 模式接受 e_t 站点。首跑冷编在 sa_ec_a 报
`sa_emit 不在 scope`（expand_t 原在 builtins=
sa_emit，ec 不依赖它）→ expand_t 移 util
（sa_base）后重拼单 bin（体积不变）+ corpus
复跑同数，再生成功：

- layout3 **411 .rt / 17 crate / max 933 行**
  （sa_interp/interp/p42.rt），超 1000 行 0 件，
  与 r23 线1 layout3 同文件数/max；tab 字节
  133,042 保留在 .rt 内。
- 冷编 **17/17**（8.07s 墙），bin sa-cold
  **12,635,072B** sha 253b11f8…；hot/hot_sla/
  hot_wasm 与 cold sha 全等（logs_canonical_build.txt）。
- canonical bin 定向：big2000 .s 与单 bin 逐字节
  同 sha、swap native 正确、min648 build-c 运行
  rc0（dedent C 模板经 canonical 不坏）。

## 未证/边界

- 全门未复跑：C/JS/WASM 全语料差分、sla 63、async、
  float、strip、DCE、run 341——四线各自已证、拼装
  面由 541 + 定向 + big2000 .s 覆盖，未亲测不冒认。
- perf23 速度增益在本机噪声内未独立复证（线5配对
  0.90–0.93 为其证据）；dedent compile 净成本同。
- Chrome/stage1/整栈 ococ 不变未验。整合进 sart
  正支/推送未做，等父级裁定（canonical 已可作
  落地源：layout3 + 本目录 patch 链二选一）。

## 复现

```bash
cd ~/workspace/bear-ocaml/sart-integrate-20270101/work
python3 build.py && python3 corpus.py
cd .. && python3 probe.py
cd canonical && python3 regen.py && python3 split.py \
  && python3 split3.py && python3 build.py
# 基座重拼: cp -a ../sart-memory-fix-20270101/work work
# 线6: python3 fix_patch.py && python3 fix_patch2.py
# 线7 frag 逐字拷 + perf23/errno/dedent 三 patch 接线见上表
```

# sart 第六轮 线程6/8 strip/regalloc 密度档接线+探针差分（2026-12-31）

帮助对象：我自己后端。结论：**密度档整链接通且与 OCaml 原版
逐字节对齐（唯一残差仍是 builtins batch4+ 的 1,207B b64 表）**。
`sa_regalloc.ml` 2,466 行全转（parts/21，3,843 行 rattle），
`--strip` bundle overlay + slot_share/cs_preserve/pin 门 +
areas/ret_void + pro/epi stub 尾发全部接线。探针差分
**64/64 PASS**，整链差分 **50/50 PASS**（5 样本 × 10 姿态，
函数块/stub 逐字节、运行 stdout/rc、直出 .o 与 OCaml
obj_encode 一致）。未 push，sart-wt 只读未改（git status 空，
head 7d89e3b），bob/sci 未碰，样本自写。

## 接线（基：round5 thread6 整链）

| 件 | 接法 |
|---|---|
| sa_regalloc 全转 | parts/21_sa_regalloc.rtfrag：zero/fwd/dse/reg/retarget(+far)/promote(cs 池+gain)/dead/remat/frame/frame_sort+shrink/noframe/rsp/peep/xchg/lea/dup_cond/pushimm(+pro/epi stub) 全 pass，管线序与 OCaml optimize 一致；env 门改 RaCfg 显式穿线（cs/xmm15/zero_pair/retarget_far/cs_frame/promote/cs_promote/cs_min_gain/dead/remat/noframe/rsp/frame_sort/shrink/peep/imm32_zx/xchg/lea/dup/push_imm/abs32/epi/pro/narrow） |
| --strip bundle | bin/main.ml 3642-3663：rattle std 无 set_var（亲测），改显式 overlay eff_*：显式 env 胜、SA_STRIP_DENSITY 在场则不注入（re-exec 守卫）、--object/--runtime/--link=dynamic 排除 xmm15、--strip 任意位置识别并剥离。bundle 九项全入 overlay |
| shipping 门补齐 | slot_share(4467)/cs_preserve(685 两级门)/no_regalloc/pin_across(4144-4160)/pin_census 原字段在、shipping 未接，本轮接；alloc_die/zero_elide/imm32/memcpy 改走 eff_*；imm32 static 改可设（emit_op 读点） |
| areas/ret_void | emit_function prescan stub 改真全局写（4085-4086，build.py 断言 splice）；glue 每函数 reset→emit→areas+ret_void(146266 口径) 入 RaCfg→optimize；pro/epi stub 排序尾发（146326-146356，whole 无 COMDAT） |
| 惰性项明示 | SA_FUNCTION_SECTIONS 仅 --object 生效、SA_INLINE_MAX_BODY 随 inline（本链 identity）、alloc_die/memcpy_call 仅 object_mode 门内——whole 姿态下 bundle 设了也无输出效应，差分含 strip_noslotshare 等对照证实非假绿冒认 |

偏差明示：timing 计数丢弃（诊断无输出效应）；operand memo
丢弃（Ins info/rw 缓存语义保留为重算）；same_lines 物理相等
改渲染文本比较（promote 原地改写因此直见）；Hashtbl 迭代序
两边均未定，promote 同分 tie-break 可能异序（本轮语料未触发）。

## 差分

口径 `SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`，relax 开。
Oracle 复用 /tmp/sart-r4t6-ocaml（lib/+bin/ 与 sart-wt
`diff -rq` 空，本轮复验）。

探针（diff_probe.py，logs/diff_probe.log，64/64）：oracle
密度 emit 门开+SA_REGALLOC=0 的函数 chunk 前像，经两边
optimize 必须复现 oracle --strip/regalloc-only 函数块
（hello/fib/args8/alloc/big 共 8 函数 × 2 姿态，含 sink
ret_void、work/poly areas）；合成 chunk 6 件（zero/loop/
callcs/deep/rbp_bail/pushimm 边界 127/128/-128/-129）×
7 env（regalloc/xmm15/cs-off/push_imm-off/promote-off/
frame_sort-off/abs32）+ areas/ret_void 变体；stub 表归一比对。

整链（diff_strip.py，logs/diff_strip.log，50/50）：5 样本
（+big：stack_alloc 64/256、void sink、24 load 链、循环）
× 10 姿态（default/--strip/bundle-env/regalloc-only/
strip+REGALLOC=0 显式胜/strip+XMM15=0/strip+守卫/
density 单独/strip+CS=0/strip+SLOT_SHARE=0）。每格整 .s
delta 恒 **1,207B**（sart 中段 0、oracle 中段 1,207 =
.Lb64urltab/.Lb64url_rev），函数块逐字节同，stub 同
（big strip 2 stub），as+ld 运行同，直出 .o 与 OCaml
encode(sart .s) 逐字节同。strip .o 例：hello 27,160B
（default 27,176）、big 28,240B（default 28,544）。

性能：big strip 编译中位 **23ms**（oracle 41ms，default
5ms/31ms；5 次中位）。首版 fam_name/reg_of 分配式查表曾
1,426ms，改 match 表后 23ms，差分复跑无回归。bin/sa
3,337,440B，rattle 编译 ~0.85s，app.rt 69,103 行。

负控：pushimm 阈值 127→126 变异被探针检出（pushimm 5 格
FAIL），恢复后 64/64。--strip 前置位置、未知参数 rc2、
check 子命令亲测。

## 已知缺口（非本线引入，量化）

1. builtins batch4+ 1,207B b64 表（round5 残差，整 .s 全等
   前提）。
2. head pass（mem2reg/coalesce/tmp_color/move_elide）本链
   identity：单用链样本（原 big poly 24 链、blocks.sa）
   oracle coalesce 入 rbx 而 sart 不，default 即分歧
   （blocks default delta 133B 非 1,207；slot_share 在 sart
   触发 -44B、oracle 因 head pass 后槽数/pin 不触发）。
   blocks.sa 留作该缺口探针，未计入 PASS 矩阵。
3. inline/constprop/DCE、dynamic/object/runtime 姿态、
   panic stub、tui（同 round5 剩余）；--strip 在 object/
   runtime/dynamic 下的 xmm15 排除已入 overlay，姿态本身
   待拼装线。
4. promote 同分 tie-break 哈希序未定（见偏差）。

复现：`python3 probe/build.py && python3 build.py &&
python3 diff_probe.py && python3 diff_strip.py`
（oracle/ 需 ocamlopt unix.cmxa sa_regalloc.ml main.ml，
enc 同理 obj_parse/obj_encode/enc_main.ml）。

# sart 第六轮 线程7/8 c-float/rattle-float/cache-dir/fork batch 接线（2026-12-31）

帮助对象：我自己后端。结论：**四件全接真，门禁 117/117 PASS**
（r5t8 回归 71 项口径 + 本轮 46 项；gate.py，OCaml oracle 同口径
`SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`）。未 push，sart-wt
只读未改（git status 空），bob/sci 未碰，样本自写。
默认不可变 + let mut（仅 ref/Hashtbl 对应处）。

## 关键地基：foreign image 构建

rattle std 无 `process::Command`（本轮复探：nothing named
`Command`），extern "C" 裸调用报 needs `--image`，且只有
link/verdict 收 `--image`。解法：sa 本体改多步构建
（build.py）：std 七 crate 从 rattle-std 源码（3237c1496）
interface/bodies/export/object 重建，obj_parse/obj_encode/app
同法，`imports app.o` → cc image → link --image --unproved。
clean 全建 8.6s，增量（std 缓存）~3.3s，bin/sa 2,501,616B。
由此 fork/execvp/waitpid/pipe/read/write/close/dup2/stat/chmod
经 unsafe extern "C" 进来（probe/p4+p5 先行验证 fork+pipe+
execvp+子进程分配；catch_unwind 实测非法指令，panic=abort）。

## 接了什么（parts/22 新 877 行 + glue 19 改写 do_build_asm）

- **c-float**（lib/c_float.ml 146 行全转）：kernel 源逐字、
  cc_flags、SA_CC_BIN、SA_C_FLOAT_PLATFORM、tmp 目录清理、
  as×2+cc+ld、chmod 755。dispatch 与 main.ml 同序同文案：
  互斥、single-file only、平台、conflicts object/runtime/
  emit-obj、static-only、错误前缀 rc2。
- **rattle-float**（lib/rattle_float.ml 394 行全转）：
  compact_elf 纯函数全转、plug/shim 源逐字、SA_RATTLE_BIN/
  SA_RATTLE_STD_DIR、core 四步+plug 五步+imports+as/objcopy/
  cc image/link 全步序、平台 uname -m 实跑 capture。
- **cache-dir**（main.ml cache_key 648-1015 全转）：MD5 自实现
  （Digest 等价）、env_keys 严格扫描、tag 全字段（fingerprint
  stat ino/size/mtime/ctime %.6f、sa_version/epoch 标签、link、
  flags 逆序、fnsize、root 归一、crate、inline/constprop 等
  开关、42 个 switch 名单、SA_PATH/SA_STD_PATH 归一、全部
  SA_* 环境长度前缀、ENV! keys）、fast single-file 路径、
  dependency_manifest 路径（flattener 已转件）、contents/
  root_lines 快照贯穿 miss 构建、hit ELF 校验、tmp+rename
  存储、sidecar 后出现跳存储、bypass。--timing/--fn-size-*
  全局剥离补齐（cache tag 需要）。
- **fork batch**（main.ml 1198-1557）：jobs 解析/default
  cores≤4、largest-first（tie 名字）、cold/warm 分流、snapshot
  窗口预算+window_cap、fork 池+outcome pipe 行
  （hit/miss direct/fallback/plain）、reap 计数、failures→rc1、
  batch timing 行、emit-obj 汇总+reject 桶。build_asm_one 升
  全形返回 (code,cacheable,bucket,src_bytes)，encode 拒时
  assemble_fallback 真跑 as（原 r5 留 .s 响亮 rc1）。
- flag_value 改 last-wins（OCaml prepend+find_opt 语义）。

## 亲测（gate.py → logs/gate.log，117 PASS / 0 FAIL）

- float 错误 20 例与 oracle rc+stderr 逐字同（bogus 值、互斥、
  batch/cache/jobs、conflicts×6、link dynamic、平台 override、
  缺/坏 SA_RATTLE_STD_DIR）；缺 cc 时 ours 响亮 rc2 带 argv
  （oracle 未捕获 Unix_error，文案不同、rc 同）。
- c-float dot 运行 42 输出对、rattle 源走 c-float 别名 42、
  oracle 同样本 42、默认输出名、off 输出逐字节不变；
  rattle-float dot 运行 42，compact 后 96,512B（<1MB）。
  样本用 hex const 数组（2^-10×256 精确积 1000.0）：canonical
  stack_alloc 样本撞 emit Alloc 臂 STUB（r5t8 链存量，r5t4
  探针已清未拼入本链），且 hex const ≥0x80 字节被链上
  UTF-8 化（1.5 的 0xf8→c3 b8，oracle 对照实证）——两项
  均非本轮件，样本绕开并在此明示。
- fork：jobs1 vs jobs4 输出逐字节同、timing 计数对、默认
  jobs、jobs 非法与 oracle 同文案、坏单元隔离（rc1、好单元
  照出、failures=1）、emit-obj batch 汇总 direct=2。
  另手动 40 文件 jobs4+cache：冷 0.023s misses=40，暖
  0.005s hits=40。
- cache：冷/暖 hits/misses、输出=串行字节、路径拼写
  ./hello.sa 命中、**cache 文件名按 main.ml tag 独立复算
  逐字同**（干净环境，含 MD5 与 fingerprint）、SA_ 环境改
  换键、fn-size 改换键、源改新条目、@import manifest
  冷/暖/依赖改换键、emit-obj 缓存+污染条目重建（misses
  口径与 oracle 实测同为 0）、cache-dir 是文件响亮 rc2、
  ENV! 非平凡提及 bypass 不入缓存。
- audit.py：c_float/rattle_float 全部顶层 let + main.ml 入口
  + batch 内件名齐，missing=0。

## 剩余 / 未证

1. Alloc 臂 STUB（stack_alloc emit panic）与 const ≥0x80
   字节 UTF-8 化是链上存量，挡 canonical float 样本与
   ENV!/INCLUDE_STR 正例缓存测；归 emit/const 线程。
2. cache_key 的 OCaml try-bypass 在 rattle 无 catch_unwind：
   manifest panic（INCLUDE 在 macro 内/非字面）此处响亮
   abort 而非绕缓存。fast 路径与正常 manifest 不受影响。
3. assemble_fallback as 回退无 encode 拒样本可测（链上
   样本全 direct），代码按 main.ml 逐行对应，未亲测。
4. structured-obj 路径 sart 本无（encode_string_classified
   路）；--timing 单文件分段行未接（batch 行已接），
   SA_PROFILE putenv 无 set_var 未接。
5. DCE/inline/constprop、--strip、interp 仍响亮 rc2（同 r5）；
   builtins 仍 batch1，整 .s 非全等（同 r5 口径）。
6. `--unproved`，无证明覆盖；foreign 调用为可信代码面，
   与 OCaml 原版同口径（Linux x86_64 only、默认 off）。

复现：`python3 build.py [--clean] && python3 audit.py &&
python3 gate.py`（oracle 复用 /tmp/sart-r4t6-ocaml）。
产出：src/parts/22_float_cache_fork.rtfrag、19_glue_cli 改写、
build.py+build_r5.py、gate.py+gate_round6.pyfrag、audit.py、
samples/dot_{c,rattle}.sa、probe/、bin/sa、logs/、本 RESULT。

# sart 第三轮 线程8/8 — CLI cache + do_test + emit-runtime(ASM)

源只读：`sart-wt/bin/main.ml`（3692 行）+ 第二轮 thread8 产物为基。
产出只在本目录，未 push，bob/sci 未碰，样本全自写。
rattle + std `.rti` 复用（`rt-refactor-pilot-20261231/pre/*.rti`，
`--unproved`），默认不可变、`let mut` cli_body 71 + cli_round3 101 处。

## 产物

- `src/cli_body.rtfrag`（1092 行）：第二轮 1025 行 + Sig 扩展
  （kind/ignored/should_panic/return_ty 头扫描）、load_source、
  interp::call_named stub、cache 接线、emit-runtime/test 分发。
- `src/cli_round3.rtfrag`（1054 行）：本轮新转，build.py 插入。
- `src/unit_probe.rtfrag`（37 行）：MD5 向量/normalize/env_keys/
  undef-builtins 单测主函数（`build.py unit`）。
- `build.py`：拼第一轮真库模块 + usage 原文 + cli_body + cli_round3，
  并从只读 `lib/emit_asm.ml` 原文抽 `builtin_externs_raw`
  （33258 字符、1459 名）→ `probe/cli_asm.rt` 3088 行。
- `probe/cli_asm` 496,224B，编译约 0.29–0.38s rc0；`probe/unit_probe`。
- `test_probe.py`：88 例实跑全过（第二轮 54 例口径更新 + 本轮 34 例）。

## 转完（源行号）

- 660–1021 build_fingerprint + cache_key 全：ENV! 严格同行扫描
  （非字面量 bypass）、finish tag 全字段（fingerprint、sa_version/
  sa_epoch 标签、link、flags、fnsize、root 规范化、crate、inline
  15 项、allocstinline、norel8、43 个 emit 开关表与源逐项核对一致、
  SA_PATH/SA_STD_PATH 规范化、maxsrc/heapmb、全 SA_* 环境
  length-prefixed、ENV! 键值 length-prefixed）、单文件 fast path
  （sidecar/@import/INCLUDE 探针）、manifest 路径 parts 逆序与源
  preimage 一致、MD5 自实现（Digest.string 等价，向量亲测）。
- 1258–1320 build_one hit 校验（emit-obj ELF64/ET_REL/EM_X86_64
  污染条目 miss）+ store（sidecar 中途出现不存、tmp+rename、pid 后缀）
  串行接进 batch，hits 真计数（第二轮恒 0 已消除）。
- 1579–1745 elf_undef_defined（ELF64 LE、section/symtab、bind 1/2、
  shndx、名字越界/截断 exit2）+ do_emit_runtime（wanted/other、
  sa_f_main/defined 排除、builtin 集 + sa_heap_alloc/free/sa_oom_die
  特例、mmap 六参 extern、link 校验、-o/stdout、stderr 汇总与
  unresolved 明细）。分发接通，不再 deferred。
- 2207–2280 build_undefined_builtins（label/.set defined 排除、token
  扫描）+ build_runtime_asm（空集 sa_print_bytes 兜底、Runtime emit）。
  build/build-sla 分发仍 deferred，故 CLI 不可达，unit 探针覆盖前者。
- 3459–3525 display_test_name + do_test 全：Test_func+has_body 过滤、
  --filter 子串、--list、ignored skipped、void/non-void outcome、
  should_panic 反转、passed/failed/skipped 汇总与退出码。分发接通。
- 附带真转：Flattener.normalize_path/dirname/env_list/resolve_import
  （bases 去重、segment stripping、probe_ext、sa_std 前缀、sibling
  一层搜索）+ dependency_manifest 闭包子集（seen/visiting 环检、
  .sai/.sal sidecar、@import 解析、INCLUDE/STR/BYTES 扫描含
  [MACRO] 深度与非字面量失败、ancestor 8 层 resolve、deps 排序）。

## Stub / 偏差（响亮不冒认）

- dependency_manifest 是闭包子集非 flattener 全量：root_lines 只保留
  存在标志（sidecar_appeared 判定用），contents 未穿线进 STUB
  compile::load_path，miss 时重读；解析/环/不可达一律 None bypass，
  与源 raise 后 cache_key 捕获同净效。collect 的行级 flatten 语义
  （diamond 位置、错误顺序）未转，属 flattener 线程。
- compile::load_path/verify、Emit_asm.emit_asm、Obj_encode、Interp
  仍为第二轮 stub：emit-runtime 输出是 stub asm 行（带 link/mode/
  insts），不是真 runtime；do_test 的 call_named 返回 Int(0) 并
  stderr 明示，should_panic 因此真 FAILED（探针断言），passing
  不证明 body 通过。Sig 头扫描按 flattener @test 规则（引号名、
  ignored/should_panic 前缀词）但 body 不解析。
- batch 仍串行：fork 池/窗口调度/snapshot 预算未转，jobs 只进
  timing 行；hits/misses 串行计数与源并行计数口径可能差在
  build_one_lazy 的预计数细节，输出文件不变。
- build_fingerprint 用 current_exe+metadata（ino/ctime 经
  MetadataExt 探针亲测可用），与源 Unix.stat 同字段同格式；
  mtime/ctime %.6f。
- 其余第二轮 stub 不变：assemble_fallback、--strip re-exec、
  cap_contract、sab、float build、异常通道。

## 剩余（main 3692 行中）

- 1746–2206 build-sla 主体、2281–3397 build/build-js/wasm/c/ll/sla：
  非 ASM 链或等 SLA/其他后端，分发响亮 stub rc1。
- fork 并行池（约 1400–1578 内）、test 三文件未动。

## 亲测

`build.py` rc0（3088 行，0 错误；首轮 Collect Drop + 开关表
44→43 两类共 9 错已修，开关表与源脚本逐项比对一致）；
`build.py unit` + unit_probe 11/11（MD5 空/abc/62 字节向量、
normalize、env_keys 三形态、undef-builtins、display name、builtin 集）；
`test_probe.py` 88/88：第二轮 53 例（deferred-test 已转真移除）
+ cache warm hit/内容 rekey/SA_PEEP rekey/路径拼写 hit/@import
闭包 hit 与 dep rekey/ENV! 键 hit 与 rekey/非字面量 bypass 两轮/
emit-obj 污染条目 miss 后 hit/sidecar 出现 rekey/INCLUDE dep rekey、
do_test list/run/filter/空 filter/should_panic stub FAILED/缺参、
emit-runtime 无参/真 .o（自写 C 经 cc）builtins=3 unresolved=1/
-o/dynamic/坏 link/非 ELF/缺文件。
错误数：最终编译 0、unit 0、集成 0。

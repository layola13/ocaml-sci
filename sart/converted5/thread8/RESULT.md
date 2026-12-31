# sart 第五轮 线程8/8 dynamic/object/runtime 拼装 + CLI 其余 ASM 子命令接整链（2026-12-31）

帮助对象：我自己后端。结论：**整链四姿态通了**——以第四轮线程6
整链为基，`bin/sa` 现支持 whole/static、whole/dynamic
（`--link=dynamic`）、`--object`（含 `--crate` mangle、weak 符号、
bare alias 计数、重名检查）、`--runtime`（alloc/clear outline
helper + 全局别名 + `.globl` 重写），及 ASM 子命令
check/dump-cap/build-asm（batch 串行+out-dir+jobs/no-sort）/
emit-runtime/layout/explain/test(--list/--filter)/version/help/
sab-disasm(deferred 原文)。门禁 **71/71 PASS**（gate.py，OCaml
原版 oracle 同口径 `SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`）。
未 push，sart-wt 只读未改（git status 空），bob/sci 未碰，样本自写。

## 拼装

- 基：r4t6 parts 01–18+20 原样拷贝；19 glue 重写（317→1220 行，
  pure_callees 原样保留）；新增 21_modes_consts（机械抽取，
  tools_extract_modes.py 断言锚点）：alloc-outline 4251B、
  clear-outline 669B、runtime 别名 3397B、builtin 名单 1459 名、
  usage 原文 4549B、version。app.rt 24,167 行，rattle 编译
  ~0.9s，bin/sa 2,144,424B，0 错误。
- emit_asm_mode 按 emit_asm_to 序：头/heap equ（object 省）→
  sa_text_begin+builtins batch1（object 省，dynamic/runtime 标志
  入 env/opts，原已预留）→ outline helper（runtime 必出，
  whole 随 SA_ALLOC_OUTLINE/SA_CLEAR_OUTLINE）+ runtime 别名 →
  函数（runtime 省；object 跳 Test_func、weak、export/ffi bare
  alias）→ sa_text_end/f64（object 省）→ texts/consts（runtime
  省；dynamic/object vtable 入 .data.rel.ro）→ 尾（object 仅
  GNU-stack；dynamic 尾 mt=1+__dso_handle+五 dyn state skip）→
  runtime `.globl` 重写（sa_*/builtin 标签，.L* 保持 local）。
- CLI 按 main.ml：split_options 子集、校验文案/rc 对齐
  （object+runtime 互斥、emit-obj runtime/dynamic 拒、crate
  校验、unknown --link 均 rc2；object+dynamic 原版 rc1
  `error: build-asm: --object is static-only…` 已对齐）；
  build-asm 默认输出改名 .s/.o（原版口径），r4 的
  `--emit-obj out.o` 旧形兼容（.s 与 .o 都写）；
  emit-runtime 复用 r3t8 elf_undef_defined 原样 + wanted 过滤
  （builtin 集+heap 三特例、mmap 六参、unresolved 明细）；
  check 输出对齐原版 `path: OK (N instructions, gas G)`+--json+
  --dump-ir；dump-cap 接 cap_contract 真件；layout 按 layout.ml
  转（text/json）；explain 接 trap 表；test --list/--filter 真
  列表。batch 串行 largest-first（--no-sort 关），--out-dir 建目录。

## 亲测（gate.py → logs/gate.log，71 PASS / 0 FAIL）

- 子命令与 oracle 逐字节同：version/help/check/check-json/
  dump-cap/dump-cap-json/layout/layout-json/explain(码+名)/
  test --list/--filter。
- dynamic：hello/vt 标记（__libc_start_main@PLT、__dso_handle、
  mt=1、dyn skip、vtable .data.rel.ro）与 oracle 同在；
  as+ld -pie -lc 运行 `hello from sart`/`vt ok` rc0。
  builtins 段与 oracle 共同前缀 23,010B（batch1 终点，
  其后 oracle 是 batch2+）。
- object：.weak sa_f_main/helper、无 _start/heap equ、
  bare-alias 0 注释与 oracle 同；sa_f_helper 函数块逐字节同，
  sa_f_main 仅差已知 cmp+br 融合窥孔一形（r4t6 已量化）；
  --crate unit 出 sa_f_4unit_helper 且函数块逐字节同；
  object --emit-obj 直出 .o 链接运行对。
- runtime：emit-runtime unit.o → builtins=1（oracle 同判），
  runtime.s 含 globl _start/sa_print_bytes/heap/outline/clear/
  memmove、无用户函数/const；unit.o+runtime.o 运行 `unit ok`；
  --runtime 直出、emit-runtime --link=dynamic（pie）两路同跑通。
  runtime builtins 段 22,901B 是 oracle 逐字节前缀。
- whole 回归：hello .s/.o 两路运行对；batch 两文件 out-dir 对。
- 错误/响亮：7 类校验 rc 对齐；--dce full/--cache-dir/--strip/
  --c-float=on/run/test 执行均 rc2 明示 not spliced，不静默。

## 通到哪 / 剩余

通：parse→verify→emit 四姿态→.s/直出 .o（whole/object）→
as/ld（static/pie/object+runtime）运行闭环；ASM 子命令面除
interp 与非 ASM 后端外接齐。
剩余（按挡路程度）：
1. emit_builtins batch2+（整 .s 字节等价前提；dynamic hello
   30,779 vs oracle 57,745B，runtime 46,113 vs 73,033B，
   差即 batch2+ 模板；object 1,038 vs 962B 差融合窥孔）。
2. DCE/inline/constprop pass（--dce full/std 响亮拒，默认档
   与原版 whole=full 不等价，差分靠 SA_DCE=no）、--strip 密度、
   --rattle-float/--c-float=on、--cache-dir、fork 并行 batch
   （现串行，jobs 只解析）、emit-obj 编码拒时 as 回退
   （rattle std 无 process spawn，现留 .s 响亮 rc1）。
3. interp 未拼：run、test 执行响亮 rc2（--list 真）。
4. 非 ASM：build/build-sla/build-js/wasm/c/ll、sla/init/lint
   响亮 rc2；--timing/--fn-size-*/--json 诊断全形未接
   （--json 仅 check/dump-cap）。
5. tui_needed 恒 false（batch1 无 tui 段）、word-copy helper
   预扫、panic/pro/epi stub、COMDAT const alias 未接（同 r4t5
   剩余）；Alloc 臂/融合窥孔同 r4t6 剩余。

## 错误（已修）

1. usage 解码首版 4695B（续行空格未剥）→ 按 OCaml 续行规则
   解码 4549B 与 oracle 逐字节同。
2. elf_bad 切片漏定义、Command 不在 rattle std → 补定义、
   as 回退改响亮留 .s。
3. object+dynamic 首版 panic rc132 → 对齐 oracle rc1 文案。
4. legacy --emit-obj 旧形在 .o 已存在时误判 → 按后缀判定。
无字节 diff 未解释项（main 融合窥孔为已知形）。

复现：`python3 tools_extract_modes.py && python3 build.py &&
python3 gate.py`（oracle 复用 /tmp/sart-r4t6-ocaml，
lib 基线同；/tmp 已满未重建）。

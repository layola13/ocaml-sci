# sart 第四轮 线程6/8 整链组装 ASM 端到端（2026-12-31）

帮助对象：我自己后端。结论：**整链通了**——`bin/sa build-asm`
（flattener+syntax+referee/cap+emit_op/emit_function/emit_call+
builtins batch1+obj_parse/obj_encode+CLI 胶水）对自写
hello/fib/args8 三样本端到端出 .s、直出 .o、as/ld 链接运行全对；
与 OCaml 原版差分：函数块 hello/sum8 逐字节一致，fib/main 仅差
cmp+br 融合窥孔一处形状，builtins 段是原版逐字节前缀，
obj_encode .o 三样本逐字节一致（SA_NO_REL8 口径）。
未 push，sart-wt 只读未改（git status 空），bob/sci 未碰。

## 组装（build.py 机械拼装，断言守卫）

`src/app.rt` 22,319 行单 crate + obj_parse/obj_encode 两 crate，
rattle + std `.rti` 复用 `--unproved`，编译约 0.6–1.1s，
`bin/sa` 1,920,312B，0 错误（首编 1 错 imm_val 重名，已去重）。

| 件 | 来源 | 接法 |
|---|---|---|
| sa_types/util/trap/capability/syntax/cap_contract/referee | round3 thread7 parts 01–13 | 原样 |
| flattener（全量） | round3 thread1 | 包 `pub mod flattener`，接真 trap（原桩已换） |
| emit_function | round3 thread3 | 包模块；返回宽化 `(String, texts)` 保文本字面量；dispatch Op/Call STUB 臂换真臂 |
| emit_op | round3 thread2 | 只抽 op-only 16 fn（helper 与 emit_function 重复不带），load_op 等 5 类调用点补 imm32 参，拼进同一模块 |
| emit_call_args/emit_call | 本轮新转 emit_asm.ml 1509–1647 + Call 平臂 | `16b_emit_call_glue.rtfrag`；modify/alloc_st inline 臂未转，走平 call（SA_NO_MODIFY_INLINE 口径） |
| emit_builtins batch1 | round3 thread4 prelude+batch1 | Sig/Env 由 `&'static` 切片改 owned String/Vec 以便运行时 Module 建 env；batch1 原样插入 |
| obj_parse/obj_encode | round3 thread5（encode_inst 全） | 独立 crate，`--emit-obj` 调 encode_string；relax_text（thread6）未嫁接 |
| CLI/emit_asm_to 胶水 | 本轮新写 `19_glue_cli.rtfrag` | whole/static 序：头/heap equ/.text/sa_text_begin/builtins/逐函数/sa_text_end/.rodata f64+texts+consts/尾；pure_callees 闭包按原版转；shipping opts 默认（flush_elide 等）+ env 开关 |
| data/bss 尾 | `tools_extract_tail.py` 从 emit_asm.ml 字面块机械抽 | static、tui_needed=false 口径，生成 `20_tail.rtfrag` |

CLI 面（最小）：`sa check <file.sa>`、`sa build-asm <file.sa>
[-o out.s] [--emit-obj out.o]`。其余子命令未接（usage rc2）。

## 亲测（自写样本 samples/）

- hello：check ok（sigs=2 consts=1 insts=3）；build-asm .s 30,413B，
  --emit-obj .o 22,416B；as+ld 运行 `hello from sart` rc0；
  直出 .o ld 运行同。
- fib(15)=610 递归：check ok（3/2/32）；.s 31,460B，.o 22,792B；
  两路运行 `fib ok` rc0。
- args8（8 参栈参 call）：check ok（3/1/21）；运行 `args ok` rc0。
- 负例：未知寄存器 check 被 referee 拒（UnknownRegister-1007
  文案出，rc132 panic 形）；alloc 样本命中 Alloc STUB 响亮
  panic rc132，不静默错发。

## 与 OCaml 原版差分（diff_check.py，logs/diff.log）

原版在 /tmp 拷贝 dune 构建（sart-wt 未动）。口径：
`SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`（inline/constprop/DCE
未转），obj_encode 比对 `SA_NO_REL8=1`（relax 未嫁接）；
其余 shipping 默认。

| 项 | hello | fib | args8 |
|---|---|---|---|
| .s sart / OCaml | 30,413 / 57,380B | 31,460 / 58,265B | 31,473 / 58,359B |
| builtins 段 | sart 22,861B 是 OCaml 49,871B 逐字节前缀 ✓ | 同 ✓ | 同 ✓ |
| 函数块 | sa_f_main 268B 逐字节一致 ✓ | fib 706 vs 625B、main 577 vs 496B ✗ | sum8 728B 一致 ✓，main 610 vs 529B ✗ |
| 运行 stdout/rc | 三路一致（sart .s / OCaml .s / sart 直出 .o） | 同 | 同 |
| obj_encode .o | 22,416B sha 一致 ✓ | 22,792B 一致 ✓ | 22,680B 一致 ✓ |

函数块唯一差异形状（3 处同形，diff/*.txt）：cmp 结果物化
`setl/sete al; movzx; mov [rbp-16],rax; cmp [rbp-16],0; je`
vs 原版融合 `jge/jne`——即 emit_function 融合窥孔
4821–5787 未转的那块，语义等价、字节不等价，已量化 +81B/处。
整 .s 差 ~27KB = emit_builtins batch2+ 未转（原版该样本
builtins 49,871B，batch1 只到 22,861B 前缀）+ 头行署名
（sart vs ocaml-sci，第 15B 起差）。
relax 开时原版 encode hello .o 22,112B vs sart 22,416B，
差 304B 即 relax_text 嫁接要闭的量。

## 通到哪 / 剩余 / 错误

通：parse→verify（含 cap 默认全开）→emit（Op/Call/Br/Return/
Release/Assign 等已转分派）→builtins batch1（_start/heap/
sa_print_bytes）→.s→obj_encode 直出 .o→ld 运行，hello 级
程序全链闭环且与原版函数级/对象级字节对齐（上述口径）。

剩余（按挡路程度）：
1. emit_builtins batch2+ 约 130,025 行——整 .s 字节等价与
   更多 extern（alloc/GC/IO 全家）的前提。
2. emit_function 融合窥孔 4821–5787（含 Alloc 臂、cmp+br 融合）——
   alloc 程序现在响亮 panic；函数块字节等价差在此。
3. emit_call 的 modify/alloc_st inline 臂（1649–1836）。
4. relax_text 嫁接（thread6 件拼 thread5 encode_inst，差 304B/样本）。
5. inline/constprop/DCE/head passes（现恒等，差分靠 env 关原版）。
6. emit_asm_to 其余：dynamic/object/runtime 模式、word-copy/
   alloc-outline/clear helper、panic stubs、COMDAT const alias、
   tui_needed 真值；CLI 其余子命令/cache/batch（thread8 件未拼）。
7. Trap/panic 不可捕获（rc132、文案部分打印），与原版异常不等价。

错误：组装首编 1 错（imm_val 重名）；尾抽取首版跨 OCaml
条件段误抽，已改只抽字面块；diff 脚本首版 .o 命名互覆盖
（as 输出盖直出 .o）已修。最终编译 0 错，差分 fails=3
全为上述融合窥孔一形，非未知差异。

复现：`python3 tools_extract_tail.py && python3 build.py &&
./bin/sa build-asm samples/fib.sa -o bin/fib.s --emit-obj bin/fib_enc.o
&& python3 diff_check.py`

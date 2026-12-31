# 线程5/8 sart 抄袭 — runtime alloc/GC 相关小文件

源：`~/workspace/bear-ocaml/wasm-replay-20261231/repo/lib/`
目标：`~/workspace/bear-ocaml/sart-copy-20261231/thread5/`
**严禁编译运行证明：本线程未编译、未运行任何转写文件，不作可运行/等价证明。**

## 语言口径（每 .rt 头已注明）
- rattle 目标 `.rt`；**默认不可变，修改仅经显式 `let mut`**。源 OCaml 的 `ref` / `mutable` 字段 / `:=` / `<-` / `Buffer`/`Array`/`Hashtbl` 原地更新，移植时一律映射为 `let mut`（或其容器），其余 `let` 保持不可变。
- **rattle + `.rti` 预编译接口复用预留**：每模块除 `<name>.rt` 外预留同名 `<name>.rti`（5 行结构占位），将来放该模块预编译接口；下游复用 `.rti` 而非重编 `.rt` 本体。当前 `.rti` 仅结构预留、未由编译生成、未验证。

## 整文件逐字转写清单（.rt = 6 行头 + 源文件逐字本体，已字节校验 body==源）
| 源文件 | 源行数 | .rt | .rt 行数 | .rti 行数 |
|---|---|---|---|---|
| lib/layout.ml | 91 | layout.rt | 97 | 5 |
| lib/trap.ml | 412 | trap.rt | 418 | 5 |
| lib/trap.mli | 112 | trap_mli.rt | 118 | 5 |
| lib/util.ml | 308 | util.rt | 314 | 5 |
| lib/capability.ml | 75 | capability.rt | 81 | 5 |
| lib/sa_types.ml | 188 | sa_types.rt | 194 | 5 |

选入理由：layout=struct 布局/对齐（alloc 尺寸依据，依赖 sa_types）；trap/trap.mli=trap 分类含 Arena_oom/Memory_leak/借用冲突等 runtime 错误码；util=管线共享字符串/列表助手；capability=CapabilityMask 位与转移真值表（owns_children/immutable 等所有权语义）；sa_types=prim_type/capability 前缀/函数种类（layout 与 runtime 共同依赖）。均为 runtime 相关小文件。

## grep 定位：大文件 runtime/alloc/GC 段（未在本线程重复抄）
命中计数（runtime|alloc|gc|heap|arena|safepoint）：emit_asm.ml 1741、emit_c.ml 969、emit_wasm.ml 268、interp.ml 160，其余小文件 ≤133（duck_db）。
**大文件 runtime 段在 emit_asm/interp 内，本线程未重复抄，由线程3/6 覆盖。** 定位锚点供对照：
- `lib/emit_asm.ml`（146801 行）：L10 静态 256MiB `.bss` arena / `SA_HEAP_BYTES`；L97-111 `heap_bytes_of_env`/`SA_HEAP_MB`；L500-503 明言 **no GC root scanner exists in this backend**、safepoint flush；L569-571 safepoint flush（call/alloc）；L1620-1727 modify 内联 nursery/marking_active（OCaml GC 交互，`emit_modify_inline` L1649）；L1748-1782 `alloc_st_mode`/`emit_alloc_st_inline`（ocaml_alloc_st 内联）；L3565 `emit_function`（alloc_inline/alloc_outline/clear_outline/flush_elide 参数）；L3894/L3911 Alloc 分派、alloc_dsts；L4102-4132 arena_alloc roots 排除/alloc_roots；L5354 起 Alloc 发射、`sa_heap_alloc(_nozero)`、L5473-5594 `sa_heap_mt/sa_heap_freelist/sa_heap_cursor/sa_heap_meta` 内联 bump/freelist；L9641 `emit_builtins`（runtime builtins 主体）；L10467-10476 `.Lsa_alloc_preserve`；L145494 `emit_asm_to`、L145825-146057 `.Lsa_alloc_outline*_die` outline 助手。
- `lib/interp.ml`（34201 行）：L3 alloc 内存模型；L442-448 `heap_blocks`（BR heap reclaim，native validated heap free 镜像）；L564-619 live-block cap 镜像 256MiB arena、`SA_HEAP_MB`、heap_blocks 初始化；L937-963 `alloc_size_checked` 单块上限/Panic 107；L1140-1165 buffer trio/free；L13879-13929 Alloc 执行、heap_blocks 登记（stack/arena 区分）。

## 可变点清单（移植须 `let mut`）
- layout.ml：L26 `offset = ref 0`、L27 `max_align = ref 1`（L34/35/37 `:=`）；L69-75 `Buffer` 累积。无全局可变、无 GC root。
- trap.ml：仅 L357-370 `Buffer` 转义累积；其余纯表/函数（Double_mutable_borrow/Transfer_into_immutable 等仅为 trap 名，非可变状态）。trap.mli：无可变。
- util.ml：局部 ref 密集——L63-68、L79-91（parts/start）、L98（i）、L135-149 与 L162-183（parts/depth/in_q/esc/start，含 L167/L193 `a/b = ref` 游标）；均为函数局部，移植为局部 `let mut`。无全局可变。
- capability.ml：无 ref/mutable/Buffer，纯常量+真值表（mask_immutable/owns_children 为语义位）。
- sa_types.ml：无任何可变点，纯类型/标签映射。

## GC root 点清单
- 本线程 6 文件内：**无 GC root**（无全局 ref/Hashtbl/Array 持有堆指针；layout/util/trap 的 ref/Buffer 均为局部短命累积，不跨 safepoint 持有 SA 堆指针）。
- 真正 root/safepoint 在大文件（线程3/6）：emit_asm 明言无 GC root scanner（L500），靠 safepoint flush（call/alloc，L569）+ pin dirty/stale 表（L4579 ctx 的 dirty_pins/stale_pins Hashtbl、const_labels ref）；alloc root 集合 L4123-4132、arena roots 排除 L4102；OCaml 侧 nursery/marking 交互 L1620-1727（modify/alloc_st 不产生需 root 的中间值，L1720-1721）。interp 侧 `heap_blocks` Hashtbl（L448/L619/L13929）是解释器堆块登记表，等价 root/存活集，free 经 sa_mem_free/Release 移除。

## 未做
未编译、未运行、未生成真 `.rti`、未抄 emit_asm/interp runtime 段（线程3/6）、未改源仓。

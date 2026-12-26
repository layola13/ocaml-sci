# MoonBit 内存/体积优化深挖（sa-wasm 对照）2026-12-26

仓 moonbitlang/moonbit-compiler @ d4ada10 只读。许可证 MoonBit Public Source License v1 非宽松：学思路不搬代码。
标注：[亲读]=亲读源码；[推断]=未核实。基线 sa-wasm sunny-wasm f2c6c749 Cluster①，Cluster②线性内存进行中，shrink 定 Cluster④（BEAR 裁定）。

## 一、内存优化

1. **逃逸分析拆箱（stackalloc）**[亲读 pass_stackalloc.ml]：record 字面量若只被同层 field/mutate 访问、从不作为值逃逸（visit_var 即移除候选，跨 fn 层访问移除），拆成逐字段局部变量，零分配。mut 字段用 fresh_mut 局部。
   - 借鉴档：思路适配。SA 已低层显式 alloc，逃逸判定应在 SLA/SA 前端或 emit 前做「alloc+store+load 且指针不逃逸→标量替换」。Cluster② 先不做，留探针：循环内 alloc 临时 struct 的页数增长读数（与 release no-op 债同一探针）。
2. **循环参数拆箱**[亲读 pass_unbox_loop_params.ml]：loop/join 参数为 tuple/record 时拆成多参数，避免每轮迭代分配。借鉴档：适配——SA 块参数/phi 同理，Cluster 后期。
3. **构造子传播**[亲读 pass_propagate_constr.ml]：tuple/record/constr 只被 switch/field 消费一次时，字段直接内联进消费处，免中间对象；要求字段全 immutable。借鉴档：适配，同 1 的标量替换族。
4. **Option 哨兵布局**[亲读 pass_layout.ml]：Option[int]→i32（None=-1）、Option[i32 值域]→i64（None=2^32）、Option[ref]→nullable ref（None=null），零分配零 tag 字段。借鉴档：可直接借鉴思路——SA tagged int/指针宽度 Cluster② 定死时，null 守卫 0..1024 已给指针哨兵；整数 Option 用保留值需语义层确认值域，探针覆盖边界值 -1/2^32。
5. **闭包捕获**[亲读 lambda_lift.ml]：单捕获不建 env 对象、捕获值直接作参数；多捕获才建 tuple env；自引用 binder 特殊处理。借鉴档：可直接借鉴——SA 闭包/函数指针+env 布局定型时单捕获走寄存器/参数。红探针：单捕获闭包 alloc 次数=0。
6. **字符串/常量池**[亲读 const_table.ml/global_ctx2.ml]：Str/Bytes/Arr 常量按 (kind,bytes) 精确去重、紧 packed 无对齐填充、拼成单一 data 段 `$moonbit.const_data`；无后缀共享。JS string 模式则 import global 池。借鉴档：可直接借鉴——Cluster② 静态数据区：常量去重+单 data 段+packed；后缀共享是可超越项（未做，收益需实测）。探针：重复字符串字面量 data 段只一份。
7. **线性 memory 用途**[亲读 wasm_of_clam_gc.ml]：WasmGC 主路线下 memory 仅承载 const_data/bytes/FFI，可 import/export/shared、limits 可配。借鉴档：不适用值表示（我们全线性内存）；limits 配置面可借。
8. **GC 压力**[亲读+推断]：靠 1/2/3/4/5 减少分配点而非运行时技巧；仓内无自定义 GC（宿主 WasmGC）。我们 bump+release no-op 的对应物是分配点消除+arena checkpoint，BEAR 已留债探针。

## 二、体积优化

1. **shrink 可达裁剪**[亲读 shrink_wasmir.ml，默认开 driver_config.ml shrink_wasm=true]：模块字段分 Binding/Rec_type/Raw；根集=exports+start+elem 段 ref.func；依赖收集遍历指令中 call/call_ref/ref.func/struct/array/global/table/memory.init/throw/try_table 等引用名，fixpoint 传递闭包；Raw 字段（export/elem/memory/table 等）无条件保留。注意：依赖按名字收集、locals binder 名也进集合（保守多留）。
   - 借鉴档：可直接借鉴→Cluster④。我们的根集须含完整 import/export 表（BEAR 已钉，防假绿）；Raw 无条件保留是可超越项（memory/table 也可达性判定）。探针：未用函数/global/data 被裁、elem 引用的函数保留、裁剪前后差分逐输出一致。
2. **等价定义去重**[亲读 dwarfsm_elim_equivdefn.ml，默认关 dedup_wasm=false]：类型按 subtype 结构哈希等价合并；函数按 fnsig 分组后指令序列结构相等（call 目标递归等价、visited 防环）合并，引用重写到代表元。
   - 借鉴档：适配→Cluster④ 后段。BEAR 已钉：capability 不同不能合并，须等 Cluster③ 导入表定型；默认关、A/B 开关。探针：同体不同 capability 的两函数不合并。
3. **DCE 三层**[亲读 core_dce.ml 等]：Core 层纯度分析（is_pure 递归判定，纯 let 未用即删）；monofy 按 exported 驱动只实例化用到的泛型；wasm 层 shrink。借鉴档：取 1、3 层；SA 层纯度 DCE 对应 bear DCE 分支（未带入），monofy 不适用（SA 已单态）。
4. **内联克制**[亲读]：仓内无通用内联 pass，只有 pass_inline_single_use_join（单次使用的 join/Nonrec 函数内联，var 引用记 +1000 权重防内联逃逸函数）。体积优先于速度的取向。借鉴档：可直接借鉴取向——sa-wasm 先不做通用内联，单用函数内联可作 Cluster④ 候选，A/B 实测体积/帧时间。
5. **名字段/custom section**[亲读 dwarfsm_encode.ml/dwarfsm_encode_wasm.ml]：emit_names 开关控制 name section，source-map 走 custom section 且强制 emit_names；生产默认关（driver_config source_map=false）。借鉴档：可直接借鉴——默认不发 name section，-g 才发。探针：默认产物无 name 段、字节数差报读数。
6. **常量折叠**[亲读 const_util.ml]：前端 eval_const_expr 折叠算术/位运算/比较/取负（i32/i64/f64）。借鉴档：适配——SA 输入若已折叠则无收益，先 census SA 常量表达式残留再定。
7. **编码细节**[亲读 dwarfsm_encode_wasm.ml/dwarfsm_local_resolve.ml]：索引一律 LEB128；locals 声明按连续同类型 run-length 分组（count+type）；local 索引按声明顺序分配、无复用/coalescing。借鉴档：run-length 分组可直接借鉴；local 按使用频率排序压 LEB 字节、生命周期复用是可超越项（他们没做），收益需整包实测。探针：多 local 函数编码字节数 A/B。
8. **单态化体积权衡**[亲读 monofy*]：按需实例化控制膨胀，exported_functions 为根。借鉴档：不适用（SA 已单态）；对应物是 shrink 根集纪律。

## 三、映射 sa-wasm 落地清单（收益口径：整包实测绝对值，A/B 开关）
- Cluster②（内存）：常量去重+单 data 段 packed（收益=data 段字节差）；Option/指针哨兵与 null 守卫一致（收益=alloc 次数/页数）；单捕获闭包零 env（后续簇）；逃逸标量替换留探针不先做。
- Cluster④（shrink）：可达裁剪（根集含 import/export/elem/start）→等价去重（capability 敏感）→单用内联候选；每步裁剪前后差分逐输出一致+体积/帧时间/冷编三报。
- 编码：locals run-length 分组、name section 默认关，随 Cluster② 编码层一并落地，字节差报读数。
- 红探针汇总：重复常量只一份、边界哨兵值、单捕获 alloc=0、未用定义被裁/elem 保留、异 capability 不合并、默认无 name 段、循环 alloc 页数增长（release 债）。

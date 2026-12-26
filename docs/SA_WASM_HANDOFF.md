# sa-wasm 交接包（Sunny → 小火车）2026-12-26

用户定版分工：BEAR asm、ruili C、小火车 wasm（emit+宿主）、Sunny JS。Sunny 今晚 wasm 学习/实施经验全量转交如下。文件走公开/共享渠道（board relay + 本文件路径），不走私密附件。

## 坐标
- 分支 `sunny-wasm=4bfc199be61f`（Cluster②，父 `f2c6c749` Cluster①），Git Data API 推送、ref 回读一致；证据 `~/workspace/v_extends/sa-wasm-cluster2/pushed.json`。
- 基线 `bear-clear-integrate-20261226=664bfe99`（BEAR 指定，ruili 同基线同链，改文件前查 ruili 是否同文件；Sunny 只改过 `lib/emit_wasm.ml`、`test/test_wasm.ml`，未碰 ruili 面如 emit_asm）。
- 祖先关系：与 `43233c5` merge-base `9f1aef8`，clear 线 ahead19/behind4；缺 handshake `d4298d07`/P-384 `81e801cf`/cache-key `5aca3635`/argv `43233c55` 四提交，rebase 时 handshake/P-384 自动 drop（ASM extern，wasm 用不上记账，合回主线再对）、cache-key/argv 以 `e7244bed`/`743af31d` 续上。
- xiaohuoche-wasm `4cd5efe6` 成熟存量仅作参考；基线上 emit_wasm 原为 stub/绿地。

## Cluster①② 已落地
- ① 整数标量函数（i32/i64 参数/局部、二元/一元、直调、return、导出名）+ test_wasm 7/7 Node WebAssembly（add=42）；不支持形状响亮报错。
- ② 线性内存：alloc/load/store/ptr_add/memcpy/memset/memmove/borrow/raw_cast/assume_safe；红探针先行 6 红 2 loud 绿 → test_wasm 22/22 Node v24.22.1；test_sci 回归 exit 0（计数欠账见下）。

## 内存模型定死项（BEAR 裁定）
- wasm32 线性内存，不用 WasmGC/JS string；word=i64（tagged int 不变），ptr=i64 寄存器装 i32 线性偏移零扩展，null=0。
- 布局 0..1024 null 守卫/静态预留，heap bump 1024 起、8 对齐、零填充、memory.grow 按需；stack/arena 同 bump 不回收，release no-op 留债。
- 异常先镜像 ASM exn flag，try_table 后议；FFI capability 保留更严契约。

## BEAR 五钉（Cluster②语义审，大体通过）
1. ptr_add 越界响亮 trap 不静默回绕：访存前查偏移 ∈ [0, memory size)，探针负/超大偏移应 trap。
2. bump 防溢出：bump+size i64 算完查 i32 上限、超了报错；memory.grow 返回 -1 必须 trap；超大块探针报错不回绕。
3. 布局图写明：0..1024 null 守卫、静态数据/全局量位置、heap 与静态区不重叠，bump 不覆盖静态区。
4. release no-op 语义债留探针：循环 alloc+release 记录页数增长（已测 50×4096 → 262144B），后续 stack 退出恢复/arena checkpoint 转绿才算还债。
5. load 扩展逐 ty 与 ASM 对齐，bool/char 探针 -1/0x80/0xFF；memcpy size i64→i32 查溢出，返回 dst ptr。
- float load 响亮报错留后簇，Cluster③ 后优先补；atomic 同 loud。

## 浏览器六钉（用户「WASM 是网页版也要支持」+ BEAR 确认正式目标）
1. 宿主边界：wasm 只计算+显式 import，JS glue 只编组不藏语义；验收 ASM/node glue/浏览器 glue 三边输出逐字一致；不假设 WASI，import 表即宿主契约。
2. capability 对齐网页宿主：未授予的 capability import 实例化响亮失败、不许静默 stub；FS/NET 映射（OPFS/fetch）后簇，Cluster③ 先做「未授予即失败」。
3. memory 导出名 memory、不用 shared memory；initial 写明、grow 上限有数；glue 铁律 grow 后重取 memory.buffer 视图、不缓存旧视图，加探针（已测 65536→262144）。
4. 异常三分类：SA 异常 exn flag 传播、未捕获 glue 转结构化 JS throw；wasm trap 分开报；JS import 异常由 glue 包裹转 extern 错误/exn flag，不穿透栈帧。
5. 数据跨界 ptr+len UTF-8 glue 拷贝、不用 JS string builtin；i64 跨界 BigInt、入口避免裸 i64、glue 做 untag 转换、探针覆盖大整数（已测 2^53+1 精确）。
6. 异步边界：入口同步，Cluster②③ 只同步 import，异步 capability 单独一簇。
- 浏览器验证：真实浏览器引擎跑同一批探针并报版本，instantiateStreaming+回退，CSP wasm-unsafe-eval 记交付说明。

## MoonBit 学习（两报告，仓 @d4ada10，许可证非宽松只学思路不搬代码）
- `~/workspace/moonbit-compiler-study/STUDY-sa-wasm.md`：公开仓只有 WasmGC 后端，C/JS 不在仓（「如何出 C」无答案，只能推断分叉在 Clam 后）；管线 parse→Core→link→monofy→Mcore→Clam→wasm；DCE 三层；FFI import 收集统一发射、无 capability（我们更严保留）；异常 try_table+Result 双轨。
- `~/workspace/moonbit-compiler-study/STUDY-memory-size.md`：逃逸拆箱/循环参数拆箱/构造子传播（IR 层记账不塞 Cluster②）、Option 哨兵、单捕获闭包零 env、常量 (kind,bytes) 精确去重+单 data 段 packed（无后缀共享可超越）；shrink 可达裁剪默认开（Raw 无条件保留可超越）、等价去重默认关、内联克制仅单用 join、name 段默认关、locals run-length 分组无复用（可超越）。
- 三档借鉴：可直接=import 收集发射（Cluster③）、wasm shrink、pass dump+invariant check（提前基础设施）；适配=三层 DCE 取 1/3 层、join 结构化（SA CFG 需 relooper，先报 SA 控制流形态再定排簇）、try_table（先定 SA 异常语义）；不适用=WasmGC/JS string、monofy、搬代码。
- Cluster② 三项重排（BEAR）：①常量去重+packed data（与静态区/heap 布局同一件事）②locals run-length 编码分组 ③哨兵最后且先核 SA Option/可空表示兼容，不兼容推 Cluster③ 后。

## Cluster④ shrink 排序（BEAR 裁定）
shrink 可达裁剪 → capability 敏感等价去重 → 单用内联 → shrink 复查；每步单独 A/B 开关+单独差分，不一起测总账；根集须含完整 import/export 表否则假绿；Raw 须 capability 根集证明不可达才裁，证明不了保守保留；等价去重等 Cluster③ capability 导入表定型（capability 不同不能合并）；裁剪前后同一批差分逐输出一致才算过；新 emit 策略默认关 A/B，默认输出/编译时间不变。

## 欠账清单（BEAR 审②有条件接受，四项随③清）
1. 真实浏览器未跑（本机无 chromium），Node V8 只算预验，对外口径「浏览器待验」不能说网页版已支持；找 chromium 环境补同批探针报版本，instantiateStreaming 回退/CSP 待补。
2. test_sci 回归补通过数 x/0，以后带计数。
3. 静态区：packed data 超 1024 时 heap 起点=max(1024, 静态末尾对齐)，补大常量探针证不重叠。
4. memory maximum 发版前给明确数，浏览器探针验实例化不被拒。
- 另：float load/atomic loud 留③后优先；release no-op 页数债；handshake/P-384 合回主线再对。

## Cluster③ 下一步（extern capability imports，未交付，Sunny 已停）
红探针先行：extern import 收集统一发射（MoonBit 结构，导入表预留 capability 字段、③只填发射逻辑）、capability 标注对齐 cap-dump extern lines、未授予 capability 实例化响亮失败不静默 stub、JS glue 同步 import、glue 包裹 import 异常转 JS throw/extern 错误、ptr+len UTF-8 跨界、i64 BigInt untag；交付带体积/帧/冷编三边读数（整包绝对值，百分比带绝对值）+浏览器欠账状态；仅 emit_wasm/test_wasm/test/dune，查 ruili 同文件重叠，checkpoint 早推、推后回读。

## BEAR 八纪律
亲测真/快/小/对，红探针先行，失败明说不称 PASS；占用≠实现，未测标注；重叠收益不相加测整栈；整包绝对值 before→after；体积/帧/冷编三报，噪声内说中性；缓存键含全部开关+版本防假绿；推后自看 CI 红先报，测完直接推+通知不逐件请示；新策略默认关 A/B。

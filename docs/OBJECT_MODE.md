# 对象模式 / 运行时模式（分单元汇编链接）

komodo relay 63146 四点需求的落地。默认整程序模式不变；
`--object` / `--runtime` 是 opt-in 的分单元编译路径，替代
seplink 的剥前奏做法。

## 用法

```sh
# 每个单元一份 .sa，只出本单元函数与只读常量
sa build-asm unit_a.sa --object -o unit_a.s
sa build-asm unit_b.sa --object -o unit_b.s
# 运行时：一份只声明所用 builtin extern 的 .sa
sa build-asm runtime.sa --runtime -o runtime.s

as -o unit_a.o unit_a.s
as -o unit_b.o unit_b.s
as -o runtime.o runtime.s
ld -o prog unit_a.o unit_b.o runtime.o

# 批量并行 + 内容缓存（编译性能，komodo 64049）：
sa build-asm --object --jobs 4 --cache-dir .sa-cache --out-dir units/ unit_*.sa
# --timing 给每单元分段与批量汇总（hits/misses/total）
sa build-asm --timing --object --jobs 4 --cache-dir .sa-cache unit_*.sa
```

缓存键 = 依赖 manifest digest：源文件 + `@import` 闭包 +
`.sai`/`.sal` sidecar（与解析器同一 resolver 解析，依赖变化、
sidecar 新出现、解析结果变化都会换键）+ link/mode/版本/相关
环境（SA_NO_INLINE/SA_PATH/SA_STD_PATH/cwd）。含 `INCLUDE!`/
`INCLUDE_STR!`/`INCLUDE_BYTES!` 的单元仍绕过（宏展开期读文件，
不在闭包内）。命中直接拷贝 `.s`，跳过 parse/verify/emit。

运行时 `.sa` 只写 `@extern` 声明（全程序用到的 builtin 并集），
不要写函数体：运行时模式抑制用户函数与常量，并为每个声明过的
builtin 发射实现。声明了非 builtin extern 也不会生成 exit-99
桩——缺单元在链接期报 undefined symbol，响亮失败。

## 四点对照

1. **`--object` 只出函数和只读常量**：无前奏、无 `_start`、无
   exit-99 桩、无 `.data`/`.bss`。声明过的 extern 留未定义符号。
   `alloc`/`arena_alloc`（含 `_nozero` 形，前端证明存满才可用）/释放走未定义的 `sa_heap_alloc` / `sa_heap_alloc_nozero` /
   `sa_heap_free` / `sa_oom_die`，由运行时对象提供真符号
   （不响亮拒绝，堆助手成真符号）。
2. **运行时模式出全局符号**：builtin 实现、运行时状态
   （`sa_heap`、chan/sync/task 等表）、`_start` 全部 `.globl`。
   `_start` 调未定义的 `sa_f_main`，由含 `@main` 的单元提供；
   含 main 的单元不必是运行时那份。`.L*` 内部助手仍是运行时
   本地符号。动态链接的运行时加 `--link=dynamic`（dlopen 家族
   照旧）；`--object` 只支持静态，动态直接报错。
3. **调用名与定义名对齐（双别名契约，muse 78808）**：跨单元 SA
   函数在调用单元用无冒号 `@export helper(x: i64) -> i64` 声明，
   调用点与 vtable 槽都写定义标签 `sa_f_helper`；`@extern` 只留
   builtin 与真外来 C 符号，调用点写裸名。普通定义只导出
   `sa_f_<name>`，不再补裸名别名（`.set` 双别名已删，省
   symtab/strtab）；只有带体 `@export` 与 `@ffi_wrapper` 定义（有意 C 可见/C 入口）保留
   裸名别名逃生口，对象模式输出尾注 `# bare-name aliases: N`
   计数。整程序模式下未定义的无冒号 `@export` 声明生成
   `sa_f_<name>` exit-99 响亮桩。混链注意：旧前端把跨单元声明
   写成 `@extern` 的单元（裸名引用）与新定义单元链接会
   undefined 裸名响亮失败，前端须先把跨单元声明翻成无冒号
   `@export`（二期分类清单），全单元同后端版本重编。带体
   `@export` 的裸名勿与 libc 同名（`main`/`malloc`…）除非有意
   截获；其别名与另一定义标签碰撞时发射期报错点名。
4. **代码指针校验**：整程序模式保留
   `sa_task_spawn`/`sa_task_spawn_supervised` 的
   `[sa_text_begin, sa_text_end]` 范围校验（字节不变）；运行时
   模式去掉范围校验、保留空指针检查（null 仍返回状态 2），
   入口可位于任一单元对象。`sa_thr_create` 本来就没有文本
   边界校验，分单元加线程不受影响。入口是非空垃圾指针时
   行为未定义（崩溃而非状态 2）——入口是受信代码指针，
   真边界是 `assume_safe` airlock，不是地址范围。

## 注意事项

- 常量标签（`sa_const_*`、文本字面量）是单元本地符号，
  跨单元引用常量请走函数或 vtable，不要直接引用别单元的
  常量名。
- 每个 builtin 只在运行时对象里有一份实现与状态；单元对象
  声明 builtin 只产生未定义引用，不再各带私有副本。
- 整程序模式（无开关）输出与此前逐字节一致。

## 直出 .o 评估（U1 解析器已落地，编码器排后）

U1 已落地：`lib/obj_parse.ml` 行式解析器 + 指令 ADT + 形分类
（助记符+操作数种类），未知行整单元回退判定、永不部分成功；
`SA_OBJ_STATS=1` 在 `--object` 时对发射的 .s 打形直方图/回退
判定到 stderr，观察-only，不改输出与缓存键。编码器/ELF（U2）
与生产集成（U3）排在 ASM 可见性之后（用户 2026-12-18：asm
版本直接看到问题修改容易，先 asm 后直出），形口径先与 komodo
语料（327 单元、219 形、top80 覆盖 319）对齐再定编码清单。

现版 `--object` 仍出 `.s`、仍需 `as`（komodo ococ 全量 as 累计
约 120s）。评估结论：可行，路线 (a) 文本子集汇编器优先。

- object 发射面封闭：用户函数发射仅 emit_asm.ml 前约 1282 行
  模板，约 69 个字面助记符头、展开 cc/ALU 家族后约 90 种拼写；
  寄存器集限 rax/rcx/rdx/rdi/rsi/r8/r9/rsp/rbp + xmm0/xmm1；
  重定位只有 3 种：call 的 R_X86_64_PLT32（已定义函数亦然）、
  lea 常量的 R_X86_64_PC32（节符号+偏移-4）、vtable .quad 的
  R_X86_64_64。无 GOT/TLS/绝对 32。
- 路线 (a)：解析现有 .s（行式 Intel 子集）→ 汇编指令 ADT →
  两遍编码（标签 + rel8/rel32 relaxation 不动点）→ ELF 写出；
  任一行未知形则整单元回退 `as`，永不比现状差。中间 ADT 按
  路线 (b)（IR 直发结构化指令）的发射目标设计，编码器/ELF/
  差分测试可复用，解析器届时退役。路线 (b) 直接改共用发射
  路径，整程序逐字节回归风险高，暂缓。
- 范围：仅 --object + 静态；节 .text/.rodata/.data.rel.ro/
  .note.GNU-stack（复刻空 .data/.bss 利差分）；低频形（浮点/
  原子/rep/cmov/setcc 等）进 v1——回退是整单元的，一行稀有
  指令毒化整个单元。验收：语义等价差分（节/符号/重定位集合
  + objdump -dr）+ 与 as 产出 runtime 混合链接运行；逐字节
  一致只作诊断。目标单元回退率 <1%（as 耗时加权 <2%）。
- 接口：布尔开关（如 --emit-obj）与 --object 组合，自动进
  缓存键 flags 串；输出/缓存后缀参数化为 .o；回退单元不写
  缓存（避外部 as 版本入键）；--jobs 池原样复用；--timing
  加 assemble 段与 fallback 计数。
- 先补数据：komodo 语料统计（单元数/.s 总量/as 耗时构成与
  串并行/形直方图）。工具 tools/obj_corpus_stats.py 已备
  （助记符行数+单元覆盖双口径）；examples 三例实测 18 种
  助记符、mov 占约三分之一。

## 直出 .o 落地与裁定（2026-12-19）

U2 编码器/ELF 写出（lib/obj_encode.ml）与 U3 `--emit-obj`
开关（与 `--object` 组合、静态限定、回退 `as` 且不写缓存）
已落地推送。muse 裁定（relay 66463/66465）：运行时单元
永久走 `as`、不进编码器（编码器只吃 --object 干净单元）；
U2 覆盖范围按 komodo 语料 62 形收窄口径验收，超出形整单元
回退 `as` 是设计内行为；顺序上 komodo 先接 `--object`、删
finish_asm 文本手术并走 `as` 验等价，编码器不赶在前面，
U2 对干净单元验证。下一刀：komodo 干净单元语料的形覆盖/
回退率实测与编码器性能（大单单元 parse+encode 约为 `as`
1.5 倍、批量小单元靠免进程启动约快 3 倍，见提交信息）。

拒绝桶聚合（2026-12-19）：编码器拒绝结构化为
stage/bucket/why，bucket 为有界键（encode/<shape>、
parse/unknown_mnemonic/<mnem>、parse/unknown_directive/<dir>，
标识符不入桶；内部异常单列 internal 桶，验收须为 0）。
批量 --emit-obj 结束输出汇总行 attempted/direct/fallback、
fallback_unit_rate（单元口径）与 fallback_byte_rate（.s
字节口径，as 工作量代理）及按计数降序的 reject 桶表；
分母只算实际尝试单元，缓存命中单列 cache_hits 不入分母。
fork 池子进程经 pipe 回传 outcome，子进程无回传计 internal。
--runtime --emit-obj 入口硬拒（exit 2），do_build_asm_one
内亦断言 object-only。

## build-sla 整机冷编路径（2026-12-24）

`sa build-sla` 把 SLA 前端接进生产二进制（bin 链 sla 库）：
单进程内 SLA -> SA（内存）-> parse/verify -> object 发射 ->
`--emit-obj` 直出 .o，SA 文本与 .s 文本都不落盘。此前冷编
只能走测试二进制 `--dump-sa` 逐文件出 SA 文本、再
`build-asm --object --emit-obj` 批量消费 .sa，两段进程
启动 + SA 落盘（2026-12-24 pilot：15 个大 crate SA 57MB、
.s 434MB）全是整机冷编的固定开销。

```sh
# 单文件
sa build-sla --cold --object --emit-obj -o unit.o unit.sla
# 批量（fork 池，扁平 --out-dir，重名输出响亮拒绝）
sa build-sla --cold --object --emit-obj --jobs 4 --out-dir units/ crates/*/src/*.sla
# 整机驱动（274 crate entry 单元，大单元优先调度）
tools/coldbuild_ococc.sh <ococ-sla-dir> <fresh-out-dir> [jobs]
```

口径与守卫：**默认冷**（AH，2026-12-24）——环境未设
`SLA_DEFCACHE` 时 build-sla 自动关 definition cache
（带 @import 的 crate 上 defcache 不 mint 且 pilot A/B
实测前端 +75%，冷编不该付）；环境显式设值则尊重，
`--cold`/`--defcache` 强制关/开（二者同给报错）。
批量调度默认**大单元优先**（输入字节降序，LPT 防尾巴；
`--no-sort` 恢复 argv 序，build-asm 批量同），默认
`--jobs` = 核数封顶 4（pilot：emit-obj jobs4 最优、
超核数纯争抢；单单元峰值 RSS 约 2.3GiB 亦封顶理由）。`--emit-obj` 仍须 `--object`、
静态限定、回退 `as` 且汇总 direct/fallback/拒绝桶，
与 build-asm 同合同。无 `--runtime`（运行时单元是 .sa
extern 声明，走 build-asm）、无 `--cache-dir`（内容缓存
是 build-asm 的事）。批量结束恒打一行汇总
`[build-sla] files= jobs= direct= fallback= failures=
sa_bytes= asm_bytes= out_bytes= total=`，`--timing` 另给
每单元 frontend/parse_verify/emit_asm/write 分段。

整机实测（2026-12-24，htch-runtime 4 核、并发争抢口径，
ococ-20261219 语料树 274 crate entry）：`--jobs 4` 冷编
274/274 direct、fallback 0、failures 0，墙钟 252.9s，
.o 合计 548MB（SA 文本 331MB、asm 文本 2.27GB 均只在
内存流过）。带 `--timing` 的同口径跑（272/274，另 2 个
当时被字面量 String move 误杀、已修）分段合计
frontend 329s / parse_verify 126s / emit_asm 324s /
encode+write 270s（逐单元墙钟合计，含 4 路争抢）：
没有单一段能单独把整机带进 99s，前端、发射、编码
三段都要砍。落地同时修了 ea3 前端对整机语料的三处
误杀：显式 `Str { ptr, len }` 构造被当 frame-local
view、owned 构造器 call 的参数 origin 保守转移
（新增 return-view 摘要 fixpoint）、字面量绑定的
String 被 move 检查消费。

## crate 符号 mangling（BL，2026-12-24）

多 crate 分单元链接时，同名普通定义（各 crate 自己的
`helper`、同名类型的 `__sla_m_<Type>_<method>`、生成的
`__sla_deepcopy_<Type>` 等助手）此前都导出同一符号
`sa_f_<name>` + 裸名别名：强符号普通 `ld` 直接
multiple definition，weak 链接则静默取第一份、调用落到
别 crate 的实现（AZ 碰撞审计 487 个不同体同名上限）。

真修：`build-sla --object` 的每个 crate 单元自带命名空间，
普通定义只导出 `sa_f_<len><crate>_<name>`（长度前缀使
crate/name 边界无歧义），单元内引用（直接 call、vtable
槽）用同一标签，**不导出裸名别名**。命名空间由入口路径
派生：`crates/<name>/...` 取 `<name>`，否则取文件 stem，
再加规范绝对路径的 8 位十六进制摘要（同名 crate/同 stem
不同目录仍互异）；`--crate NAME`（单单元）可显式指定，
批量模式拒绝（各单元按路径派生）。SA 单元可用
`build-asm --object --crate NAME` 同样 mangling；不带
`--crate` 的 SA `--object` 保持旧裸名别名 ABI 逐字节不变，
整程序/runtime 模式符号不变（`--crate` 在非 object 模式
响亮拒绝）。

不 mangling 的 ABI 面：`main`（runtime `_start` 调
`sa_f_main`）、SA `@export` 定义（SLA `extern` 定义与
`@no_mangle` 定义，见 SLA_FRONTEND BL 段）、FFI wrapper、
GPU kernel——仍导出 `sa_f_<name>` + 裸名别名。跨 crate
调用走 `@import` 闭包（定义随单元进来、按本单元命名空间
绑定）或 `@export` 裸名；只声明 `@extern` 原型却不 import
定义方的普通函数，链接期 undefined symbol 响亮失败，
不再静默错绑。两个 crate 显式导出同名 `@export` 仍是
multiple definition 响亮冲突（用户 ABI 冲突，非静默）。
## framed 后端对接（B 路，2026-12-26）

`sla build --framed [--framed-backend EXE]`（opt-in，默认关；
后端亦可由 `SLA_FRAMED_BACKEND` 指定，不猜路径）：前端逐
unit 编 SA（内存），以帧
`SAUNIT1 <sa_version> <crate_len> <name_len> <src_len>` +
`<crate><name><src>` 管道喂 BEAR framed 后端
（`build-obj-stdin --framed -o -`），回帧
`SAOBJ1 <sa_version> <crate_len> <name_len> <obj_len> <fallback>`
逐 unit 核版本/crate/name，不符响亮拒绝不消费。适用
`--emit obj`（任意 unit 数）与多 unit exe（runtime 单元仍
进程内合成）；单 unit exe、`--emit sa/asm`、`--debug` 拒绝。

B 路定版：crate 字段放**前端派生好的 namespace 本身**
（与 `build-sla --object` 同一 `crate_namespace_of_path`
派生，如 `alpha_146fb623`），后端**原样用作 namespace、
不再 hash/转义**，符号形 `sa_f_<len><namespace>_<name>`
与进程内 object 路径逐字一致；weak/main/@export 等保留
规则亦须与进程内一致，字节等价门以此为准。后端
verbatim 分支合入并过等价门前，framed 保持 opt-in、
进程内为默认。`sla build --emit obj` 进程内路径同批对齐：
object unit 按路径派生 namespace mangling（此前裸名），
与 `build-sla --object` 一致。

## 整机链接（AZ，2026-12-24）

274 crate 冷编出 .o 后整机链接此前未证，两个缺口：

1. **闭包重复定义**：SLA 单元文本 @import 依赖闭包，每个
   crate .o 都带一份共享函数（如 str_util 的函数出现在
   每个导入它的 crate 里），强符号下 `ld` 全是 multiple
   definition。修法：`--object` 模式函数符号（`sa_f_*` 与
   裸名别名）改 **weak**（`.weak`，直出 .o 编码器同步
   STB_WEAK 且对 weak 定义的引用走符号重定位而非节符号，
   否则链接器无法换入胜出副本）。链接器保留第一份 weak
   副本，强定义（runtime 对象/专职单元）仍胜出；真缺单元
   时引用仍是强未定义，照旧响亮失败。代价：同名不同体
   不再链接报错、静默取第一份——crate 函数名必须保持
   语料内唯一（前缀约定）。整程序/runtime 模式符号不变。
2. **runtime 单元靠手写**：runtime.sa 要逐个声明全程序
   用到的 builtin，274 crate 无人维护得起，漏一个到 ld
   才爆 undefined。新增 `sa emit-runtime <unit.o>...
   [-o runtime.s] [--link=static|dynamic]`：读各单元 ELF
   符号表，未定义并集减去任一单元已定义（含 weak 闭包
   副本）与 `sa_f_main`，按 builtin 名集分流——builtin
   生成 @extern 声明并以 Runtime 模式发射，非 builtin
   逐个报 stderr 并留给 ld 响亮失败。声明签名是哑签名
   （实现选择只按名门控），两个例外已处理：`mmap` 用真
   6 参声明（≤2 参会选 demo compat-page 形）、不声明
   main（`_start` 调 `sa_f_main` 并以其 eax 退出）。

整机驱动 `tools/wholink_ococc.sh <ococ-sla-dir> <work-dir>
[jobs] [sa-exe]`：冷编 274 单元 → emit-runtime → as
runtime → 编冒烟入口（str_util+json 的 fn main）→ 普通
`ld`（无 --allow-multiple-definition）链全部 crate .o +
冒烟 + runtime → 运行冒烟须打印 `az-wholink-ok` 且退出
0。注意弱副本不做 COMDAT 去重：每份闭包副本的 .text
都进二进制，整机体积远大于单闭包程序；去重（函数级
group section）是后续体积工作，不在本线。
## 出口链一致性（2026-12-21 二进制审计）

后端只产 .s/.o，不调 ld、不 strip；最终链接在打包脚本。
三条路的加固分工：

- GNU-stack note：object/runtime/whole（含 whole 静态）
  发射层无条件发，plain ld 即得 PT_GNU_STACK RW。此前
  whole 静态漏发，sqrequest 链出 RWE 可执行栈，已补。
- RELRO/BuildID 是链接参数：打包 ld 加
  `-z relro -z now --build-id=sha1`。object/runtime 的
  vtable 在 .data.rel.ro，RELRO 段由此成形；whole 静态
  vtable 在 .rodata（绝对地址、无重定位需求），本就只读。
- PIE：whole dynamic 路现成（ld -pie + libc）；静态
  EXEC 无 ASLR，static-pie 自重定位未做，单独立项。
- strip 与源码路径抹除在打包/前端：符号表 strip 回收，
  路径字符串是 SA 常量，后端改写等于改语义，前端做
  路径映射。

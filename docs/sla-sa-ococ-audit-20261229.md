# SLA / Rattle / bob 现状与问题审核文档（2026-12-30 最新版）

> 用途：交专家独立审核并帮忙修复，主线只讲 SLA 编译器、Rattle 兼容与 bob 验证场。时点：2026-12-30 16:23 CST 更新（主线现头 b492589 epoch99，GHA 52704455615 全绿；bob 默认阈值 compile+run 通、--help 0.013s，见 §2.4/§2.5。上一版 epoch94 口径已作废：toml 兼容、数值一致性、专家摘取链、原版 STD 对照均已推进，勿按旧题投入；底稿 2026-12-29）。语法问题盘点见 §5.1，请专家按优先级帮忙。
> 作者口径：小猫（SLA 编译器负责人）。远程头据 2026-12-30 上午至中午各批推后回读与 GHA 结果登记（见 §0/§2.4），专家开工前请先现核 xiaomao-sla 现头，若已越过 b492589 以现头为准。
> 约束（用户定版）：不动 SA 编译器、SLA 生成的 SA 文本自由；`&mut` 返回 native 冻结，2026-12-30 09:12 CST 裁定仅 `@rattle_compat` 兼容层、&mut 返回源自 `&mut self` receiver 时 warning 降级放行；bob 源码零改动；不查 Rattle 证明；全量测试走 GitHub Actions（GHA），本地小批量/子集/二分；正确性优先于速度；原版 Zig SLA 有的功能都要做、**SAB 不做**、以 SLA 语言文档为准。
> 对接面一句：SLA 前端 lowering 生成 SA 文本交 SA 后端出原生/C/wasm，SA/OCOC 不在本文件范围。

## 0. 现头总表（2026-12-30 16:23 CST）

| 线 | 仓库 | 分支 | 现头 | 说明 |
|---|---|---|---|---|
| SLA 主线 | layola13/ocaml-sci | `xiaomao-sla` | `b492589` | **epoch99，GHA 52704455615 全绿**。链：…97fe160 epoch94 → a1d3201 epoch95 Rattle toml/Bazel 工程兼容 → d91f7a8 epoch96 专家 packed 三批摘取 → af5d528 epoch97 数值一致性 → epoch98 数值偏差六项 → b63f223 epoch99 专家证明两笔摘取 → b492589 GHA 修绿。bob 零改动、SA 未动、渲染正确性未证（§2.4/§2.5）；数值残余补齐批（i128 打印等）在跑 |
| bear 后端线 | layola13/ocaml-sci | `bear-ocaml-asm` | `4247e58` | 2026-12-30 下午现核已越过 6f7c052（ruili emit_c + WASM 基线时点 BEAR 报 test_wasm 302/0、test_sla 1259/0、test_sci 937/0，CI 唯一红 tls flake）；下次同步以现头 4247e58 为 pin 并核小堆 b20ac7f 是否已合入去重 |
| GPT 修复线 | layola13/ocaml-sci | `gpt-sla-rattle-audit-fix-20261229` | `abd2a11` | 5 笔 epoch84，4 批修复+34 回归，已合主线 24cff91 epoch85 |
| 小堆修复线 | layola13/ocaml-sci | `bear-heap-probe-20261229` | `b20ac7f` | BEAR 临时分支；我方已 cherry-pick 合主线 a235d89 epoch81；**未合入 bear 主线**，下次同步 bear 现头时注意去重 |
| SLA/Rattle 修复线 | layola13/ocaml-sci | `cloudshell-sla-fix` | `9cd522a` | gcp1 修复分支；四批+后续3批（8561c3d/c0da83b/9cd522a）已合主线 epoch80 |
| SLA 审计线 | layola13/ocaml-sci | `instaboxmain-sla-audit-20261229` | `4788a2c` | 第一节 CI/docs 已 cherry-pick 合入主线 fed6718，GHA 全绿 |
| slabob 上游基线 | layola13/slabob | `main` | `68960398` | = bndrwe/bob 上游头，bob 零改动 |
| slabob 移植线 | layola13/slabob | `xiaomao-slabob` | `8723312` | FEED_LOG 至第八轮 C 线；与 demos 分支历史分叉（见 S-9） |
| RattleDemos | layola13/slabob | `xiaomao-rattle-demos-20261229` | `e3b26d1` | `RattleDemos/` 97 demo 索引 README 在此分支 |

## 0.1 仓库与编译器获取地址（专家复现入口）

- **SLA 编译器源码**：https://github.com/layola13/ocaml-sci ，分支 `xiaomao-sla`（现头 b492589 epoch99）。**无公开二进制 release**，须源码构建：OCaml 4.14.1 / dune 3.14.0（apt 口径），仓内 `dune build bin/main.exe`（内存紧时 `-j 1`）。`sla build` 定版：工程 `config.toml` + 单文件 `.sla`，SA/asm 全内存，`--debug` 不 strip 仍内存，只有 `--dump-sa` 写 `.sa` 文件；bob 直喂形如 `main.exe build bob/src/main.rt -o <out>`（epoch88 起默认 fn-size 阈值即通，不再需要 `--fn-size-error` 放宽，见 §2.4）。增量缓存带版本号（升级/降级失效）。
- **原版 Zig SLA（语义对照）**：https://github.com/layola13/sa_plugin_sla ，只读审计头 `0679f0f`；语义全抄、自己实现，SAB 除外。
- **bob 验证场**：上游 https://github.com/bndrwe/bob （MIT，head `68960398`）；fork https://github.com/layola13/slabob （`main`=68960398 上游基线、`xiaomao-slabob`=8723312 移植线、`xiaomao-rattle-demos-20261229`=e3b26d1 demos 线）。
- **Rattle 预编译 oracle**：https://github.com/Abreto/rattle-prebuilt/releases/tag/build-3237c1496 ，SHA256=`f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`。⚠️ research preview 未安全审计，只喂可信输入、隔离运行。用法一律带证明关闭：`rattle build NAME=ROOT --crate-name NAME --output FILE --unproved`，小测试差分。**STD 口径（2026-12-30 14:32–14:36 CST 用户更新定版）**：允许下载并编译原版 STD，一律 `--unproved` 无证明模式，用户令「禁止查证明」不变；STD 来源为上游 anthropics/rattle @ `3237c1496`（与 Abreto 预编译 build-3237c1496 同一提交对应），仓外只读使用、不入仓。此前「不拉上游 rattle 源码树 stdlib」旧口径作废。带 STD 后 oracle 可差分 Vec/Option/String 等此前盲区（B-2 相应收窄，覆盖实测以最新报告为准）。

## 1. SLA 编译器是什么

OCaml 实现的 SLA 语言前端：解析 SLA/Rattle 兼容语法 → 所有权/借用检查 → lowering 生成 SA 文本。SLA `let` 默认可变（示例勿写 `let mut`）；Rattle 兼容模式 `@rattle_compat;` 内建映射 bob `let mut`=SLA `let`、bob `let`=SLA `const`。兼容降级/证明省略处发显式 warning 带 file:line，默认开、`--quiet` 关。`&mut` 只在 SLA 前端、不进 SA；只作参数不逃逸，禁直接/间接返回（含 struct/泛型/容器包装），无法证明直接拒绝不静默降级；只读借用返回源自 receiver 同寿命放行（生命周期省略，2026-12-27 批准）；&mut 返回 native 冻结至下一版本，兼容层 self 来源降级为 2026-12-30 新裁定且已落地合入 epoch86（§2.2、S-2）。

原版对齐：layola13/sa_plugin_sla 语义全抄、自己实现；第九轮已落 supertrait/derive(ord)/union、imported macro/运算符优先级/supervised trap、collect/Bytes/GrowVec/std wrap 核证/shader cap 门。

冷编译：GHA 口径 274 冷编 **61.586s ≤99s 达标**（jobs4，run 51974040138，方差约 1.6x）；旧本地最佳 114.503s，本地同口径未实测——MemAvailable 长期约 0.4–2.0GB（2026-12-30 晨约 0.47GB、合入时约 1.9–2.1GB，间歇曾过 4GB 又回落），重构建门 4GB 多数时点未达，两口径不混比。cold38 只读预检已到 batch64、候选登记到 134（batch1–6 入仓 `docs/cold38-rebaseline-checklist-20261229.md`，其余仓外 `hidden_files/cold38-batch{7..64}-*/`），38e 定版 C 方案（单遍+重复检测回退旧两遍末位胜出，无条件字节等价）；2026-12-30 11:54 CST 内存约 5.14GB 过 4GB 门、R0 preflight 完成，下一步 baseline 与探针 114–134，**五刀构建未完成**，开建前须现核内存仍 ≥4GB。

framed 多 unit：274/274 rc0 fallback0，前端 `sla build --framed` opt-in（a7890db7 epoch30）；保留规则（__sla_*/ocaml_*）与字节等价未闭，保持 opt-in 默认关；BEAR shape 基线已同步到 3b44875 epoch91 并记账（epoch92–94 尚未同步）；invoke cap/SIMD 现头原文仍欠 BEAR 交付，须按 epoch91+ 现头提取（outlining 新增 SIMD helper，勿按 epoch85 旧形）；bear-ocaml-asm 4247e58 尚未合入小猫主线，合并时小堆修复去重。

## 2. Rattle 与 bob 验证场

- **Rattle 是什么**：Rust 形语法、带形式证明面（ensures/requires/ghost/total 等）的语言。bob = bndrwe/bob（MIT，Rattle 写的 3D 建模/渲染引擎，src 约 35,667 行 .rt + 304 个 .pipe，27 模块，fn 1550、let 7168 其中 let mut 2119、pub 912、use 207、Vec 1133、Option/Result/? 145+）。与 SLA 骨架基本一样（相似度报告 slabob `docs/SIMILARITY.md`），差异主要在：bob let 默认不可变（SLA 默认可变，兼容映射内建）、属性密度高（inline(never) 976、derive(Drop) 约 76）、证明标记遍布、&mut 返回仅约 10 处。
- **为什么拿 bob 做验证场**：真实大工程压语法/语义面，比自造 demo 更能暴露组合形缺口。验收只到编译通过+能运行，不卡渲染字节等价，不查证明，证明面只解析+warning 降级、绝不静默吞。bob 源码零改动，修编译器。
- **速度对照**（2026-12-28 fib(32) 同机中位，内存紧噪声大）：编译 Rattle 约 13ms vs SLA 约 55ms cold（Rattle 快约 4 倍）；运行约 22ms vs 29ms 同档；产物 63,376B vs 32,864B。测速必报二进制日期+DCE/缓存开关，不混比。

### 2.1 RattleDemos 拆验：99 exit42 + 2 预期拒

用户令拆 bob 语法逐个验：全扫 **99 exit42 + 2 预期拒**（54 `&mut` 返回冻结、59 shader 无 cap 响亮拒），0 fail（epoch93–94 修通 100–103 后口径）。链：59 个 49 通 9 缺口 → 9 缺口全修（epoch71）→ 扩 37 个组合形（epoch72–73）→ 残余 7 fail 全修（epoch74）。覆盖面含属性/derive、let 映射、ghost/ensures（warning 降级）、never、if-let/let-else/while-let、macro_rules!/imported macro、tuple struct、generic/supertrait、dyn Fn/Box<dyn Fn>/Vec<dyn Fn>、io/fs（含 fs::read/write）、SIMD/u128 长除/atomic/Mutex（warning）、union、collect/Bytes/GrowVec、shader cap 门等。索引：slabob demos 分支 `RattleDemos/README.md`。RattleDemos 编号至 103，100–103 已于 epoch93–94 全修通 exit42（方法实参 dyn/impl coerce、impl Trait return、rchunks/windows for-head、get_mut(range) packed 写回）。

### 2.2 bob 整程序：compile+run 冒烟已通并合入 epoch86（历史口径，现头见 §2.4）

- **结果（2026-12-30）**：bob 整程序 **compile 通过、run 冒烟通**，已合入主线 **`fcd41b0` epoch86**（父 d0d9c08 epoch85），其后 GHA 修复四轮至现头 **`7106e92`**；GHA 首跑 52665102964 红（diagnostic 1 + test_sla computed-string 10 败），四轮修复（computed-string buf 所有权、Rc<String> &str 门、compat let adopt+scope 释放、remove/pop borrow binder、adopted tombstone）后 **GHA 52670389390 仍红 3 例**（S-11），bob 冒烟每轮复跑保持通（warning2452，--help/spec/version/spec cli exit0）。口径如实：compile 用 `--fn-size-error 100000` 放宽既有构建选项（默认阈值 5000 仍卡 cli__tell 6564 / export__glb 20859 / export__material 11751，前端 put!/cat! 内联展开过大，当时 **fn-size outlining 未做**，已于 epoch87–88 完成、默认阈值现通，见 §2.4）；warning **2452**，fallback=1（fsin 汇编 fallback），产物 11,403,912B（合入树复跑口径）；run `--help`/无参 exit0 636B usage、`spec` exit0 3368B、`version` exit0 40B（`bob 1.3.2` + URL，尾多一空行）、`spec cli` exit0 3745B。bob 源码零改动、SA 编译器不动、不查证明；**不证明渲染输出正确**，.pipe 304 个未纳入编译面。
- **路径**：parse 27/27；首错 `main.rt:278`（拼接位置）→ `render.rt:3741` → `rig.rt:168`（warning 2362）→ 用户 2026-12-30 09:12 CST 裁定兼容降级 → 逐墙 19 堵（rig450 Arc<Vec> len、text50/502/625、unwrap287 元组布局、uv268、render501 &mut 切片重借、math456 take void、SA ptr_add/load &SLA_STR、UseAfterMove/PhiStateConflict/IDX_MISS/MemoryLeak 等）→ compile exit0 → run OOM/segfault 链修复 → 冒烟通。
- **&mut 兼容降级已落地**：`mut_return_sourced_from_self`（每个返回值含嵌套块须源自 self，闭包内不扫）+ compat/&mut self/Mut_ref 来源证明门 + warning 带 file:line（rig.rt:168:5 一条，文案明示 native 仍冻结、exclusivity 未证明）；trait 普通方法门放行、dyn 声明门保持冻结；泛型方法门 compat+Self_mut+来源证明、泛型自由函数拒绝。探针五面：compat self 放行+warning exit42、explicit return 放行 exit42、native 同形冻结拒绝、compat 参数来源拒绝、compat 方法参数来源拒绝（合入树复跑全对）。
- **run 根因择要（均 lib/sla）**：32GiB OOM 三层——Vec<i32> slice repack 双重 stride、span 切片双重 pair load、packed slice copy 每字节泄漏（登记+调用后释放）；computed string 栈累积 segfault（heap alloc+语句后释放）；block String 结果槽静态 maxlen 过期溢出；Piece &str dispatch 误选 &String 自递归；&mut 写回被嵌套调用 drain 吃掉（pending_writeback_floors，inflate 距离 extra bits 丢失）；unsafe 块 String 赋值未 loop-carried；char literal dispatch 误选 u32（'\n' 打印 decimal 10）。探针含 inflate 与 python zlib 同字节、bits_exact_extra、mut_writeback_argcall 等。
- **合入与合并期修复**：直喂树（基 c41e562 epoch79，脏 8 文件 +7381/-403）经用户 2026-12-30 10:34 CST 精确放行 rebase 到 d0d9c08，冲突 5 处（lower 2/mono 3）保主线 u128/named-reference/borrow-receiver 修复；epoch 79→86。合并期子集回归抓出并修 4 处 feed 回归：Vec.push 臂 guard 绑整个 alternatives 致 native push 全拒、u128 typed 实参诊断、显式 `&mut Box<String>` 对 &str 误放行、`&Box<dyn Fn>` iter binder invoke 少 load slot 段错误。合入验证：slafix 回归 **85/85**、RattleDemos **95 exit42 + 2 预期拒**、mutret 五面、bob 冒烟复跑（上）。
- **残余风险（如实，epoch86 时点）**：packed slice copy 在 callee 返回借用 slice 参数时释放悬垂（ret_borrow_origin 未接入 lower_arg/dyn 调用点）；Vec→slice 打包与 String concat O(n²)（string_push_grow 15s 超时）；char 变量（非 literal）dispatch 与 u32 不可区分；version 尾多空行；Mutex 串行无真锁、generic empty 不真清空、Vec::new prim 期望默认 u64、float op_add Real 单字段假设、array map 非 prim 所有权、split_at_mut 解构后半 len、String clear len 读回等既有风险未扩大。

### 2.3 batch33–62 bob 覆盖分流（仓外清单，只读分诊、未构建验证）

候选登记到 **134**（batch63–64 续增；batch57–62 新增 Sep/Quoted 读尾、Real/V3 续、Rng 双引擎、Motion、Stack BVH 等，清单 `hidden_files/cold38-batch{57..62}-20261230/`）。择要：mem take/swap/replace 高频、unsafe/async/HashMap/原始指针/net 全 0、derive(Drop) 76 处、macro_rules 16 处；iter 229/collect 仅 2、any/all/find 短路 99；as 转换 713（as usize 517）、wrapping_ 153、format!/println! 全 0（自建 w! 661+cat! 65）；match 264/if-let 179、enum 7 个全硬形（借用载荷 enum 候选）；trait 18 无 supertrait、impl 140、dyn 6 全 &dyn Fn；Vec 独大、HashMap/BTreeMap 0、as_bytes 视图真墙；from_utf8 失败形三类；as_str().span() 子切片链 13 处；words!113/cat!67/put!257 三宏同骨架靠 Piece by-value trait 18 实现逐段 put_to（put! 最大须同批）；free! 334 处 empty+forget 两步不可降级（同族 discard/let_go/renew/replace_by、into_bytes 3 处并入）；w! 661 处 ≤16B ASCII 打 u128、t! 48 处 >16B 两级 const+S.1 依赖数组长+first<const N>+Tight(&B) static 提升四件缺一不可、m! 251 处 const 子串查 packed::MESSAGES 首匹配查无编译期拒；cat!/words! 零参/尾逗号 bob 0 用例但宏定义允许必须收；matches! 34 处（或模式 17、守卫 3），不移动 scrutinee、const 名模式不得当绑定恒真；Fixed 25 处/Jf 18 处，非有限三政策不可统一（Jf 写 0、Jn 写 null、Fixed 写 inf/NaN）；byte() 42 处实为同名四函数、items() 26 处三函数，所有权谱互斥不可按名合并；V3 三 Real 字段无算子 impl（命名方法，算子形须拒）、mul 只收 Real 标量、len 溢出 inf 不换 hypot、axis(a>=2) 给 z 不 panic、min/max NaN 不对称禁指令 lowering、norm 阈值 l>1e-300 否则回退 z 轴。windows 11 处零迭代器形、.join 9 处全用户自定义（残余关闭）、get_mut 28 处=range 5+索引 22+rig.rt:168、spawn 仅 render.rt:5397 scope.spawn_with_stack、Atomic 仅 AtomicUsize+Relaxed。清单在 `hidden_files/cold38-batch{36..64}-20261230/`（batch33–35 在 20261229 目录）。

### 2.4 epoch87–94：默认阈值打通 + help 毫秒级（2026-12-30 下午，现头口径）

- **GHA 3 败已修绿**（旧 S-11 作废）：get_mut binder 多 load 一层把 len 写进 buf 区、Box dyn Fn 浅拷贝进闭包 env 双释、chan String payload cast 临时泄漏，三例根因修复合入 c4383ae epoch86，GHA 52672225764 success；探针双口径 exit42，slafix 85/85、diagnostic 36/36、RattleDemos 95+2。
- **借用逃逸修复**（e1fe16e+6e05534，GHA 52675301597 全绿）：&str 返回门控此前只查 Ref 型，`&*r`（Rc/Box）、`s.as_str()` 返回与存入外层容器均未查逃逸；现以句法 taint 分析拒绝 owned 参数/局部来源借用返回或存入更浅作用域容器/字段/外层变量，native+compat 同严，&self 来源、String 参数 view、局部即用不误拒。残余：闭包捕获、Call 转发借用等面未全封（S-2/S-4 请审）。
- **fn-size outlining 两阶段**（aa7d76a epoch87、2f11a31 epoch88，GHA 全绿）：const 字节数组 blob 化+copy_bytes 委托、enum 深释放 outlining、ext-match guard 臂复制去重（7 guard 指数复制 128 份折进条件）、match 臂体 outlining、SIMD helper。超 5000 函数 17→0（lang__binop 35687→2338、cli__tell 6416→1271、export__glb 20716→4991），产物 11.5MB→约 7.70MB。**bob 默认阈值 compile+run 通，不再需要 `--fn-size-error` 放宽**，四命令输出逐字节一致；仍只是冒烟，渲染正确性未证。
- **专家独有修复摘取**（c9d8e5b epoch90，用户确认该专家可继续后独立复验摘取）：Vec<&String> 不再归一化、借用 Rc/Box 读 payload、packed 独立构造证明、String 字段借用区分；遮蔽（`let self = 参数` 冒充 self 来源）/包装返回/借用逃逸红探针全拒、正例全过，bob 默认阈值四命令逐字节一致，专家分支 cli.rt:552 阻塞未带入。hark-sla-rattle-20261230（72bb667，基 epoch85）S-2 摘取经用户令先停、未摘取，其 12 堵 cli 墙我方已全越过。
- **help/spec 速度两批**（3b44875 epoch91、515f027 epoch92，GHA 52688833949 全绿）：`__sla_from_utf8` 逐字符拼接 O(n²) 改批量拷贝+memmove+打包 gather，help 9.75s→1.247s；再以 mono 参数特化消除 `&Vec` 实参对 `&[T]` 参数每次整表拷贝（inflate 每符号每字节各拷一份），**--help 中位 0.013s、spec 0.012s**（最初约 12s），四命令逐字节一致，slafix 93/93。
- **epoch93–94 残余清仓**（97fe160，GHA 52692920573 全绿）：async delay 时序红改同钟 elapsed 实测确定性判定，连跑 30 次 0 败；RattleDemos 100–103 全真缺口全修通 exit42（全扫 99+2），含顺带修 String::from 别名 rodata 既有 segfault；bob 四命令逐字节一致、help 16ms。残留响亮拒：block-let impl 返回、receiver 类型未知方法实参 coercion。

### 2.5 epoch95–99：工程兼容、数值一致性、原版对照与体积 census（2026-12-30 下午）

- **Rattle 工程 toml/Bazel 兼容**（a1d3201 epoch95，GHA 全绿）：bob 本身是 Bazel 工程无 toml；`sla build` 现认 rattle.toml/Rattle.toml（package/bin/lib/path 依赖）与 BUILD.bazel rattle_binary，bob 工程目录直接 `sla build <bob-dir>` 编通四命令逐字节一致。未支持：registry/git 依赖、Bazel deps 标签链接、features/workspace。
- **专家摘取链**（d91f7a8 epoch96、b63f223 epoch99）：packed backing 寿命/Box 字段输出/String 输出复制/容器标量查询证明等独有进步独立复验摘取，packed 84/0、红探针全拒；专家特化收紧未摘（我方 retain+warning 语义下转发不悬垂，其禁令威胁 help 特化链）；专家分支 bob 卡 3MF/from_utf8 证明未带入。
- **数值类型一致性**（af5d528 epoch97 + epoch98 偏差六项，GHA 全绿）：46 组探针覆盖 i8–i128/u8–u128/f32/f64/isize/usize/char/bool，42 通过、修 6 处（f32 算术、i128 比较/移位、u64 MAX 字面量等）+偏差六项（混合比较 native 拒/生成形 warning、!整数位取反、char 打字符、f32 最短打印、{:x} 格式、i128 native 放开）。oracle --unproved 定版 float→int 回绕非饱和，我方一致。残余补齐中：i128/u128 `{}` 打印、char 参数/字段打印码点、f64 大值格式化饱和。
- **原版带 STD 对照**（用户允许下载编译原版 STD、--unproved 无证明）：原版 Rattle+std 编通 bob，四命令与我方逐字节一致。bob compile 原版 -O3 中位 44.8s/峰值 443MiB/产物 1,371,144B，我方约 19–26s/702MiB/约 7.7MB（编译快约 2 倍、产物大 5.6 倍）；编译器自身我方 32.2MB vs 原版 111.9MB（含证明器）；fib 产物我方 32,832B vs 原版 63,376B；小文件 compile 原版快约 4 倍；demos oracle 带 std 覆盖 66/101（无 std 8/101）。
- **体积 census**：差距全在 .text（我方 7.55MB vs 原版 1.20MB），rodata 我方更小；最大单一模式槽清零 `movq $0,slot` 125,166 条 ≈1.38MB（原版 1,555 条），SA 后端逐槽清零 stack_alloc home。BEAR 已确认 `stack_alloc_nozero` 后端形可加（语义同 alloc_nozero，前端证全写后读/不逃逸/无 safepoint 扫），落地归 BEAR 后端分支先行，前端准备证明；1.38MB 为上界，实际收益整编 A/B 为准。

## 3. cloudshell-sla-fix 四批 + 后续 3 批（SLA/Rattle 正确性主线）

外部修复线（gcp1 推送，分支 `cloudshell-sla-fix` 现头 9cd522a，不直接改主线），小猫逐批审 diff、独立复验后合入 `xiaomao-sla`。仓内依据：`docs/cloudshell-sla-fix-20261229.md`、根 `HANDOFF.md`、回归运行器 `tools/slafix_regressions.py` 与 `test/slafix/`。

- **第一批 `07cfbf4` + 第二批 `df04c2f`（epoch75–76）**：封 dyn 借用捕获返回漏洞——借用捕获的 dyn Fn 经直接返回、别名、Vec/struct 包装、嵌套 block/block-result 逃逸（以前能编译、悬垂风险）现保守拒绝，含 &mut 捕获；修 struct-update 覆盖 Box/RefCell 等拥有资源字段时漏释放（Box<Rc<i32>> 引用计数 3→2）。原生回归 14/14、slabob 子集 281/0，第一批 GHA 全绿。
- **第三批 `84f6dd5`（epoch77，GHA 52449939682 全绿）**：封借用捕获 dyn 另外两条逃逸路——block/if/for 里写入外层变量/Vec、经 forward 函数转发绕过检查；自有捕获同形仍正常 exit42。`lib/sla/sla_lower.ml` +27 行 + 7 个新回归；复验 21/21、281/0。
- **第四批 `5721258`（epoch78，GHA 52450438672）**：dyn env 引用计数+捕获释放——闭包销毁后捕获 Rc 计数 3（应为 1），根因 heap env 不释放且复制了临时 env 捕获值；env 加引用计数、经 vtable 释放捕获，修正 SLA_MOVE=0 时临时 pair 多留一份环境引用。原生回归 32/0、SLA_MOVE=0 6/0、281/0。带出的主线红由小猫 32b4527 epoch79 修绿（GHA 52452502628）。
- **后续 3 批（3ca39764 epoch80，GHA 52460469096 全绿）**：8561c3d 小堆定位文档+探针（后已修复合入，见 §3.1）；c0da83b Box/RefCell 深释放平衡真修复（对照臂 13 fail→15/15 pass）；9cd522a dyn invoke 借用 pair（与主线 32b4527 重复，新增 4 探针）。本地原生回归 51/0、SLA_MOVE=0 25/0、slabob 281/0。
- **instaboxmain 第一节 `4788a2c` 已合（fed6718）**：非代码修复，仅 workflow 加 `instaboxmain-*` GHA 触发 + bob 基线文档入 docs/；GHA 全绿。
- **未闭合（如实）**：dyn 完整寿命/所有权（provenance 标记可能在调用摘要/参数传播中丢失）、深释放、别名、imported macro 双释、weak 同名、struct-update 更多资源类型、274 crates 执行证据、1042 tests sweep、framed/cap/cold38。

### 3.1 小堆修复链（写死，2026-12-29 晚闭合）

**提交到哪里：主线 `xiaomao-sla` 的 `a235d89`（epoch81），GHA 52516596265 全绿。** 链条：cloudshell 后续批 `8561c3d` 定位+探针（direct 读 sa_heap_mt+1 误判、堆锁死循环、gnu-as OOM exit235，当时未修）→ BEAR 专线确认属其后端面并修复，临时分支 `bear-heap-probe-20261229=b20ac7f`（基 bear 893034d）→ 小猫独立复跑探针（htch-runtime，SA_HEAP_MB=4，64+128+dyn100 ×20万：基线 epoch80 gnu/direct 双 OOM 235，修复后双 ok rc0）→ cherry-pick 合入主线 **`a235d89` epoch81**。两 bug：① alloc 内联把 64/128 块类别编号写错（1/2，应 2/4），与 free 不一致、永不回收，churn OOM；② obj_encode PC32 addend 偏一字节，读到 sa_heap_mt+1 误判多线程、锁可能不放。归属：cloudshell 定位、BEAR 修复、小猫复验合入，不冒认。**注：b20ac7f 当时未合入 bear 主线（6f7c052 时点），bear 现头已 4247e58，下次同步先核是否已合入再去重。**

### 3.2 GPT 分支合入与需求文档（2026-12-29 晚）

- **GPT 分支 `gpt-sla-rattle-audit-fix-20261229` 现头 `abd2a11`**（5 笔、epoch84，基 22f8640）：4 批修复+34 回归，原生回归 85/85、全量 test_sla 1728/1728、缓存测试 774/774；修 dyn 借用逃逸、重复公开定义、模块诊断、Vec 释放、u128、引用 trait 派发、String/Box 字符串借用；char/u32 仍 8/9 未完（差字符转换作方法接收者路径，如实）。小猫审后合入主线 **`24cff91` epoch85，GHA 52521588759 全绿**，合入时保留主线 epoch81 小堆修复，epoch 升 85 防缓存串。
- **拆分快速修复验证需求文档 `f52e545`**（docs-only）：`docs/sla-rattle-split-fix-requirement-20261229.md`，目标拆小 demo 快速修复验证 SLA Rattle 语法，残余按优先级、流程拆 demo→Rattle oracle `--unproved` 差分→修编译器→exit42→子集+GHA→回 bob 整程序。
- **Rattle 工程 toml 兼容待做**：bob 工程靠 toml 定模块/入口，`sla build` 定版已有工程 `config.toml`+单文件 `.sla`；Rattle 工程 toml 格式须兼容读入并映射到 SLA 工程模型，否则整程序直喂只能手工拼模块。未做，登记待办。

## 4. 残余缺口

- 方法实参 dyn/impl、impl Trait return、rchunks/windows、get_mut range 已于 epoch93–94 修通；残留 block-let impl 返回、receiver 类型未知方法实参 coercion 响亮拒。
- 真原子/spawn join 未做：AtomicUsize/Ordering 为 u64 槽标量降级+竞态 warning，thread::scope 串行降级 warning；bob 实际面见候选 104/105。
- 候选 104–134 已登记待建 demo（§2.3），优先序请专家审（S-10）。
- packed copy 借用返回悬垂风险已登记未修；String concat / Vec→slice 打包 O(n²) 残余面、char 变量 dispatch、version 尾空行（§2.2 残余风险）；async delay 时序红已于 epoch93 确定性修复（§2.4）。
- demos 1172/1256 实测、约 80 拒绝、stdout 未差分（用户令先核心后 demos，暂停中）；tests 1042 未 sweep；约 240/274 crate 零执行证据，整机链接 epoch13 后未复跑。
- heap +67% 瘦身未做；kv/wellknown 目标版本未定；raw-pointer PR 用户未定不擅自开。unsafe 边界：raw deref/裸内存/C 字符串扫描/typed-pointer 算术须显式 unsafe，创建/存储指针允许。
- char 身份残余：参数/字段形打印码点（补齐批在跑）；i128/u128 打印补齐中（§2.5）。
- slabob 分支分叉：`xiaomao-slabob=8723312` 与 demos 分支 e3b26d1 历史分叉，处置待裁定 cherry-pick 或接受新分支合并。
- cold38 R0 已完成、baseline 与探针 114–134 待内存现核后推进，本地 274 冷跑未实测（§1）；framed 保留规则/字节等价未闭，invoke cap/SIMD 现头原文 BEAR 仍欠，epoch92–94 基线未同步 BEAR，bear 4247e58 未合入（合并时小堆去重）。

## 5. 问题清单（请专家重点审核/帮忙修复）

- **B-1 证明面降级风险**：ensures/ghost/total 降级后运行时无保证，warning 2362 条（整程序 rig.rt:168 时点口径）是否足以让使用者知情、会不会淹没真警告。
- **B-2 oracle 可信度**：Rattle 预编译 research preview 未安全审计，只喂可信输入隔离运行；此前 oracle 无 std 致 Vec/Option/String 小 demo 无法差分；2026-12-30 用户已允许下载编译原版 STD（anthropics/rattle @ `3237c1496`，`--unproved` 无证明模式），盲区待带 STD 重测后收窄，版本对应与覆盖数字以实测报告为准。
- **B-3 语义映射风险**：let mut/let 映射、生命周期省略、dyn Fn (fn,env) pair、atomic 标量降级、thread 串行降级、Mutex 串行降级均为兼容降级，与 Rattle 原语义不等价处靠 warning 明示，清单是否完整。
- **B-4 整程序冒烟通≠渲染正确**：compile+run 冒烟已通（§2.4，默认阈值口径），但输出未差分、.pipe 304 个未纳入；下一步验证集（spec/导出/渲染金样）如何最小可信？
- **B-5 速度差距**：编译约慢 Rattle 4 倍（fib32 口径）；bob 整程序 compile 我方同口径实测 26.1s exit0、峰值 702MiB、产物 7.70MB（冷编清缓存 3 轮中位、并行批 load 约 3），与 Rattle 整程序对照未测，勿用小 demo 外推；run 侧 help/spec 已 0.013s/0.012s（§2.4）；GHA 61.586s 口径可否对外宣称达标。
- **S-1 正确性未 100%**：约 240/274 crate 零执行证据；编译过≠运行时对（PTY offset、C14c double-free 教训）。证据 `hidden_files/correctness-audit-20261226.md`。执行证据补齐的优先序与最小可信集？
- **S-2 `&mut` 返回与借用逃逸：请审残余边界**：native 冻结不变；仅 `@rattle_compat`、&mut 返回源自 `&mut self` receiver 时 warning 降级（§2.2）。遮蔽/包装/借用逃逸红探针已全拒（epoch89–90 专家摘取+我方 taint 修复，§2.4），但 all-self match 过拒、闭包捕获与 Call 转发借用面未全封；provenance 判定（tail+全部 return、闭包内不扫）还有无绕过形？冻结解除（native）的最终前置证明条件是否充分？
- **S-3 静默错面**：深释放、别名、imported macro 双释、弱符号同名静默错绑未闭（struct-update 漏释放已修，Rc 3→2）；四批+后续3批后最小复现与回归门是否完备？
- **S-4 dyn 寿命**：借用捕获逃逸已封（epoch75–77）、env 泄漏已修（epoch78，Rc 3→1），但完整寿命/所有权未闭合，provenance 丢失面是否仍有绕过路径？warning 不能替代安全保证。
- **S-5 兼容门**：epoch69 Vec.clear 未加 is_rattle_compat 门泄漏 native 拒绝（GHA 红 2 例）；epoch86 合并期又抓出 Vec.push guard 绑 alternatives 致 native push 全拒、显式 &mut Box<String> 误放行（均已修，现 slafix 93/93）。门控审计方法如何系统化防复发（native 负例矩阵）？
- **S-6 slice 范围长度分支寄存器赋值被后端合并丢弃**（demo 70/78 根因）：前端改 stack slot 避开；前端避开是否掩盖后端问题、回归探针是否足够？
- **S-7 framed/cap**：framed 保留规则（__sla_*/ocaml_*）与字节等价未闭、invoke wrapper cap token 传递/间接调用计费、SIMD 车道序/对齐/extract-insert 现头原文，BEAR 核对仍欠；opt-in 默认关是否足够隔离风险？
- **S-8 合并正确性请审**：直喂合入（rebase d0d9c08、冲突 5 处保主线修复、epoch86、子集回归抓修 4 处，§2.2）与 epoch89–90 专家摘取（§2.4）两处大 diff，冲突解法与摘取边界有无语义丢失？审查切分建议？
- **S-9 分支收敛**：slabob 移植线与 demos 分支分叉（§4），cherry-pick 还是接受新分支？bear 同步 pin 现头 4247e58 且小堆 b20ac7f 去重，顺序如何？
- **S-11（已解决，勿再投入）**：epoch86 GHA 红 3 例 c4383ae 修绿、async delay 时序红 epoch93 修、demos 100–103 epoch93–94 全通（§2.4）；当前请专家优先看 S-1/S-2/S-4 残余面与候选 104–134 优先序。
- **S-10 候选 104–134 优先序**：§2.3 分流均为只读未构建，哪些是 bob 整程序真墙、哪些可降级 warning、哪些必须响亮拒绝？Rattle 工程 toml、char/u32 1/9、cold38 baseline/探针与本地冷编实测的排序？

### 5.1 语法问题盘点（2026-12-30 16:23 CST，请专家按优先级帮忙）

对照原版 Zig SLA 文档、Rattle 语法与 bob 用法，以实测/登记为准：

**P0 安全/语义（请优先审）**
1. `&mut` 返回 native 冻结（compat self 来源 warning 降级为唯一例外）；all-self match 过拒、闭包捕获与 Call 转发借用逃逸面未全封（S-2）。
2. dyn Fn 完整寿命/所有权未闭，provenance 在调用摘要/参数传播中可能丢失（S-4）。
3. 深释放/别名/imported macro 双释/弱符号同名静默错绑未闭（S-3）。
4. packed copy 借用返回悬垂风险登记未修；Vec 扩容后 backing 视图失效门已补 Prim 限定，非 Prim 形待核。

**P1 语法缺口/响亮拒**
5. impl Trait block-let 返回响亮拒；receiver 类型未知时方法实参 dyn/impl coercion 响亮拒。
6. shader cap 语法：无 cap 响亮拒（demo59 预期拒），cap 形完整语义未做。
7. union 已落基础形，完整语义（drop/布局）待核；cfg/env 口径与原版不一致（oracle demos 失败面之一）。
8. 真原子/spawn join 未做：Atomic 标量降级+竞态 warning、thread::scope 串行降级、Mutex 串行无真锁。
9. char 类型身份：与 u32 同 prim，参数/字段打印码点（补齐中）；char 变量 dispatch 与 u32 不可区分。
10. i128/u128 `{}` 打印响亮拒（补齐中）；f64 大值格式化饱和（补齐中）。

**P2 覆盖/工程**
11. 候选 104–134 未建 demo（bob 分流登记，§2.3），哪些是真墙请专家排优先序（S-10）。
12. registry/git 依赖、Bazel deps 标签链接、features/workspace 未做（§2.5）。
13. 证明面（ensures/ghost/total）只解析+warning 降级，运行时无保证（B-1）；.pipe 304 个未纳入编译面。
14. demos 1172/1256 暂停、tests 1042 未 sweep、约 240/274 crate 零执行证据（S-1）。

## 6. 证据索引（本地 hidden_files，仓外）

- 正确性：`correctness-audit-20261226.md`；Zig 全抄：`zig-full-copy-audit-20261226.md`、`zig-full-copy-8thread-20261226.md`；framed：`framed-274-evidence.md`。
- slabob：`slabob-exp/`（bob-ref、r8-io-inventory.md、r9-doc-gap.md、FEED_LOG/SLA_GAPS/SIMILARITY）；demos：`rattle-demos-20261229/RattleDemos/README.md`；直喂树：`bob-feed-epoch79-20261229/`（sci/bob/probes）。
- cold38/bob 分流：仓内 `docs/cold38-rebaseline-checklist-20261229.md` + 仓外 `cold38-batch{7..64}-*/`；直喂日志 `bob-feed-epoch79-20261229/FEED_LOG_20261230.md`。
- 仓内文档：`docs/sla-sa-ococ-audit-20261229.md`（本文件）、`docs/sla-rattle-split-fix-requirement-20261229.md`、`docs/cloudshell-sla-fix-20261229.md`。
- 旧状态文档：`~/workspace/your_files/sla-status-detail-20261226.md`、`sla-expert-consult-20261226.md`。

# RESULT ruili-c partial override / builtin 评估段 2026-12-18

## 基线与范围

- 基线：`ruili-c` 头 `953ab1e267ec2271f6c2049c34bb580bca2934db`
  （已推送远程，全量 761/0），本机 `~/workspace/ocaml-sci`，
  工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
  未连 25027，未碰 SAB/仓 AGENTS.md（C deferred 与派工冲突按
  派工走）/emit_asm/解释器。
- 只读评估，无代码改动。探针脚本/读数
  `~/workspace/ocaml-sci-tmp/partial-override-eval/{probe.py,results.txt}`，
  13 形双端实测（解释器 printf 未知 extern exit 1，故数值读数
  用 C plain 对 C+假 runtime，解释器基线另用无 printf 形核：
  fmt "42" + modstate 42 + argc 双端 rc 0 一致）。
- 登记来源：core-link 段（2026-12-17）部分覆盖危害未探针钉死、
  builtin 不可覆盖约定待裁；narrow-decl 段 strong-symbol 窄返回
  高 32 位未定。本段逐项实测。注：builtin 现为 8 名（原 6 +
  sys_write_file/sys_read_file），core 名单 1119 名级。

## 一、partial core override split（实测）

链接器逐符号选强定义，家族无完整性强制。假 runtime 只覆盖
一部分时其余走内联 weak 定义，**全程无诊断**：

| 形 | plain | partial rt | 性质 |
|---|---|---|---|
| fmt 生产者 only（rt 返 handle 7） | h=1 dnull=0 n=2 | h=7 **dnull=1 n=0** f=0 | 静默丢数据 |
| fmt 读者 only（rt data="zz"） | "42" | "zz" | rt 按自家语义解释内联 handle |
| modstate get only（rt 返 99） | g=42 | g=99（set 仍内联） | 状态分裂无声 |
| 句柄碰撞（内联 u64 先建 handle 1="42"，rt i64 返 1 本意 "99"） | h=2 n=2 | h=1 dnull=0 n=2 | **静默错内容**（读回 "42"） |
| rt 在 archive（弱引用不拉入） | h=1 n=2 | 同 plain（未覆盖） | 静默不覆盖；--whole-archive 才 h=7 |

即三档后果：丢数据（null/0 可检）、状态分裂、错内容（不可检）。
handle 家族面广（core 名单中 _data 20/_len 41/_free 57 名级，
fmt/json/toml/yaml/regex/multipart/cookie/fs/net 等表），任一
家族 partial 都同形。解释器无此面（单实现）。

定价：
- A 保现状 + 文档整家提供/whole-archive：零代码。错内容档仍在。
- B 生成头注释 + 家族清单文档：~10 行注释。只降误用率。
- C handle 命名空间标记：内联 handle 加高位标记（如 bit62），
  内联读者遇无标记 handle 返回无效码而非查表。碰撞档变可检
  （dnull/n=0），但 rt handle 恰带标记仍碰撞；且 handle 数值
  本身是可观察面（探针多处钉 handle 值/计数器基数），改标记
  破既有钉值与解释器数值一致。~50–150 行 + 大面积探针翻钉。
- D 运行时注册握手：runtime 构造器注册已提供家族，内联包装
  首调用核对同家族是否被 partial 注册、是则 panic 诊断。
  需家族分组表（1119 名分组）+ 构造器约定（GNU/Clang 专有，
  非 GNU 退化）+ 每调用核对（可缓存）。~300–500 行，且
  runtime 需配合改，单方落地无用。
- E core 改回 static（取消覆盖）：~5 行，废 core-link 段裁定
  的 runtime 路线，不推荐。

建议：A+B 先行（注释写明整家 + whole-archive + 错内容风险）；
C/D 仅当 partial runtime 裁为支持面再做，D 需 runtime 侧约定
一并裁。

## 二、strong-symbol narrow return 高 32 位（实测）

分三类，结论不同：

1. **弱 stub 名（ruled 家族/未知）声明窄返回：安全。** 生成 C
   声明即窄型（`SA_WEAK int32_t sa_std_tls_foo(int64_t)`），
   调用点 `(uint64_t)(int64_t)` 符号扩展。rt int32 -1 →
   r=ffffffffffffffff eqm1=1；u8 200 → c8；i8 -1 → 全 f。
   反向 rt 用 uint64 定义返 0x100000005、声明 i32 → r=5，
   高位被调用点截断，确定。
2. **core 名声明窄返回、rt 按自然窄型定义：高位未定实测为零。**
   core 包装 ABI 是全槽（`SA_CORE_LINK uint64_t
   sa_fmt_buffer_free(uint64_t)`，narrow 段裁定），调用点
   `(uint64_t)(int64_t)` 作用在 uint64 返回值上不扩展。
   rt `int32_t sa_fmt_buffer_free(...)` 返 -1 →
   r=**00000000ffffffff** eqm1=0（x86-64 eax 写零扩展；
   ABI 上高 32 位未定，换编译器/架构可异）。rt 按槽 ABI
   `uint64_t` 返 -1 → 全 f eqm1=1。参数同理：声明 i32
   base 传 2^32+3，内联读全槽（h=1 n=2），rt int32 参数
   只见 3（h=3）。
3. builtin 返回全宽定义（int64_t/void*），无窄面。

根源：core 覆盖 ABI（全槽）与 SA 声明型（可窄）不一致，且
生成 C 不发 core 原型头供 runtime 作者对齐，注释也未写明。

定价：
- A 文档 ABI：生成头注释写明 core 强符号须用槽 ABI
  （整数参数/返回 uint64_t，ptr/float 保持 C 形）。~5 行。
  rt 作者照 sa_std.h 自然窄签名写仍静默错。
- B 调用点按声明型掩码/符号扩展 core 返回：rt 窄定义变
  正确，但内联 core 的全槽返回被截，**回退 narrow 段对齐**
  （buffer_len i8=200 等探针翻）。不可兼得，链接期不知谁胜出。
- C core 包装 ABI 改回声明型：同 B 回退面，更大。
- D 发射 runtime 原型头（注释块或独立 .h 产物）：作者可
  直接抄槽 ABI 签名。注释块 ~20 行（只发已声明 core 名的
  签名行）；独立文件改 CLI 面，需裁。
- E ABI 版本符号：生成 C 强引用 `sa_runtime_abi_slot_v1`，
  弱定义兜底 standalone；rt 须提供该符号表态已按槽 ABI，
  缺失则……弱兜底使缺失不报错，强制力同 partial D 的问题，
  需配合链接旗才硬。~15 行，软强制。

建议：A+D 注释块先行；B/C 不做（保 narrow 对齐）；E 随
partial D 一并裁（同属 runtime 约定面）。

## 三、builtin 8 override 约定（实测）

8 名全 static 定义（sa_print_bytes/sys_print/sys_exit/
sa_sys_exit/sys_argc/sys_argv/sys_write_file/sys_read_file）。
rt 强符号同名提供时**静默忽略**：print 仍 "ok" 非 "RT"、
argc 仍 3 非 99、argv0 非空、sys_exit(3) 仍 rc 3 无 RT 输出、
sys_write_file 仍 w=2 非 99。无链接错误（static 不冲突），
强符号成死代码；rt 若被别处引用则双实现并存。解释器
native_sys 同语义，C plain 与解释器一致，分叉只在
"runtime 想接管"这一预期面。

partial 角度 builtin 反而最 coherent：print/exit/write/read
各自独立，接管一部分不分裂状态；唯一耦合对是 argc/argv
（main 写 sa_argc_g/sa_argv_g 全局，覆盖一者与全局脱钩；
全覆盖则 rt 自备 argv 来源）。

定价：
- A 保 static 约定 + 注释写明不可覆盖：零代码。接管需求
  （沙箱 print/exit、虚拟 FS）无路。
- B 全 8 名改 SA_CORE_LINK weak：~8 行 + builtin_no_override
  探针翻钉。argc/argv 脱钩风险如上；非 GNU 仍 static。
- C 六名 weak（print×2/exit×2/write/read）、argc/argv 保
  static：~6 行 + 探针改钉。保全局不变量，接管面齐。
- D argc/argv 也 weak 且全局改非 static 弱定义供 rt 读：
  ~15 行，导出新符号面，需裁命名。

建议：请 muse 裁 A 或 C；若裁 C，本段后小段落地（探针
fail-before 现成：本评估 builtin_all/exit/write 三形）。

## 全量与产物

- 全量：首轮 760 passed; 1 failed（tail 截断失败名未捕获，
  如实登记）；复跑 **761 passed; 0 failed; 0 skipped**，
  无失败名，与基线一致（无代码改动）。
- 残差：recv sentinel 待裁不变（63269）；未知指针洞 B 暂缓、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁集。本段三项均待 muse 裁，未擅自改语义。

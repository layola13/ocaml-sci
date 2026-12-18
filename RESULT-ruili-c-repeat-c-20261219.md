# RESULT ruili-c repeat C 展开根治段 2026-12-19

基线：`ruili-c` 头 `c6b0cf73bfdedb3950d8002481cc15d7e00adf4e`
（已推送远程，全量 840/1 tls flaky），本机
`~/workspace/ocaml-sci`，工作树干净，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace，未连 25027，未碰
SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
先读 residual-overview 与 resweep18 RESULT。

## 问题与方案实测

大 repeat const 此前在 emit_c 展开为逐字节初始化列表，
OCaml 侧 const_bytes 先 String.make 全量物化。手工
fail-before（scratch `~/workspace/ocaml-sci-tmp/repeat-c/`）：

- repeat:268435456 build-c 26.1s 后 OOM 被杀（rc137）。
- repeat:1048576 生成 C 4,252,325 B，运行 ok。
- 替代形同测 256 MiB：GNU range designator
  `[0 ... N] = 66` 与 struct doubling 初始化链 cc1 均
  OOM 被杀（编译器内部展开）；BSS + memset 即时完成，
  二进制 16,032 B。故填充循环是唯一根治形。

## 实现（lib/emit_c.ml +69/-7）

- count > 4096 的 repeat const 发射 BSS 数组
  `static unsigned char sa_const_X[size+1];`（尾 NUL 为
  BSS 零），不再展开；小 repeat 保持 const 展开初始化
  原样。注册尺寸改算术计算，大形 OCaml 侧零物化。
- `sa_const_fill` 一次性 memset（byte 0 跳过，BSS 已零；
  cbytes 前缀逐字节赋值，纯 repeat 前缀为空）。触发三路：
  GNU/Clang constructor（守卫内）、main wrapper、
  sa_reg_init 首行；guard 防重复填充。保留名表新增
  sa_const_fill/filled/ctor；portability 注释同步。
- 登记分叉：大 repeat backing 可写（小 repeat 仍
  .rodata）；checked 写仍走 const shadow，裸 libc 写
  此前 segfault 现落盘。无 main 的非 GNU TU 须先经
  registry 路径才填充，裸 libc 指针直读为残差。

## 探针与全量

新探针两例入 test_sci：emit 文本断言（BSS 声明、
memset 行、小 repeat const 原样、生成 C < 300,000 B）
+ repeat:1048576 运行例（首/中/末/4096 字节 + 尾 NUL，
pedantic-errors 编译）。

- fail-before 全量 **841 passed; 2 failed; 0 skipped**：
  文本探针恰失败；运行例首版含直 store 被 referee
  ConstMutation 拒（探针设计误，已改 load 形，手工
  1 MiB 双端 ok 实证运行形本身 pass-before）。
- 手工 pass-after：256 MiB build-c 0.017s、生成 C
  58,375 B、cc pedantic 0.135s、运行 ok；at-cap
  1 GiB build-c 0.025s、cc 0.130s、末字节 load 双端
  ok（尾 NUL load 双端同 panic 101，语义对齐）。
- pass-after 全量 **842 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（843 = 基线 841 + 两新探针）。

提交链：checkpoint（探针）-> 实现 -> 本 RESULT。
bundle 更新（prerequisite 30b3d93）。

## 残差

- unknown B、AGENTS B 待 muse 裁；recv/read cap
  sentinel 待 muse 新裁不变（63269 不变）。
- 大 repeat backing 可写分叉、无 main 非 GNU 裸读
  残差如上登记。
- 剩余 stub 209 名全已裁集。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。

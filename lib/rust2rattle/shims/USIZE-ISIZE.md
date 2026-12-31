# usize/isize 类型位恢复：现状与转换器侧需求清单（2026-12-31，批5 已落地）

本批只动垫片/探针层，不改转换器主逻辑
（`r2r_convert.ml`/`r2r_print.ml` 并行批在动）。
本文是交协调者的转换器侧清单 + 探针层已落地的部分。

## 普查（symplect3d src/ 70 文件）

- `usize` 词频 1368：`as usize` cast 356、类型位
  （`: usize`/`-> usize`/字段/泛型参）约 714+、
  `usize::MAX/MIN/BITS` 29、`<usize>` 53。
- `isize` 词频 31：cast 14、类型位约 12、`isize::MAX` 等 3。
- 即类型位是 cast 位的约两倍，主体转换前必须补，
  不是边角。

## 现状（2026-12-31 实测，转换器 bd60084 + rattle --unproved）

- ✅ cast 位已恢复：`xs[i as usize]`、`(0-2) as isize`、
  `usize::MAX` 打印正确，probe08 编译运行通过。
- ❌ 类型位仍擦除：参数/字段/返回/let 标注的
  `usize`→`u64`、`isize`→`i64`。rattle 中 usize≠u64，
  实测两处硬错：
  - `v[i]`（i: u64）：`error: expected usize, found u64`
  - `v.len()` 返回位 u64：`error: expected u64, found usize`
  复现文件：`probes/wall_usize_positions.rs`（未入 runner，
  转换器修好后改名 probeNN + 补 .expected，期望输出已写在
  文件头）。
- ❌ 附带实测：整数后缀字面量打印坏——`1i32`→`1i32i32`、
  `-2isize`→`-2isizei64`（probe08 已绕开写法）。
  symplect3d 有 `28_u32`、`0x3f33_0000` 等后缀/下划线形，
  同属数值字面量面。

## 探针/垫片层已落地

1. probe08_usize_cast：cast 位 + usize::MAX 回归探针（绿）。
2. wall_usize_positions.rs：类型位墙的最小复现 + 期望输出，
   转换器落地后一键转正。
3. 垫片侧无 usize 垫片可做：rattle std 原生有 usize/isize，
   产物只要打印对名字即可；垫片 glam.rt 内部 Index<usize>
   已按原生 usize 写（probe06 `from_arr[1]` 验证）。

## 转换器侧需求清单（交协调者/并行批）

按优先级：

1. **类型位恢复**：预扫描回收 usize/isize 出现位
   （与现有 cast 位回收同机制，扩到参数/字段/返回/
   let 标注/泛型实参 `Vec<usize>`/数组长度位外），
   打印期按位还原。注意与真 u64/i64 区分——不能全局
   把 u64 改回 usize（symplect3d 真 u64 亦多）。
   建议：预扫描记 (行, 列区间, 原类型)，打印时按
   源码位置对位；或 parser 侧给 prim 类型加 usize/isize
   变体（动 SLA AST，波及面大，慎）。
2. **const 泛型位**：`impl<const N: usize>`、
   `[T; N]`、`[f32; 4]` 等长度位 usize 语义；
   symplect3d 有 `const OCTAVES: usize` 等。打印形
   与 rattle const 泛型对齐需单独探针。
3. **整数后缀字面量**：`1i32`/`28_u32`/`1.0_f32`/
   `0x3f33_0000` 打印去重后缀、保留下划线或规范化，
   不得拼出 `1i32i32`。
4. **`usize::MAX` 等关联常量**：现打印直通且 rattle
   认（probe08 验证 MAX）；MIN/BITS 未验，补探针时带上。
5. 恢复后验收：wall_usize_positions 转 probe 并绿；
   再抽 symplect3d 一个 usize 密集文件（如 bvh.rs）
   转换+rattle 编译作主体前哨。

## 批5 落地（2026-12-31）

- 类型位恢复：预扫描 post-pass 把类型位的 `usize`/`isize`
  改写为占位类型 `__R2rUsize`/`__R2rIsize`（注入占位
  struct 声明供 parser），打印器还原为 `usize`/`isize`。
  覆盖字段/参数/返回/let/const/alias/泛型实参/闭包标注/
  cast 位；`usize::MAX` 等关联路径不改写；字段名/函数名
  位置不改写。真 `u64`/`i64` 不动。
- `wall_usize_positions.rs` 转正为
  `probes/probe27_usize_positions.rs`，转换+rattle 编译
  运行通过（输出 `20 3 -2 3`）。
- 整数后缀打印去重：`1i32` 不再印成 `1i32i32`；
  `1.0_f32`/`28_u32` 下划线后缀预扫描规范化
  （probe26）。
- 未验：`usize::MIN/BITS` 关联常量（打印直通，MAX 已验）；
  const 泛型位 `impl<const N: usize>` 的 rattle 对齐仍待
  主体探针。

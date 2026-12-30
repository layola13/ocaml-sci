# --c-float：C 浮点专用外挂（可选，默认关）

用户裁定 2026-12-30：`--rattle-float` 同形状用 C 试，C 能用则
WASM/JS 共用同一内核。仅 Linux x86_64，其他平台明确报错。

```bash
sa build-asm --c-float=off prog.sa -o prog.s   # 默认，输出不变
sa build-asm --c-float=on prog.sa -o prog      # 可执行文件
SA_CC_BIN=clang sa build-asm --c-float=on prog.sa -o prog
```

## 形态

- 整段浮点热循环搬给 C 内核，逐元素调用不行。
- SA 侧声明内核并传指针+长度，共享同一进程内存、零拷贝：

  ```sa
  @extern sa_c_f64_dot(a: ptr, b: ptr, n: i64, reps: i64) -> f64
  s = call @sa_c_f64_dot(a, b, 4096, 20000)
  ```

- 内核同时导出 `sa_rattle_f64_dot` 别名（同签名），为
  `--rattle-float` 写的 SA 源码在 `--c-float=on` 下原样链接。
- **链接主权在我方**：整程序 ASM 经 `as`、C 内核经
  `cc -O3 -fno-fast-math -ffp-contract=off` 编成普通对象，
  `ld` 链接。不走 foreign image、无稀疏空洞后处理、不依赖
  外部编译器预编包/std 版本。`--rattle-float=on` 与
  `--c-float=on` 互斥，同开响亮报错。
- FP 语义：禁 fast-math 与 FMA 收缩，累加是与 SA 循环逐位
  一致的顺序 f64 求和。向量化档需另开 opt-in 并放宽等价契约。

## 口径与代价

- 默认 `off`：输出与无此选项逐字节一致（cmp 亲测）。
- `on` 仅 Linux x86_64（SA ASM 目标 ABI）；其他平台明确报错
  退出 2，不静默回退。坏值、batch/cache/jobs、
  `--object/--runtime/--emit-obj`、`--link=dynamic` 同样响亮报错。
- 工具链：`SA_CC_BIN`（默认 PATH 上的 `cc`）。缺失/失败响亮报错。
- GC 保活、能力记账、原生无隔离：与 rattle-float 同口径
  （内核不分配/无 safepoint/不回调，调用方保活，纯计算
  普通 `@extern` 记账，崩溃即全进程崩溃）。

## 跨后端共用路径

同一份 C 内核源码是三后端共享层：

- ASM：`cc -O3 -c` 原生对象，`ld` 链入（本选项已接）。
- WASM：`clang --target=wasm32 -O3 -c` 编成 wasm 对象，共享
  线性内存，指针+长度形状不变；与 emit_wasm 产物链接需
  wasm-ld 或等价链接步（未接，待小火车侧）。
- JS：经上述 wasm 模块接入（WebAssembly.instantiate），
  或原生扩展；纯 JS 无此路径（未接，待 sunny 侧）。

## 实测

见证据目录 `c-float-evidence/RESULT.md`（81.92M f64 dot
SA/rattle/C 三方同口径）。未测：整栈 ococ、GC 压力保活、
cap 整栈记账、WASM/JS 实际链接。浮点自修（xmm residency）
仍是主线方向，外挂是可选加速档。

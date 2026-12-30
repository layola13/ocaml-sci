# --rattle-float：浮点专用外挂（可选，默认关）

用户裁定 2026-12-30：可选编译选项，仅 Linux x86_64，其他平台
暂时不支持。

```bash
sa build-asm --rattle-float=off prog.sa -o prog.s   # 默认，输出不变
SA_RATTLE_BIN=/path/to/rattle \
SA_RATTLE_STD_DIR=/path/to/rattle/library \
sa build-asm --rattle-float=on prog.sa -o prog      # 可执行文件
```

## 形态

- 整段浮点热循环搬给 rattle，逐元素调用不行（试点实测反而更慢）。
- SA 侧声明内核并传指针+长度，共享同一进程内存、零拷贝：

  ```sa
  @extern sa_rattle_f64_dot(a: ptr, b: ptr, n: i64, reps: i64) -> f64
  s = call @sa_rattle_f64_dot(a, b, 4096, 20000)
  ```

- rattle 拥有最终链接；SA 程序（object 单元 + runtime 单元）
  作 foreign image 经 `foreign_main` 接入。直接把 rattle `.o`
  链进 SA 主导的链接会 segfault（2026-12-30 试点），所以不走那条路。
- 产物做 ELF 稀疏空洞后处理：rattle 段排在 SA 256MiB 堆 bss
  之后，表观约 288MB、占盘约 200KB；后处理改 `p_offset/sh_offset`
  压到真实大小（试点 288,700,800B → 100,608B）。

## 口径与代价

- 默认 `off`：输出与无此选项逐字节一致（cmp 亲测）。
- `on` 仅 Linux x86_64；其他平台明确报错退出 2，不静默回退。
  坏值、batch/cache/jobs、`--object/--runtime/--emit-obj`、
  `--link=dynamic` 同样响亮报错。
- 工具链：`SA_RATTLE_BIN`（默认 PATH 上的 `rattle`）+
  `SA_RATTLE_STD_DIR`（官方 anthropics/rattle `library/`，
  须与预编包同 commit；预编包本身不带 std）。缺失响亮报错。
  内核只用 core，不带 std 运行时；每次构建重编 core 约 3–4s。
- GC 保活：内核不分配、不进 SA safepoint、不回调 SA；调用方
  须在自己帧里保活两数组，指针只借调用期、内核不得留存。
- 能力记账：内核纯计算、无 FS/NET；SA 侧是普通 `@extern`
  声明，cap-contract 按 extern 记账，不给 rattle 侧发能力令牌。
- 原生无隔离（不像 WASM 沙箱）：内核崩溃即全进程崩溃，
  只给可信热函数用。链接主权在 rattle，依赖其预编包/std 版本。

## 实测（2026-12-30 本机，81.92M 次 f64 dot）

- SA 自身循环中位 1.178s，外挂中位 0.091s（7 轮，含填充/启动，
  结果同为 245760000.0、rc 42）。试点不同数据口径约 8.5 倍。
- 未测：整栈 ococ 作 foreign、GC 压力下保活、cap 整栈记账、
  启动/体积整栈影响、带证明档。浮点自修（xmm residency）
  仍是主线方向，外挂是可选加速档。

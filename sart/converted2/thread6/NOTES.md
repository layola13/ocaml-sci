# sart 第二轮 线程6/8 obj_parse — 结果

源（只读，未改）：`sart-wt/lib/obj_parse.ml` 2128 行
（sha256 `95e7ad20…e39`，与第一轮 thread4 逐字转写同体）。
产出只在本目录，未 push，未碰 bob/sci。
复现：`python3 build.py`（单 crate + 多 crate + .rti 生成/复用 + OCaml 差分）。

## 转完多少

**obj_parse 全量转完**：`obj_parse.rt` 2417 行（注释保留源文，含 cold11–16
等性能注记）。源 144 个顶层 let 中 91 个同名在场；其余 53 个是等价内联，
不是遗漏：

- `reg_rax`…`reg_r15`、`op_*`（42 个）：hot dispatch 直接构造
  `Reg{rname:&'static str,…}`（Copy），不再查表取共享盒。
- `no_reg`/`no_operand`/`slice_table_find_go`：哨兵 → `Option` 返回。
- `st_operands`→`ST_OPERANDS`+`st_operand()`；`imm_int_cap`→`IMM_INT_CAP`。
- `parse_hex64_go`/`parse_dec64_go`：i64 wrapping 累加与源两段式
  （native int → Int64）终值相同，合并进 `parse_hex_go`/`parse_dec_go`。
- 源中本就死的 `hot_mnem`/`hot_reg` 包装未带（`hot_reg_operand` 在
  parse_operand_slice 处内联 pack）。

9 个 type 全转（Reg/Mem/Operand/Directive/Item/Fallback/SinkStats/
LineSink/Stats）。通用路径 + slice 快路径 + expand_equ + parse_fold/parse
+ line sink（fragment 与 chunk 两路）+ shape_stats 全部在内。
**剩余未转：0 行本体。** 未做的是证明档（--unproved）与性能对标（见下）。

## 容器等价定版（本轮核心，probes/p1–p8 亲测）

| OCaml | rattle 定版 | 绑定 |
|---|---|---|
| `Hashtbl.t` | `std HashMap`（p1/p3/p8 实测 insert/get/get_mut/entry/iter/remove） | 局部 `let mut`，写经 `&mut`；只读模块表 `OnceLock<HashMap>` 建一次共享 `&'static`（p5） |
| `Bytes.t` | `Vec<u8>`（push/extend_from_slice/truncate/resize，p2/p6/p8） | `let mut`；sink 行缓冲 truncate(0) 保容量 |
| `Buffer.t` | `Vec<u8>` 或 `String` + push/push_str | `let mut` |
| `'a array` | `Vec<T>`（slice 表 512 桶 `Vec<Vec<..>>`，sk_pos `Vec<i64>`） | 同上 |
| `'a list` | `Vec<T>`（序保持，源 rev 处对应构造序） | 同上 |
| `ref`/`mutable` 字段 | `let mut` 局部 / struct 字段经 `&mut self` 改 | 其余默认不可变（obj_parse.rt 共 145 处 `let mut`） |
| `exception Fallback/Bail` | `Result<T, ParseErr>` 内部，公开 API `Result<T, Fallback>` | Bail 仍是快路径弃权、零 emit 副作用 |
| `sk_emit` 闭包字段 | `out: Vec<Item>` 队列 + `sink_drain()` | 存储的 FnMut 字段把捕获借用锁死 sink 全生命周期（p7 编译失败实测），队列序与 last-label 跟踪不变 |
| `D_ascii of string` | `D_ascii(Vec<u8>)` | 解码字节不必是 UTF-8，OCaml string 本是字节串 |
| `reg.rname: string` | `&'static str` | 名字全是字面量，Reg 因此 Copy |
| `int`/`int64` | `i64`，模 2^64 累加处 `wrapping_*` | — |

给 obj_encode 线程的提示：state 里的 10 个 Hashtbl + section Bytes
按上表可直接落（HashMap `let mut` 字段经 `&mut self`，Bytes→`Vec<u8>`）；
全局只读表用 OnceLock，不要 Mutex（p4 能编但每查加锁）。

## 编译探针亲测（build.py 全绿）

| 路径 | build rc | run | 编译 | 体积 |
|---|---:|---:|---:|---:|
| 单 crate（obj_parse 作 module + main.rt 96 项检查） | 0 | **42** | ~0.11s | 395,360B |
| 多 crate（obj_parse 独立 crate） | 0 | **42** | ~0.12–0.14s | 394,792B |
| .rti 复用（app 对预编译 obj_parse.rti） | 0 | **42** | ~0.05–0.09s | 412,728B |

真 .rti 已生成（非草案）：`interface`→obj_parse.rti 20,676B，
`codegen-interface`→.rtc 9,780B，`bodies`→.rtg 312,898B，
`object`→.rts 608,184B；app 对 .rti 复用构建+运行通过。
注意 .rti 生成需同时给依赖的 `--interface *.rti --codegen-interface *.rtc`
（只给 .rti 时 OnceLock 报 codegen interface 缺失，8 错，logs/interface.log
为成功版）。

## 差分验证（对 OCaml 原版亲测）

`diff/`：106 行语料（指令/mem 形/指令词/cc 族/全部 directive/错误形/
hex 边界）逐行 parse_line 渲染 + 整文档 parse（含 .equ）+ shape_stats
+ sink chunk，共 109 行输出，OCaml（ocamlopt 编原版）对 rattle
**108/109 逐字一致**。两处发现：

1. **真 bug（已修）**：`0xffffffffffffffff` OCaml `Int64.of_string`
   接受为 -1（hex 全 u64 范围 wrap），初版按有符号界拒绝；
   parse_imm 已改 u64 界，探针加了两项断言。
2. **源 bug（保留修正，待裁）**：sink `sk_last_label` OCaml 恒为 `""`。
   `sink_create` 的 emit 闭包捕获复制前的 record，`{sk with sk_emit=emit}`
   返回副本后闭包改的是原 record 的 sk_last，stats 读副本永远空。
   rattle 版正确跟踪（`last=bar`）。若要与源逐字等价需故意复刻，
   建议不复刻、回源头修 OCaml 一行（obj_encode 的 reject 归因靠它）。

## 语义/性能 delta（明说，不冒认等价）

- parse_fold/sink 每行先收集 items 再喂消费者（源是闭包直喂）：
  多一个小 Vec 分配/行；sink_line 把行 clone 成 String 再解析
  （源 Bytes.unsafe_to_string 零拷贝）；非 UTF-8 行字节经
  from_utf8_lossy（源不查）。chunk 路径仍零拷贝原地解析。
- 表命中 clone 枚举盒（Reg Copy、Operand clone），源是共享盒；
  imm/st 缓存保留但同样 clone 出。
- 未做性能对标：快路径结构（pack/hot/slice 表/递归）原样保留，
  但 rattle 侧 HashMap/Vec 分配成本未测，不声称追平 OCaml 版速度。
- `--unproved` 档；带证明档未测。D_ascii 载荷类型变化与
  sink 队列 API 变化需 obj_encode 线程对齐（.rti 已是新 API）。

# sla build（工程 / 单文件 / SA 内存传输）

`build` 是面向用户的构建命令：一条命令从 `.sla` 到可执行文件。
默认（release）SA/asm **全内存不落盘**——前端 `compile_to_sa`
输出直接在内存里喂给后端 `Compile.load_source`，asm 直调进程内
emit-obj 核心（`Obj_encode.encode_string_classified`）出 `.o`；
核心分类拒绝时才回落 `as`（stdin 管道，asm 仍不落盘）并打印
`[build] fallback=as ...` 标记、汇总 `fallback=N`。
只有中间 `.o`（私有临时目录，链接后删除）与最终可执行文件落盘。

`--debug` **不 strip、保留符号/调试信息，仍然全内存编译**，
不自动落 SA；asm 经 `as --gdwarf-5`（stdin）带 DWARF。
SA 文件只在显式 dump 时生成：`--dump-sa`（正名，`--keep-sa`
为别名）写产物旁 `<stem>.sa`，或 `--emit sa`。`--debug` 与
`--strip` 互斥报错。

二进制名仍是 `sa`；`sa sla build ...` 是别名，装一个
`sla -> sa` 符号链接后即可直接 `sla build ...`。

## 用法

```sh
# 单文件 -> ./hello（hello / hello.sla 两种写法都行）
sla build hello.sla
sla build hello -o myprog

# 工程：无参数从当前目录向上找 config.toml（正名；
# sa.mod/sla.toml/sla.mod 兼容），入口 src/main.sla
#（或 main.sla），产物 <root>/target/<name>
sla build
sla build path/to/project
sla build path/to/project/config.toml
sla build hello.sla --debug   # 单文件调试：符号+DWARF，仍全内存
sla build hello.sla --dump-sa # 显式 dump 才生成 hello.sa

# 多单元：每单元 object 模式，运行时单元在内存合成
#（跨单元调用在调用方写 extern fn helper() -> i32;）
sla build main.sla helper.sla -o prog --jobs 4
```

工程文件正名 `config.toml`（`sa.mod`/`sla.toml`/`sla.mod`
保留兼容）：

```toml
# config.toml
name = "myapp"
entry = "src/main.sla"
# units = ["src/main.sla", "src/helper.sla"]
# debug = true            # 命令行 --debug 优先
# sla_version = "0.1.0"   # 与编译器不符响亮拒绝
# sla_epoch = 1
```

## 选项

| 选项 | 含义 |
|---|---|
| `-o out` | 输出路径（单文件默认 `./<stem>`，工程默认 `target/<name>`） |
| `--out-dir DIR` | 输出目录（产物名不变） |
| `--jobs N` | 多单元并行（默认核心数，上限 4） |
| `--emit exe\|obj\|asm\|sa` | 默认 exe；obj 只出 `.o` 不链接；asm/sa 单单元写文本（`-o -` 打到 stdout） |
| `--dump-sa`（别名 `--keep-sa`）/ `--keep-asm` | 显式 dump 才生成 SA / 汇编文本在输出旁（默认含 --debug 均不落盘） |
| `--strip` | 链接后 strip（与 `--debug` 互斥） |
| `--debug` | 不 strip、保留符号、DWARF（`as --gdwarf-5`），仍全内存不落 SA；`config.toml` 可写 `debug = true` |
| `--cold` / `--defcache` | 与 `build-sla` 同合同：默认冷（defcache 关，除非 `SLA_DEFCACHE` 已设） |
| `--timing` | stderr 打印分段汇总（units/jobs/sa_bytes/asm_bytes/total） |

静态链接 only（`--link=dynamic` 响亮拒绝）；无 `--cache-dir`。

## 实现要点

- 单文件 / 工程入口走 Whole 模式（整程序含运行时）：
  release/debug 均内存 SA -> 内存 asm -> emit-obj 核心
  （debug 改走 `as --gdwarf-5` 带 DWARF）-> `ld`；
  `.sa` 只在显式 `--dump-sa`/`--emit sa` 时生成。
- 版本/epoch：`config.toml` 的 `sla_version`/`sla_epoch`
  （或环境 `SLA_EXPECT_VERSION`/`SLA_EXPECT_EPOCH`）与编译器
  （现 0.1.0+epoch1）不符响亮拒绝 exit 2，不回退落盘；
  defcache 缓存键 envtag 已含 sla_version+sla_epoch。
- 多单元走 Object 模式；运行时单元由各单元 asm 中
  「引用了但未定义」的 builtin 名在内存合成 `@extern`
  声明后以 Runtime 模式发射，不需要手写 `runtime.sa`。
- 失败响亮：找不到工程、清单入口缺失、多单元输入非
  `.sla`、输出覆盖输入，全部 exit 2 并点名。

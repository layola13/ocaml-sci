# sla build（工程 / 单文件 / SA 内存传输）

`build` 是面向用户的构建命令：一条命令从 `.sla` 到可执行文件。
SA 文本**不落盘**——前端 `compile_to_sa` 的输出直接在内存里喂给
后端 `Compile.load_source`（与 `build-sla` 同一进程内路径）；
汇编文本也不落盘，经 stdin 管道喂给 `as -o unit.o -`。
只有中间 `.o`（私有临时目录，链接后删除）与最终可执行文件落盘。

二进制名仍是 `sa`；`sa sla build ...` 是别名，装一个
`sla -> sa` 符号链接后即可直接 `sla build ...`。

## 用法

```sh
# 单文件 -> ./hello（hello / hello.sla 两种写法都行）
sla build hello.sla
sla build hello -o myprog

# 工程：无参数从当前目录向上找 sa.mod / sla.toml / sla.mod，
# 入口 src/main.sla（或 main.sla），产物 <root>/target/<name>
sla build
sla build path/to/project

# 多单元：每单元 object 模式，运行时单元在内存合成
#（跨单元调用在调用方写 extern fn helper() -> i32;）
sla build main.sla helper.sla -o prog --jobs 4
```

工程清单（`sa.mod` 为 `sla init` 形式，`sla.toml`/`sla.mod`
为 key = "value" 形式）：

```toml
# sa.mod
package "myapp"

# sla.toml（可选 entry / units）
name = "myapp"
entry = "src/main.sla"
# units = ["src/main.sla", "src/helper.sla"]
```

## 选项

| 选项 | 含义 |
|---|---|
| `-o out` | 输出路径（单文件默认 `./<stem>`，工程默认 `target/<name>`） |
| `--out-dir DIR` | 输出目录（产物名不变） |
| `--jobs N` | 多单元并行（默认核心数，上限 4） |
| `--emit exe\|obj\|asm\|sa` | 默认 exe；obj 只出 `.o` 不链接；asm/sa 单单元写文本（`-o -` 打到 stdout） |
| `--keep-sa` / `--keep-asm` | 显式保留 SA / 汇编文本在输出旁（默认不落盘） |
| `--strip` | 链接后 strip |
| `--cold` / `--defcache` | 与 `build-sla` 同合同：默认冷（defcache 关，除非 `SLA_DEFCACHE` 已设） |
| `--timing` | stderr 打印分段汇总（units/jobs/sa_bytes/asm_bytes/total） |

静态链接 only（`--link=dynamic` 响亮拒绝）；无 `--cache-dir`。

## 实现要点

- 单文件 / 工程入口走 Whole 模式（整程序含运行时），
  一份内存 SA -> 一份内存 asm -> `as`（stdin）-> `ld`。
- 多单元走 Object 模式；运行时单元由各单元 asm 中
  「引用了但未定义」的 builtin 名在内存合成 `@extern`
  声明后以 Runtime 模式发射，不需要手写 `runtime.sa`。
- 失败响亮：找不到工程、清单入口缺失、多单元输入非
  `.sla`、输出覆盖输入，全部 exit 2 并点名。

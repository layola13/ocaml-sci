# RESULT inventory137 fsync（2026-12-21）

段：ocaml-sci inventory137 `fsync`（muse relay 74375 序30，ococ
实际调用频次 3；前一名 inventory136 execvpe 已完）。
基线：inventory136 头 `c67b802de7008b24743935bbeda9bb566b7bf615`
（隔离分支 `ruili-c-inventory136` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1145/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory137`，分支
`ruili-c-inventory137`，自基线 c67b802 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（常规 fd 形状一轮、pty 一轮）+ OCaml
`Unix.fsync` 同形 probe 一轮，全部形状一致：

- 成功 0、errno 不动：普通文件（写后 O_RDWR、O_RDONLY、
  O_WRONLY、重复 fsync）、目录 fd（O_RDONLY|O_DIRECTORY 与
  "."）、memfd、tmpfs（/dev/shm）文件。
- 失败 -1/EINVAL(22)：pipe 两端、socketpair 与 AF_INET socket、
  /dev/null、/dev/zero、标准流（pipe 形）、pty master 与 slave。
- 失败 -1/EBADF(9)：不存在的 fd（9999）、负 fd（-1）、已关闭
  fd、O_PATH fd。

## 实现

- `lib/interp.ml`：`"fsync"` arm（execvpe 后）；fd i32 截断，
  一次 `Unix.fsync`（close 形），成功 0 且 errno 不动，失败
  errno 经 unix_errno_code。
- `lib/emit_c.ml`：`fsync` 入外层声明门，execvpe 旁自声明
  `extern int fsync(int);`（hijack 名单早已有 fsync）；fs
  helper chunk 同名声明兼容。Windows 有 `_commit`、无 fsync，
  登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）：文件写后
  fsync、只读文件、目录 "." 成功；pipe 两端、socketpair、
  /dev/null EINVAL；坏 fd、负 fd、已关闭 fd EBADF；errno
  预置 42 逐项读回，pin 自建/清理 /tmp 一文件。双端逐字
  `fails=0 clean=0 e=42,42,42,22,22,22,22,9,9,9`。

## 验证

- fail-before：interp rc1 `unknown extern 'fsync'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'fsync'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=-1`；pin 双端
  （emit_c C -O1、interp）逐字
  `fails=0 clean=0 e=42,42,42,22,22,22,22,9,9,9`。
- 全量 suite：**1147 passed; 0 failed; 0 skipped**（基线
  1145/0 + 2 新 pin `emit_c fsync`、`interp fsync` 均 ok，
  无失败名）。
- checkpoint `248e9de`（unproven 标注，2 文件）；RESULT
  提交见头号回报。
- 本地盘可用 127,482,769,408 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **38**
  （39-1）。
- 登记限制：Windows 无 fsync 无声明（`_commit` 形状不同，
  不冒充）；EIO 等真实落盘错误形状未测（无故障注入手段），
  走 syscall 原样 errno。
- 下一名按 74375 序表续派（序31 getuid，频次 3），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

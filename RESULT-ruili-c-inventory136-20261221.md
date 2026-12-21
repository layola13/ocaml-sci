# RESULT inventory136 execvpe（2026-12-21）

段：ocaml-sci inventory136 `execvpe`（muse relay 74375 序29，ococ
实际调用频次 3；前一名 inventory135 shutdown 已完）。
基线：inventory135 头 `c08d0c56a774a227019e77e265bbaebf06a062bc`
（隔离分支 `ruili-c-inventory135` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1142/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory136`，分支
`ruili-c-inventory136`，自基线 c08d0c5 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（fork 子进程逐项，失败以 errno 为退出码）+
OCaml `Unix.execvpe` 同形 probe 一轮，全部形状一致：

- 成功替换进程像、永不返回。无斜杠名按调用者 environ 的 PATH
  查找——envp 里的 PATH 不参与查找、只进子进程环境（envp
  PATH=/nonexistent 仍找到 true；environ PATH 指向自建目录时
  envp PATH 坏也找到）；PATH 未设置走默认路径（找到 true）；
  空元素或 PATH="" 即当前目录；候选 EACCES 记住并继续查找，
  全失败才报 EACCES(13)（PATH 仅含不可执行文件时 13，
  其后有 /usr/bin/true 时成功）。含斜杠名直试（相对 ./ 亦然）。
- envp 是子进程全部环境（FOO 传递实测，无 `=` 的串亦透传）；
  argv[0] 为调用者拼写（custom0 实测 $0）；argv 中间 NULL
  即截断。
- 可执行但无 shebang 的文本文件走 /bin/sh 回退（exit 33 实测，
  $0 为脚本路径、$1 为原 argv[1]）；经 PATH 找到的脚本亦然。
- 失败 -1 + errno：不存在（无斜杠/斜杠/空名）ENOENT(2)，
  不可执行文件与目录 EACCES(13)，穿文件 ENOTDIR(20)，
  符号链接环 ELOOP(40)，超长名 ENAMETOOLONG(36)。
- NULL argv、空 argv（首槽 NULL）、NULL envp、空 envp 均可运行
  （空 argv/空环境）；NULL file glibc 段错误（子进程信号 11）。

## 实现

- `lib/interp.ml`：`"execvpe"` arm（shutdown 后）；file 走
  file_cstr（NULL 响亮陷阱，glibc 段错误的安全侧登记，同
  unlink 形）；argv/envp 按 8 字节指针槽逐个读至 NULL 终止
  （NULL 数组读作空数组，与实测一致；越界读零增长至终止槽，
  slack 模型；65536 项上限响亮）；一次 `Unix.execvpe`，失败
  errno 经 unix_errno_code。fork 子进程内成功 exec 替换子
  进程像，fork 段 _exit 边界不见它；失败返回子进程 SA 程序
  同 C；主进程成功 exec 替换宿主，即 C 进程边界本身。
- `lib/emit_c.ml`：`execvpe` 入外层声明门，shutdown 旁自声明
  `extern int execvpe(const char *, char *const *, char *const *);`
  （hijack 名单早已有 execvpe）；proc helper chunk 同名声明
  兼容。Windows 无 execvpe，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）+ interp
  loud 一项：六个进程内失败（不存在无斜杠/斜杠、空名、目录、
  穿文件、不可执行文件，errno 预置 42 逐项读回）+ 九个 fork
  子进程（PATH 查找 true、/bin/false、env 传递、argv0 自定义、
  NULL argv、空 argv、无 shebang 脚本 sh 回退、子进程失败
  返回后 exit 7、envp PATH 被查找忽略），父进程 waitpid 原始
  状态逐项核对并求和；双端逐字
  `fails=0 e=2,2,2,13,20,13 stsum=10496`。pin 自建/清理
  /tmp 两文件（不可执行文件与脚本）。

## 验证

- fail-before：interp rc1 `unknown extern 'execvpe'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'execvpe'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=-1`；pin 源码双端
  （interp、C -O1、C -O2）逐字
  `fails=0 e=2,2,2,13,20,13 stsum=10496`。
- 全量 suite：**1145 passed; 0 failed; 0 skipped**（基线
  1142/0 + 3 新 pin `emit_c execvpe`、`interp execvpe`、
  `interp execvpe loud` 均 ok，无失败名）。
- checkpoint `2bfbae6`（unproven 标注，2 文件）；RESULT
  提交见头号回报。
- 本地盘可用 127,589,720,064 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **39**
  （40-1）。
- 登记限制：NULL file glibc 段错误、interp 响亮陷阱（安全侧）；
  野 argv/envp 数组或元素指针响亮；Windows 无 execvpe 无声明；
  主进程成功 exec 替换宿主（C 边界本身，fork 子进程为正用形）。
- 下一名按 74375 序表续派（序30 fsync，频次 3），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

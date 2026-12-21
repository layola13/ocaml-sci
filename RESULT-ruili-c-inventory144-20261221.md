# RESULT inventory144 mkfifo（2026-12-21）

段：ocaml-sci inventory144 `mkfifo`（muse relay 74375 序37，
ococ 实际调用频次 1；前一名 inventory143 ioctl 已完）。
基线：inventory143 头 `e1f5cb7422e9287ac6264cd1090d19856fbfc6f9`
（隔离分支 `ruili-c-inventory143` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1165/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory144`，分支
`ruili-c-inventory144`，自基线 e1f5cb7 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（umask 022/077/0 切换，stat 读回）：

- 成功返回 0、errno 不动，创建 S_IFIFO。创建 mode 为
  mode & ~umask：0777 在 umask 022 下 0755、0666 在 077 下
  0600、0600 在 0 下 0600、0 为 0。与 mkdir 不同，
  setuid/setgid/sticky 位全保留：04755/02755/01755 读回
  完整，07777 读回 07777。
- mode 位超出 07777|S_IFIFO 失败 -1/EINVAL(22) 且不创建：
  0100644、020000、040000、0100000、-1 均实测；S_IFIFO
  位本身（010000）成功且 mode 0。OCaml Unix.mkfifo 同形
  probe 全一致（mode 原样透传，EINVAL 形状相同），故
  interp 直接用 Unix.mkfifo，无需 stub。
- 失败：二次 mkfifo、已存在普通文件、指向 fifo 的符号
  链接、dangling 链接、"."、"/" 均 -1/EEXIST(17)；父目录
  不存在、空串、新 fifo 带尾斜杠（mkdir 此形成功，mkfifo
  不）均 -1/ENOENT(2)；穿普通文件 -1/ENOTDIR(20)；超长
  路径 -1/ENAMETOOLONG(36)；NULL 路径 -1/EFAULT(14)。

## 实现

- `lib/interp.ml`：`"mkfifo"` arm（ioctl 后，mkdir 形状）。
  file_cstr 路径（NULL/野指针响亮陷阱，glibc EFAULT 处
  安全侧登记，与 mkdir/rmdir 同形）；mode i32 截断（C
  mode_t 声明 ABI 形，OCaml stub 恢复位形）；一次
  Unix.mkfifo，失败 errno 经 unix_errno_code；fs 家族
  interp 无 host-authority/policy 门，不新增。
- `lib/emit_c.ml`：`mkfifo` 入外层声明门，ioctl 旁自声明
  `extern int mkfifo(const char *, unsigned int);`；fs
  helper chunk 的同名声明兼容。Windows 无 mkfifo（chunk
  仅非 Windows 臂声明），登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp
  loud 检查，13 项 errno 预置 42 逐项读回：0777 成功
  is_fifo 且 owner 位全、二次 EEXIST、mode 0 读回 0、
  04755 setuid 位保留、父不存在/空串 ENOENT、"." 与
  已存在文件 EEXIST、穿文件 ENOTDIR、尾斜杠新 fifo
  ENOENT、0100644 EINVAL 且不创建（重试 0666 成功）、
  S_IFIFO 位本身成功 mode 0。双端逐字
  `fails=0 clean=0,0,0,0,0,0 e=42,17,42,42,2,2,17,17,20,2,22,42,42`；
  NULL loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'mkfifo'`；生成 C
  无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'mkfifo'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`（C -O1/-O2
  同）；pin 双端（interp/C -O1）逐字一致（上行）。
- 全量 suite：**1168 passed; 0 failed; 0 skipped**（基线
  1165/0 + 3 新 pin `emit_c mkfifo`、`interp mkfifo`、
  `interp mkfifo loud` 均 ok，无失败名）。
- checkpoint `5c703ec`（unproven 标注，3 文件 +307/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 126,863,892,480 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **31**
  （32-1）。
- 登记限制：NULL/野指针路径响亮陷阱（glibc EFAULT 处，
  mkdir/rmdir 同形安全侧）；Windows 无 mkfifo。
- 下一名按 74375 序表续派（序38 _Exit 起频次 0，读
  inventory108 RESULT 序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

# RESULT inventory134 utimes（2026-12-21）

段：ocaml-sci inventory134 `utimes`（muse relay 74375 序27，ococ
实际调用频次 6；前一名 inventory133 socketpair 已完）。
基线：inventory133 头 `4582d2e79cc09d6d984351a73900cbdc6b8e71a5`
（隔离分支 `ruili-c-inventory133` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1138/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory134`，分支
`ruili-c-inventory134`，自基线 4582d2e 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮（设置读回、NULL times、链接、失败形、校验序）：

- 成功 0、errno 不动；struct timeval[2]（tv_sec/tv_usec i64 对，
  偏移 0/8/16/24）设置后 stat 读回 atim/mtim 秒与微秒精确
  （nsec = usec*1000），含 epoch（0/999999）与负 tv_sec
  （-1000000.500000、-1.000001 读回 -1 秒 1000 纳秒）。
- NULL times 置 atime/mtime 为当前时间（两字段同刻）。
- 符号链接跟随：目标时间改变、链接自身 lstat 时间不变；目录可设。
- 失败 -1：dangling/不存在/空路径 ENOENT(2)，NULL 路径
  EFAULT(14)，过长 ENAMETOOLONG(36)，穿文件与文件尾斜杠
  ENOTDIR(20)。
- tv_usec 越界（1000000、2000000、-1）-1/EINVAL(22)，文件时间
  不变；路径先于 tv_usec 校验（不存在+坏 usec 是 ENOENT，
  NULL 路径+坏 usec 是 EFAULT）。

## 实现

- `lib/pty_stubs.c` 新增 `sa_utimes` stub：Unix.utimes 浮点秒
  载不动大 tv_sec 下的微秒、且无越界 tv_usec 的 EINVAL 形，
  故 32 字节 timeval[2] 镜像（空串 = NULL times）直传 glibc，
  校验序与 errno 由 glibc 自持；返回 0 或 -errno。
- `lib/interp.ml`：`"utimes"` arm（symlink 后）；路径 file_cstr
  （NULL/野响亮陷阱，link/stat/access 安全侧分歧，glibc 为
  EFAULT）；times NULL 传空镜像，野指针响亮 Runtime_error
  （glibc 读时 segfault），短块零增长（slack 模型）；失败
  errno_set 后 -1，成功 0 errno 不动。
- `lib/emit_c.ml`：`utimes` 入声明门控名单（外层门与自声明
  两处），symlink 旁自声明
  `extern int utimes(const char *, const void *);`；fs helper
  chunk 的同名声明兼容。Windows `_utime` 形状不同，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）：设置
  读回 atim/mtim 秒与纳秒、NULL times 置今、链接跟随、
  dangling/不存在/空 ENOENT、穿文件 ENOTDIR、usec 越界
  EINVAL 且文件不变、不存在+坏 usec ENOENT（路径先判）、
  usec -1 EINVAL；errno 预置 42 逐项读回，双端逐字
  `fails=0 clean=0,0,0 e=42,42,42,2,2,2,20,22,2,22`。
  pin 的 tv_sec 取小值：interp stat arm 时间为浮点秒
  （inventory113 形状），1e9 量级秒的 nsec 读回不精确
  （首轮 pin 1139/1 唯一失败即此，fails=2 两纳秒项，
  errno 序全对）；C 端任意量级精确，probe 实测。登记为
  既有 stat 形状限制，非本段引入。

## 验证

- fail-before：interp rc1 `unknown extern 'utimes'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'utimes'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`，stat 读回
  atim/mtim 微秒精确，自声明就位。
- 全量 suite：**1140 passed; 0 failed; 0 skipped**（基线
  1138/0 + 2 新 pin `emit_c utimes`、`interp utimes` 均 ok，
  无失败名）。
- checkpoint `a4631b1`（unproven 标注，4 文件 +338/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 127,684,747,264 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **41**
  （42-1）。
- 登记限制：NULL/野路径响亮陷阱（glibc EFAULT）；野 times
  响亮（glibc segfault）；短 times 块零增长；interp stat
  浮点秒 nsec 读回大秒不精确（既有形状）；Windows `_utime`
  无声明。
- 下一名按 74375 序表续派（序28 shutdown，频次 4），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

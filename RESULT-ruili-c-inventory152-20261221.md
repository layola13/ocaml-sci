# inventory152 fchown 真实现（2026-12-21）

muse relay 74375 序45（ococ 频次 0，closedir 之后）。基线
inventory151 头 `190293f4770e7b991eb52ac54f14e8f0a190e59d`
（全量 suite 1185/1 ssh flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory152`，分支
`ruili-c-inventory152`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，root，errno 预置 42，-fno-builtin）

- 成功 0、errno 不动，uid/gid 精确设置（1000/1001 读回）；
  任一侧 -1 保持该侧（-1/-1 全保持、0/-1 只改 uid）；
  uid/gid 传 4294967295 与 -1 同形（保持不变）。
- 只读 fd 与目录 fd 均成功；经符号链接打开的 fd 改目标
  （1111/1112 读回），链接本身不变。
- 内核在 fchown 时清 setuid/setgid 位：04755、02755 均
  读回 0755。
- 坏 fd、负 fd、已关闭 fd、O_PATH fd 均 -1/EBADF(9)。

## 实现

- interp `"fchown"` arm（closedir 后，fsync fd 形状 +
  chown uid/gid 形状）：fd/uid/gid i32 截断、一次
  `Unix.fchown`，失败 errno 经 unix_errno_code。
  fs 家族 interp 无 host-authority/policy 门，不新增；
  core `sa_fs_fchown` 本已同形调用 Unix.fchown。
- 登记残项 symlink-target/fchown 与本段关系：该残项指
  core `sa_fs_lchown` 落在 Unix.chown（跟随链接、非链接
  本身）的待裁定项；本段 libc direct 名是 fd 形，无
  symlink-target 问题，残项不动。
- emit_c 外层声明门 + closedir 旁自声明
  `extern int fchown(int, unsigned int, unsigned int);`；
  fs helper chunk 同声明兼容。Windows 无 fchown 登记。
- 双端 pin 8 项逐字
  `fails=0 clean=0 e=42,42,42,42,42,9,9,9`
  （含 metadata uid/gid 读回、setuid 位清除、只读 fd、
  已关闭/负/9999 fd EBADF）；O_PATH 形状 probe 实测
  EBADF，但 interp open 拒绝 O_PATH 旗标本身，pin 不含
  该项（首轮全量因此 interp pin 失败，修正后重跑）。
  fail-before 双端确认（interp unknown extern rc1、
  生成 C 隐式声明 -Werror 失败），pass-after 最小 probe
  双端逐字 `r=-1 e=9`（C -O1/-O2 一致）。

## 读数

- checkpoint `2f8a111`（unproven 标注，3 文件
  +242/-1）先行，pin 修正 checkpoint `d5c0799`，RESULT
  提交在后。
- 全量 suite：**1187 passed; 1 failed; 0 skipped**
  （基线 1185/1 + 2 新 pin `emit_c fchown`、
  `interp fchown` 全 ok）。唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky，
  与本段无关。
- 本地盘可用 126,150,615,040 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **23**（24-1）。下一名序46 freeifaddrs（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

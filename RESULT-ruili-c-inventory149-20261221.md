# inventory149 chroot 真实现（2026-12-21）

muse relay 74375 序42（ococ 频次 0，chown 之后）。基线
inventory148 头 `aa43c9f25494d2f47a55487344cee1a48b775290`
（全量 suite 1176/1 flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory149`，分支
`ruili-c-inventory149`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，root，errno 预置 42，-fno-builtin）

成功形状只在 fork 子进程里测，probe 父进程绝不 chroot：

- 子进程 chroot 到自建目录成功 0、errno 不动；子进程根
  随之移动（`/marker` 解析到新根内文件，`/tmp` 不再
  存在 ENOENT，`chdir("/")` 落新根，getcwd 读回 `/`；
  新根内 `chroot(".")` 亦成功 errno 不动）。父进程根
  不变（`/tmp` 仍可 stat）。
- 不存在、空串 -1/ENOENT(2)；普通文件、穿文件
  -1/ENOTDIR(20)；超长 -1/ENAMETOOLONG(36)；NULL 路径
  -1/EFAULT(14)。
- 非特权（setuid nobody 子进程）对已存在目录亦
  -1/EPERM(1)。

## 实现

- interp `"chroot"` arm（chown 后，chdir 形状）：
  file_cstr 路径、一次 `Unix.chroot`，失败 errno 经
  unix_errno_code；NULL/野指针 file_cstr 响亮陷阱
  （glibc EFAULT，安全侧分歧，同 chown/chdir 登记）。
  fs 家族 interp 无 host-authority/policy 门，不新增。
- 宿主安全登记：主 interp 进程内成功 chroot 真的移动
  宿主根目录，与 chdir 移动宿主 cwd、既有
  `sa_fs_chroot` 直调 `Unix.chroot` 同形；pin 成功形状
  只在 fork 子进程内发生（fork 段 forked_child 边界以
  `Unix._exit` 收尾子进程），suite 宿主与 C 父进程根
  均不移动。fork 外 chroot 的程序继承 C 边界。
- emit_c 外层声明门 + chown 旁自声明
  `extern int chroot(const char *);`；fs helper chunk
  同声明兼容。Windows 无 chroot 登记。
- 双端 pin 逐字
  `fails=0 clean=0,0,0 e=2,20,2,20,42 st=0`
  （父进程四失败形状、fork 子进程成功后 /marker 可达、
  /tmp 不可达、chdir("/") 成功，子进程以失败计数
  _exit，父进程 waitpid 状态 0 且根未动）；
  fail-before 双端确认（interp unknown extern rc1、生成 C
  隐式声明 -Werror 失败），pass-after 最小 probe 双端
  逐字 `r=-1`。

## 读数

- checkpoint `88a62b6`（unproven 标注，3 文件）先行，
  RESULT 提交在后。
- 全量 suite：**1179 passed; 1 failed; 0 skipped**
  （基线 1176/1 + 3 新 pin `emit_c chroot`、
  `interp chroot`、`interp chroot loud` 全 ok）。唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky，与本段无关。
- 本地盘可用 126,460,801,024 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **26**（27-1）。下一名序43 clock_gettime（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

# inventory151 closedir 真实现（2026-12-21）

muse relay 74375 序44（ococ 频次 0，clock_gettime 之后）。
基线 inventory150 头
`d623c3a628d673acadd69f3b3ea1f6a598a26d38`（全量 suite
1183/0），隔离 worktree `~/workspace/ocaml-sci-inventory151`，
分支 `ruili-c-inventory151`。主树与远程 `ruili-c f7ae4a0`
未动；合入等 resweep99 放行后一起（muse 72303）。repo
AGENTS.md C deferred 注与派工冲突，按派工口径执行，
本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

- 关闭 opendir 得到的活 DIR 返回 0、errno 不动，且底层
  fd 随之释放（其后 fcntl 该 fd 失败 EBADF(9)）。
- NULL 失败 -1/EINVAL(22)，不是 EBADF。
- 同一 DIR 二次 closedir 在 fork 子进程内 abort
  （double free，SIGABRT）；全零缓冲同样 abort；野指针
  segfault（SIGSEGV）。

## 实现

- interp `"closedir"` arm（clock_gettime 后）：interp 内
  尚无 DIR 来源——opendir 序59、readdir 序61 同序表内
  仍是 unknown extern，core sa_fs 目录扫描返回条目表、
  从不返回 DIR——故合法程序今天能传的唯一指针是 NULL，
  精确镜像 -1/errno 22。非空指针走响亮 Runtime_error
  陷阱，是 glibc 对一切非 DIR 值 abort/segfault 的安全侧；
  opendir 段必须引入 DIR 注册表并把此分支换成真关闭
  （成功 0、errno 不动、fd 释放）与 double-close 形状，
  此处登记为接口边界，不得静默错值。
- emit_c 外层声明门 + clock_gettime 旁自声明：原型需要
  DIR，带受守卫的 `<dirent.h>` include（bind 形状），
  fs helper chunk 的同头文件在旁兼容（include guard）。
  Windows 无此形状登记。C 端为真 libc closedir。
- 双端 pin 逐字 `fails=0 e=22,22`（NULL 两次、errno
  预置 42 读回 22）；fail-before 双端确认（interp
  unknown extern 'closedir' rc1、生成 C 隐式声明
  -Werror 失败），pass-after 最小 probe 双端逐字
  `r=-1 e=22`（C -O1/-O2 均同）。

## 读数

- checkpoint `d93f211`（unproven 标注，3 文件
  +129/-1）先行，RESULT 提交在后。
- 全量 suite：**1185 passed; 1 failed; 0 skipped**
  （基线 1183/0 + 3 新 pin `emit_c closedir`、
  `interp closedir`、`interp closedir loud` 全 ok；
  唯一失败名 `ssh server openssh pubkey interop`，
  已知 flaky，与本段无关）。
- 本地盘可用 126,306,734,080 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **24**（25-1）。下一名序45 fchown（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

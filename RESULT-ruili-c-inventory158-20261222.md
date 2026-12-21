# inventory158 getppid 真实现（2026-12-22）

muse relay 74375 序51（ococ 频次 0，getpeername 之后）。
基线 inventory157 头 `69ef377be7ccdf010362f12665af22d7df1eda6f`
（全量 suite 1202/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory158`，分支
`ruili-c-inventory158`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮 + OCaml `Unix.getppid` 同形 probe 一轮，
形状一致：

- 返回父进程 pid，正、重复调用同值、不等于自身 pid，
  errno 不动，永不失败。
- fork 子进程读到的 getppid 等于 fork 进程的 pid，
  errno 不动。
- 孤儿 reparent：中间父进程 fork 孙进程后立即退出，
  孙进程 getppid 不再等于中间父进程 pid、仍为正、
  errno 不动（新父为 init 或最近 subreaper，无固定值
  可 pin，登记）。

## 实现

- interp `"getppid"` arm（getpeername 后，getpid 形）；
  一次 `Unix.getppid`，errno 不动。身份为调用者自身
  父进程（interp 下为解释器进程的父进程、C 端为生成
  程序的父进程），与 getpid/getuid/getgid 同口径。
- emit_c 外层声明门 + getpeername 旁自声明
  `extern int getppid(void);`，与 proc helper chunk 的
  同名声明逐字一致、并存兼容。Windows 无此形状，
  登记。
- 双端 pin（emit_c + interp 各一）：正、重复同值、
  errno 预置 42 逐项读回、fork 子进程读 getppid
  等于父 getpid 且 errno 不动（子进程以退出码回报，
  父 waitpid 核 st=0）。双端逐字
  `fails=0 e=42,42,42 st=0`。

## 验证

- fail-before：interp rc1 `unknown extern 'getppid'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'getppid'`。
- pass-after：同最小 probe 双端 rc0 逐字 `ok=1 e=42`
  （C -O1/-O2 同）；pin 双端逐字
  `fails=0 e=42,42,42 st=0`（C -O1/-O2 同）。
- checkpoint `21bfbac`（unproven 标注，3 文件
  +157/-1）先行，RESULT 提交在后。
- 全量 suite **1205 passed; 0 failed; 0 skipped**
  （基线 1202/1 + 2 新 pin `emit_c getppid`、
  `interp getppid` 全 ok；基线 tls flaky 本轮通过，
  无失败名），7m1s。
- 本地盘可用 125,719,908,352 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **17**（18-1）。下一名序52 getsockopt（频次 0）。
- 登记限制：Windows 无 getppid 形状无声明；孤儿
  reparent 目标（init/subreaper）宿主相关，不 pin
  固定值。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

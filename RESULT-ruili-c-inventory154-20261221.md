# inventory154 getgid 真实现（2026-12-21）

muse relay 74375 序47（ococ 频次 0，freeifaddrs 之后）。
基线 inventory153 头 `8e3a8aabf77c8fb355204331f39b3cfef142dcd3`
（全量 suite 1190/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory154`，分支
`ruili-c-inventory154`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮 + OCaml `Unix.getgid` 同形 probe 一轮，
形状一致（宿主以 root 运行，gid/egid 均为 0）：

- 返回真实 gid，重复调用同值，errno 不动，永不失败。
- 真实 gid 而非有效 gid：子进程 `setegid(1000)` 后 getgid
  仍读 0、getegid 读 1000；`setgid(65534)` 后两者均读
  65534；`setregid(1000,2000)` 后 getgid=1000、
  getegid=2000。父进程不受子进程影响。
- OCaml `Unix.getgid` 同形：本进程 0，fork 子进程
  setgid(65534) 后读 65534（OCaml Unix 无 setegid 绑定，
  真实/有效分离以 C probe 为据）。

## 实现

- interp `"getgid"` arm（freeifaddrs 后，getuid 形）；
  一次 `Unix.getgid`，errno 不动。身份为调用者自身真实
  gid（interp 下为解释器进程、C 端为生成程序），与
  getpid/getuid 同口径。
- emit_c 外层声明门 + freeifaddrs 旁自声明
  `extern unsigned int getgid(void);`，与 proc helper
  chunk 的同名声明逐字一致、并存兼容（gid_t 为
  unsigned int）。Windows 无 gid，登记。
- 双端 pin（emit_c + interp 各一）：非负、重复同值、
  errno 预置 42 逐项读回、fork 子进程读同 gid 且 errno
  不动（子进程以退出码回报，父 waitpid 核 st=0）。
  双端逐字 `fails=0 e=42,42,42 st=0`。

## 验证

- fail-before：interp rc1 `unknown extern 'getgid'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'getgid'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0 e=42`
  （C -O1/-O2 同）；pin 双端逐字
  `fails=0 e=42,42,42 st=0`。
- checkpoint `90896b8`（unproven 标注，3 文件
  +149/-1）先行，RESULT 提交在后。
- 全量 suite 首跑 **1192 passed; 1 failed; 0 skipped**
  （基线 1190/1 + 2 新 pin `emit_c getgid`、
  `interp getgid` 全 ok；唯一失败名
  `emit_c core_http_server_ws`），同树复跑
  **1193 passed; 0 failed; 0 skipped**，该失败名确认为
  ws 网络形 flaky，与本段无关。
- 本地盘可用 126,052,327,424 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **21**（22-1）。下一名序48 gethostbyaddr（频次 0）。
- 登记限制：Windows 无 gid 无声明；C 端声明取
  unsigned int 与 proc chunk 一致，overflowgid
  （4294967295）在 C 端读作大正数、interp
  `Unix.getgid` int 形读作 -1，仅 overflow gid 宿主
  可见，登记；getegid 不在本段范围（序表外另名）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。

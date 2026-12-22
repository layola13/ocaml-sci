# inventory174 setuid 真实现（2026-12-22）

muse 74375 序67（ococ 频次 0；前一名
inventory173 setgroups 已完；inventory166
opendir、169 recvfrom 停在执行风险检查等用户
本人放行，均维持不碰）。授权：muse 派单按
用户指令 + 用户 2026-12-17 主动令 +
2026-12-22 09:49「继续做你的工作」。基线
inventory173 头
`12192d9337fa1bd5f63b5afe1465c4add9ad6c99`（全量
suite 1243/0），隔离 worktree
`~/workspace/ocaml-sci-inventory174`，分支
`ruili-c-inventory174`。主树与远程 `ruili-c
f7ae4a0` 未动，未推送、未发 relay，完工回报
父级核推；合入等 resweep99 放行后一起（muse
72303）。repo AGENTS.md C deferred 注与派工
冲突，按派工口径执行，本文件登记。setgid 段
（inventory172）同形对照；truncate 为下一名，
本段只做 setuid。本机 shell 为 uid=0，probe
与 pin 的改 uid 调用全部只在 fork 子进程，
宿主进程凭据从未被改。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（-O1/-O2 输出逐字同；改 uid
调用全在 fork 子进程，父进程 uid/euid 前后
不变；getresuid 回读核对；OCaml Unix.setuid
探针一致）：

- 成功形：恒等 setuid(euid) 返回 0，errno
  不动。特权（euid 0）setuid(3000) 后
  getresuid 读 3000,3000,3000，real/effective/
  saved 全变；setuid(65535) 同。
- 非特权形：setreuid(1000,2000) 后
  setuid(1000)（real）与 setuid(2000)（saved）
  成功，只移 effective；setuid(3000)、
  setuid(65534) 均 -1/EPERM(1)。root
  setuid(65535) 降权后 setuid(0)、
  setuid(1000) 均 -1/EPERM(1)。
- 无效 uid：setuid(-1) 即 4294967295，特权与
  非特权均 -1/EINVAL(22)。沙箱形：本机
  user-namespace uid_map 为 0..65535，
  setuid(99999) 未映射 uid 连 root 都
  -1/EINVAL(22)；环境形，不入 pin，登记。
- 宽参截断：2^32+euid 双端截断为 uid_t，
  恒等成功；-(2^32+1) 截断为 -1，
  -1/EINVAL(22)。

## 实现

- interp `"setuid"` arm（setgroups arm 后）：
  一次 Unix.setuid，成功 0/errno 不动，
  Unix_error 经 unix_errno_code 写 errno 槽
  返回 -1（setgid 形）。凭据改变真实且非特权
  可不可逆，与 C 端同；pin 成功形只在 fork
  子进程经退出状态报，进程内只测恒失败的
  -1/EINVAL 形，suite 宿主凭据不动。
- emit_c 外层声明门 + setgroups 旁自声明
  `extern int setuid(unsigned int);`，与 proc
  helper chunk 的同名声明兼容。C 端为真 libc
  setuid。Windows 无 uid，登记。
- pin 两形（双端）：真值一（进程内
  setuid(-1) -1/EINVAL；fork 子进程恒等
  setuid(getuid()) 成功 errno 不动 getuid
  不变，经退出状态报），逐字
  `fails=0 e=22,42 st=0`；宽参一（进程内
  setuid(-(2^32+1)) 截断 -1/EINVAL；fork
  子进程 setuid(2^32+getuid()) 截断恒等
  成功），逐字 `fails=0 e=22 st=0`。EPERM
  非特权形与未映射 uid 形 probe 实测登记，
  不入 pin（pin 宿主为 root，进程内无法
  确定性复现非特权形）。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'setuid'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'setuid'`。
- pass-after：同 probe 双端逐字 `r=-1 e=22`
  （interp、生成 C -O1/-O2）。
- checkpoint `9cd4f96`（实现）与 `ae33f9a`
  （pin）unproven 标注先行，RESULT 提交在后。
- 全量 suite **1246 passed; 1 failed; 0
  skipped**（基线 1243/0 总数 1243 + 4 新 pin
  `emit_c setuid`、`interp setuid`、
  `emit_c setuid wide`、`interp setuid wide`
  全 ok，总数 1247；唯一失败名
  `tls server asm 1302 mtls openssl`，已知
  flaky，与本段无关）。suite 残留已清，
  工作树干净。
- 本地盘可用 124,053,757,952 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **3**（4-1：opendir, recvfrom,
  truncate）。下一名序68 truncate；
  opendir/recvfrom 等用户本人放行，落地后
  opendir 须接 DIR 注册表、兑现
  closedir/readdir 响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

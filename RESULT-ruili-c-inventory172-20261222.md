# inventory172 setgid 真实现（2026-12-22）

muse 74375 序65（ococ 频次 0；前一名
inventory171 sendto 已完；inventory166
opendir、169 recvfrom 停在执行风险检查等用户
本人放行，均维持不碰）。授权：muse 派单按
用户指令 + 用户 2026-12-17 主动令 +
2026-12-22 09:49「继续做你的工作」。基线
inventory171 头
`05c65c1e15ce05831b63b187dd1160b4ec75f926`（全量
suite 1236/0），隔离 worktree
`~/workspace/ocaml-sci-inventory172`，分支
`ruili-c-inventory172`。主树与远程 `ruili-c
f7ae4a0` 未动，未推送、未发 relay，完工回报
父级核推；合入等 resweep99 放行后一起（muse
72303）。repo AGENTS.md C deferred 注与派工
冲突，按派工口径执行，本文件登记。getgid 段
（inventory154）同形对照；setuid/setgroups 为
后续名，本段只做 setgid。本机 shell 为 uid=0，
probe 与 pin 的成功形全部只在 fork 子进程，
宿主进程凭据从未被改。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（-O1/-O2 输出逐字同，md5 同；
改凭据调用全在 fork 子进程，父进程
uid/gid/egid 前后不变）与 OCaml Unix.setgid
probe（同为子进程）：

- 恒等形：setgid(egid) 返回 0，errno 不动，
  getgid/getegid 不变。OCaml 侧同。
- 特权形：setregid(1000,2000) 后 setgid(3000)
  返回 0，real/effective 全变 3000（saved 同
  变，POSIX 特权形）。
- 非特权形：setregid(1000,2000) 后
  setuid(65534) 降权，setgid(1000)（real）与
  setgid(2000)（saved）均成功且只移 effective
  gid，setgid(3000) -1/EPERM(1)；降权后
  setgid(65534) 同 -1/EPERM(1)。
- 无效 gid：setgid(-1) 即 4294967295 特权与
  非特权均 -1/EINVAL(22)，OCaml
  Unix.setgid (-1) 同 EINVAL。沙箱形：本机
  user-namespace gid_map 为 0..65535，
  setgid(99999) 未映射，特权（root 子进程）与
  非特权均 -1/EINVAL(22)，OCaml 侧同；
  setgid(65534) 特权子进程成功全变 65534。
  99999 形为环境形，不入 pin，登记。
- 宽参截断：2^32+egid 经 gid_t 原型截断为
  egid 恒等成功，errno 不动；OCaml
  Unix.setgid (2^32+egid) 同（stub 截断）。

## 实现

- interp `"setgid"` arm（sendto arm 后）：一
  次 Unix.setgid（参数 Int64.to_int，宽参在
  stub 截断 gid_t，与 C 端原型截断一致）；
  成功 VInt 0、errno 不动，Unix_error 经
  unix_errno_code 写 errno 槽返回 -1（setsid
  形）。凭据改变真实且非特权可不可逆，与 C
  端同（chroot/setsid 形）；pin 成功形只在
  fork 子进程（forked_child 边界以 Unix._exit
  收尾，suite 宿主凭据不动），进程内只测恒
  失败的 -1/EINVAL 形。
- emit_c 外层声明门 + sendto 旁自声明
  `extern int setgid(unsigned int);`，与 proc
  helper chunk 的同名声明兼容（gid_t 为
  unsigned int，-1 读作无效 gid 4294967295
  失败 EINVAL，与 interp 形一致）。C 端为真
  libc setgid。Windows 无 gid，登记。
- pin 四形：双端真值一（进程内 setgid(-1)
  -1/EINVAL、fork 子进程恒等
  setgid(getgid()) 成功 errno 不动 gid 不变
  经退出状态报、父 errno 不动），逐字
  `fails=0 e=22,42 st=0`；双端宽参一
  （i64 形参：进程内 setgid(-4294967297)
  截断 -1/EINVAL、子进程 setgid(2^32+gid)
  截断恒等成功），逐字 `fails=0 e=22 st=0`。
  EPERM 非特权形 probe 实测登记，不入 pin
  （pin 宿主为 root 且 setuid 未实现，无法在
  进程内确定性复现）。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'setgid'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'setgid'`。
- pass-after：同 probe 双端逐字 `r=0 e=42`
  （interp、生成 C -O1/-O2）。
- checkpoint `2ca0426`（实现）与 `c38835d`
  （pin）unproven 标注先行，RESULT 提交在后。
- 全量 suite **1240 passed; 0 failed; 0 skipped**
  （基线 1236/0 总数 1236 + 4 新 pin `emit_c
  setgid`、`interp setgid`、`emit_c setgid
  wide`、`interp setgid wide` 全 ok，总数
  1240）。suite 残留已清，工作树干净。
- 本地盘可用 124,280,659,968 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **5**（6-1：opendir, recvfrom,
  setgroups, setuid, truncate）。下一名序66
  setgroups；opendir/recvfrom 等用户本人
  放行，落地后 opendir 须接 DIR 注册表、兑现
  closedir/readdir 响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

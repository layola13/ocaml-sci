# inventory173 setgroups 真实现（2026-12-22）

muse 74375 序66（ococ 频次 0；前一名
inventory172 setgid 已完；inventory166
opendir、169 recvfrom 停在执行风险检查等用户
本人放行，均维持不碰）。授权：muse 派单按
用户指令 + 用户 2026-12-17 主动令 +
2026-12-22 09:49「继续做你的工作」。基线
inventory172 头
`b3b028dddcf0b46a6aa7b5d97adf7cf9fe8cbb5f`（全量
suite 1240/0），隔离 worktree
`~/workspace/ocaml-sci-inventory173`，分支
`ruili-c-inventory173`。主树与远程 `ruili-c
f7ae4a0` 未动，未推送、未发 relay，完工回报
父级核推；合入等 resweep99 放行后一起（muse
72303）。repo AGENTS.md C deferred 注与派工
冲突，按派工口径执行，本文件登记。setgid 段
（inventory172）同形对照；setuid 为下一名，
本段只做 setgroups。本机 shell 为 uid=0，
probe 与 pin 的改组调用全部只在 fork 子进程，
宿主进程组集从未被改。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（-O1/-O2 输出逐字同；改组调用
全在 fork 子进程，父进程组集前后不变；
getgroups 回读核对）：

- 成功形：setgroups(3,{1000,2000,3000}) 返回
  0，errno 不动，回读 [1000,2000,3000]；内核
  排序且保留重复（{3000,1000,3000} 回读
  [1000,3000,3000]，{5000,100,5000,100} 回读
  [100,100,5000,5000]）。setgroups(65536, list)
  成功（NGROUPS_MAX 本机 65536）。
- 清空形：setgroups(0,NULL) 返回 0 回读空集；
  size 0 不读 list，野指针 (gid_t*)0x1 同样
  成功，errno 不动。
- size 截断：glibc wrapper 把 size_t 截断为
  int。2^32 清空成功，2^32+1 设一组成功，
  2^33+2 设两组成功；2^31、2^31+1、-1、
  65537、2^32+65537 均 -1/EINVAL(22)，且
  size 无效先于 list 判定（NULL list 同
  EINVAL 不 EFAULT）。
- list 判定：有效正 size 下 NULL 或野 list
  -1/EFAULT(14) 不崩；list 含无效 gid
  4294967295（-1）-1/EINVAL(22)。沙箱形：
  本机 user-namespace gid_map 为 0..65535，
  list 含 65536/99999 未映射 gid 连 root 都
  -1/EINVAL(22)，65535 成功；环境形，
  不入 pin，登记。
- 非特权形：子进程 setuid(65534) 降权后
  setgroups 一律 -1/EPERM(1)，且权限判定
  先于参数判定（设组、清空、负 size、NULL
  list 全 EPERM）。

## 实现

- interp `"setgroups"` arm（setgid arm 后）：
  经 `lib/pty_stubs.c` 新 stub `sa_setgroups`
  真调 libc setgroups（Unix.setgroups 只收
  int array，表达不了 NULL list 与越界 size
  形），errno 预置装入，内核保留自身判定
  顺序与 errno（EPERM 先于参数、EINVAL size
  先于 list、EFAULT、坏 gid EINVAL 全精确）。
  原始 i64 size 原样直通，glibc wrapper 截断
  与 C 端逐字一致。list 三态：截断 size 在
  1..65536 时镜像 size*4 字节、块尾零生长
  （bind 形）；NULL list 直通 NULL + size 原样
  （有效 size 为内核 EFAULT 形，size 0/越界
  内核只判权限与 size 不读 list）；截断 size
  为 0 或越界时非 NULL list 同样以 NULL 直通
  （野 list 在这些 size 下与实测逐字一致）。
  有效正 size 下野 list 响亮陷阱，glibc 为
  -1/EFAULT（accept 安全侧，登记）。
  组集改变真实且非特权可不可逆，与 C 端同
  （setgid 形）；pin 成功形只在 fork 子进程
  经退出状态报，进程内只测恒失败的
  EINVAL/EFAULT 形，suite 宿主组集不动。
- emit_c 外层声明门 + setgid 旁自声明
  `extern int setgroups(size_t, const unsigned
  int *);`，与 proc helper chunk 的同名声明
  兼容。C 端为真 libc setgroups。Windows 无
  补充组，登记。
- pin 三形：双端真值一（进程内
  setgroups(-1)/setgroups(65537)/
  setgroups(2147483648) 均 -1/EINVAL、
  setgroups(1,NULL) -1/EFAULT、list 含 -1
  gid -1/EINVAL；fork 子进程设三组、宽 size
  2^32+1 截断设一组、setgroups(0,NULL)、
  setgroups(0,野指针)、宽 size 2^32 截断
  清空全成功 errno 不动，经退出状态报），
  逐字 `fails=0 e=22,22,14,22,22 st=0`；
  interp loud 一（有效 size 野 list 响亮
  陷阱）。EPERM 非特权形与未映射 gid 形
  probe 实测登记，不入 pin（pin 宿主为 root
  且 setuid 未实现，无法在进程内确定性
  复现）。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'setgroups'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function
  'setgroups'`。
- pass-after：同 probe 双端逐字 `r=-1 e=22`
  （interp、生成 C -O1/-O2）。
- checkpoint `63fc528`（实现）与 `45f46b7`
  （pin）unproven 标注先行，RESULT 提交在后。
- 全量 suite **1243 passed; 0 failed; 0
  skipped**（基线 1240/0 总数 1240 + 3 新 pin
  `emit_c setgroups`、`interp setgroups`、
  `interp setgroups loud` 全 ok，总数 1243）。
  suite 残留已清，工作树干净。
- 本地盘可用 124,163,145,728 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **4**（5-1：opendir, recvfrom,
  setuid, truncate）。下一名序67 setuid；
  opendir/recvfrom 等用户本人放行，落地后
  opendir 须接 DIR 注册表、兑现
  closedir/readdir 响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

# inventory175 truncate 真实现（2026-12-22）

muse 74375 序68（ococ 频次 0；前一名
inventory174 setuid 已完；inventory166
opendir、169 recvfrom 停在执行风险检查等用户
本人放行，均维持不碰）。本段为 74375 序表
末名，完后序表只剩被拦的 opendir/recvfrom
两名等用户放行。授权：muse 派单按用户指令
+ 用户 2026-12-17 主动令 + 2026-12-22 09:49
「继续做你的工作」。基线 inventory174 头
`b6ab80a293cf58bce3a0ad8f7c907229799f7c64`
（全量 suite 1246/1 tls flaky），隔离
worktree `~/workspace/ocaml-sci-inventory175`，
分支 `ruili-c-inventory175`。主树与远程
`ruili-c f7ae4a0` 未动，未推送、未发 relay，
完工回报父级核推；合入等 resweep99 放行后
一起（muse 72303）。repo AGENTS.md C deferred
注与派工冲突，按派工口径执行，本文件登记。
utimes 段（inventory134）与文件族同形对照。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（-O1/-O2 输出逐字同；stat
回读核对；本机 shell uid=0）：

- 成功形：返回 0，errno 不动。缩短保留前缀
  （10→4 内容 `0123`）；延长零填（4→8，
  新字节全 0）；同长、截零均为成功；符号
  链接跟随（经链接延长，目标变长）。
- 宽长：off_t 全 i64。稀疏延长
  3,000,000,000（过 2^31）成功且 stat 尺寸
  精确；2^62 与 INT64_MAX 本机亦成功
  （环境形，不入 pin 后两形）。
- 负长：-1/EINVAL(22)，且长度先于路径判定
  ——不存在路径、目录、甚至 NULL 路径配负长
  均为 EINVAL。
- 路径失败：不存在/悬空链接/空路径
  -1/ENOENT(2)；目录 -1/EISDIR(21)；穿普通
  文件 -1/ENOTDIR(20)；超 PATH_MAX
  -1/ENAMETOOLONG(36)；NULL 路径
  -1/EFAULT(14)。
- 只读文件（0444）本机 root 延长成功；
  非特权 EACCES(13) 形由内核调用继承，
  root 宿主无法确定性复现，不入 pin，登记。

## 实现

- interp `"truncate"` arm（setuid arm 后）：
  长度为全 i64，负长先判 -1/EINVAL（先于
  路径解码，与实测判定序一致）；其余一次
  Unix.LargeFile.truncate，成功 0/errno 不动，
  Unix_error 经 unix_errno_code 写 errno 槽
  返回 -1（utimes 形）。NULL/野路径走
  file_cstr 响亮陷阱（link/stat/access/
  utimes 安全侧分歧；glibc 为 -1/EFAULT），
  仅负长形不触及。
- emit_c 外层声明门 + setuid 旁自声明
  `extern int truncate(const char *, long);`，
  与 fs helper chunk 的同名声明兼容。C 端为
  真 libc truncate。Windows 有 _chsize 异形，
  登记。
- pin 一形（双端）：缩短保前缀、延长零填
  逐字节核、负长 EINVAL 尺寸不变、不存在
  路径配负长仍 EINVAL（判定序）、不存在/
  空路径 ENOENT、穿文件 ENOTDIR、目录
  EISDIR、链接跟随延长、悬空链接 ENOENT、
  3 GB 稀疏延长 stat 精确；逐字
  `fails=0 clean=0,0,0
  e=42,42,22,22,2,2,20,21,42,2,42`。

## 验证

- fail-before：最小 probe interp rc1 `unknown
  extern 'truncate'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function
  'truncate'`。
- pass-after：同 probe 双端逐字 `r=0 e=42`
  （interp、生成 C -O1/-O2，文件 10→4）。
  pin 单跑双端逐字同上。
- checkpoint `1b7ec90`（实现）与 `822e394`
  （pin）unproven 标注先行，RESULT 提交在后。
- 全量 suite **1249 passed; 0 failed; 0
  skipped**（基线 1246/1 总数 1247 + 2 新 pin
  `emit_c truncate`、`interp truncate` 全 ok，
  总数 1249；基线 tls flaky 本轮通过，无失败
  名）。suite 残留已清，工作树干净。
- 本地盘可用 123,986,276,352 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **2**（3-1：opendir, recvfrom），
  均为被执行风险检查拦住等用户本人放行；
  74375 序表至此只剩此两名。落地后 opendir
  须接 DIR 注册表、兑现 closedir/readdir
  响亮边界。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

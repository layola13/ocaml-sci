# inventory168 readdir 真实现（2026-12-22）

muse relay 79798 序61（ococ 频次 0，poll 之后；
inventory166 opendir 等用户本人放行维持不碰，本段
跳过 166 自 inventory167 头续）。授权：用户
2026-12-17 主动令 + 2026-12-20「非必要不要弹出
授权/你自己决定」+ 2026-12-22 09:49「继续做你的
工作」+ muse 79798 开工令。基线 inventory167 头
`64890c7cf250323d9e45298e8857667b6015501a`（全量
suite 1225/0），隔离 worktree
`~/workspace/ocaml-sci-inventory168`，分支
`ruili-c-inventory168`。主树与远程 `ruili-c f7ae4a0`
未动，未推送、未发 relay，完工回报父级核推；合入
等 resweep99 放行后一起（muse 72303）。repo
AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。closedir 段（inventory151）同形
对照，DIR 来源边界同其登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（DIR 由 libc opendir 取得，仅 probe
内；实现段不引入 opendir 用户面）：

- 正常枚举：新建目录（aaa.txt/bbb 子目录/ccc
  符号链接）依次返回 `.`、`..`、ccc、bbb、
  aaa.txt（文件系统顺序），每项 errno 不动；
  struct dirent 280 字节，d_ino i64@0、d_off
  i64@8、d_reclen u16@16、d_type u8@18、d_name
  @19；DT_DIR 4、DT_REG 8、DT_LNK 10。空目录
  只有 `.`、`..` 两项。
- EOF：返回 NULL 且 errno 不动（预置 42 保持），
  重复调用同形；EOF 与错误只能靠调用前预置
  errno 区分。
- 错误形：先 close 底层 fd（dirfd）再 readdir
  返回 NULL/EBADF(9)；closedir 后再 readdir
  同为 NULL/EBADF(9)（fork 子进程实测）。
- 无效指针：readdir(NULL) 在 fork 子进程内
  SIGSEGV，野指针 12345 同样 SIGSEGV——与
  closedir 的 NULL -1/EINVAL 不同，readdir 的
  NULL 无 errno 形制；全零缓冲返回
  NULL/ENOTDIR(20)。

## 实现

- interp `"readdir"` arm（poll 后）：interp 内尚无
  DIR 来源——opendir 序59 仍等用户本人放行、
  仍是 unknown extern，core sa_fs 目录扫描返回
  条目表、从不返回 DIR——故合法程序今天能传的
  任何指针（含 NULL）都不是活 DIR，全部走响亮
  Runtime_error 陷阱
  `readdir: no DIR source in the interpreter yet
  (opendir unimplemented)`，是 glibc 对 NULL/野
  指针 segfault 的安全侧；在此返回 NULL 会是
  静默 EOF（错值），绝不。opendir 段落地时须
  引入 DIR 注册表并把此分支换成真枚举（条目
  顺序、dirent 镜像、EOF NULL 且 errno 不动、
  fd 关闭后 EBADF），此处登记为接口边界。
- emit_c 外层声明门 + closedir 旁自声明门：
  guarded <dirent.h> include +
  `extern struct dirent *readdir(DIR *);`，与 fs
  helper chunk 及 closedir 声明共用同一头文件
  兼容（include guard）。C 端为真 libc readdir。
  Windows 无此形状登记。
- pin 三形：emit_c 真调一（DIR 由 ~rt 辅助函数
  的 libc opendir 供给，opendir 用户面不引入；
  新建 /tmp 目录含 aaa.txt 与 bbb，枚举恰
  `.`/`..`/`aaa.txt`/`bbb` 四项、按 d_name 字节
  匹配、d_type ∈ {0,4,8}、每项与 EOF 两次
  errno 预置 42 保持、closedir 0、pin 自清理），
  逐字 `fails=0 cnt=4 matched=4 clean=0,0,0
  e=42,42`，单独跑通且 /tmp 无残留；interp
  loud 两形（NULL 与非空 stack 缓冲）——interp
  无合法输入可 pin 真值，此为与 closedir 段的
  登记不对称（closedir 的 NULL 有 -1/EINVAL
  真形可双端 pin，readdir 的 NULL 是 segfault）。

## 验证

- fail-before：interp rc1 `unknown extern
  'readdir'`；生成 C 无声明，
  `-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'readdir'`。
- pass-after：interp rc1 响亮原文如上（NULL 与
  非空同）；生成 C 带自声明，gcc -std=c99 -O1
  -Werror=implicit-function-declaration rc0 零
  implicit（仅 probe 形制的 nonnull 警告）；
  emit_c pin 单独编译运行逐字同上。
- checkpoint `93132da`（unproven 标注，3 文件
  +312/-1）先行，RESULT 提交在后。
- 全量 suite **1227 passed; 1 failed; 0 skipped**
  （基线 1225/0 总数 1225 + 3 新 pin `emit_c
  readdir`、`interp readdir loud`、`interp
  readdir loud nonnull` 全 ok，总数 1228；唯一
  失败名 `ssh server openssh pubkey interop`，
  已知 flaky，与本段无关）。suite 残留已清，
  工作树干净。
- 本地盘可用 124,754,948,096 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc
  direct 名 **8**（9-1：opendir, recvfrom, send,
  sendto, setgid, setgroups, setuid, truncate）。
  序59 opendir 仍等用户本人放行；其落地后须接
  DIR 注册表，把 closedir/readdir 两段的响亮
  边界换成真关闭/真枚举。
- resweep99 收尾与 ococ hello 仍待用户本人放行。

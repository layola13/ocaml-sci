# RESULT ruili-c fs 整族扩面段三 (2026-12-18)

基线：`ruili-c` 头 `54f0f84659ab71a0c0b960da5f35829494ed2d03`
（fs 段二，已推远程），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/
解释器。全量基线 636 passed; 1 failed（tls mtls
flaky）。IO backbone 序 muse 未下，本段按段一登记切分
自取 fs 段三（用户 2026-12-17 16:45 主动令），muse
下序后调整后续。

提交链：checkpoint `114f57281f9c8a4135062ec8277befa99d13c11e`
（2 例探针入 test_sci，+1158 行）→ 实现
`495b52ca21cca7bf7f9f9bde0255d187ddc8fc1f`（lib/emit_c.ml
+737/-2）→ 本 RESULT。主会话推送远程，本段未自行
推送。

## 扩面名清单（38 名 core 镜像，fs 整族收口）

盘点 fs 族三段切第三段，段内整族子集完整，
SA_CORE_LINK 弱定义，零新链接依赖（libc only；
unlink/rmdir/rename/mkdir/chmod/link/symlink/chown/
fchown/chroot/mkfifo/access/realpath/dup/isatty/utimes
入 libc_externs 防弱桩劫持）：

- sa_fs 变更系 20：remove_file / remove_path / rename /
  make_dir / create_dir / make_dir_mode /
  create_dir_mode / mkdir_p / remove_dir /
  remove_dir_all / copy_file / set_permissions /
  set_times_ms / hard_link / symlink / chown / lchown /
  fchown / chroot / mkfifo
- sa_fs_watch 6：watch_create / watch_add /
  watch_remove / watch_poll / watch_next / watch_close
- sa_std_fd 7：fd_dup_raw / fd_from_raw / fd_into_raw /
  fd_close_raw / fd_is_terminal / fd_as_raw / fd_dup
- sa_std_fs 5：remove / exists / try_exists /
  canonicalize / read_link

与解释器派发表集合差核对：interp.ml 全部
sa_fs_*/sa_std_fs_*/sa_std_fd_* 名在 emit_c 均有 core
臂，差集为空。fs 三段 39+62+38=139，整族至此收口
（盘点 142 差 3 为口径差，段一已登记）。

## 语义（镜像 lib/interp.ml）

- 句柄走共享 sa_fs_alloc（fs_next 基数 1000000）与
  (fd, path) 表，canonicalize/read_link buffer 走共享
  sa_fmt 表。错误码 fs_err_code 同段一（ENOENT 3、
  EACCES/EPERM 4、EINVAL/EFAULT 1、EBADF 2、ENOMEM 5、
  余 6）；路径内嵌 NUL 返 3、null 指针返 6（exists/
  try_exists 全失败折 3/out 0）。
- make_dir/mkdir_p 逐组件 mkdir 忽略 EEXIST：已存在
  目录、末组件已存在文件、空路径、"." 均成功（探针
  钉）；中间组件是文件时下一级 ENOTDIR 返 6。
  create_dir 单级 mkdir，已存在 EEXIST 返 6，父缺失
  返 3。mode 形同。
- remove_path/remove_dir_all 同一 rm_tree：lstat 分型，
  真目录递归（跳 . / ..），symlink 只 unlink 不跟随，
  缺失返 3。remove_dir 非空/文件返 6。
- copy_file 先整读源（上限 256MiB 静默截断）再开
  目标截断写：源缺失返 3 且目标不动，目标是目录
  返 6，同文件自拷成功，目标 mode 不继承源。
- rename/hard_link/symlink 直达 syscall；symlink
  target 不必存在（悬空链接 exists 返 3、try_exists
  out 0、metadata is_symlink 1、read_link 读原文）；
  read_link 非链接 EINVAL 返 1、缺失返 3，失败 out
  先清 0。
- set_permissions 直 chmod 精确 mode；set_times_ms
  经 float 秒 + utimes，微秒向零截断与解释器同形
  （1700000000123ms 落盘 accessed_ms 读回
  1700000000122，探针钉）。
- chown/lchown 两名都走 chown（解释器 Unix.chown
  同形，lchown 跟随 symlink，怪癖逐字镜像不修）；
  has_uid/has_gid 为假传 -1；fchown 句柄 miss 返 2。
  chown 本机 capability-dropped root 亦 EPERM，探针
  钉 {0,4} 双臂。
- chroot 直达 syscall；探针只钉缺失/空路径 {3,4}，
  不钉成功臂（成功即毒化进程）。
- mkfifo 直达，metadata is_fifo 钉。
- watch 是桩面：watch_create 清 out 返 8，其余五名
  任意参数/任意 arity 恒返 8（解释器忽略参数）。
- fd 系：dup_raw/from_raw 负 fd 返 2 且 out 先清 0；
  from_raw 不验真伪直接包装（9999 读 EBADF：sa_fs 臂
  2、std 臂 6）；dup_raw(9999) dup 失败返 6；dup 句柄
  miss 返 2；as_raw/into_raw miss 返 2 且 out i32 先
  写 -1，into_raw 摘表不关 fd（后 file_close 返 2）；
  close_raw 负返 1、其余恒 0 忽略错误；is_terminal
  miss 返 2 且 out 不动。
- canonicalize：无 SA_FS_ROOT 时 realpath 失败回显
  输入字节原文（含内嵌 NUL，len 全长）返 0；有
  SA_FS_ROOT 时 realpath 失败返 fs 错误、逃逸全部
  root 返 4 且 out 0、root 内返句柄。手动差分三形
  （root=cwd / root=/ / 无 root）解释器与 C 读数
  逐一相等（10/5/1）。
- arity 不符回弱桩哨兵（remove_file 一参 -1 实测），
  watch_close 零参仍 8；未声明 fs 程序零
  sa_cx_fs/sa_cx_fd 符号（grep 0 实测）。

## 探针与读数

2 例差分探针共 175 检查（core_fs_tree 126 /
core_fs_fd 49），期望先经解释器干净目录核实全过，
探针树 sa_c_fs3_t 与文件 sa_c_fs3_fd.txt 落 suite
cwd、入口重置、出口自清（pass-after 后无 fs3 残留）。

- fail-before 全量：637 passed; 2 failed; 0 skipped，
  失败正是两新探针（tree 弱桩段错误 139、fd err）。
- pass-after 全量：638 passed; 1 failed; 0 skipped，
  唯一失败 `tls server asm 1302 mtls openssl` 预存
  flaky，两新探针 ok，无新失败名。
- 手工 build-c 两例 `-std=c99 -pedantic-errors
  -Wall -Wextra` 全过（警告仅 watch 未用参数与探针
  未用 helper 既有形态）；ASan/UBSan
  （detect_leaks=0）两例全过且自清。

## 残差

- 解释器 proc pidfd 表 generated C 尚无：fd 系对
  pidfd/proc 句柄走真 fd 形，待 process 段共表消
  （同 net 表 close miss 登记类）。
- rm_tree 递归深度无上限（解释器同形），只读目录
  中途失败部分删除（解释器同形）；readdir 中途错误
  与 EOF 不分（段二同）。
- copy_file 超 256MiB 静默截断（解释器同形）；
  set_times_ms 负 ms float 截断形未探；时间戳粒度
  依赖文件系统。
- chown/chroot 成功臂环境依赖未钉（见语义节）。
- Windows 形未实测：unlink/rmdir/mkdir/chmod/access/
  dup/isatty 映射 _* 形，link/symlink/chown/fchown/
  chroot/mkfifo/utimes/readlink 与目录树删除返 6，
  canonicalize 无 root 回显、有 root 返 6。
- out null 守卫跳过对解释器崩溃（安全侧既有类）；
  partial override、abort-vs-sentinel、仓 AGENTS.md
  deferred、emit_asm 分叉、json 空 key 崩溃对齐、
  net 表未建 close miss 返 2 均未变。

fs 整族 139 名收口。IO backbone 余 process →
std_net+net_plain → http_server → http_client，
待 muse 下序；不等下序则按盘点建议自取 process。

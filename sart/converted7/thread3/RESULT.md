# sart 第七轮 3/8 — interp extern 族 fs/io/env/proc

帮助对象：BEAR 自己的 sart 后端（interp）。产出在本目录，未 push；
`sart-wt` 只读参考，结束时 `git status` 干净。

## 名数（程序普查，可复算）

原版 `lib/interp.ml` `call_builtin`（14278 起）arm 名去重 **1,426**。
本轮 scope 定义（前缀 + 相邻 singleton）共 **260** 名：

| 族 | 名数 |
|---|---|
| `sa_fs_*` | 103 |
| `sa_std_fs_*` | 27 |
| `sa_io_*` | 15 |
| `sa_fd_*` + `sa_std_fd_*` | 3 + 7 |
| `sa_env_*` | 23 |
| `sa_std_process_*` | 50 |
| `sa_std_pidfd_*` | 6 |
| `sa_unix_*` + `sa_pipe` | 11 + 1 |
| singleton（`sys_read/write_file`、`sa_unsetenv`、`sa_std_read/close`、`sa_dup2`、`sa_fcntl`、`sa_umask`、`sa_stat/lstat/fstat`、`sa_access`、`sa_chmod/fchmod`） | 14 |

- 第六轮 base 已有 scope 内 15 名（env 9、io 5、`sa_unix_exit` 1；
  `sa_fd_write` 原为 stdio-only，本轮重做为真 fd 写）。
- **本轮新转 245 名**（`src/parts/23_interp_extern_r7.rtfrag`，
  5,336 行，`call_r7` 显式名表 gate + `call_r7_inner` dispatch；
  22_interp 只加 state 字段、delegate、fork_child print/exit 接线，
  删旧 `sa_fd_write` arm）。
- scope 260 名全部有实现，无遗漏（普查差集为空）。
- 全 extern：已处理 **328** / 1,426，**剩余 1,098** 名
  （清单 `diff/remaining_externs.txt`；大头 sa_std_net 166、
  sa_http 118、sa_net 61、sa_json 46、sa_std_tls 46、sa_cookie 43…）。

实现要点：真 syscall（`extern "C"` open/read/write/stat/fork/
execve/waitpid/pipe2/dup3/fcntl…，`__errno_location`，
`dlsym(NULL,"environ")` 读 host environ——rattle 不支持 extern
static）。原版怪癖照留：file handle = fd+1,000,000、metadata
mode=perm/rdev=0、`sa_fs_lchown` 跟随、sync_data 实调 fsync、
watch 族恒 8、pgid>0 spawn 子进程不 setpgid、exec_capture 先读
stdout 再 stderr、abort=Panic 134、pidfd kill 无 ESRCH 容忍、
`sa_unix_spawn` cfg 64B 全校验/PATH 搜索/xerr、fork 子进程
print 直写 fd1 且 exit 走 `_exit`、SA_FS_ROOT fail-closed。

## 差分门禁

`python3 gate.py` → **42/42 PASS**（`logs/gate_final.log`），
对 OCaml oracle（/tmp/sart-r4t6-ocaml）字节比对
stdout+stderr+rc；每 binary 独立 fresh cwd + 相同 fixture，
mutating 样本另比 `work/` 文件树（名/类型/perm/内容）。

- 新样本 9 个（自写，`gen_samples.py` 生成）：fs_basic（含
  SA_FS_ROOT 变体）、fs_file、fs_dir、env_io（喂 stdin）、proc、
  proc_abort、fallible_err、unix、errors（含 SA_FS_ROOT 变体）；
  另 9 个 check 差分。样本实际调用 scope 内 **255/260** 名
  （未调用：env buffer 三件套为第六轮已有、std_fs read
  to_string/base64 两名与已测 read_file 同 arm）。
- 第六轮回归子集 22 项（hello/fib/…/unknown_extern/test/version）。
- 负对照 1 项（hello vs fib 输出须可区分）。

归一化仅限 host 可变值：cwd/exe 路径、metadata-json 的
ino/dev/created/accessed/changed 时间戳；pid/ino/dev/时间类
一律只打印关系（>0 等），try_wait ready 只打印形状（竞态）。
inherit-stdout 子进程用 /bin/true 避免与父进程输出竞态排序。

构建：`python3 build.py` rc0，app.rt 32,347 行，
bin/sa 2,949,696B（std crate 缓存下约 3.5s）。

## 已知偏差 / 未证

- `sa_env_args_json`/`current_exe` 内容依赖 binary 路径，只验
  argc/长度形状，未字节比对内容。
- `sa_env_vars_json` 多个 override 追加顺序原版即 Hashtbl
  fold 未定序；样本只用 1 个 override。
- io_read/read_exact 负 cap 原版抛 Invalid_argument 未捕获；
  本实现返回 Runtime 文本，未差分崩溃形状。
- metadata blksize/blocks 原版 shell-out `stat -c`，本实现直读
  stat buf 同字段；样本实测一致（4096/8）。
- env override 存储沿用第六轮 String-lossy，非 UTF-8 env 值
  未证。
- 档位：能跑 + 上述差分已清；未合入主线（本轮不 push，
  父级整合），整栈/CI 未验。

# DESIGN ruili-sart 移植段6：process 余 33 名 + fs_metadata 盘点

承 net3/proc1（362f3b0）。inventory 复核：sart 覆盖
796、登记臂 1098、缺口 445、process 缺口 33、
net 缺口 87。

## process 33 名分组（OCaml 登记臂）

- proc_arm 24 名（任务口径 21，实数 24：spawn 既有
  覆盖不在内，spawn_stream 在内）：run 1（n>=3）、
  exec_capture/spawn_cwd/run_cwd/spawn_stream 4
  （n>=5）、exec_capture_cwd/spawn_stream_cwd 2
  （n>=7）、spawn_bidi_cwd 1（n>=8）、command_ext
  三族 run/spawn/spawn_stream 各 ext 3（n>=12）、
  ext_pidfd 3（n>=13）、ext_chroot/ext_groups 6
  （n>=15）、ext_uid_gid 3（n>=16）、
  exec_command_ext 1（n>=21）。
- 其余 9 名：pidfd/into_pidfd 2、read_stdout/
  read_stderr 2、try_wait/try_wait_raw 2、child_id、
  close、wait_raw 各 1。

闭包盘点（OCaml 33 名探针生成 C 126,048B）：
proc_arm 本体 + spawn_common/child_fail/parse_argv/
str/free_argv/capture_fd/opts 约 31KB（544 行）；
wait/try_wait/child_id/pidfd/read_pipe/close 约
155 行。整批一并做，不拆：同 shard 一次接线。

适配（sart proc_ent 只有 {h,pid,live}，模板在
sa_base expand 表不可改字段）：新 shard
ec_helpers_af 加侧表 sa_cx_proc_xent
{h,pgid,pidfd,in_fd,out_fd,err_fd,status} +
pidfd 表，helper 文本逐字移植后把 e->pgid/pidfd/
in/out/err/status 改走侧表；do_wait/try_wait 用
status 缓存版（ae 的 live 版保留给 signal）；
sa_cx_fs_i63->sa_cx_i63（同前）；缺失件补齐：
fs_loud_store、fs_read_into（去 out_ok 注册表检查，
登记）、SA_CX_FS_READ/CLOSE 宏；proc_str 去
sa_cx_stage（sart 无 reg/shadow staging，登记）。
既有件复用：sa_fs_alloc、sa_cx_fs_add、sa_fmt_new、
slot32/64、fs_err、proc_find。

## fs_metadata 38 名盘点（本段只盘点不移植）

- meta_field 37 名（n>=1，value）：accessed/blksize/
  blocks/changed/created/dev/gid/ino/is_* 8/len/mode/
  modified/nlink/rdev/st_* 17/uid，单 helper 字段
  序号臂。
- meta_fallible 1 名：sa_fs_metadata_json（n>=2，
  status 臂）。
- 真 type 对齐登记：sa_fs_metadata/_free fallible
  loss 在本族（4 处真 type 之一），移植时不擅自改
  语义，待对齐裁决；本段不碰。
- sart 侧无 fs_meta 表（shrink 关生成 C 仅 2 处
  提及），下段移植需 meta 表 + lstat helper 闭包。

## 验证

33 名探针逐名 build-c，臂行与 OCaml 生成 C 对照，
cc+运行（全零参：spawn 族 parse_argv 空返 1 等，
两版同形）；另加真 spawn 探针（/bin/true argv）
验 run/wait/child_id/close 真路径。hello/fib
shrink 字节不回归；逃逸两路 md5 登记（新 shard
全发增量）。478/541 未随附不冒认。
预期覆盖 796->829，process 缺口 33->0，
登记臂缺口 445->412。

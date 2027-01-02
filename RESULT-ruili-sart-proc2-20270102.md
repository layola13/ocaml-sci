# RESULT ruili-sart 移植段6：process 余 33 名 + fs_metadata 盘点

承 net3/proc1（362f3b0），DESIGN 3eea415。OCaml 对照
只读头 b0c908d。

## 做了什么

ec_body_ac 加 33 臂（p01.rt），新 shard ec_helpers_af
（p02.rt 接线）：

- proc_arm 24 名（run/exec_capture/spawn_cwd/run_cwd/
  spawn_stream、cwd 变体、spawn_bidi_cwd、command_ext
  三族 ext/ext_pidfd/ext_chroot/ext_groups/ext_uid_gid、
  exec_command_ext）+ pidfd/into_pidfd、read_stdout/
  read_stderr、try_wait/try_wait_raw、child_id、close、
  wait_raw 9 名。process 族清零。
- helper 逐字移植：spawn_common/child_fail/parse_argv/
  str/free_argv/capture_fd/opts、wait/try_wait/child_id/
  pidfd/read_pipe/close、fs_read_into、fs_loud_store。
  适配登记：sart proc_ent {h,pid,live} 不可改字段，
  pgid/pidfd/in/out/err/status 走侧表 sa_cx_proc_xent
  + pidfd 表；do_wait 用 status 缓存版 do_wait_x
  （ae live 版保留给 signal）；sa_cx_fs_i63->sa_cx_i63；
  proc_wait->proc_wait2（sart 既有同名 helper 占名）；
  proc_str 去 sa_cx_stage、fs_read_into 去 out_ok
  （sart 无 reg/shadow，登记）；补 environ/execvpe/
  setgroups 声明与 SA_CX_FS_READ/CLOSE 宏。
- fs_metadata 38 名只盘点（DESIGN）：meta_field 37
  （n>=1 value）+ metadata_json 1（n>=2 status）；
  sa_fs_metadata/_free fallible loss 真 type 对齐
  在本族，登记不改语义；sart 无 fs_meta 表。

## 读数（rattle+.rti 冷编 17/17 rc0，bin 11,097,664B）

- 33 名探针（真实元数，stream ext 族 guard 后还有
  out 参）：sart 生成 C 66,907B，OCaml 126,698B；
  臂行 32/33 逐字 IDENTICAL，wait_raw 仅 helper
  改名 proc_wait2。cc 两版 rc0（各 1 write 警告）；
  全零参运行两版同 loud store rc1（child_id null
  out，形同）。
- 真 spawn 探针（/bin/true argv）：spawn/child_id/
  wait_raw/close/run 全 rc0，sart 与 OCaml 同 ok rc0。
- 覆盖（inventory 复核）：sart 796->829，process
  缺口 33->0，登记臂缺口 445->412，net 缺口 87 不变。
- 不回归：hello shrink 5,841B（5,585，+256 为 af
  无名块宏/声明恒保留）、fib 7,618B（7,362，+256）、
  vtable 7,980B，cc+运行 rc0。
- 逃逸：hello --shrink=0 与 SA_EMIT_C_SHRINK=0 md5
  同 524a42d0…（522,259B，net3 500,353，+21,906
  为新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认。

## 后续

fs_metadata 38 名移植（meta 表 + lstat 闭包，
fallible 对齐待裁决）；net 余 87 名。未推远端，
等主会话推回读。未碰 OCaml 树/held/SAB。

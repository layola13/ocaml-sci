# DESIGN ruili-sart 移植段9：fs 余 48 名整批

承 fs1（9d840d4d），OCaml 对照只读头 b0c908d。
起点覆盖 898、登记臂缺口 343、net 缺口 87、
fs 缺口 48（fs_gap 脚本复核，fs2-out/gap.json）。

## 整批 48 名分组

- read 整读 7：sa_fs_read_file/_base64/
  read_to_string（status，read_fallible）、
  sa_std_fs_read_file/_base64/read_to_string
  （std_read_whole）、sa_fs_read_file_view。
- read_dir 7：sa_fs_read_dir_entries/_json
  （status，meta_fallible）、sa_std_fs_read_dir_
  entries/_json（std_read_dir）、dir_entries_
  len/entry/free、dir_entry_free、dir_buffer_
  data/len/free、std dir_entries_get（计 12，
  含 dir 表填充 read_dir 本体）。
- file 13：file_create/read/read_exact/write/
  seek/truncate/sync/sync_data/flush（常量 0
  body）、std file_read_at/read_exact_at/write/
  write_at/write_all_at/seek、open_options、
  open_create_excl（计 17）。
- write_file 2：write_file/_base64。
- chown/times 4：chown/lchown/fchown/
  set_times_ms。
- watch 6：watch_create + add/remove/poll/
  next/close（常量 0 body，guard 0）。

合计 48，fs 族清零预期。

## 实现与适配（登记，不改语义）

ec_body_ac 加 48 臂（臂行逐字取 OCaml 生成 C，
status 臂按既有 status 形），新 shard
ec_helpers_ai（ah 后）放 helper 闭包逐字移植。
适配沿 fs1 口径：sa_cx_fs_i63->sa_cx_i63、
SA_CX_FS_* 宏->POSIX 名、stat_t->struct stat、
intern 去 reg_add、stage 去除登记、dirent
守卫。read_dir 填充 ah 已建 dir 表；file 表
若与 sart 既有 fd 表重名则收窄/改名登记
（proc2 先例）。fallible loss 真 type 对齐
不改（meta1/fs1 登记延续）。

## 验证

48 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真路径 harness：
临时目录 write_file/read_file/read_to_string/
read_dir entries+entry+len/free、file_create/
write/seek/read/truncate/sync、chown 本人、
set_times、watch_create/add/poll/close 链
（sart 真跑，OCaml 同 harness 对照）。
hello/fib/vtable 不回归；逃逸两路 md5 登记。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 898->946，登记臂缺口 343->295，
fs 缺口 48->0。

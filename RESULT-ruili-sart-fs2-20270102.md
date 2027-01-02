# RESULT ruili-sart 移植段9：fs 余 48 名整批清零

承 fs1（9d840d4d），DESIGN cc69367b。OCaml 对照
只读头 b0c908d。

## 做了什么

ec_body_ac 加 48 臂（p01.rt），新 shard
ec_helpers_ai（p02.rt 接线，ah 后，30,307B）：

- read 整读/view、read_dir/dir 表填充
  （dir_scan/dir_add/dir_get/entries_len/
  entry/free、dir_buffer data/len/free）、
  file create/read/read_exact/write/seek/
  truncate/sync/flush、std file read_at/
  read_exact_at/write/write_at/write_all_at/
  seek、open_options/open_create_excl、
  write_file/_base64、chown/lchown/fchown、
  set_times_ms、watch 6 名。fs 族清零。
- helper 闭包 47 块逐字移植。适配登记：
  sa_cx_fs_i63->sa_cx_i63、SA_CX_FS_* 宏->
  POSIX 名、stat_t->struct stat、
  SA_CX_DATA_MAX 数值 1073741824LL、
  out_ok reg 检查去除、stage 去除、
  slotptr->slot64、oflags 用 sart 1 参版
  +custom128->O_EXCL、utimes tv 加 (void*)
  消警告；sart 既有 sa_cx_fs_file_read 是
  std 4 参形，OCaml 3 参 helper 改名
  sa_cx_fs_file_read_raw（臂行随改名）；
  ag meta_fallible 只 kind<=1，read_dir
  两臂改走 ai 内 dir_fallible 包装
  （OCaml meta_fallible kind2/3 本体逐字）；
  dir_buffer len/free 臂 i63 随改名。
  fallible loss 真 type 对齐未改。

## 读数（rattle+.rti 冷编 17/17 rc0 4.328s，bin 11,171,392B）

- 48 名探针：sart 生成 C 68,641B，OCaml
  131,988B；臂行 43/48 逐字 IDENTICAL，
  5 名改名适配（file_read_raw、
  read_dir 两臂 dir_fallible、dir_buffer
  len/free i63）。cc 两版 rc0 零警告，
  全零参两版同 loud store rc1。
- 真路径 harness 两版逐行一致 rc0：
  write/write_b64、read/read_str/read_b64、
  fallible read、view、dir entries/entry/
  get/free、dir_json、create、open_options、
  fwrite/seek/fread/read_exact/write_at/
  write_all_at/read_at/read_exact_at、
  flush/sync、fchown、truncate、
  excl 已有 rc6、chown/lchown、set_times、
  watch 全 8、dir_buffer 全 0（句柄形
  两版同）。
- 覆盖（inventory 复核）：sart 898->946，
  fs 缺口 48->0，登记臂缺口 343->295，
  net 缺口 87 不变。
- 不回归：hello/fib/vtable shrink 字节与
  fs1 逐一相同（5,969/7,746/8,108），
  cc 零警告运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 efbf8633…
  （573,776B，fs1 543,461，+30,315
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

登记臂缺口 295（net 87 最大族）；
残余 119 名对账未含本段口径。
未推远端，等主会话推回读。未碰
OCaml 树/held/SAB。

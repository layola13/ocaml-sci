# RESULT ruili-sart 移植段8：fs 全族首批 31 名

承 meta1（074746fb），DESIGN 77670c52。OCaml 对照
只读头 b0c908d。

## 做了什么

ec_body_ac 加 31 臂（p01.rt），新 shard
ec_helpers_ah（p02.rt 接线，ag 后）：

- path_op 13 + two_path 4 + dir_entry 6 +
  std 单名 8（exists/try_exists、std_metadata/
  json、metadata_free、std_len、read_link、
  file_from_raw_fd）。
- helper 闭包逐字移植：intern、dir 表+find、
  dir_entry_field/name_ptr、from_raw_fd、std_len、
  write_all、mkdir_p、rm_tree、path_op、two_path、
  exists、read_link。适配登记见 DESIGN
  （i63/宏->POSIX/stat/intern 去 reg_add/
  write_all 去 stage/dirent 守卫）。
  std_metadata 复用 ag meta_fallible（kind0 注册
  cx2 表、kind1 json 句柄），metadata_free 改
  cx2 表 live=0，与 field 臂句柄一致；dir 表
  本段只建表，read_dir 填充后续段。
- 既有 sa_fs_metadata/_free raw-fallible 臂 cc
  失败根因定位：臂体 return struct sa_fallible，
  wrapper 非 fallible 时返回 uint64 形，struct
  不能转 uint64；fallible loss 真 type 对齐
  待裁决，本段未改。

## 读数（rattle+.rti 冷编 17/17 rc0 4.23s，bin 11,130,432B）

- 31 名探针：sart 生成 C 41,105B，OCaml
  95,148B；臂行 31/31 逐字 IDENTICAL。cc 两版
  rc0 零警告，全零参运行两版同 loud store rc1
  （from_raw_fd 空 out）。
- 真路径 harness 两版逐行一致 rc0：mkdir_p=0、
  exists=0/try out=1、len=8、meta 句柄非零、
  free=0、copy/rename/hard/sym=0、readlink
  目标正确、chmod/mkfifo/remove/rmall=0、
  exists_after=3。
- 覆盖（inventory 复核）：sart 867->898，
  fs 缺口 79->48，登记臂缺口 374->343，
  net 缺口 87 不变。
- 不回归：hello shrink 5,969B（meta1 5,841，
  +128 无名块）、fib 7,746B、vtable 8,108B，
  cc 零警告运行 rc0。
- 逃逸：hello --shrink=0 与 SA_EMIT_C_SHRINK=0
  md5 同 5d3c485f…（543,461B，meta1 532,021，
  +11,440 为新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认（541 整合
  时 BEAR 跑）。

## 后续

fs 余 48 名（read_whole/read_fallible/read_dir/
file_*/watch/chown/write_file 等）；net 余 87 名。
未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。

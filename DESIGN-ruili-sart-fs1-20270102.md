# DESIGN ruili-sart 移植段8：fs 全族首批 31 名

承 meta1（074746fb），OCaml 对照只读头 b0c908d。
起点覆盖 867、登记臂缺口 374、net 缺口 87、
fs 缺口 79（std_fs 23 + sa_fs_* 非 metadata 56，
脚本 fs_gap.py 复核）。

## 首批 31 名（同形状 value 单 helper）

- path_op 13：chroot/create_dir(_mode)/make_dir
  (_mode)/mkdir_p/mkfifo/remove_dir/remove_dir_all/
  remove_file/remove_path/set_permissions/
  std_fs_remove。
- two_path 4：copy_file/hard_link/rename/symlink。
- dir_entry 6：field 4（file_name_len/name_len/
  ino/kind）+ name_ptr 2。
- std 单名 8：exists/try_exists、std_metadata/
  std_metadata_json、metadata_free、std_len、
  read_link、file_from_raw_fd。

## 实现与适配（登记，不改语义）

ec_body_ac 加 31 臂（臂行逐字取 OCaml 生成 C），
新 shard ec_helpers_ah（ag 后）放 helper 闭包
逐字移植：intern/dir 表+find/dir_entry_field/
name_ptr、from_raw_fd、std_len、mkdir_p、rm_tree、
write_all、path_op、two_path、exists、read_link。
适配：sa_cx_fs_i63->sa_cx_i63、SA_CX_FS_* 宏->
POSIX 名（unlink/rmdir/mkdir/chmod/open/read/
close/write/access/stat/lstat，同 ag 口径）、
sa_cx_fs_stat_t->struct stat、intern 去
sa_reg_add（sart 无此表，登记）、write_all 去
sa_cx_stage（sart 无 staging，proc2 已登记，
DATA_MAX 数值保留）、rm_tree 的
SA_CX_FS_HAVE_DIRENT 改 shard 内 dirent.h
__has_include 守卫。
std_metadata 适配：kind0/1 复用 ag 的
meta_fallible（kind0 注册 cx2 表、kind1 json
句柄），out 先清零、status 作返回值；
metadata_free 适配 cx2 表 live=0（与 field 臂
句柄一致，OCaml metas 表口径偏差同 meta1 登记）。
dir 表本段只建表+find，read_dir 填充后续段。

既有 sa_fs_metadata/_free raw-fallible 臂 cc
失败根因定位：臂体 return struct sa_fallible，
wrapper 签名非 fallible 时返回 uint64 形，
struct 不能转 uint64 故 cc 报错；属 fallible
loss 真 type 对齐（4 处之一），本段不改。

## 验证

31 名探针逐名 build-c，臂行与 OCaml 生成 C
对照；cc+运行全零参两版对照；真路径 harness：
临时目录内 mkdir_p/exists/try_exists/len/
metadata+field/free/copy/rename/hard_link/
symlink/read_link/set_permissions/remove 链
（sart 侧真跑，OCaml 侧同 harness 对照）。
hello/fib/vtable 不回归；逃逸两路 md5 登记。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 867->898，登记臂缺口 374->343，
fs 缺口 79->48。
